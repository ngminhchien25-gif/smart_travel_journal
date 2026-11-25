"""Test API địa điểm trên PostgreSQL + PostGIS thật.

Cần cơ sở dữ liệu thử có PostGIS: đặt TEST_DATABASE_URL (ví dụ postgresql://user:pass@localhost:5432/diago_test).
Mỗi test tạo một schema riêng rồi xóa đi, không đụng tới dữ liệu thật trong schema public.
"""
import asyncio
import json
import os
import types
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import asyncpg
import httpx
import pytest
from fastapi import FastAPI

import import_places as ip
from app.db import get_conn
from app.photos import GEO_RADIUS_M
from app.routers import places
from app.security import current_user_id

DSN = os.getenv("TEST_DATABASE_URL", "")
pytestmark = pytest.mark.skipif(not DSN, reason="Đặt TEST_DATABASE_URL để chạy test cơ sở dữ liệu")
BACKEND = Path(__file__).resolve().parent.parent

SEED = {
    "v": 7, "center": [10.78, 106.7], "radius_m": 10000,
    "places": [
        ["node/1", "Quán Cà Phê Mười", "ca_phe", 10.78, 106.70],
        ["way/2", "Nhà thờ Đức Bà", "khac", 10.7798, 106.699, {"wd": "Q123456", "cm": "File:Notre Dame.jpg"}],
        ["node/3", "Chợ Bến Thành", "tham_quan", 10.7725, 106.698],
    ],
}


@pytest.fixture
async def pool():
    schema = "t_" + uuid.uuid4().hex[:10]
    admin = await asyncpg.connect(DSN)
    await admin.execute(f'CREATE SCHEMA "{schema}"')
    await admin.close()
    p = await asyncpg.create_pool(DSN, min_size=1, max_size=4, server_settings={"search_path": f"{schema},public"})
    async with p.acquire() as c:
        for f in ("schema.sql", "schema_places.sql"):
            await c.execute((BACKEND / f).read_text(encoding="utf-8"))
    try:
        yield p
    finally:
        await p.close()
        admin = await asyncpg.connect(DSN)
        await admin.execute(f'DROP SCHEMA "{schema}" CASCADE')
        await admin.close()


@pytest.fixture
async def world(pool):
    version, rows, _ = ip.load_rows(json.dumps(SEED))
    async with pool.acquire() as c:
        await ip.import_rows(c, rows, version)
        uid = await c.fetchval("INSERT INTO users (email, password_hash) VALUES ('a@x.vn', 'h') RETURNING id")
        other = await c.fetchval("INSERT INTO users (email, password_hash) VALUES ('b@x.vn', 'h') RETURNING id")
    return types.SimpleNamespace(pool=pool, uid=uid, other=other)


def make_app(pool, uid=None, provider=None):
    app = FastAPI()
    app.state.pool = pool

    async def conn_dep():
        async with pool.acquire() as c:
            yield c

    app.dependency_overrides[get_conn] = conn_dep
    if uid is not None:
        app.dependency_overrides[current_user_id] = lambda: uid
    app.dependency_overrides[places.photo_provider] = lambda: provider
    app.include_router(places.router, prefix="/api/v1")
    return app


def client(app):
    return httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://t")


def now():
    return datetime.now(timezone.utc)


def ev(place_id="node/1", type="open", **kw):
    return {"id": str(uuid.uuid4()), "place_id": place_id, "type": type, "occurred_at": now().isoformat(), **kw}


def search(query="nhà thờ", **kw):
    return {"id": str(uuid.uuid4()), "query": query, "occurred_at": now().isoformat(), **kw}


