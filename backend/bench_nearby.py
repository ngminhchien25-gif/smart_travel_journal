r"""Đo tốc độ truy vấn "ghi chú trong bán kính" của Diago trên PostGIS (chỉ tiêu NFR03).

Tạo lược đồ tạm `bench` (KHÔNG đụng vào bảng thật), nạp N điểm ngẫu nhiên quanh TP. Hồ Chí Minh, rồi đo cùng một
truy vấn (ST_DWithin + ST_Distance + sắp theo khoảng cách + LIMIT 100) trong hai điều kiện: có và không có chỉ mục GiST.
Mỗi lần đo dùng một tâm ngẫu nhiên; thời gian tính phía máy khách (gồm cả vòng đi về tới cơ sở dữ liệu).

Cách chạy (trong thư mục backend). PHẢI dùng Python của .venv (nơi đã cài asyncpg):
    .\.venv\Scripts\Activate.ps1          # PowerShell; hoặc gọi thẳng .\.venv\Scripts\python.exe bench_nearby.py ...
    python bench_nearby.py                         # 100.000 ghi chú, bán kính 1 km, 30 lần
    python bench_nearby.py --n 100000 --radius 1000 --runs 30 --out ket_qua_pgis.json
    python bench_nearby.py --dsn postgresql://user:pass@localhost:5432/diago

Kết quả in ra bảng Markdown để dán vào báo cáo. Máy chủ cơ sở dữ liệu nên là máy bạn dùng thật (ghi rõ cấu hình máy
trong báo cáo: CPU, RAM, PostgreSQL và PostGIS phiên bản nào).
"""
import argparse
import asyncio
import json
import os
import random
import statistics
import sys
import time
from pathlib import Path

import asyncpg

# vùng quanh TP. Hồ Chí Minh
LAT_MIN, LAT_MAX = 10.60, 10.95
LNG_MIN, LNG_MAX = 106.55, 106.85

NEARBY_SQL = """
SELECT n.id, ST_Distance(n.location, q.pt) AS dist_m
FROM bench.notes n,
     LATERAL (SELECT ST_SetSRID(ST_MakePoint($1::float8, $2::float8), 4326)::geography AS pt) q
WHERE n.deleted_at IS NULL
  AND (n.is_public OR n.user_id = $3::uuid)
  AND ST_DWithin(n.location, q.pt, $4::float8)
ORDER BY dist_m
LIMIT 100
"""


DSN_NAMES = ("DATABASE_URL", "POSTGRES_URL", "DB_URL", "DATABASE_DSN")


def read_dotenv(path: Path) -> dict[str, str]:
    """Đọc tệp .env đơn giản: KEY=VALUE, bỏ dòng chú thích, bỏ dấu nháy, chịu được BOM của Windows."""
    data: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip().removeprefix("export ").strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        data[key] = value
    return data


def resolve_dsn(cli_value: str) -> tuple[str, list[str]]:
    """Tìm địa chỉ cơ sở dữ liệu theo thứ tự: --dsn, biến môi trường, .env, cấu hình của ứng dụng.
    Trả về (địa chỉ, danh sách nơi đã tìm) để báo lỗi rõ ràng khi không thấy."""
    searched = ["--dsn"]
    if cli_value:
        return cli_value, searched
    for name in DSN_NAMES:
        searched.append(f"biến môi trường {name}")
        if os.getenv(name):
            return os.environ[name], searched
    here = Path(__file__).resolve().parent
    seen: set[Path] = set()
    for folder in (Path.cwd(), here, here.parent):
        env = folder / ".env"
        if env in seen:
            continue
        seen.add(env)
        searched.append(str(env) + (" (có)" if env.exists() else " (không có)"))
        if env.exists():
            data = read_dotenv(env)
            for name in DSN_NAMES:
                if data.get(name):
                    return data[name], searched
    try:  # cấu hình của ứng dụng (backend/app/config.py)
        sys.path.insert(0, str(here))
        from app.config import settings  # type: ignore

        for attr in ("database_url", "DATABASE_URL", "postgres_url", "dsn"):
            value = getattr(settings, attr, "")
            if value:
                return str(value), searched + ["app.config.settings"]
        searched.append("app.config.settings (không có trường địa chỉ cơ sở dữ liệu)")
    except Exception as exc:  # noqa: BLE001 - chỉ để báo lỗi, không làm hỏng việc đo
        searched.append(f"app.config.settings (không nạp được: {type(exc).__name__})")
    return "", searched


