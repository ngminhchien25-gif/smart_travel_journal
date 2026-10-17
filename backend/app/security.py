import base64
import hashlib
import hmac
import os
import uuid
from datetime import datetime, timedelta, timezone
from typing import Literal

import jwt
from fastapi import Depends, Header, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import MIN_JWT_SECRET_LENGTH, get_settings

TokenKind = Literal["access", "refresh"]

_N, _R, _P, _DKLEN = 2**14, 8, 1, 32
_MAXMEM = 64 * 1024 * 1024


def _b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


def hash_password(password: str) -> str:
    salt = os.urandom(16)
    digest = hashlib.scrypt(
        password.encode("utf-8"), salt=salt, n=_N, r=_R, p=_P, dklen=_DKLEN, maxmem=_MAXMEM
    )
    return f"scrypt${_N}${_R}${_P}${_b64(salt)}${_b64(digest)}"


def verify_password(password: str, stored: str) -> bool:
    """So khớp mật khẩu với chuỗi đã lưu. Chuỗi hỏng hoặc tham số bất thường trả False."""
    try:
        scheme, n, r, p, salt_b64, digest_b64 = stored.split("$")
        if scheme != "scrypt":
            return False
        n_i, r_i, p_i = int(n), int(r), int(p)
        if n_i < 2 or n_i > 2**16 or r_i > 16 or p_i > 4:
            return False
        salt = base64.b64decode(salt_b64, validate=True)
        expected = base64.b64decode(digest_b64, validate=True)
        actual = hashlib.scrypt(
            password.encode("utf-8"),
            salt=salt, n=n_i, r=r_i, p=p_i, dklen=len(expected), maxmem=_MAXMEM,
        )
    except (ValueError, TypeError):
        return False
    return hmac.compare_digest(actual, expected)

DUMMY_HASH = hash_password("mat-khau-gia-khong-ai-dung")


def create_token(
    user_id: str,
    kind: TokenKind,
    ttl: timedelta,
    secret: str,
    now: datetime | None = None,
) -> str:
    issued = now or datetime.now(timezone.utc)
    payload = {
        "sub": user_id,
        "typ": kind,
        "iat": int(issued.timestamp()),
        "exp": int((issued + ttl).timestamp()),
        "jti": uuid.uuid4().hex,
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def decode_token(token: str, kind: TokenKind, secret: str) -> str:
    """Trả về user_id. Ném jwt.PyJWTError nếu sai chữ ký, hết hạn hoặc sai loại token."""
    payload = jwt.decode(
        token,
        secret,
        algorithms=["HS256"],  
        options={"require": ["exp", "sub", "typ"]},
    )
    if payload.get("typ") != kind:
        raise jwt.InvalidTokenError("sai loại token")
    sub = payload["sub"]
    if not isinstance(sub, str):
        raise jwt.InvalidTokenError("sub không hợp lệ")
    return sub


def jwt_secret() -> str:
    """Khóa ký JWT, hoặc 503 nếu chưa cấu hình đủ mạnh (đóng theo mặc định)."""
    secret = get_settings().jwt_secret
    if len(secret) < MIN_JWT_SECRET_LENGTH:
        raise HTTPException(503, "Máy chủ chưa được cấu hình khóa đăng nhập")
    return secret


bearer_scheme = HTTPBearer(auto_error=False)
_UNAUTHORIZED = {"WWW-Authenticate": "Bearer"}


def user_id_from_credentials(creds: HTTPAuthorizationCredentials | None) -> uuid.UUID:
    if creds is None:
        raise HTTPException(401, "Thiếu mã đăng nhập", headers=_UNAUTHORIZED)
    try:
        return uuid.UUID(decode_token(creds.credentials, "access", jwt_secret()))
    except (jwt.PyJWTError, ValueError):
        raise HTTPException(
            401, "Phiên đăng nhập không hợp lệ hoặc đã hết hạn", headers=_UNAUTHORIZED
        ) from None


async def current_user_id(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> uuid.UUID:
    return user_id_from_credentials(creds)


async def require_user_or_app_key(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    x_app_key: str | None = Header(default=None),
) -> None:
    if creds is not None:
        user_id_from_credentials(creds)
        return
    settings = get_settings()
    secret = settings.app_shared_secret
    if (
        settings.allow_legacy_app_key
        and secret
        and x_app_key is not None
        and hmac.compare_digest(x_app_key.encode(), secret.encode())
    ):
        return
    raise HTTPException(401, "Cần đăng nhập", headers=_UNAUTHORIZED)