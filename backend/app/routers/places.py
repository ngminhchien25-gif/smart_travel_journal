"""Địa điểm: ảnh, sự kiện tương tác, lịch sử tìm kiếm và ghi chú AI.

Nguyên tắc dữ liệu:
- Sự kiện và lịch sử tìm kiếm là TÍN HIỆU THẬT của người dùng, dùng để cá nhân hóa.
- Ghi chú AI (place_ai_notes) là SUY ĐOÁN từ tên và nhóm, luôn đánh dấu chưa kiểm chứng, không dùng để xếp hạng.
- Mọi dữ liệu theo người dùng xóa được bằng DELETE /places/history, và tự xóa khi tài khoản bị xóa.
"""
import asyncio
import json
import logging
import uuid
import weakref
from collections.abc import Sequence
from datetime import datetime, timedelta, timezone
from typing import Annotated, Any, Literal

import asyncpg
import httpx
from fastapi import APIRouter, Depends, Request
from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, field_validator

from ..db import get_conn
from ..photos import (
    GetJson,
    Photo,
    PhotosNotConfigured,
    RateLimited,
    make_get_json,
    resolve_photo,
    user_agent_from_env,
)
from ..security import current_user_id
from ..sync_logic import clamp_updated_at

logger = logging.getLogger("diago.places")
router = APIRouter(prefix="/places", tags=["places"])

EventType = Literal["impression", "open", "save", "directions", "dismiss", "visit", "search_click"]
TimeSlotName = Literal["morning", "noon", "afternoon", "evening", "night"]

PHOTO_FOUND_TTL = timedelta(days=90)
PHOTO_NONE_TTL = timedelta(days=14)
MAX_PHOTO_IDS = 12
MAX_INTENT_CHARS = 2000
PHOTO_WORKERS = 3
# Thời gian tối đa một yêu cầu chờ ảnh được tìm xong trước khi trả lời (giây). Chưa xong thì để `pending`
# và tác vụ vẫn chạy tiếp ở nền.
PHOTO_WAIT_S = 2.5

# Địa điểm đang được tìm ảnh ở nền, để hai yêu cầu cùng lúc không gọi Wikimedia hai lần.
_inflight: set[str] = set()
# Giữ tham chiếu tới các tác vụ nền, nếu không asyncio có thể thu gom chúng khi chưa chạy xong.
_tasks: set[asyncio.Task] = set()
# Mỗi vòng lặp sự kiện có một semaphore riêng (test tạo vòng lặp mới cho mỗi test).
_gates: "weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, asyncio.Semaphore]" = weakref.WeakKeyDictionary()

EVENT_SQL = """
INSERT INTO place_events (id, user_id, place_id, event_type, time_slot, occurred_at)
SELECT $1::uuid, $2::uuid, $3::text, $4::text, $5::text, $6::timestamptz
WHERE EXISTS (SELECT 1 FROM places WHERE id = $3::text)
ON CONFLICT (id) DO NOTHING
"""

SEARCH_SQL = """
INSERT INTO search_events (id, user_id, query, intent, result_count, clicked_place_id, occurred_at)
VALUES ($1::uuid, $2::uuid, $3::text, $4::jsonb, $5::int,
        (SELECT id FROM places WHERE id = $6::text), $7::timestamptz)
ON CONFLICT (id) DO NOTHING
"""

PHOTOS_SQL = """
SELECT p.id, p.name, ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lng,
       p.wikidata, p.commons,
       ph.status, ph.title, ph.thumb_url, ph.page_url, ph.license, ph.author, ph.method, ph.checked_at
FROM places p
LEFT JOIN place_photos ph ON ph.place_id = p.id
WHERE p.id = ANY($1::text[])
"""

SAVE_PHOTO_SQL = """
INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method, checked_at)
VALUES ($1::text, $2::text, $3::text, $4::text, $5::text, $6::text, $7::text, $8::text, now())
ON CONFLICT (place_id) DO UPDATE SET
    status = EXCLUDED.status, title = EXCLUDED.title, thumb_url = EXCLUDED.thumb_url,
    page_url = EXCLUDED.page_url, license = EXCLUDED.license, author = EXCLUDED.author,
    method = EXCLUDED.method, checked_at = now()
"""

