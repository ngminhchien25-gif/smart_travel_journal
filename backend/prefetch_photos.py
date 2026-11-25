"""Nạp sẵn ảnh địa điểm vào bảng place_photos, để người dùng bấm vào là có ảnh ngay.

Chạy tay một lần (và chạy lại khi cần), từ thư mục backend:

    python prefetch_photos.py                  # địa điểm có thẻ wikidata/commons mà chưa có kết quả còn mới
    python prefetch_photos.py --limit 50       # thử với 50 địa điểm đầu
    python prefetch_photos.py --geosearch      # thêm địa điểm nhóm tham_quan không có thẻ (tìm theo vị trí + tên)
    python prefetch_photos.py --refresh        # làm lại cả những dòng còn mới
    python prefetch_photos.py --sleep 1.0      # nghỉ lâu hơn giữa các địa điểm (mặc định 0,6 giây)

Cần: đã chạy schema_places.sql và import_places.py, và WIKIMEDIA_USER_AGENT trong backend/.env.
Lịch sự với Wikimedia: nghỉ giữa các lần gọi; bị giới hạn tần suất thì nghỉ đúng Retry-After rồi thử lại
(tối đa 2 lần, sau đó bỏ địa điểm đó); gặp 5 lỗi liên tiếp thì dừng cả tập lệnh.
"""
import argparse
import asyncio
import os
import sys
import time
from collections.abc import Awaitable, Callable
from datetime import datetime, timezone
from pathlib import Path

import asyncpg
import httpx

from app.photos import GetJson, PhotosNotConfigured, RateLimited, make_get_json, resolve_photo, user_agent_from_env
from app.routers.places import _fresh, _save_photo

DEFAULT_SLEEP_S = 0.6
DEFAULT_RETRY_AFTER_S = 30.0
MAX_RATE_LIMIT_RETRIES = 2
MAX_CONSECUTIVE_ERRORS = 5

CANDIDATES_SQL = """
SELECT p.id, p.name, ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lng,
       p.wikidata, p.commons, ph.status, ph.checked_at
FROM places p
LEFT JOIN place_photos ph ON ph.place_id = p.id
WHERE p.wikidata IS NOT NULL OR p.commons IS NOT NULL
   OR ($1::boolean AND p.category_id = 'tham_quan')
ORDER BY ph.checked_at NULLS FIRST, p.id
"""

Sleeper = Callable[[float], Awaitable[None]]


async def prefetch(
    pool: asyncpg.Pool,
    get_json: GetJson,
    *,
    limit: int | None = None,
    sleep: float = DEFAULT_SLEEP_S,
    refresh: bool = False,
    geosearch: bool = False,
    sleeper: Sleeper = asyncio.sleep,
    log: Callable[[str], None] = print,
) -> dict:
    """Tìm và lưu ảnh cho các địa điểm cần nạp. Trả về thống kê:
    processed (= found + none), found, none, errors, skipped (đã còn mới hoặc bị giới hạn tần suất),
    stopped (True nếu dừng sớm vì lỗi liên tiếp), seconds."""
    started = time.monotonic()
    stats = {"processed": 0, "found": 0, "none": 0, "errors": 0, "skipped": 0, "stopped": False}
    now = datetime.now(timezone.utc)

    async with pool.acquire() as conn:
        rows = await conn.fetch(CANDIDATES_SQL, geosearch)
    targets = []
    for row in rows:
        if not refresh and _fresh(row, now):
            stats["skipped"] += 1
            continue
        targets.append(row)
    if limit is not None:
        targets = targets[: max(limit, 0)]

    consecutive_errors = 0
    for index, t in enumerate(targets):
        if index:
            await sleeper(sleep)
        outcome = None  # found | none | error | skipped
        for attempt in range(MAX_RATE_LIMIT_RETRIES + 1):
            try:
                photo = await resolve_photo(
                    get_json, name=t["name"], lat=t["lat"], lon=t["lng"],
                    wikidata=t["wikidata"], commons=t["commons"],
                )
                await _save_photo(pool, t["id"], photo)
                outcome = "found" if photo is not None else "none"
                break
            except RateLimited as e:
                if attempt >= MAX_RATE_LIMIT_RETRIES:
                    outcome = "skipped"
                    break
                wait = e.retry_after if e.retry_after is not None else DEFAULT_RETRY_AFTER_S
                log(f"  bị giới hạn tần suất, nghỉ {wait:g} giây rồi thử lại ({attempt + 1}/{MAX_RATE_LIMIT_RETRIES})")
                await sleeper(wait)
            except (httpx.HTTPError, ValueError, asyncpg.PostgresError) as e:
                log(f"  lỗi với {t['id']}: {type(e).__name__}")
                outcome = "error"
                break

        if outcome in ("found", "none"):
            stats["processed"] += 1
            stats[outcome] += 1
            consecutive_errors = 0
        elif outcome == "skipped":
            stats["skipped"] += 1
        else:
            stats["errors"] += 1
            consecutive_errors += 1
            if consecutive_errors >= MAX_CONSECUTIVE_ERRORS:
                log(f"{MAX_CONSECUTIVE_ERRORS} lỗi liên tiếp: dừng. Kiểm tra mạng rồi chạy lại để tiếp tục.")
                stats["stopped"] = True
                break
        if (index + 1) % 50 == 0:
            log(f"  đã xét {index + 1}/{len(targets)} địa điểm (có ảnh {stats['found']}, không có {stats['none']})")

    stats["seconds"] = round(time.monotonic() - started, 1)
    return stats


async def main(args: argparse.Namespace) -> int:
    from dotenv import load_dotenv

    load_dotenv(Path(__file__).parent / ".env")
    dsn = os.getenv("DATABASE_URL", "")
    if not dsn:
        print("DATABASE_URL trống: kiểm tra backend/.env")
        return 1
    try:
        user_agent = user_agent_from_env()
    except PhotosNotConfigured as e:
        print(e)
        return 1
    pool = await asyncpg.create_pool(dsn, min_size=1, max_size=2)
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            stats = await prefetch(
                pool, make_get_json(client, user_agent),
                limit=args.limit, sleep=args.sleep, refresh=args.refresh, geosearch=args.geosearch,
            )
    finally:
        await pool.close()
    print(
        f"Đã xử lý {stats['processed']} địa điểm: có ảnh {stats['found']}, không có ảnh {stats['none']}; "
        f"lỗi {stats['errors']}, bỏ qua {stats['skipped']}; mất {stats['seconds']} giây."
    )
    if stats["stopped"]:
        print("CẢNH BÁO: đã dừng sớm vì lỗi liên tiếp.")
        return 2
    return 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--limit", type=int, default=None, help="chỉ xử lý tối đa N địa điểm")
    ap.add_argument("--sleep", type=float, default=DEFAULT_SLEEP_S, help="giây nghỉ giữa hai địa điểm")
    ap.add_argument("--refresh", action="store_true", help="làm lại cả những dòng còn mới")
    ap.add_argument("--geosearch", action="store_true",
                    help="thêm địa điểm nhóm tham_quan không có thẻ (tìm theo vị trí 60 m và tên khớp)")
    sys.exit(asyncio.run(main(ap.parse_args())))