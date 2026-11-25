"""Test tập lệnh nạp sẵn ảnh (prefetch_photos.py) và đếm độ phủ (photo_coverage.py) trên PostgreSQL + PostGIS thật.

Cần TEST_DATABASE_URL như test_places_api.py. Mỗi test dùng một schema riêng rồi xóa.
"""
import json
import os
import uuid
from pathlib import Path

import asyncpg
import httpx
import pytest

import import_places as ip
import photo_coverage as pc
import prefetch_photos as pp
from app.photos import GEO_RADIUS_M, WIKIDATA_API, RateLimited

DSN = os.getenv("TEST_DATABASE_URL", "")
pytestmark = pytest.mark.skipif(not DSN, reason="Đặt TEST_DATABASE_URL để chạy test cơ sở dữ liệu")
BACKEND = Path(__file__).resolve().parent.parent

TAGGED = {"wd": "Q123456", "cm": "File:Notre Dame.jpg"}
SEED = {
    "v": 7, "center": [10.78, 106.7], "radius_m": 10000,
    "places": [
        ["node/1", "Quán Cà Phê Mười", "ca_phe", 10.78, 106.70],
        ["node/2", "Nhà thờ Đức Bà", "khac", 10.7798, 106.699, TAGGED],
        ["node/3", "Chợ Bến Thành", "tham_quan", 10.7725, 106.698],
        ["node/4", "Dinh Độc Lập", "tham_quan", 10.777, 106.695, {"wd": "Q1"}],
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


async def load(pool, seed=SEED):
    version, rows, _ = ip.load_rows(json.dumps(seed))
    async with pool.acquire() as c:
        await ip.import_rows(c, rows, version)


def many_tagged(n):
    return {**SEED, "places": [[f"node/{i}", f"Địa điểm {i}", "tham_quan", 10.78, 106.70, {"cm": f"File:A{i}.jpg"}]
                               for i in range(1, n + 1)]}


def commons_page(title="File:Notre Dame.jpg", lic="CC BY-SA 4.0"):
    return {"title": title, "index": 1, "imageinfo": [{
        "thumburl": "https://upload.wikimedia.org/thumb/x/500px-x.jpg", "mime": "image/jpeg",
        "descriptionurl": f"https://commons.wikimedia.org/wiki/{title}",
        "extmetadata": {"LicenseShortName": {"value": lic}, "Artist": {"value": "Nguyễn A"}}}]}


def reply(*pages):
    return {"query": {"pages": list(pages)}}


def ok(url, params):
    """Wikimedia giả luôn có ảnh: Wikidata trả tên tệp ảnh, Commons trả một ảnh giấy phép CC BY-SA."""
    if url == WIKIDATA_API:
        return {"claims": {"P18": [{"mainsnak": {"datavalue": {"value": "Dinh Doc Lap.jpg"}}}]}}
    return reply(commons_page())


class Provider:
    def __init__(self, handler):
        self.handler, self.calls = handler, []

    async def __call__(self, url, params):
        self.calls.append((url, params))
        result = self.handler(url, params)
        if isinstance(result, Exception):
            raise result
        return result


class Sleeps:
    """Hàm nghỉ giả: ghi lại thời gian muốn nghỉ nhưng không chờ thật."""

    def __init__(self):
        self.durations = []

    async def __call__(self, seconds):
        self.durations.append(seconds)


async def run(pool, provider, **kw):
    kw.setdefault("sleeper", Sleeps())
    kw.setdefault("log", lambda *_: None)
    return await pp.prefetch(pool, provider, **kw)


async def photo_row(pool, place_id):
    async with pool.acquire() as c:
        return await c.fetchrow("SELECT * FROM place_photos WHERE place_id = $1", place_id)


async def put_row(pool, place_id, status="found", age="1 day", thumb="https://u/old.jpg"):
    async with pool.acquire() as c:
        await c.execute(
            "INSERT INTO place_photos (place_id, status, title, thumb_url, page_url, license, author, method, checked_at) "
            f"VALUES ($1, $2, 't', $3, 'https://p', 'CC0', '', 'wikidata', now() - interval '{age}')",
            place_id, status, thumb if status == "found" else None)


# ---------------------------------------------------------------- chọn địa điểm
async def test_only_places_with_tags_are_processed_by_default(pool):
    await load(pool)
    provider = Provider(ok)
    stats = await run(pool, provider)
    assert (stats["processed"], stats["found"], stats["none"], stats["errors"]) == (2, 2, 0, 0)
    assert await photo_row(pool, "node/2") is not None and await photo_row(pool, "node/4") is not None
    assert await photo_row(pool, "node/1") is None and await photo_row(pool, "node/3") is None  # không thẻ: bỏ qua


async def test_fresh_rows_are_skipped_and_stale_ones_are_redone(pool):
    await load(pool)
    await put_row(pool, "node/2", age="1 day")            # còn mới
    await put_row(pool, "node/4", age="100 days")         # đã cũ (quá 90 ngày)
    provider = Provider(ok)
    stats = await run(pool, provider)
    assert stats["processed"] == 1 and stats["skipped"] == 1
    assert (await photo_row(pool, "node/2"))["thumb_url"] == "https://u/old.jpg"  # không bị đụng tới
    assert (await photo_row(pool, "node/4"))["thumb_url"].startswith("https://upload.wikimedia.org/")


async def test_refresh_redoes_fresh_rows_too(pool):
    await load(pool)
    await put_row(pool, "node/2", age="1 day")
    provider = Provider(ok)
    stats = await run(pool, provider, refresh=True)
    assert stats["processed"] == 2 and stats["skipped"] == 0
    assert (await photo_row(pool, "node/2"))["thumb_url"].startswith("https://upload.wikimedia.org/")


async def test_geosearch_flag_adds_sights_without_tags(pool):
    await load(pool)
    provider = Provider(lambda u, p: reply())
    await run(pool, provider)
    assert await photo_row(pool, "node/3") is None
    provider = Provider(lambda u, p: reply())
    stats = await run(pool, provider, geosearch=True)
    assert (await photo_row(pool, "node/3"))["status"] == "none"
    assert any(p.get("ggsradius") == str(GEO_RADIUS_M) for _, p in provider.calls)
    assert await photo_row(pool, "node/1") is None  # quán cà phê không thuộc nhóm tham_quan
    assert stats["processed"] == 1  # hai địa điểm có thẻ đã được xử lý ở lần chạy đầu và còn mới


async def test_limit_caps_the_number_of_places(pool):
    await load(pool, many_tagged(5))
    provider = Provider(ok)
    stats = await run(pool, provider, limit=2)
    assert stats["processed"] == 2
    async with pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_photos") == 2


async def test_rests_between_places_but_not_before_the_first(pool):
    await load(pool, many_tagged(3))
    sleeps = Sleeps()
    await run(pool, Provider(ok), sleep=0.25, sleeper=sleeps)
    assert sleeps.durations == [0.25, 0.25]


# ---------------------------------------------------------------- kết quả
async def test_no_photo_is_stored_as_none(pool):
    await load(pool, many_tagged(1))
    stats = await run(pool, Provider(lambda u, p: reply()))
    assert (stats["found"], stats["none"]) == (0, 1)
    assert (await photo_row(pool, "node/1"))["status"] == "none"


async def test_a_license_that_is_not_allowed_is_never_written(pool):
    await load(pool, many_tagged(2))
    provider = Provider(lambda u, p: reply(commons_page(lic="CC BY-NC 4.0"), commons_page("File:B.jpg", lic="GFDL")))
    stats = await run(pool, provider)
    assert stats["found"] == 0
    async with pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_photos WHERE status = 'found'") == 0
        assert await c.fetchval("SELECT count(*) FROM place_photos WHERE license ILIKE '%NC%' OR license = 'GFDL'") == 0


# ---------------------------------------------------------------- giới hạn tần suất, lỗi mạng
async def test_rate_limit_waits_retry_after_then_retries(pool):
    await load(pool, many_tagged(1))
    state = {"n": 0}

    def handler(u, p):
        state["n"] += 1
        return RateLimited(7) if state["n"] == 1 else reply(commons_page())

    sleeps = Sleeps()
    stats = await run(pool, Provider(handler), sleeper=sleeps)
    assert sleeps.durations == [7]
    assert (stats["found"], stats["skipped"], stats["errors"]) == (1, 0, 0)


async def test_rate_limit_without_retry_after_waits_30_seconds_and_gives_up_after_two_retries(pool):
    await load(pool, many_tagged(1))
    provider = Provider(lambda u, p: RateLimited(None))
    sleeps = Sleeps()
    stats = await run(pool, provider, sleeper=sleeps)
    assert sleeps.durations == [30.0, 30.0]
    assert len(provider.calls) == 3                       # lần đầu + 2 lần thử lại
    assert (stats["processed"], stats["skipped"], stats["errors"], stats["stopped"]) == (0, 1, 0, False)
    assert await photo_row(pool, "node/1") is None        # bị giới hạn: không lưu "không có ảnh"


async def test_five_consecutive_network_errors_stop_the_script(pool):
    await load(pool, many_tagged(8))
    provider = Provider(lambda u, p: httpx.ConnectError("down"))
    stats = await run(pool, provider)
    assert stats["errors"] == 5 and stats["stopped"] is True
    assert len(provider.calls) == 5
    async with pool.acquire() as c:
        assert await c.fetchval("SELECT count(*) FROM place_photos") == 0  # lỗi mạng không bị ghi nhớ là "không có ảnh"


async def test_a_success_resets_the_error_streak(pool):
    await load(pool, many_tagged(9))
    state = {"n": 0}

    def handler(u, p):
        state["n"] += 1
        return reply(commons_page()) if state["n"] == 5 else httpx.ConnectError("down")

    stats = await run(pool, Provider(handler))
    assert stats["errors"] == 8 and stats["found"] == 1 and stats["stopped"] is False


# ---------------------------------------------------------------- độ phủ
async def test_coverage_counts_found_none_and_unchecked_per_category(pool):
    await load(pool)
    await put_row(pool, "node/2", "found")
    await put_row(pool, "node/4", "none")
    async with pool.acquire() as conn:
        report = await pc.coverage(conn, samples=5)
    by_cat = {r["category_id"]: r for r in report["by_category"]}
    assert (by_cat["tham_quan"]["total"], by_cat["tham_quan"]["none"], by_cat["tham_quan"]["unchecked"]) == (2, 1, 1)
    assert (by_cat["khac"]["found"], by_cat["khac"]["with_wikidata"], by_cat["khac"]["with_commons"]) == (1, 1, 1)
    assert report["totals"]["total"] == 4 and report["totals"]["found"] == 1
    assert [s["id"] for s in report["samples"]] == ["node/2"]
    assert "TỔNG" in pc.render(report)