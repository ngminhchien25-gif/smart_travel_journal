import uuid
from datetime import timedelta

import httpx
import pytest

from app import main
from app.security import create_token

SECRET = "x" * 40
BODY = {
    "date": "2026-10-28",
    "segments": [{"kind": "leg", "start": "08:05", "minutes": 5, "mode": "walk", "distance_m": 400}],
}


@pytest.fixture(autouse=True)
def env(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", SECRET)
    monkeypatch.setenv("APP_SHARED_SECRET", "legacy-secret")
    monkeypatch.setenv("ALLOW_LEGACY_APP_KEY", "false")
    # Không có khóa Gemini nên một yêu cầu qua được xác thực sẽ dừng ở 503, không gọi mạng.
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)


async def post(headers=None):
    transport = httpx.ASGITransport(app=main.app)
    async with httpx.AsyncClient(transport=transport, base_url="http://test") as c:
        return await c.post("/api/v1/ai/diary", json=BODY, headers=headers or {})


def token(kind="access", secret=SECRET):
    return create_token(str(uuid.uuid4()), kind, timedelta(minutes=5), secret)


async def test_no_credentials_is_rejected():
    assert (await post()).status_code == 401


async def test_legacy_key_is_rejected_when_disabled():
    assert (await post({"X-App-Key": "legacy-secret"})).status_code == 401


async def test_legacy_key_still_works_when_enabled(monkeypatch):
    monkeypatch.setenv("ALLOW_LEGACY_APP_KEY", "true")
    assert (await post({"X-App-Key": "legacy-secret"})).status_code == 503


async def test_valid_access_token_passes_auth():
    assert (await post({"Authorization": f"Bearer {token()}"})).status_code == 503


async def test_refresh_token_is_not_accepted_as_access():
    assert (await post({"Authorization": f"Bearer {token('refresh')}"})).status_code == 401


async def test_token_signed_with_another_secret_is_rejected():
    assert (await post({"Authorization": f"Bearer {token(secret='y' * 40)}"})).status_code == 401