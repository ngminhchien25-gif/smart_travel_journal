"""Chạy một tệp SQL trên cơ sở dữ liệu trong DATABASE_URL (đọc từ backend/.env). Không cần cài psql.

    python apply_sql.py schema_places.sql
"""
import asyncio
import os
import sys
from pathlib import Path

import asyncpg
from dotenv import load_dotenv


async def main(path: str) -> int:
    load_dotenv(Path(__file__).parent / ".env")
    dsn = os.getenv("DATABASE_URL", "")
    if not dsn:
        print("DATABASE_URL trống: kiểm tra backend/.env")
        return 1
    sql = Path(path).read_text(encoding="utf-8")
    conn = await asyncpg.connect(dsn)
    try:
        await conn.execute(sql)
    finally:
        await conn.close()
    print(f"Đã chạy {path}")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    sys.exit(asyncio.run(main(sys.argv[1])))