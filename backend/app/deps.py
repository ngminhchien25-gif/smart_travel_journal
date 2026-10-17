import uuid
from dataclasses import dataclass

import asyncpg
from fastapi import Depends, HTTPException

from .db import get_conn
from .security import current_user_id


@dataclass(frozen=True)
class CurrentUser:
    id: uuid.UUID
    email: str
    display_name: str | None


async def current_user(
    user_id: uuid.UUID = Depends(current_user_id),
    conn: asyncpg.Connection = Depends(get_conn),
) -> CurrentUser:
    row = await conn.fetchrow(
        "SELECT id, email, display_name FROM users WHERE id = $1", user_id
    )
    if row is None:
        raise HTTPException(
            401, "Tài khoản không còn tồn tại", headers={"WWW-Authenticate": "Bearer"}
        )
    return CurrentUser(id=row["id"], email=row["email"], display_name=row["display_name"])