# ---------------------------------------------------------------- nạp địa điểm
def test_load_rows_skips_bad_entries_and_normalizes():
    seed = {"v": 1, "places": [
        ["node/1", "  Quán A  ", "ca_phe", 10.0, 106.0],
        ["node/1", "trùng id", "ca_phe", 10.0, 106.0],
        ["node/2", "  ", "ca_phe", 10.0, 106.0],
        ["node/3", "Nhóm lạ", "la_lung", 10.0, 106.0],
        ["node/4", "Ngoài phạm vi", "ca_phe", 95.0, 106.0],
        ["node/5", "Thiếu cột", "ca_phe"],
        "không phải danh sách",
        ["node/6", "x" * 300, "khac", 10.0, 106.0, {"wd": "Q9", "cm": "File:a.jpg"}],
        ["node/7", "Thẻ sai", "khac", 10.0, 106.0, {"wd": "Q9; DROP", "cm": "http://x"}],
    ]}
    version, rows, skipped = ip.load_rows(json.dumps(seed))
    assert version == 1 and skipped == 6
    by_id = {r[0]: r for r in rows}
    assert set(by_id) == {"node/1", "node/6", "node/7"}
    assert by_id["node/1"][1] == "Quán A"
    assert len(by_id["node/6"][1]) == 120
    assert (by_id["node/6"][5], by_id["node/6"][6]) == ("Q9", "File:a.jpg")
    assert (by_id["node/7"][5], by_id["node/7"][6]) == (None, None)


@pytest.mark.parametrize("text", ["không phải json", "[]", '{"v": 1}', '{"v": "1", "places": []}'])
def test_load_rows_rejects_broken_files(text):
    with pytest.raises(ValueError):
        ip.load_rows(text)


async def test_import_is_idempotent_and_updates(world):
    changed = dict(SEED, v=8, places=[["node/1", "Tên mới", "an_uong", 10.781, 106.701]])
    version, rows, _ = ip.load_rows(json.dumps(changed))
    async with world.pool.acquire() as c:
        await ip.import_rows(c, rows, version)
        await ip.import_rows(c, rows, version)
        total = await c.fetchval("SELECT count(*) FROM places")
        row = await c.fetchrow("SELECT name, category_id, seed_version FROM places WHERE id = 'node/1'")
        tags = await c.fetchrow("SELECT wikidata, commons FROM places WHERE id = 'way/2'")
    assert total == 3
    assert (row["name"], row["category_id"], row["seed_version"]) == ("Tên mới", "an_uong", 8)
    assert (tags["wikidata"], tags["commons"]) == ("Q123456", "File:Notre Dame.jpg")


async def test_import_does_not_erase_photo_tags_when_new_file_has_none(world):
    _, rows, _ = ip.load_rows(json.dumps({"v": 9, "places": [["way/2", "Nhà thờ Đức Bà", "khac", 10.7798, 106.699]]}))
    async with world.pool.acquire() as c:
        await ip.import_rows(c, rows, 9)
        tags = await c.fetchrow("SELECT wikidata, commons FROM places WHERE id = 'way/2'")
    assert tags["wikidata"] == "Q123456"


async def test_schema_can_be_applied_twice(pool):
    async with pool.acquire() as c:
        await c.execute((BACKEND / "schema_places.sql").read_text(encoding="utf-8"))


# ---------------------------------------------------------------- sự kiện
async def test_events_are_stored_for_the_logged_in_user(world):
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/events", json={"events": [
            ev("node/1", "open", time_slot="morning"), ev("way/2", "directions")]})
    assert res.json() == {"accepted": 2, "skipped": 0}
    async with world.pool.acquire() as c:
        rows = await c.fetch("SELECT user_id, place_id, event_type, time_slot FROM place_events ORDER BY place_id")
    assert [(r["user_id"], r["place_id"], r["event_type"], r["time_slot"]) for r in rows] == [
        (world.uid, "node/1", "open", "morning"), (world.uid, "way/2", "directions", None)]


