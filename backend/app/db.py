from collections.abc import AsyncIterator

import asyncpg
from fastapi import HTTPException, Request


async def create_pool(dsn: str) -> asyncpg.Pool:
    return await asyncpg.create_pool(dsn, min_size=1, max_size=5)


async def get_conn(request: Request) -> AsyncIterator[asyncpg.Connection]:
    pool: asyncpg.Pool | None = getattr(request.app.state, "pool", None)
    if pool is None:
        raise HTTPException(503, "Cơ sở dữ liệu chưa được cấu hình")
    async with pool.acquire() as conn:
        yield conn