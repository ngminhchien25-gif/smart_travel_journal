NOTE_COLS = (
    "id, category_id, journey_id, title, content, rating, is_public, "
    "ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lng, "
    "created_at, updated_at, deleted_at, server_updated_at"
)

UPSERT_SQL = """
INSERT INTO notes (
    id, user_id, category_id, journey_id, title, content, rating, is_public,
    location, created_at, updated_at, deleted_at, server_updated_at
) VALUES (
    $1, $2, $3, $4, $5,
    CASE WHEN $13::timestamptz IS NOT NULL THEN NULL ELSE $6::text END,
    $7, $8,
    ST_SetSRID(ST_MakePoint($9, $10), 4326)::geography,
    $11, $12, $13, clock_timestamp()
)
ON CONFLICT (id) DO UPDATE SET
    category_id       = EXCLUDED.category_id,
    journey_id        = EXCLUDED.journey_id,
    title             = EXCLUDED.title,
    content           = EXCLUDED.content,
    rating            = EXCLUDED.rating,
    is_public         = EXCLUDED.is_public,
    location          = EXCLUDED.location,
    updated_at        = EXCLUDED.updated_at,
    deleted_at        = EXCLUDED.deleted_at,
    server_updated_at = clock_timestamp()
WHERE notes.user_id = EXCLUDED.user_id
  AND notes.updated_at <= EXCLUDED.updated_at
RETURNING id
"""

SELECT_OWN_SQL = f"SELECT {NOTE_COLS} FROM notes WHERE id = $1 AND user_id = $2"

PULL_SQL = f"""
SELECT {NOTE_COLS} FROM notes
WHERE user_id = $1
  AND (server_updated_at, id) > ($2::timestamptz, $3::uuid)
ORDER BY server_updated_at, id
LIMIT $4
"""

NEARBY_SQL = """
SELECT n.id, n.category_id, n.title, n.content, n.rating,
       ST_Y(n.location::geometry) AS lat, ST_X(n.location::geometry) AS lng,
       ST_Distance(n.location, p.pt) AS distance_m,
       (n.user_id = $1) AS is_mine,
       n.updated_at
FROM notes n,
     LATERAL (SELECT ST_SetSRID(ST_MakePoint($3::float8, $2::float8), 4326)::geography AS pt) p
WHERE n.deleted_at IS NULL
  AND (n.is_public OR n.user_id = $1)
  AND ST_DWithin(n.location, p.pt, $4::float8)
  AND ($5::text IS NULL OR n.category_id = $5::text)
ORDER BY distance_m, n.id
LIMIT $6
"""