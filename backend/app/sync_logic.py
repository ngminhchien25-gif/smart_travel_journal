import base64
from datetime import datetime, timedelta, timezone
from uuid import UUID

EPOCH_CURSOR: tuple[datetime, UUID] = (
    datetime(1970, 1, 1, tzinfo=timezone.utc),
    UUID(int=0),
)

CLOCK_TOLERANCE = timedelta(minutes=5)


def encode_cursor(ts: datetime, note_id: UUID | str) -> str:
    """Con trỏ không trong suốt: (server_updated_at, id). Có id để các bản ghi trùng thời
    điểm không bị bỏ sót hay lặp ở ranh giới giữa hai trang."""
    raw = f"{ts.astimezone(timezone.utc).isoformat()}|{note_id}"
    return base64.urlsafe_b64encode(raw.encode("utf-8")).decode("ascii").rstrip("=")


def decode_cursor(cursor: str) -> tuple[datetime, UUID]:
    """Ném ValueError nếu con trỏ không hợp lệ (UnicodeDecodeError và binascii.Error đều
    là lớp con của ValueError)."""
    padded = cursor + "=" * (-len(cursor) % 4)
    raw = base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8")
    ts_str, id_str = raw.split("|", 1)
    ts = datetime.fromisoformat(ts_str)
    if ts.tzinfo is None:
        raise ValueError("con trỏ thiếu múi giờ")
    return ts, UUID(id_str)


def clamp_updated_at(
    updated_at: datetime,
    now: datetime,
    tolerance: timedelta = CLOCK_TOLERANCE,
) -> datetime:
    return now if updated_at > now + tolerance else updated_at