AI_NOTE_SQL = """
INSERT INTO place_ai_notes (place_id, time_slot, best_for, tip, reason, model, verified, generated_at)
SELECT $1::text, $3::text, $4::text, $5::text, $6::text, $7::text, false, now()
WHERE EXISTS (SELECT 1 FROM places WHERE id = $1::text AND name = $2::text)
ON CONFLICT (place_id, time_slot) DO UPDATE SET
    best_for = EXCLUDED.best_for, tip = EXCLUDED.tip, reason = EXCLUDED.reason,
    model = EXCLUDED.model, verified = false, generated_at = now()
"""


def _affected(command_tag: str) -> int:
    """Số dòng bị ảnh hưởng từ kết quả của conn.execute, ví dụ 'INSERT 0 1' -> 1."""
    try:
        return int(command_tag.rsplit(" ", 1)[-1])
    except ValueError:
        return 0


# ---------------------------------------------------------------- sự kiện
class PlaceEventIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: uuid.UUID
    place_id: str = Field(min_length=1, max_length=64)
    type: EventType
    time_slot: TimeSlotName | None = None
    occurred_at: AwareDatetime


class EventsIn(BaseModel):
    events: list[PlaceEventIn] = Field(min_length=1, max_length=100)


class EventsOut(BaseModel):
    accepted: int
    skipped: int  # đã có từ trước, hoặc địa điểm không có trong bảng places


@router.post("/events", response_model=EventsOut)
async def post_events(
    body: EventsIn,
    user_id: uuid.UUID = Depends(current_user_id),
    conn: asyncpg.Connection = Depends(get_conn),
) -> EventsOut:
    now = datetime.now(timezone.utc)
    accepted = 0
    async with conn.transaction():
        for e in body.events:
            res = await conn.execute(
                EVENT_SQL, e.id, user_id, e.place_id, e.type, e.time_slot,
                clamp_updated_at(e.occurred_at, now),
            )
            accepted += _affected(res)
    return EventsOut(accepted=accepted, skipped=len(body.events) - accepted)


class SearchEventIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: uuid.UUID
    query: str = Field(min_length=1, max_length=200)
    intent: dict[str, Any] | None = None
    result_count: int = Field(default=0, ge=0, le=10_000)
    clicked_place_id: str | None = Field(default=None, max_length=64)
    occurred_at: AwareDatetime

    @field_validator("query")
    @classmethod
    def _not_blank(cls, v: str) -> str:
        v = " ".join(v.split())
        if not v:
            raise ValueError("Câu tìm không được để trống")
        return v

    @field_validator("intent")
    @classmethod
    def _small(cls, v: dict[str, Any] | None) -> dict[str, Any] | None:
        if v is not None and len(json.dumps(v, ensure_ascii=False)) > MAX_INTENT_CHARS:
            raise ValueError("intent quá lớn")
        return v


class SearchEventOut(BaseModel):
    stored: bool  # false nếu id này đã được gửi trước đó


@router.post("/search-events", response_model=SearchEventOut)
async def post_search_event(
    body: SearchEventIn,
    user_id: uuid.UUID = Depends(current_user_id),
    conn: asyncpg.Connection = Depends(get_conn),
) -> SearchEventOut:
    res = await conn.execute(
        SEARCH_SQL, body.id, user_id, body.query,
        None if body.intent is None else json.dumps(body.intent, ensure_ascii=False),
        body.result_count, body.clicked_place_id,
        clamp_updated_at(body.occurred_at, datetime.now(timezone.utc)),
    )
    return SearchEventOut(stored=_affected(res) == 1)


class HistoryOut(BaseModel):
    place_events: int
    search_events: int


@router.delete("/history", response_model=HistoryOut)
async def delete_history(
    user_id: uuid.UUID = Depends(current_user_id),
    conn: asyncpg.Connection = Depends(get_conn),
) -> HistoryOut:
    """Xóa toàn bộ sự kiện và lịch sử tìm kiếm của chính người dùng."""
    async with conn.transaction():
        events = _affected(await conn.execute("DELETE FROM place_events WHERE user_id = $1", user_id))
        searches = _affected(await conn.execute("DELETE FROM search_events WHERE user_id = $1", user_id))
    return HistoryOut(place_events=events, search_events=searches)