async def test_resending_the_same_events_does_not_duplicate_them(world):
    body = {"events": [ev(), ev("node/3", "save")]}
    async with client(make_app(world.pool, world.uid)) as c:
        first = await c.post("/api/v1/places/events", json=body)
        again = await c.post("/api/v1/places/events", json=body)
    assert first.json()["accepted"] == 2
    assert again.json() == {"accepted": 0, "skipped": 2}
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_events") == 2


async def test_events_for_unknown_places_are_skipped_not_fatal(world):
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/events", json={"events": [ev("node/999"), ev("node/1")]})
    assert res.json() == {"accepted": 1, "skipped": 1}


async def test_future_timestamps_are_clamped_to_now(world):
    future = (now() + timedelta(days=3)).isoformat()
    async with client(make_app(world.pool, world.uid)) as c:
        await c.post("/api/v1/places/events", json={"events": [ev(occurred_at=future)]})
    async with world.pool.acquire() as c:
        stored = await c.fetchval("SELECT occurred_at FROM place_events")
    assert stored <= now() + timedelta(seconds=5)


async def test_another_user_cannot_take_over_an_existing_event_id(world):
    shared = ev()
    async with client(make_app(world.pool, world.uid)) as c:
        await c.post("/api/v1/places/events", json={"events": [shared]})
    async with client(make_app(world.pool, world.other)) as c:
        res = await c.post("/api/v1/places/events", json={"events": [shared]})
    assert res.json()["accepted"] == 0
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT user_id FROM place_events") == world.uid


@pytest.mark.parametrize("body", [
    {"events": []},
    {"events": [dict(ev(), type="hack")]},
    {"events": [dict(ev(), extra="x")]},
    {"events": [dict(ev(), time_slot="midnight")]},
    {"events": [dict(ev(), occurred_at="2026-11-08T10:00:00")]},  # thiếu múi giờ
    {"events": [ev() for _ in range(101)]},
])
async def test_invalid_event_batches_are_rejected(world, body):
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/events", json=body)
    assert res.status_code == 422


@pytest.mark.parametrize("method,path,body", [
    ("POST", "/api/v1/places/events", {"events": []}),
    ("POST", "/api/v1/places/search-events", {}),
    ("POST", "/api/v1/places/photos", {"ids": ["node/1"]}),
    ("DELETE", "/api/v1/places/history", None),
])
async def test_endpoints_require_login(world, method, path, body):
    async with client(make_app(world.pool)) as c:
        res = await c.request(method, path, json=body)
    assert res.status_code == 401


# ---------------------------------------------------------------- tìm kiếm
async def test_search_event_keeps_query_intent_and_clicked_place(world):
    body = search("  địa điểm   hẹn hò ", intent={"categories": ["ca_phe"], "mood": "yên tĩnh"},
                  result_count=7, clicked_place_id="node/1")
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/search-events", json=body)
    assert res.json() == {"stored": True}
    async with world.pool.acquire() as c:
        row = await c.fetchrow("SELECT query, intent, result_count, clicked_place_id, user_id FROM search_events")
    assert row["query"] == "địa điểm hẹn hò"
    assert json.loads(row["intent"]) == {"categories": ["ca_phe"], "mood": "yên tĩnh"}
    assert (row["result_count"], row["clicked_place_id"], row["user_id"]) == (7, "node/1", world.uid)


async def test_search_event_with_unknown_clicked_place_stores_null_and_allows_no_intent(world):
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/search-events", json=search(clicked_place_id="node/404"))
    assert res.json() == {"stored": True}
    async with world.pool.acquire() as c:
        row = await c.fetchrow("SELECT intent, clicked_place_id FROM search_events")
    assert (row["intent"], row["clicked_place_id"]) == (None, None)


async def test_search_event_resend_is_reported_not_duplicated(world):
    body = search()
    async with client(make_app(world.pool, world.uid)) as c:
        await c.post("/api/v1/places/search-events", json=body)
        again = await c.post("/api/v1/places/search-events", json=body)
    assert again.json() == {"stored": False}
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM search_events") == 1