def percentile(values: list[float], p: float) -> float:
    ordered = sorted(values)
    k = (len(ordered) - 1) * p
    lo, hi = int(k), min(int(k) + 1, len(ordered) - 1)
    return ordered[lo] + (ordered[hi] - ordered[lo]) * (k - lo)


async def setup(conn: asyncpg.Connection, n: int, seed: int) -> None:
    await conn.execute("DROP SCHEMA IF EXISTS bench CASCADE; CREATE SCHEMA bench;")
    await conn.execute(
        """
        CREATE TABLE bench.notes (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id uuid NOT NULL,
            title text NOT NULL,
            is_public boolean NOT NULL DEFAULT false,
            location geography(Point, 4326) NOT NULL,
            deleted_at timestamptz
        )
        """
    )
    await conn.execute("SELECT setseed($1::float8)", (seed % 1000) / 1000.0)
    # 10 người dùng, 30% công khai, 2% đã xóa; tọa độ ngẫu nhiên đều trong vùng
    await conn.execute(
        """
        INSERT INTO bench.notes (user_id, title, is_public, location, deleted_at)
        SELECT ('00000000-0000-0000-0000-' || lpad((1 + floor(random() * 10))::int::text, 12, '0'))::uuid,
               'ghi chu ' || g,
               random() < 0.30,
               ST_SetSRID(ST_MakePoint($1::float8 + random() * ($2::float8 - $1::float8),
                                       $3::float8 + random() * ($4::float8 - $3::float8)), 4326)::geography,
               CASE WHEN random() < 0.02 THEN now() END
        FROM generate_series(1, $5::int) g
        """,
        LNG_MIN, LNG_MAX, LAT_MIN, LAT_MAX, n,
    )
    await conn.execute("ANALYZE bench.notes")


async def measure(conn: asyncpg.Connection, centers: list[tuple[float, float]], radius_m: int) -> dict:
    """Đo trên đúng cùng danh sách tâm (5 tâm đầu để khởi động), để hai điều kiện so sánh công bằng."""
    user = "00000000-0000-0000-0000-000000000001"
    for lng, lat in centers[:5]:  # khởi động bộ nhớ đệm, không tính
        await conn.fetch(NEARBY_SQL, lng, lat, user, radius_m)
    times, counts = [], []
    for lng, lat in centers[5:]:
        t0 = time.perf_counter()
        rows = await conn.fetch(NEARBY_SQL, lng, lat, user, radius_m)
        times.append((time.perf_counter() - t0) * 1000)
        counts.append(len(rows))
    lng, lat = centers[5]
    plan = await conn.fetch("EXPLAIN (ANALYZE, BUFFERS) " + NEARBY_SQL, lng, lat, user, radius_m)
    plan_text = "\n".join(r[0] for r in plan)
    uses_index = "Index" in plan_text or "Bitmap" in plan_text
    return {
        "median_ms": round(statistics.median(times), 2),
        "p95_ms": round(percentile(times, 0.95), 2),
        "max_ms": round(max(times), 2),
        "rows_median": int(statistics.median(counts)),
        "plan_uses_index": uses_index,
        "plan_first_lines": plan_text.splitlines()[:6],
    }


