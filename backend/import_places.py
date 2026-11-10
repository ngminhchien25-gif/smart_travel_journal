"""Nạp địa điểm tải sẵn (assets/places/places_seed.json) vào bảng places. Chạy lại nhiều lần không sao.

    python import_places.py                      # dùng ../assets/places/places_seed.json
    python import_places.py duong/dan/khac.json

Cần đã chạy schema_places.sql. Cột thứ 6 (tùy chọn) của mỗi địa điểm có thể là {"wd": "Q123", "cm": "File:..."}
để tìm ảnh chính xác hơn.
"""
import argparse
import asyncio
import json
import os
import re
import sys
from pathlib import Path

import asyncpg
from dotenv import load_dotenv

MAX_NAME = 120
CATEGORIES = {"an_uong", "ca_phe", "tham_quan", "luu_tru", "mua_sam", "canh_bao", "khac"}
_QID = re.compile(r"^Q[0-9]+$")
CHUNK = 1000

UPSERT_SQL = """
INSERT INTO places (id, name, category_id, location, wikidata, commons, seed_version, updated_at)
VALUES ($1::text, $2::text, $3::text,
        ST_SetSRID(ST_MakePoint($5::float8, $4::float8), 4326)::geography,
        $6::text, $7::text, $8::bigint, now())
ON CONFLICT (id) DO UPDATE SET
    name         = EXCLUDED.name,
    category_id  = EXCLUDED.category_id,
    location     = EXCLUDED.location,
    wikidata     = COALESCE(EXCLUDED.wikidata, places.wikidata),
    commons      = COALESCE(EXCLUDED.commons, places.commons),
    seed_version = EXCLUDED.seed_version,
    updated_at   = now()
"""


def load_rows(text: str) -> tuple[int, list[tuple], int]:
    """(phiên bản, các dòng (id, tên, nhóm, vĩ độ, kinh độ, wikidata, commons), số mục bị bỏ).
    Ném ValueError nếu tệp hỏng. Quy tắc cắt tên và loại mục sai giống hệt ứng dụng."""
    data = json.loads(text)
    if not isinstance(data, dict) or not isinstance(data.get("v"), int) or not isinstance(data.get("places"), list):
        raise ValueError("tệp không đúng định dạng (thiếu v hoặc places)")
    rows, seen, skipped = [], set(), 0
    for e in data["places"]:
        if not isinstance(e, list) or len(e) < 5:
            skipped += 1
            continue
        pid, name, cat, lat, lon = e[:5]
        if (not isinstance(pid, str) or not pid or not isinstance(name, str) or cat not in CATEGORIES
                or not isinstance(lat, (int, float)) or not isinstance(lon, (int, float))
                or isinstance(lat, bool) or isinstance(lon, bool)
                or not -90 <= lat <= 90 or not -180 <= lon <= 180):
            skipped += 1
            continue
        name = name.strip()[:MAX_NAME]
        if not name or pid in seen:
            skipped += 1
            continue
        seen.add(pid)
        extra = e[5] if len(e) > 5 and isinstance(e[5], dict) else {}
        wd, cm = extra.get("wd"), extra.get("cm")
        wd = wd if isinstance(wd, str) and _QID.match(wd) else None
        cm = cm.strip()[:255] if isinstance(cm, str) and cm.strip().startswith(("File:", "Category:")) else None
        rows.append((pid, name, cat, float(lat), float(lon), wd, cm))
    return data["v"], rows, skipped


async def import_rows(conn: asyncpg.Connection, rows: list[tuple], version: int) -> int:
    for i in range(0, len(rows), CHUNK):
        await conn.executemany(UPSERT_SQL, [(*r, version) for r in rows[i:i + CHUNK]])
    return len(rows)


async def main(path: str) -> int:
    load_dotenv(Path(__file__).parent / ".env")
    dsn = os.getenv("DATABASE_URL", "")
    if not dsn:
        print("DATABASE_URL trống: kiểm tra backend/.env")
        return 1
    try:
        version, rows, skipped = load_rows(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"Không đọc được {path}: {e}")
        return 1
    conn = await asyncpg.connect(dsn)
    try:
        async with conn.transaction():
            n = await import_rows(conn, rows, version)
        total = await conn.fetchval("SELECT count(*) FROM places")
    finally:
        await conn.close()
    print(f"Đã nạp {n} địa điểm ({skipped} mục bị bỏ), bảng places hiện có {total} dòng.")
    return 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("path", nargs="?", default=str(Path(__file__).resolve().parent.parent / "assets" / "places" / "places_seed.json"))
    sys.exit(asyncio.run(main(ap.parse_args().path)))