@pytest.mark.parametrize("body", [
    dict(search(), query="   "),
    dict(search(), query="x" * 201),
    dict(search(), intent={"k": "x" * 2100}),
    dict(search(), result_count=-1),
    dict(search(), extra=1),
])
async def test_invalid_search_events_are_rejected(world, body):
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.post("/api/v1/places/search-events", json=body)
    assert res.status_code == 422


# ---------------------------------------------------------------- xóa lịch sử
async def test_delete_history_removes_only_my_data(world):
    async with client(make_app(world.pool, world.uid)) as c:
        await c.post("/api/v1/places/events", json={"events": [ev(), ev("node/3")]})
        await c.post("/api/v1/places/search-events", json=search())
    async with client(make_app(world.pool, world.other)) as c:
        await c.post("/api/v1/places/events", json={"events": [ev()]})
        await c.post("/api/v1/places/search-events", json=search("quán ăn ngon"))
    async with client(make_app(world.pool, world.uid)) as c:
        res = await c.delete("/api/v1/places/history")
    assert res.json() == {"place_events": 2, "search_events": 1}
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_events WHERE user_id = $1", world.other) == 1
        assert await c.fetchval("SELECT count(*) FROM search_events WHERE user_id = $1", world.other) == 1
        assert await c.fetchval("SELECT count(*) FROM place_events WHERE user_id = $1", world.uid) == 0


async def test_deleting_an_account_deletes_its_events(world):
    async with client(make_app(world.pool, world.uid)) as c:
        await c.post("/api/v1/places/events", json={"events": [ev()]})
        await c.post("/api/v1/places/search-events", json=search())
    async with world.pool.acquire() as c:
        await c.execute("DELETE FROM users WHERE id = $1", world.uid)
        assert await c.fetchval("SELECT count(*) FROM place_events") == 0
        assert await c.fetchval("SELECT count(*) FROM search_events") == 0


async def test_stats_view_only_publishes_places_with_three_or_more_users(world):
    async with world.pool.acquire() as c:
        third = await c.fetchval("INSERT INTO users (email, password_hash) VALUES ('c@x.vn', 'h') RETURNING id")
        for u in (world.uid, world.other, third):
            await c.execute("INSERT INTO place_events (id, user_id, place_id, event_type, occurred_at) "
                            "VALUES (gen_random_uuid(), $1, 'node/1', 'save', now())", u)
        for u in (world.uid, world.other):
            await c.execute("INSERT INTO place_events (id, user_id, place_id, event_type, occurred_at) "
                            "VALUES (gen_random_uuid(), $1, 'node/3', 'save', now())", u)
        rows = await c.fetch("SELECT place_id, saves, users FROM place_stats")
    assert [(r["place_id"], r["saves"], r["users"]) for r in rows] == [("node/1", 3, 3)]


# ---------------------------------------------------------------- ảnh
def commons_page(title, lic="CC BY-SA 4.0", index=1):
    return {"title": title, "index": index, "imageinfo": [{
        "thumburl": "https://upload.wikimedia.org/thumb/x/500px-x.jpg", "mime": "image/jpeg",
        "descriptionurl": f"https://commons.wikimedia.org/wiki/{title}",
        "extmetadata": {"LicenseShortName": {"value": lic}, "Artist": {"value": "<b>Nguyễn A</b>"}}}]}


def commons_reply(*pages):
    return {"query": {"pages": list(pages)}}


class Provider:
    def __init__(self, handler):
        self.handler, self.calls = handler, []

    async def __call__(self, url, params):
        self.calls.append((url, params))
        result = self.handler(url, params)
        if isinstance(result, Exception):
            raise result
        return result


async def stored_photo(pool, place_id):
    async with pool.acquire() as c:
        return await c.fetchrow("SELECT * FROM place_photos WHERE place_id = $1", place_id)


