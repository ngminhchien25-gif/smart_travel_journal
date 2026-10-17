import asyncio
from datetime import timedelta

import asyncpg
import jwt
from fastapi import APIRouter, Depends, HTTPException

from ..config import get_settings
from ..db import get_conn
from ..deps import CurrentUser, current_user
from ..schemas import LoginIn, RefreshIn, RegisterIn, TokenOut, UserOut
from ..security import (
    DUMMY_HASH,
    create_token,
    decode_token,
    hash_password,
    jwt_secret,
    verify_password,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _issue(row, secret: str) -> TokenOut:
    settings = get_settings()
    user_id = str(row["id"])
    return TokenOut(
        access_token=create_token(
            user_id, "access", timedelta(minutes=settings.access_ttl_minutes), secret
        ),
        refresh_token=create_token(
            user_id, "refresh", timedelta(days=settings.refresh_ttl_days), secret
        ),
        expires_in=settings.access_ttl_minutes * 60,
        user=UserOut(id=user_id, email=row["email"], display_name=row["display_name"]),
    )


@router.post("/register", response_model=TokenOut, status_code=201)
async def register(body: RegisterIn, conn: asyncpg.Connection = Depends(get_conn)) -> TokenOut:
    secret = jwt_secret()  
    email = body.email.strip().lower()
    password_hash = await asyncio.to_thread(hash_password, body.password)
    try:
        row = await conn.fetchrow(
            "INSERT INTO users (email, password_hash, display_name) "
            "VALUES ($1, $2, $3) RETURNING id, email, display_name",
            email,
            password_hash,
            body.display_name,
        )
    except asyncpg.UniqueViolationError:
        raise HTTPException(409, "Email đã được đăng ký") from None
    return _issue(row, secret)


@router.post("/login", response_model=TokenOut)
async def login(body: LoginIn, conn: asyncpg.Connection = Depends(get_conn)) -> TokenOut:
    secret = jwt_secret()
    row = await conn.fetchrow(
        "SELECT id, email, display_name, password_hash FROM users WHERE email = $1",
        body.email.strip().lower(),
    )
    stored = row["password_hash"] if row else DUMMY_HASH
    ok = await asyncio.to_thread(verify_password, body.password, stored)
    if row is None or not ok:
        raise HTTPException(401, "Email hoặc mật khẩu không đúng")
    return _issue(row, secret)


@router.post("/refresh", response_model=TokenOut)
async def refresh(body: RefreshIn, conn: asyncpg.Connection = Depends(get_conn)) -> TokenOut:
    secret = jwt_secret()
    try:
        user_id = decode_token(body.refresh_token, "refresh", secret)
        row = await conn.fetchrow(
            "SELECT id, email, display_name FROM users WHERE id = $1::uuid", user_id
        )
    except (jwt.PyJWTError, ValueError, asyncpg.DataError):
        raise HTTPException(401, "Phiên đăng nhập không hợp lệ hoặc đã hết hạn") from None
    if row is None:
        raise HTTPException(401, "Tài khoản không còn tồn tại")
    return _issue(row, secret)


@router.get("/me", response_model=UserOut)
async def me(user: CurrentUser = Depends(current_user)) -> UserOut:
    return UserOut(id=str(user.id), email=user.email, display_name=user.display_name)