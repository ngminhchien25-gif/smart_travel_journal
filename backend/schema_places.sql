-- Địa điểm, ảnh, sự kiện tương tác và lịch sử tìm kiếm. Chạy sau schema.sql; chạy lại nhiều lần không sao.

-- Địa điểm OSM, nạp từ assets/places/places_seed.json bằng import_places.py.
CREATE TABLE IF NOT EXISTS places (
    id          text PRIMARY KEY,                       -- mã OSM, ví dụ 'node/123', 'way/456'
    name        varchar(120) NOT NULL,
    category_id text NOT NULL REFERENCES categories(id),
    location    geography(Point, 4326) NOT NULL,
    wikidata    text CHECK (wikidata IS NULL OR wikidata ~ '^Q[0-9]+$'),
    commons     text,                                   -- thẻ wikimedia_commons: 'File:...' hoặc 'Category:...'
    seed_version bigint,
    updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_places_location ON places USING GIST (location);
CREATE INDEX IF NOT EXISTS idx_places_category ON places (category_id);

-- Ảnh đã tìm được (hoặc đã xác định là không có) để không gọi Wikimedia lặp lại.
CREATE TABLE IF NOT EXISTS place_photos (
    place_id   text PRIMARY KEY REFERENCES places(id) ON DELETE CASCADE,
    status     text NOT NULL CHECK (status IN ('found', 'none')),
    title      text,
    thumb_url  text,
    page_url   text,
    license    text,
    author     text,
    method     text,
    checked_at timestamptz NOT NULL DEFAULT now()
);

-- Tín hiệu thật từ người dùng. id do máy khách sinh nên gửi lại không bị trùng.
CREATE TABLE IF NOT EXISTS place_events (
    id          uuid PRIMARY KEY,
    user_id     uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    place_id    text NOT NULL REFERENCES places(id) ON DELETE CASCADE,
    event_type  text NOT NULL CHECK (event_type IN
                ('impression', 'open', 'save', 'directions', 'dismiss', 'visit', 'search_click')),
    time_slot   text CHECK (time_slot IN ('morning', 'noon', 'afternoon', 'evening', 'night')),
    occurred_at timestamptz NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_place_events_user_time ON place_events (user_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_place_events_place ON place_events (place_id, event_type);

-- Câu người dùng đã tìm, ý định AI hiểu được và nơi họ bấm vào.
CREATE TABLE IF NOT EXISTS search_events (
    id               uuid PRIMARY KEY,
    user_id          uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    query            text NOT NULL CHECK (char_length(query) BETWEEN 1 AND 200),
    intent           jsonb,
    result_count     integer NOT NULL DEFAULT 0 CHECK (result_count >= 0),
    clicked_place_id text REFERENCES places(id) ON DELETE SET NULL,
    occurred_at      timestamptz NOT NULL,
    created_at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_search_events_user_time ON search_events (user_id, occurred_at DESC);

-- Nhận xét do AI SUY ĐOÁN từ tên và nhóm của địa điểm. Chưa kiểm chứng (verified luôn false),
-- chỉ dùng để giải thích, không dùng để xếp hạng.
CREATE TABLE IF NOT EXISTS place_ai_notes (
    place_id     text NOT NULL REFERENCES places(id) ON DELETE CASCADE,
    time_slot    text NOT NULL CHECK (time_slot IN ('morning', 'noon', 'afternoon', 'evening', 'night')),
    best_for     text,
    tip          text,
    reason       text,
    model        text,
    verified     boolean NOT NULL DEFAULT false CHECK (verified = false),
    generated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (place_id, time_slot)
);

-- Thống kê tổng hợp: chỉ công bố địa điểm có tín hiệu từ ít nhất 3 người dùng khác nhau.
CREATE OR REPLACE VIEW place_stats AS
SELECT place_id,
       count(*) FILTER (WHERE event_type = 'open')       AS opens,
       count(*) FILTER (WHERE event_type = 'save')       AS saves,
       count(*) FILTER (WHERE event_type = 'directions') AS directions,
       count(*) FILTER (WHERE event_type = 'visit')      AS visits,
       count(DISTINCT user_id)                           AS users
FROM place_events
GROUP BY place_id
HAVING count(DISTINCT user_id) >= 3;