async def test_unknown_place_has_no_photo_and_is_not_pending(world):
    async with client(make_app(world.pool, world.uid, Provider(lambda u, p: {}))) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["node/404"]})
    assert res.json() == {"photos": {"node/404": None}, "pending": [], "enabled": True}


async def test_fast_lookup_returns_the_photo_in_the_first_response_then_serves_from_cache(world):
    provider = Provider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        first = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
        calls_after_first = len(provider.calls)
        second = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
    photo = first.json()["photos"]["way/2"]
    assert photo["thumb_url"].startswith("https://upload.wikimedia.org/")
    assert photo["attribution"] == "Ảnh: Nguyễn A · CC BY-SA 4.0 · Wikimedia Commons"
    assert photo["method"] == "commons_tag"
    assert first.json()["pending"] == []
    assert second.json()["photos"]["way/2"] == photo and second.json()["pending"] == []
    assert len(provider.calls) == calls_after_first  # lần hai không gọi Wikimedia nữa
    assert provider.calls[0][1]["titles"] == "File:Notre Dame.jpg"
    assert not places._inflight


class SlowProvider(Provider):
    """Nhà cung cấp trả lời chậm: mô phỏng Wikimedia đang chậm."""

    def __init__(self, handler, delay=0.3):
        super().__init__(handler)
        self.delay = delay

    async def __call__(self, url, params):
        await asyncio.sleep(self.delay)
        return await super().__call__(url, params)


async def test_slow_lookup_is_pending_then_finishes_in_the_background(world, monkeypatch):
    monkeypatch.setattr(places, "PHOTO_WAIT_S", 0.05)
    provider = SlowProvider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        first = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
        assert first.json()["photos"]["way/2"] is None and first.json()["pending"] == ["way/2"]
        await asyncio.gather(*places._tasks)
        calls = len(provider.calls)
        second = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
    assert second.json()["photos"]["way/2"]["method"] == "commons_tag"
    assert second.json()["pending"] == []
    assert len(provider.calls) == calls
    assert not places._inflight


async def test_no_photo_found_is_cached_so_wikimedia_is_not_asked_again(world):
    provider = Provider(lambda u, p: commons_reply())  # không có ảnh nào
    async with client(make_app(world.pool, world.uid, provider)) as c:
        first = await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
        calls = len(provider.calls)
        again = await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
    assert first.json()["photos"]["node/1"] is None and first.json()["pending"] == []  # đã biết là không có ảnh
    assert (await stored_photo(world.pool, "node/1"))["status"] == "none"
    assert again.json()["photos"]["node/1"] is None and again.json()["pending"] == []
    assert len(provider.calls) == calls
    assert provider.calls[0][1]["ggsradius"] == str(GEO_RADIUS_M)


async def test_network_error_is_not_cached_so_the_next_request_retries(world):
    provider = Provider(lambda u, p: httpx.ConnectError("down"))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
        again = await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
    assert await stored_photo(world.pool, "node/1") is None
    assert again.json()["pending"] == ["node/1"]
    assert not places._inflight


async def test_without_a_user_agent_only_cached_photos_are_served(world):
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method) "
                        "VALUES ('node/3', 'found', 't', 'https://u/t.jpg', 'https://p', 'CC0', '', 'wikidata')")
    async with client(make_app(world.pool, world.uid, None)) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["node/3", "node/1"]})
    body = res.json()
    assert body["enabled"] is False and body["pending"] == []
    assert body["photos"]["node/3"]["attribution"] == "Ảnh: CC0 · Wikimedia Commons"
    assert body["photos"]["node/1"] is None


async def test_stale_photo_is_refreshed_within_the_wait_and_the_new_one_is_returned(world):
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method, checked_at) "
                        "VALUES ('way/2', 'found', 'old', 'https://u/old.jpg', 'https://p', 'CC0', '', 'wikidata', now() - interval '100 days')")
    provider = Provider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
    assert res.json()["photos"]["way/2"]["thumb_url"] == "https://upload.wikimedia.org/thumb/x/500px-x.jpg"
    assert res.json()["pending"] == []
    refreshed = await stored_photo(world.pool, "way/2")
    assert refreshed["checked_at"] > now() - timedelta(minutes=1) and refreshed["method"] == "commons_tag"