# ---------------------------------------------------------------- ảnh
class PhotoOut(BaseModel):
    thumb_url: str
    page_url: str
    license: str
    author: str
    attribution: str
    method: str


class PhotosIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    ids: list[str] = Field(min_length=1, max_length=MAX_PHOTO_IDS)
    # true: chỉ trả ảnh đã có trong bảng place_photos, không gọi Wikimedia và không tạo tác vụ tìm ảnh.
    cached_only: bool = False

    @field_validator("ids")
    @classmethod
    def _ids_ok(cls, v: list[str]) -> list[str]:
        if any(not i or len(i) > 64 for i in v):
            raise ValueError("id địa điểm không hợp lệ")
        return v


class PhotosOut(BaseModel):
    photos: dict[str, PhotoOut | None]
    pending: list[str]  # chưa tìm xong trong thời gian chờ: máy khách hỏi lại sau vài giây
    enabled: bool  # false nếu máy chủ chưa cấu hình WIKIMEDIA_USER_AGENT


def photo_provider() -> GetJson | None:
    """Hàm gọi JSON tới Wikimedia, hoặc None nếu chưa cấu hình WIKIMEDIA_USER_AGENT."""
    try:
        user_agent = user_agent_from_env()
    except PhotosNotConfigured:
        return None

    async def call(url: str, params: dict) -> dict:
        async with httpx.AsyncClient(timeout=10) as client:
            return await make_get_json(client, user_agent)(url, params)

    return call


def _fresh(row: asyncpg.Record, now: datetime) -> bool:
    status, checked = row["status"], row["checked_at"]
    if status is None or checked is None:
        return False
    return now - checked < (PHOTO_FOUND_TTL if status == "found" else PHOTO_NONE_TTL)


def _photo_out(row: asyncpg.Record) -> PhotoOut:
    p = Photo(row["title"] or "", row["thumb_url"], row["page_url"] or "", row["license"] or "",
              row["author"] or "", row["method"] or "")
    return PhotoOut(thumb_url=p.thumb_url, page_url=p.page_url, license=p.license, author=p.author,
                    attribution=p.attribution, method=p.method)


async def _save_photo(pool: asyncpg.Pool, place_id: str, photo: Photo | None) -> None:
    async with pool.acquire() as conn:
        if photo is None:
            await conn.execute(SAVE_PHOTO_SQL, place_id, "none", None, None, None, None, None, None)
        else:
            await conn.execute(SAVE_PHOTO_SQL, place_id, "found", photo.title, photo.thumb_url,
                               photo.page_url, photo.license, photo.author, photo.method)


def _gate() -> asyncio.Semaphore:
    """Giới hạn PHOTO_WORKERS lần tìm ảnh cùng lúc trên toàn máy chủ (không phụ thuộc số yêu cầu)."""
    loop = asyncio.get_running_loop()
    gate = _gates.get(loop)
    if gate is None:
        gate = _gates[loop] = asyncio.Semaphore(PHOTO_WORKERS)
    return gate


async def resolve_one(pool: asyncpg.Pool, get_json: GetJson, t: dict) -> None:
    """Tìm ảnh cho một địa điểm rồi lưu. Lỗi mạng hoặc bị giới hạn thì KHÔNG lưu kết quả "không có ảnh",
    để lần sau thử lại. Không bao giờ ném lỗi (chạy trong tác vụ nền)."""
    try:
        async with _gate():
            photo = await resolve_photo(
                get_json, name=t["name"], lat=t["lat"], lon=t["lng"],
                wikidata=t["wikidata"], commons=t["commons"],
            )
        await _save_photo(pool, t["id"], photo)
    except (httpx.HTTPError, RateLimited, ValueError, asyncpg.PostgresError) as e:
        logger.warning("Không tìm được ảnh cho %s: %s", t["id"], type(e).__name__)
    except asyncio.CancelledError:
        raise
    except Exception:  # noqa: BLE001 - tác vụ nền không được làm sập máy chủ
        logger.exception("Lỗi không lường trước khi tìm ảnh cho %s", t["id"])
    finally:
        _inflight.discard(t["id"])


