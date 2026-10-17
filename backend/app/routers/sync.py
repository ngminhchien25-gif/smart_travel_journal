from datetime import datetime, timezone

import asyncpg
from fastapi import APIRouter, Depends, HTTPException, Query

from ..db import get_conn
from ..deps import CurrentUser, current_user
from ..schemas import NoteOut, PullOut, PushIn, PushOut, PushResult
from ..sync_logic import EPOCH_CURSOR, clamp_updated_at, decode_cursor, encode_cursor
from ..sync_sql import PULL_SQL, SELECT_OWN_SQL, UPSERT_SQL

router = APIRouter(prefix="/sync", tags=["sync"])


@router.post("/push", response_model=PushOut)
async def push(
    body: PushIn,
    user: CurrentUser = Depends(current_user),
    conn: asyncpg.Connection = Depends(get_conn),
) -> PushOut:
    now = datetime.now(timezone.utc)
    results: list[PushResult] = []

    async with conn.transaction():
        for n in body.notes:
            applied = await conn.fetchrow(
                UPSERT_SQL,
                n.id, user.id, n.category_id, n.journey_id, n.title, n.content,
                n.rating, n.is_public, n.lng, n.lat, n.created_at,
                clamp_updated_at(n.updated_at, now), n.deleted_at,
            )
            if applied is not None:
                results.append(PushResult(id=n.id, status="applied"))
                continue

            existing = await conn.fetchrow(SELECT_OWN_SQL, n.id, user.id)
            if existing is None:
                results.append(PushResult(id=n.id, status="rejected"))
            else:
                results.append(
                    PushResult(id=n.id, status="stale", server_note=NoteOut.from_row(existing))
                )
    return PushOut(results=results)


@router.get("/pull", response_model=PullOut)
async def pull(
    cursor: str | None = Query(default=None, max_length=300),
    limit: int = Query(default=200, ge=1, le=500),
    user: CurrentUser = Depends(current_user),
    conn: asyncpg.Connection = Depends(get_conn),
) -> PullOut:
    try:
        since_ts, since_id = decode_cursor(cursor) if cursor else EPOCH_CURSOR
    except ValueError:
        raise HTTPException(400, "Con trỏ không hợp lệ") from None

    rows = await conn.fetch(PULL_SQL, user.id, since_ts, since_id, limit + 1)
    has_more = len(rows) > limit
    rows = rows[:limit]

    next_cursor = (
        encode_cursor(rows[-1]["server_updated_at"], rows[-1]["id"]) if rows else cursor
    )
    return PullOut(
        items=[NoteOut.from_row(r) for r in rows],
        next_cursor=next_cursor,
        has_more=has_more,
    )