async def test_stale_photo_is_still_shown_when_the_refresh_is_slow(world, monkeypatch):
    monkeypatch.setattr(places, "PHOTO_WAIT_S", 0.05)
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method, checked_at) "
                        "VALUES ('way/2', 'found', 'old', 'https://u/old.jpg', 'https://p', 'CC0', '', 'wikidata', now() - interval '100 days')")
    provider = SlowProvider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["way/2"]})
        await asyncio.gather(*places._tasks)
    assert res.json()["photos"]["way/2"]["thumb_url"] == "https://u/old.jpg"  # ảnh cũ vẫn hiện, không phải chờ
    assert res.json()["pending"] == []


async def test_old_negative_result_is_retried_after_two_weeks(world):
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, checked_at) VALUES ('node/1', 'none', now() - interval '20 days')")
    provider = Provider(lambda u, p: commons_reply())
    async with client(make_app(world.pool, world.uid, provider)) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
    assert provider.calls
    assert res.json()["photos"]["node/1"] is None and res.json()["pending"] == []
    assert (await stored_photo(world.pool, "node/1"))["checked_at"] > now() - timedelta(minutes=1)


async def test_a_place_already_being_resolved_is_not_resolved_twice(world):
    places._inflight.add("node/1")
    try:
        provider = Provider(lambda u, p: commons_reply())
        async with client(make_app(world.pool, world.uid, provider)) as c:
            res = await c.post("/api/v1/places/photos", json={"ids": ["node/1"]})
        assert res.json()["pending"] == ["node/1"] and provider.calls == []
    finally:
        places._inflight.discard("node/1")


async def test_two_simultaneous_requests_do_not_resolve_the_same_place_twice(world, monkeypatch):
    monkeypatch.setattr(places, "PHOTO_WAIT_S", 0.05)
    provider = SlowProvider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")), delay=0.2)
    app = make_app(world.pool, world.uid, provider)
    async with client(app) as c:
        r1, r2 = await asyncio.gather(
            c.post("/api/v1/places/photos", json={"ids": ["way/2"]}),
            c.post("/api/v1/places/photos", json={"ids": ["way/2"]}),
        )
        await asyncio.gather(*places._tasks)
    assert len(provider.calls) == 1
    assert r1.json()["pending"] == ["way/2"] and r2.json()["pending"] == ["way/2"]
    assert not places._inflight


async def test_cached_only_never_calls_wikimedia_and_omits_unchecked_places(world):
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method, checked_at) "
                        "VALUES ('way/2', 'found', 'old', 'https://u/old.jpg', 'https://p', 'CC0', '', 'wikidata', now() - interval '100 days')")
        await c.execute("INSERT INTO place_photos (place_id, status, checked_at) VALUES ('node/1', 'none', now() - interval '40 days')")
    provider = Provider(lambda u, p: commons_reply(commons_page("File:Notre Dame.jpg")))
    async with client(make_app(world.pool, world.uid, provider)) as c:
        res = await c.post("/api/v1/places/photos",
                           json={"ids": ["way/2", "node/1", "node/3", "node/404"], "cached_only": True})
    body = res.json()
    assert provider.calls == [] and not places._tasks and not places._inflight
    assert set(body["photos"]) == {"way/2", "node/1"}  # node/3 chưa kiểm tra, node/404 lạ: bị bỏ
    assert body["photos"]["way/2"]["thumb_url"] == "https://u/old.jpg"  # ảnh cũ vẫn được trả
    assert body["photos"]["node/1"] is None
    assert body["pending"] == [] and body["enabled"] is True
    assert await stored_photo(world.pool, "node/3") is None  # không tạo dòng nào


