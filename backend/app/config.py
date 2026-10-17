import os
from dataclasses import dataclass

MIN_JWT_SECRET_LENGTH = 32


def _bool_env(name: str, default: bool) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


def _int_env(name: str, default: int) -> int:
    try:
        return int(os.getenv(name, ""))
    except ValueError:
        return default


@dataclass(frozen=True)
class Settings:
    database_url: str
    jwt_secret: str
    access_ttl_minutes: int
    refresh_ttl_days: int
    allow_legacy_app_key: bool
    app_shared_secret: str


def get_settings() -> Settings:
    """Đọc cấu hình từ môi trường mỗi lần gọi (rẻ) để test đổi được bằng monkeypatch."""
    return Settings(
        database_url=os.getenv("DATABASE_URL", ""),
        jwt_secret=os.getenv("JWT_SECRET", ""),
        access_ttl_minutes=_int_env("ACCESS_TOKEN_MINUTES", 30),
        refresh_ttl_days=_int_env("REFRESH_TOKEN_DAYS", 30),
        allow_legacy_app_key=_bool_env("ALLOW_LEGACY_APP_KEY", True),
        app_shared_secret=os.getenv("APP_SHARED_SECRET", ""),
    )