def _start_resolving(pool: asyncpg.Pool, get_json: GetJson, t: dict) -> asyncio.Task:
    task = asyncio.create_task(resolve_one(pool, get_json, t))
    _tasks.add(task)
    task.add_done_callback(_tasks.discard)
    return task


@router.post("/photos", response_model=PhotosOut)
async def post_photos(
    body: PhotosIn,
    request: Request,
    _user: uuid.UUID = Depends(current_user_id),
    conn: asyncpg.Connection = Depends(get_conn),
    provider: Annotated[GetJson | None, Depends(photo_provider)] = None,
) -> PhotosOut:
    """Ảnh đã có thì trả ngay. Chưa có (hoặc đã cũ) thì tìm ở Wikimedia Commons và chờ tối đa PHOTO_WAIT_S giây
    để trả luôn; chưa xong thì báo trong `pending` và việc tìm vẫn tiếp tục ở nền.

    `cached_only=true`: chỉ đọc bảng place_photos, không gọi Wikimedia; địa điểm chưa từng được kiểm tra
    bị bỏ khỏi `photos`."""
    now = datetime.now(timezone.utc)
    ids = list(dict.fromkeys(body.ids))
    known = {r["id"]: r for r in await conn.fetch(PHOTOS_SQL, ids)}

    if body.cached_only:
        cached: dict[str, PhotoOut | None] = {}
        for pid in ids:
            row = known.get(pid)
            if row is None or row["status"] is None:
                continue  # không có địa điểm này, hoặc chưa từng tìm ảnh
            cached[pid] = _photo_out(row) if row["status"] == "found" else None  # cả bản cũ
        return PhotosOut(photos=cached, pending=[], enabled=provider is not None)

    photos: dict[str, PhotoOut | None] = {}
    needs_photo: list[str] = []  # chưa có ảnh để hiện và đang cần tìm: nếu chưa xong thì báo pending
    started: dict[str, asyncio.Task] = {}
    for pid in ids:
        row = known.get(pid)
        if row is None:
            photos[pid] = None
            continue
        # Ảnh cũ vẫn hiện trong lúc làm mới.
        photos[pid] = _photo_out(row) if row["status"] == "found" else None
        if _fresh(row, now) or provider is None:
            continue
        if photos[pid] is None:
            needs_photo.append(pid)
        if pid not in _inflight:
            _inflight.add(pid)
            started[pid] = _start_resolving(request.app.state.pool, provider, dict(row))

    if started:
        await asyncio.wait(list(started.values()), timeout=PHOTO_WAIT_S)
        after = datetime.now(timezone.utc)
        for r in await conn.fetch(PHOTOS_SQL, list(started)):
            if _fresh(r, after):  # tìm xong trong thời gian chờ: trả kết quả mới
                photos[r["id"]] = _photo_out(r) if r["status"] == "found" else None
                if r["id"] in needs_photo:
                    needs_photo.remove(r["id"])

    return PhotosOut(photos=photos, pending=needs_photo, enabled=provider is not None)


# ---------------------------------------------------------------- ghi chú AI
async def store_ai_notes(
    pool: asyncpg.Pool | None,
    *,
    place_names: dict[str, str],
    picks: Sequence[Any],
    time_slot: str,
    model: str,
) -> int:
    """Lưu kết quả gợi ý AI (best_for, tip, reason) làm ghi chú CHƯA KIỂM CHỨNG của địa điểm.

    Chỉ lưu khi id và tên trong yêu cầu khớp đúng với bảng places, để máy khách không thể gắn nhận xét
    cho một tên giả. Không bao giờ làm hỏng yêu cầu gợi ý: lỗi cơ sở dữ liệu chỉ được ghi log."""
    if pool is None or not picks:
        return 0
    try:
        async with pool.acquire() as conn, conn.transaction():
            stored = 0
            for p in picks:
                name = place_names.get(p.place_id)
                if name is None:
                    continue
                stored += _affected(await conn.execute(
                    AI_NOTE_SQL, p.place_id, name, time_slot, p.best_for, p.tip, p.reason, model,
                ))
            return stored
    except (asyncpg.PostgresError, asyncpg.InterfaceError, OSError) as e:
        logger.warning("Không lưu được ghi chú AI: %s", type(e).__name__)
        return 0