async def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dsn", default="", help="địa chỉ cơ sở dữ liệu; bỏ trống thì tự tìm trong biến môi trường, .env, cấu hình ứng dụng")
    ap.add_argument("--n", type=int, default=100_000, help="số ghi chú (mặc định 100000)")
    ap.add_argument("--radius", type=int, default=1000, help="bán kính mét (mặc định 1000)")
    ap.add_argument("--runs", type=int, default=30, help="số lần đo mỗi điều kiện (mặc định 30)")
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--out", default="", help="ghi kết quả JSON ra tệp này")
    ap.add_argument("--keep", action="store_true", help="giữ lại lược đồ bench sau khi đo")
    args = ap.parse_args()
    dsn, searched = resolve_dsn(args.dsn)
    if not dsn:
        print("Không tìm thấy địa chỉ cơ sở dữ liệu. Đã tìm ở:", file=sys.stderr)
        for place in searched:
            print(f"  - {place}", file=sys.stderr)
        print('Cách xử lý: thêm --dsn "postgresql://người_dùng:mật_khẩu@localhost:5432/tên_csdl"', file=sys.stderr)
        return 2
    # asyncpg chỉ nhận "postgresql://", không nhận "postgresql+asyncpg://" của SQLAlchemy
    dsn = dsn.replace("postgresql+asyncpg://", "postgresql://", 1)
    print(f"Địa chỉ cơ sở dữ liệu lấy từ: {searched[-1]}", flush=True)
    try:
        conn = await asyncpg.connect(dsn)
    except (OSError, asyncpg.PostgresError) as exc:
        print(f"Không kết nối được cơ sở dữ liệu ({type(exc).__name__}: {exc}).", file=sys.stderr)
        print("Kiểm tra PostgreSQL đang chạy, địa chỉ/mật khẩu đúng, và tài khoản có quyền CREATE SCHEMA.", file=sys.stderr)
        return 2
    try:
        version = await conn.fetchval("SELECT version()")
        postgis = (await conn.fetchval("SELECT postgis_version()")).split()[0]
        rng = random.Random(args.seed)
        centers = [(rng.uniform(LNG_MIN, LNG_MAX), rng.uniform(LAT_MIN, LAT_MAX)) for _ in range(args.runs + 5)]

        print(f"Nạp {args.n:,} ghi chú...", flush=True)
        t0 = time.perf_counter()
        await setup(conn, args.n, args.seed)
        print(f"  xong sau {time.perf_counter() - t0:.1f} s", flush=True)

        results = {}
        await conn.execute("DROP INDEX IF EXISTS bench.idx_notes_location")
        await conn.execute("SET enable_indexscan = off; SET enable_bitmapscan = off;")
        print("Đo KHÔNG có chỉ mục...", flush=True)
        results["khong_chi_muc"] = await measure(conn, centers, args.radius)

        await conn.execute("RESET enable_indexscan; RESET enable_bitmapscan;")
        await conn.execute("CREATE INDEX idx_notes_location ON bench.notes USING GIST (location)")
        await conn.execute("ANALYZE bench.notes")
        print("Đo CÓ chỉ mục GiST...", flush=True)
        results["co_chi_muc_gist"] = await measure(conn, centers, args.radius)

        meta = {"n": args.n, "radius_m": args.radius, "runs": args.runs, "postgresql": version.split(",")[0], "postgis": postgis}
        out = {"meta": meta, "results": results}

        print("\n## Kết quả\n")
        print(f"{meta['postgresql']} · PostGIS {postgis} · {args.n:,} ghi chú · bán kính {args.radius} m · {args.runs} lần mỗi điều kiện\n")
        print("| Điều kiện | Trung vị (ms) | p95 (ms) | Lớn nhất (ms) | Số dòng trả về (trung vị) | Kế hoạch dùng chỉ mục |")
        print("|---|---|---|---|---|---|")
        for label, key in (("Không chỉ mục (quét toàn bảng)", "khong_chi_muc"), ("Chỉ mục GiST", "co_chi_muc_gist")):
            r = results[key]
            print(f"| {label} | {r['median_ms']} | {r['p95_ms']} | {r['max_ms']} | {r['rows_median']} | {'có' if r['plan_uses_index'] else 'không'} |")
        target = results["co_chi_muc_gist"]["p95_ms"]
        print(f"\nChỉ tiêu NFR03 (dưới 300 ms với 100.000 bản ghi): p95 = {target} ms → {'ĐẠT' if target < 300 else 'KHÔNG ĐẠT'}")
        if args.out:
            with open(args.out, "w", encoding="utf-8") as f:
                json.dump(out, f, ensure_ascii=False, indent=2)
            print(f"\nĐã ghi {args.out}")
    finally:
        if not args.keep:
            await conn.execute("DROP SCHEMA IF EXISTS bench CASCADE")
        await conn.close()
    return 0


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))