async def test_cached_only_works_without_a_user_agent(world):
    async with world.pool.acquire() as c:
        await c.execute("INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method) "
                        "VALUES ('node/3', 'found', 't', 'https://u/t.jpg', 'https://p', 'CC0', '', 'wikidata')")
    async with client(make_app(world.pool, world.uid, None)) as c:
        res = await c.post("/api/v1/places/photos", json={"ids": ["node/3", "node/1"], "cached_only": True})
    assert res.json()["enabled"] is False and res.json()["pending"] == []
    assert list(res.json()["photos"]) == ["node/3"]


async def test_duplicate_ids_are_merged_and_too_many_are_rejected(world):
    async with client(make_app(world.pool, world.uid, Provider(lambda u, p: commons_reply()))) as c:
        ok = await c.post("/api/v1/places/photos", json={"ids": ["node/1", "node/1"]})
        many = await c.post("/api/v1/places/photos", json={"ids": [f"node/{i}" for i in range(13)]})
        blank = await c.post("/api/v1/places/photos", json={"ids": [""]})
    assert list(ok.json()["photos"]) == ["node/1"]
    assert many.status_code == 422 and blank.status_code == 422


# ---------------------------------------------------------------- ghi chú AI
def pick(place_id, reason="Gần bạn", best_for="nhóm bạn", tip="Đi buổi sáng"):
    return types.SimpleNamespace(place_id=place_id, reason=reason, best_for=best_for, tip=tip)


async def test_ai_notes_are_stored_unverified_and_replaced_on_the_next_run(world):
    names = {"node/1": "Quán Cà Phê Mười"}
    assert await places.store_ai_notes(world.pool, place_names=names, picks=[pick("node/1")], time_slot="morning", model="m1") == 1
    assert await places.store_ai_notes(world.pool, place_names=names, picks=[pick("node/1", tip="Mới")], time_slot="morning", model="m2") == 1
    async with world.pool.acquire() as c:
        rows = await c.fetch("SELECT tip, model, verified FROM place_ai_notes")
    assert [(r["tip"], r["model"], r["verified"]) for r in rows] == [("Mới", "m2", False)]


async def test_ai_notes_are_kept_per_time_slot(world):
    names = {"node/1": "Quán Cà Phê Mười"}
    for slot in ("morning", "evening"):
        await places.store_ai_notes(world.pool, place_names=names, picks=[pick("node/1")], time_slot=slot, model="m")
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_ai_notes") == 2


async def test_ai_notes_ignore_unknown_places_and_names_that_do_not_match(world):
    stored = await places.store_ai_notes(
        world.pool,
        place_names={"node/1": "Tên giả do máy khách gửi", "node/404": "Không có", "node/3": "Chợ Bến Thành"},
        picks=[pick("node/1"), pick("node/404"), pick("node/3"), pick("node/not-asked")],
        time_slot="noon", model="m",
    )
    assert stored == 1
    async with world.pool.acquire() as c:
        assert await c.fetchval("SELECT place_id FROM place_ai_notes") == "node/3"


async def test_ai_notes_never_break_the_request(world):
    assert await places.store_ai_notes(None, place_names={}, picks=[pick("node/1")], time_slot="noon", model="m") == 0
    assert await places.store_ai_notes(world.pool, place_names={}, picks=[], time_slot="noon", model="m") == 0
    dead = await asyncpg.create_pool(DSN, min_size=1, max_size=1)
    await dead.close()
    assert await places.store_ai_notes(dead, place_names={"node/1": "x"}, picks=[pick("node/1")], time_slot="noon", model="m") == 0


async def test_database_refuses_to_mark_an_ai_note_as_verified(world):
    async with world.pool.acquire() as c:
        with pytest.raises(asyncpg.CheckViolationError):
            await c.execute("INSERT INTO place_ai_notes (place_id, time_slot, verified) VALUES ('node/1', 'noon', true)")