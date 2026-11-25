"""Đếm độ phủ ảnh địa điểm: mỗi nhóm có bao nhiêu địa điểm có ảnh / không có ảnh / chưa kiểm tra.

    python photo_coverage.py            # bảng thống kê + 10 địa điểm có ảnh để kiểm tay
    python photo_coverage.py --samples 20

Số liệu in ra dùng cho phần "bảng số đo" trong báo cáo (ghi lại ngày chạy).
"""
import argparse
import asyncio
import os
import sys
from pathlib import Path

import asyncpg

COVERAGE_SQL = """
SELECT p.category_id,
       count(*)                                                        AS total,
       count(*) FILTER (WHERE ph.status = 'found')                     AS found,
       count(*) FILTER (WHERE ph.status = 'none')                      AS none,
       count(*) FILTER (WHERE ph.place_id IS NULL)                     AS unchecked,
       count(*) FILTER (WHERE p.wikidata IS NOT NULL)                  AS with_wikidata,
       count(*) FILTER (WHERE p.commons IS NOT NULL)                   AS with_commons
FROM places p
LEFT JOIN place_photos ph ON ph.place_id = p.id
GROUP BY p.category_id
ORDER BY total DESC, p.category_id
"""

SAMPLES_SQL = """
SELECT p.id, p.name, p.category_id, ph.method, ph.license, ph.title, ph.page_url
FROM place_photos ph
JOIN places p ON p.id = ph.place_id
WHERE ph.status = 'found'
ORDER BY random()
LIMIT $1
"""

METHODS_SQL = "SELECT method, count(*) AS n FROM place_photos WHERE status = 'found' GROUP BY method ORDER BY n DESC"


async def coverage(conn: asyncpg.Connection, samples: int = 10) -> dict:
    """{"by_category": [...], "totals": {...}, "methods": {...}, "samples": [...]}"""
    by_category = [dict(r) for r in await conn.fetch(COVERAGE_SQL)]
    totals = {k: sum(r[k] for r in by_category)
              for k in ("total", "found", "none", "unchecked", "with_wikidata", "with_commons")}
    methods = {r["method"]: r["n"] for r in await conn.fetch(METHODS_SQL)}
    sample_rows = [dict(r) for r in await conn.fetch(SAMPLES_SQL, samples)] if samples > 0 else []
    return {"by_category": by_category, "totals": totals, "methods": methods, "samples": sample_rows}


def render(report: dict) -> str:
    head = f"{'Nhóm':<12}{'Tổng':>8}{'Có ảnh':>9}{'Không ảnh':>11}{'Chưa kiểm':>11}{'Có wd':>8}{'Có cm':>8}"
    lines = [head, "-" * len(head)]
    for r in report["by_category"] + [{"category_id": "TỔNG", **report["totals"]}]:
        lines.append(f"{r['category_id']:<12}{r['total']:>8}{r['found']:>9}{r['none']:>11}{r['unchecked']:>11}"
                     f"{r['with_wikidata']:>8}{r['with_commons']:>8}")
    if report["methods"]:
        lines.append("")
        lines.append("Cách tìm ra ảnh: " + ", ".join(f"{m} {n}" for m, n in report["methods"].items()))
    if report["samples"]:
        lines.append("")
        lines.append(f"{len(report['samples'])} địa điểm có ảnh (kiểm tay xem ảnh có đúng nơi không):")
        for s in report["samples"]:
            lines.append(f"  {s['id']} | {s['name']} | {s['category_id']} | {s['method']} | {s['license']} | {s['page_url']}")
    return "\n".join(lines)


async def main(samples: int) -> int:
    from dotenv import load_dotenv

    load_dotenv(Path(__file__).parent / ".env")
    dsn = os.getenv("DATABASE_URL", "")
    if not dsn:
        print("DATABASE_URL trống: kiểm tra backend/.env")
        return 1
    conn = await asyncpg.connect(dsn)
    try:
        print(render(await coverage(conn, samples)))
    finally:
        await conn.close()
    return 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--samples", type=int, default=10, help="số địa điểm có ảnh in ra để kiểm tay")
    sys.exit(asyncio.run(main(ap.parse_args().samples)))