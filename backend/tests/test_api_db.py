import os
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import asyncpg
import httpx
import pytest
import pytest_asyncio
from fastapi import FastAPI

from app.routers import auth, notes, sync

pytestmark = pytest.mark.skipif(
    not os.getenv("TEST_DATABASE_URL"), reason="Cần TEST_DATABASE_URL"
)

SCHEMA = (Path(__file__).resolve().parent.parent / "schema.sql").read_text(encoding="utf-8")
PASSWORD = "mat-khau-dai-123"


@pytest_asyncio.fixture
async def client(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", "t" * 48)
    pool = await asyncpg.create_pool(os.environ["TEST_DATABASE_URL"], min_size=1, max_size=4)
    async with pool.acquire() as conn:
        await conn.execute(SCHEMA)
        await conn.execute("TRUNCATE notes, users CASCADE")

    # Ứng dụng thử chỉ gồm các router, không phụ thuộc main.py (có thể đổi theo AI đang dùng).
    app = FastAPI()
    app.state.pool = pool
    for r in (auth.router, sync.router, notes.router):
        app.include_router(r)

    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as c:
        yield c
    await pool.close()


# ---------- Hàm phụ ----------
def iso(dt: datetime) -> str:
    return dt.isoformat().replace("+00:00", "Z")


def ago(minutes: int) -> str:
    return iso(datetime.now(timezone.utc) - timedelta(minutes=minutes))


def note(**over) -> dict:
    base = {
        "id": str(uuid.uuid4()),
        "category_id": "ca_phe",
        "title": "Cà phê",
        "lat": 10.7769,
        "lng": 106.7009,
        "created_at": ago(120),
        "updated_at": ago(60),
    }
    base.update(over)
    return base


async def signup(client, email="a@example.com") -> dict:
    r = await client.post("/auth/register", json={"email": email, "password": PASSWORD})
    assert r.status_code == 201, r.text
    return r.json()


def bearer(tokens: dict) -> dict:
    return {"Authorization": f"Bearer {tokens['access_token']}"}


async def push(client, tokens, *notes_) -> list[dict]:
    r = await client.post("/sync/push", headers=bearer(tokens), json={"notes": list(notes_)})
    assert r.status_code == 200, r.text
    return r.json()["results"]


async def pull_all(client, tokens, limit=200) -> list[dict]:
    items: list[dict] = []
    cursor = None
    while True:
        params = {"limit": limit, **({"cursor": cursor} if cursor else {})}
        r = await client.get("/sync/pull", headers=bearer(tokens), params=params)
        assert r.status_code == 200, r.text
        body = r.json()
        items += body["items"]
        cursor = body["next_cursor"]
        if not body["has_more"]:
            return items


# ---------- Đăng nhập ----------
async def test_register_returns_tokens_and_me_works(client):
    tokens = await signup(client)
    assert tokens["token_type"] == "bearer"
    assert tokens["expires_in"] == 30 * 60
    r = await client.get("/auth/me", headers=bearer(tokens))
    assert r.status_code == 200
    assert r.json()["email"] == "a@example.com"


async def test_register_duplicate_email_is_409_case_insensitive(client):
    await signup(client, "Thu@Example.com")
    r = await client.post(
        "/auth/register", json={"email": "thu@example.com", "password": PASSWORD}
    )
    assert r.status_code == 409


async def test_register_rejects_short_password_and_bad_email(client):
    short = await client.post("/auth/register", json={"email": "a@example.com", "password": "ngan"})
    bad = await client.post("/auth/register", json={"email": "khong-phai-email", "password": PASSWORD})
    assert short.status_code == 422 and bad.status_code == 422


async def test_password_is_never_stored_in_plain_text(client):
    await signup(client)
    async with client._transport.app.state.pool.acquire() as conn:  # noqa: SLF001
        stored = await conn.fetchval("SELECT password_hash FROM users")
    assert PASSWORD not in stored and stored.startswith("scrypt$")


async def test_login_success_and_failures_look_identical(client):
    await signup(client)
    ok = await client.post("/auth/login", json={"email": "a@example.com", "password": PASSWORD})
    wrong = await client.post("/auth/login", json={"email": "a@example.com", "password": "sai-mat-khau"})
    unknown = await client.post("/auth/login", json={"email": "ai-do@example.com", "password": PASSWORD})

    assert ok.status_code == 200
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json()


async def test_login_email_is_case_insensitive(client):
    await signup(client, "thu@example.com")
    r = await client.post("/auth/login", json={"email": "THU@example.com", "password": PASSWORD})
    assert r.status_code == 200


async def test_refresh_issues_new_tokens_and_rejects_access_token(client):
    tokens = await signup(client)
    ok = await client.post("/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    bad = await client.post("/auth/refresh", json={"refresh_token": tokens["access_token"]})
    assert ok.status_code == 200 and ok.json()["user"]["email"] == "a@example.com"
    assert bad.status_code == 401


async def test_protected_endpoints_require_a_token(client):
    for method, url in (
        ("get", "/auth/me"),
        ("get", "/sync/pull"),
        ("post", "/sync/push"),
        ("get", "/notes/nearby?lat=10&lng=106"),
    ):
        r = await getattr(client, method)(url)
        assert r.status_code == 401, url


async def test_token_of_deleted_account_is_rejected(client):
    tokens = await signup(client)
    async with client._transport.app.state.pool.acquire() as conn:  # noqa: SLF001
        await conn.execute("DELETE FROM users")
    r = await client.get("/sync/pull", headers=bearer(tokens))
    assert r.status_code == 401


# ---------- Đồng bộ ----------
async def test_push_then_pull_returns_the_note_with_coordinates(client):
    tokens = await signup(client)
    n = note(title="Cà phê muối", content="Ngon", rating=4, is_public=True)

    res = await push(client, tokens, n)
    items = await pull_all(client, tokens)

    assert res == [{"id": n["id"], "status": "applied", "server_note": None}]
    assert len(items) == 1
    got = items[0]
    assert got["id"] == n["id"] and got["title"] == "Cà phê muối" and got["content"] == "Ngon"
    assert got["rating"] == 4 and got["is_public"] is True
    assert got["lat"] == pytest.approx(10.7769) and got["lng"] == pytest.approx(106.7009)
    assert got["deleted_at"] is None and got["server_updated_at"]


async def test_push_is_idempotent(client):
    tokens = await signup(client)
    n = note()
    await push(client, tokens, n)
    await push(client, tokens, n)
    await push(client, tokens, n, n)  # kể cả trùng ngay trong một lô
    assert len(await pull_all(client, tokens)) == 1


async def test_newer_update_wins(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    await push(client, tokens, note(id=nid, title="Cũ", updated_at=ago(30)))
    res = await push(client, tokens, note(id=nid, title="Mới", updated_at=ago(10)))

    assert res[0]["status"] == "applied"
    assert (await pull_all(client, tokens))[0]["title"] == "Mới"


async def test_older_update_loses_and_returns_server_version(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    await push(client, tokens, note(id=nid, title="Mới", updated_at=ago(10)))

    res = await push(client, tokens, note(id=nid, title="Cũ", updated_at=ago(30)))

    assert res[0]["status"] == "stale"
    assert res[0]["server_note"]["title"] == "Mới"
    assert (await pull_all(client, tokens))[0]["title"] == "Mới"


async def test_equal_timestamp_is_accepted_so_retries_are_safe(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    stamp = ago(10)
    await push(client, tokens, note(id=nid, title="A", updated_at=stamp))
    res = await push(client, tokens, note(id=nid, title="A", updated_at=stamp))
    assert res[0]["status"] == "applied"


async def test_delete_is_a_tombstone_and_content_is_scrubbed(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    await push(client, tokens, note(id=nid, content="Nội dung bí mật", updated_at=ago(30)))
    await push(client, tokens, note(
        id=nid, content="Nội dung bí mật", updated_at=ago(10), deleted_at=ago(10)
    ))

    items = await pull_all(client, tokens)

    assert len(items) == 1
    assert items[0]["deleted_at"] is not None
    assert items[0]["content"] is None 


async def test_note_of_another_user_cannot_be_overwritten(client):
    alice = await signup(client, "alice@example.com")
    bob = await signup(client, "bob@example.com")
    nid = str(uuid.uuid4())
    await push(client, alice, note(id=nid, title="Của Alice", updated_at=ago(30)))

    res = await push(client, bob, note(id=nid, title="Bob chiếm", updated_at=ago(1)))

    assert res[0]["status"] == "rejected"
    assert res[0]["server_note"] is None  # không tiết lộ dữ liệu của Alice
    assert (await pull_all(client, alice))[0]["title"] == "Của Alice"
    assert await pull_all(client, bob) == []


async def test_pull_only_returns_own_notes(client):
    alice = await signup(client, "alice@example.com")
    bob = await signup(client, "bob@example.com")
    await push(client, alice, note(title="Của Alice", is_public=True))
    await push(client, bob, note(title="Của Bob"))

    assert [i["title"] for i in await pull_all(client, alice)] == ["Của Alice"]
    assert [i["title"] for i in await pull_all(client, bob)] == ["Của Bob"]


async def test_pull_paginates_without_gaps_or_duplicates(client):
    tokens = await signup(client)
    sent = [note(title=f"N{i}") for i in range(5)]
    await push(client, tokens, *sent)

    first = (await client.get("/sync/pull", headers=bearer(tokens), params={"limit": 2})).json()
    assert len(first["items"]) == 2 and first["has_more"] is True

    items = await pull_all(client, tokens, limit=2)
    assert sorted(i["id"] for i in items) == sorted(n["id"] for n in sent)
    assert len({i["id"] for i in items}) == 5


async def test_pull_with_cursor_returns_only_newer_changes(client):
    tokens = await signup(client)
    await push(client, tokens, note(title="Đã có"))
    first = (await client.get("/sync/pull", headers=bearer(tokens))).json()
    cursor = first["next_cursor"]

    empty = (await client.get("/sync/pull", headers=bearer(tokens), params={"cursor": cursor})).json()
    assert empty["items"] == [] and empty["has_more"] is False
    assert empty["next_cursor"] == cursor  # không có gì mới thì giữ nguyên vị trí

    await push(client, tokens, note(title="Mới thêm"))
    newer = (await client.get("/sync/pull", headers=bearer(tokens), params={"cursor": cursor})).json()
    assert [i["title"] for i in newer["items"]] == ["Mới thêm"]


async def test_updating_a_note_makes_it_appear_again_after_the_cursor(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    await push(client, tokens, note(id=nid, title="Bản 1", updated_at=ago(30)))
    cursor = (await client.get("/sync/pull", headers=bearer(tokens))).json()["next_cursor"]

    await push(client, tokens, note(id=nid, title="Bản 2", updated_at=ago(10)))
    r = (await client.get("/sync/pull", headers=bearer(tokens), params={"cursor": cursor})).json()

    assert [i["title"] for i in r["items"]] == ["Bản 2"]


async def test_invalid_cursor_is_400(client):
    tokens = await signup(client)
    r = await client.get("/sync/pull", headers=bearer(tokens), params={"cursor": "!!!"})
    assert r.status_code == 400


async def test_far_future_client_clock_does_not_block_later_edits(client):
    tokens = await signup(client)
    nid = str(uuid.uuid4())
    future = iso(datetime.now(timezone.utc) + timedelta(days=365))
    await push(client, tokens, note(id=nid, title="Đồng hồ sai", updated_at=future))

    res = await push(client, tokens, note(
        id=nid, title="Sửa đúng giờ", updated_at=iso(datetime.now(timezone.utc))
    ))

    assert res[0]["status"] == "applied"
    assert (await pull_all(client, tokens))[0]["title"] == "Sửa đúng giờ"


@pytest.mark.parametrize(
    "over",
    [
        {"rating": 9},
        {"category_id": "khong-co"},
        {"title": ""},
        {"lat": 200},
        {"updated_at": "2026-10-14T02:00:00"},  # thiếu múi giờ
    ],
)
async def test_push_rejects_invalid_notes_with_422(client, over):
    tokens = await signup(client)
    r = await client.post("/sync/push", headers=bearer(tokens), json={"notes": [note(**over)]})
    assert r.status_code == 422


async def test_push_rejects_empty_and_oversized_batches(client):
    tokens = await signup(client)
    empty = await client.post("/sync/push", headers=bearer(tokens), json={"notes": []})
    big = await client.post(
        "/sync/push", headers=bearer(tokens), json={"notes": [note() for _ in range(101)]}
    )
    assert empty.status_code == 422 and big.status_code == 422


async def test_whole_batch_is_atomic_on_failure(client):
    tokens = await signup(client)
    good = note(title="Hợp lệ")
    bad = note(title="Hỏng", rating=9)  # bị schema chặn trước khi chạm cơ sở dữ liệu
    r = await client.post("/sync/push", headers=bearer(tokens), json={"notes": [good, bad]})
    assert r.status_code == 422
    assert await pull_all(client, tokens) == []


# ---------- Tìm quanh vị trí ----------
async def nearby(client, tokens, **params):
    base = {"lat": 10.7769, "lng": 106.7009, "radius_m": 1000}
    r = await client.get("/notes/nearby", headers=bearer(tokens), params={**base, **params})
    assert r.status_code == 200, r.text
    return r.json()


async def test_nearby_shows_own_and_public_others_but_never_private_others(client):
    alice = await signup(client, "alice@example.com")
    bob = await signup(client, "bob@example.com")
    await push(client, alice,
        note(title="A riêng", lat=10.7774),
        note(title="A công khai", lat=10.7779, is_public=True),
    )
    await push(client, bob,
        note(title="B công khai", lat=10.7784, is_public=True),
        note(title="B riêng", lat=10.7789),
        note(title="B đã xóa", lat=10.7794, is_public=True, deleted_at=ago(5), updated_at=ago(5)),
        note(title="B công khai xa", lat=10.8269, is_public=True),  # ≈ 5,5 km
    )

    found = await nearby(client, alice)

    assert [n["title"] for n in found] == ["A riêng", "A công khai", "B công khai"]
    by_title = {n["title"]: n for n in found}
    assert by_title["A riêng"]["is_mine"] is True
    assert by_title["B công khai"]["is_mine"] is False


async def test_nearby_does_not_leak_owner_identity(client):
    alice = await signup(client, "alice@example.com")
    bob = await signup(client, "bob@example.com")
    await push(client, bob, note(title="B công khai", is_public=True))

    found = await nearby(client, alice)

    assert set(found[0].keys()) == {
        "id", "category_id", "title", "content", "rating",
        "lat", "lng", "distance_m", "is_mine", "updated_at",
    }


async def test_nearby_sorted_by_distance_and_filters_radius_and_category(client):
    tokens = await signup(client)
    await push(client, tokens,
        note(title="Xa", lat=10.7829),
        note(title="Gần", lat=10.7774, category_id="an_uong"),
        note(title="Giữa", lat=10.7794),
    )

    found = await nearby(client, tokens, radius_m=1000)
    assert [n["title"] for n in found] == ["Gần", "Giữa", "Xa"]
    assert found[0]["distance_m"] < found[1]["distance_m"] < found[2]["distance_m"]
    assert found[0]["distance_m"] == pytest.approx(55.7, abs=5)

    assert [n["title"] for n in await nearby(client, tokens, radius_m=300)] == ["Gần", "Giữa"]
    assert [n["title"] for n in await nearby(client, tokens, category="an_uong")] == ["Gần"]


async def test_nearby_validates_parameters(client):
    tokens = await signup(client)
    for params in ({"radius_m": 10}, {"radius_m": 60_000}, {"lat": 100}, {"category": "khong-co"}):
        base = {"lat": 10.7769, "lng": 106.7009, **params}
        r = await client.get("/notes/nearby", headers=bearer(tokens), params=base)
        assert r.status_code == 422, params