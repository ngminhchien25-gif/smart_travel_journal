from datetime import timedelta
from uuid import uuid4

import jwt
import pytest
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials

from app.security import (
    DUMMY_HASH,
    create_token,
    decode_token,
    hash_password,
    require_user_or_app_key,
    user_id_from_credentials,
    verify_password,
)

SECRET = "s" * 48


# ---------- Mật khẩu ----------
def test_hash_then_verify():
    assert verify_password("mat-khau-dai-123", hash_password("mat-khau-dai-123"))


def test_wrong_password_rejected():
    assert not verify_password("sai", hash_password("dung"))


def test_same_password_gets_different_hash_each_time():
    assert hash_password("abc12345") != hash_password("abc12345")


def test_hash_has_expected_shape_and_hides_password():
    stored = hash_password("bi-mat-12345")
    assert stored.startswith("scrypt$16384$8$1$")
    assert "bi-mat-12345" not in stored


def test_unicode_password():
    assert verify_password("mật-khẩu-tiếng-Việt-1", hash_password("mật-khẩu-tiếng-Việt-1"))


@pytest.mark.parametrize(
    "stored",
    [
        "",
        "khong-phai-hash",
        "bcrypt$1$2$3$a$b",
        "scrypt$16384$8$1$!!!$!!!",  # base64 hỏng
        "scrypt$abc$8$1$AAAA$AAAA",  # tham số không phải số
        "scrypt$16384$8$1$AAAA",  # thiếu trường
    ],
)
def test_malformed_stored_hash_is_rejected_not_crash(stored):
    assert verify_password("x", stored) is False


def test_abnormal_parameters_rejected_before_hashing():
    assert verify_password("x", "scrypt$1073741824$8$1$AAAAAAAAAAAAAAAAAAAAAA==$AAAA") is False


def test_dummy_hash_is_valid_but_matches_no_realistic_password():
    assert DUMMY_HASH.startswith("scrypt$")
    assert not verify_password("matkhau123", DUMMY_HASH)


# ---------- JWT ----------
def test_token_roundtrip():
    tok = create_token("user-1", "access", timedelta(minutes=5), SECRET)
    assert decode_token(tok, "access", SECRET) == "user-1"


def test_refresh_token_not_accepted_as_access_and_vice_versa():
    refresh = create_token("u", "refresh", timedelta(days=1), SECRET)
    access = create_token("u", "access", timedelta(minutes=5), SECRET)
    with pytest.raises(jwt.InvalidTokenError):
        decode_token(refresh, "access", SECRET)
    with pytest.raises(jwt.InvalidTokenError):
        decode_token(access, "refresh", SECRET)


def test_expired_token_rejected():
    tok = create_token("u", "access", timedelta(seconds=-10), SECRET)
    with pytest.raises(jwt.ExpiredSignatureError):
        decode_token(tok, "access", SECRET)


def test_wrong_secret_rejected():
    tok = create_token("u", "access", timedelta(minutes=5), SECRET)
    with pytest.raises(jwt.InvalidSignatureError):
        decode_token(tok, "access", "x" * 48)


def test_payload_swapped_from_another_user_rejected():
    mine = create_token("user-1", "access", timedelta(minutes=5), SECRET)
    other = create_token("admin", "access", timedelta(minutes=5), SECRET)
    header, _, signature = mine.split(".")
    forged = ".".join([header, other.split(".")[1], signature])
    with pytest.raises(jwt.InvalidSignatureError):
        decode_token(forged, "access", SECRET)


def test_alg_none_token_rejected():
    forged = jwt.encode({"sub": "u", "typ": "access", "exp": 9999999999}, "", algorithm="none")
    with pytest.raises(jwt.PyJWTError):
        decode_token(forged, "access", SECRET)


def test_garbage_token_rejected():
    with pytest.raises(jwt.DecodeError):
        decode_token("khong.phai.jwt", "access", SECRET)


def test_each_token_has_unique_id():
    a = create_token("u", "access", timedelta(minutes=5), SECRET)
    b = create_token("u", "access", timedelta(minutes=5), SECRET)
    assert a != b


# ---------- Dependency xác thực ----------
def creds(token: str) -> HTTPAuthorizationCredentials:
    return HTTPAuthorizationCredentials(scheme="Bearer", credentials=token)


@pytest.fixture
def env(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", SECRET)
    monkeypatch.setenv("APP_SHARED_SECRET", "khoa-cu")
    monkeypatch.setenv("ALLOW_LEGACY_APP_KEY", "true")
    return monkeypatch


def test_user_id_from_valid_access_token(env):
    uid = uuid4()
    tok = create_token(str(uid), "access", timedelta(minutes=5), SECRET)
    assert user_id_from_credentials(creds(tok)) == uid


def test_missing_credentials_is_401(env):
    with pytest.raises(HTTPException) as e:
        user_id_from_credentials(None)
    assert e.value.status_code == 401


def test_refresh_token_cannot_be_used_as_bearer(env):
    tok = create_token(str(uuid4()), "refresh", timedelta(days=1), SECRET)
    with pytest.raises(HTTPException) as e:
        user_id_from_credentials(creds(tok))
    assert e.value.status_code == 401


def test_non_uuid_subject_is_401(env):
    tok = create_token("khong-phai-uuid", "access", timedelta(minutes=5), SECRET)
    with pytest.raises(HTTPException) as e:
        user_id_from_credentials(creds(tok))
    assert e.value.status_code == 401


def test_weak_server_secret_fails_closed_with_503(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", "ngan")
    with pytest.raises(HTTPException) as e:
        user_id_from_credentials(creds("bat-ky"))
    assert e.value.status_code == 503


async def test_ai_dependency_accepts_valid_jwt(env):
    tok = create_token(str(uuid4()), "access", timedelta(minutes=5), SECRET)
    assert await require_user_or_app_key(creds(tok), None) is None


async def test_ai_dependency_accepts_legacy_key_when_allowed(env):
    assert await require_user_or_app_key(None, "khoa-cu") is None


async def test_ai_dependency_rejects_legacy_key_when_disabled(env):
    env.setenv("ALLOW_LEGACY_APP_KEY", "false")
    with pytest.raises(HTTPException) as e:
        await require_user_or_app_key(None, "khoa-cu")
    assert e.value.status_code == 401


async def test_ai_dependency_rejects_wrong_key_and_missing_everything(env):
    for key in ("sai", None):
        with pytest.raises(HTTPException) as e:
            await require_user_or_app_key(None, key)
        assert e.value.status_code == 401


async def test_ai_dependency_rejects_invalid_jwt_even_with_right_legacy_key(env):
    with pytest.raises(HTTPException) as e:
        await require_user_or_app_key(creds("token-hong"), "khoa-cu")
    assert e.value.status_code == 401


async def test_ai_dependency_with_no_legacy_secret_configured_rejects(env):
    env.setenv("APP_SHARED_SECRET", "")
    with pytest.raises(HTTPException):
        await require_user_or_app_key(None, "")