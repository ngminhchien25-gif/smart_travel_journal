CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TABLE IF NOT EXISTS users (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email         text NOT NULL,
    password_hash text NOT NULL,
    display_name  text,
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS users_email_lower_key ON users (lower(email));

CREATE TABLE IF NOT EXISTS categories (
    id    text PRIMARY KEY,
    label text NOT NULL
);

INSERT INTO categories (id, label) VALUES
    ('an_uong',   'Ăn uống'),
    ('ca_phe',    'Cà phê'),
    ('tham_quan', 'Tham quan'),
    ('luu_tru',   'Lưu trú'),
    ('mua_sam',   'Mua sắm'),
    ('canh_bao',  'Cảnh báo'),
    ('khac',      'Khác')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS notes (
    id                uuid PRIMARY KEY,                      
    user_id           uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category_id       text NOT NULL REFERENCES categories(id),
    journey_id        uuid,                                  
    title             varchar(120) NOT NULL,
    content           text CHECK (content IS NULL OR char_length(content) <= 5000),
    rating            smallint CHECK (rating BETWEEN 1 AND 5),
    is_public         boolean NOT NULL DEFAULT false,
    location          geography(Point, 4326) NOT NULL,
    created_at        timestamptz NOT NULL,
    updated_at        timestamptz NOT NULL,                   
    deleted_at        timestamptz,                           
    server_updated_at timestamptz NOT NULL DEFAULT clock_timestamp()  
);

CREATE INDEX IF NOT EXISTS idx_notes_location    ON notes USING GIST (location);
CREATE INDEX IF NOT EXISTS idx_notes_user_updated ON notes (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_notes_user_cursor  ON notes (user_id, server_updated_at, id);