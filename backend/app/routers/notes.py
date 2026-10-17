import asyncpg
from fastapi import APIRouter, Depends, Query

from ..db import get_conn
from ..deps import CurrentUser, current_user
from ..schemas import NearbyNote, NoteCategoryId
from ..sync_sql import NEARBY_SQL

router = APIRouter(prefix="/notes", tags=["notes"])


@router.get("/nearby", response_model=list[NearbyNote])
async def nearby(
    lat: float = Query(..., ge=-90, le=90),
    lng: float = Query(..., ge=-180, le=180),
    radius_m: int = Query(default=1000, ge=50, le=50_000),
    category: NoteCategoryId | None = None,
    user: CurrentUser = Depends(current_user),
    conn: asyncpg.Connection = Depends(get_conn),
) -> list[NearbyNote]:
    rows = await conn.fetch(NEARBY_SQL, user.id, lat, lng, float(radius_m), category, 100)
    return [NearbyNote(**dict(r)) for r in rows]