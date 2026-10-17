from datetime import datetime, timedelta, timezone
from uuid import UUID, uuid4

import pytest
from pydantic import ValidationError

from app.schemas import NoteSync
from app.sync_logic import (
    CLOCK_TOLERANCE,
    EPOCH_CURSOR,
    clamp_updated_at,
    decode_cursor,
    encode_cursor,
)

NOW = datetime(2026, 10, 14, 5, 0, 0, tzinfo=timezone.utc)


# ---------- Con trỏ ----------
def test_cursor_roundtrip_keeps_microseconds():
    ts = datetime(2026, 10, 14, 5, 0, 0, 123456, tzinfo=timezone.utc)
    nid = uuid4()
    assert decode_cursor(encode_cursor(ts, nid)) == (ts, nid)


def test_cursor_roundtrip_converts_timezone_but_keeps_instant():
    plus7 = timezone(timedelta(hours=7))
    ts = datetime(2026, 10, 14, 12, 0, 0, tzinfo=plus7)
    got_ts, _ = decode_cursor(encode_cursor(ts, uuid4()))
    assert got_ts == ts


def test_cursor_is_url_safe_without_padding():
    c = encode_cursor(NOW, uuid4())
    assert "=" not in c and "+" not in c and "/" not in c


def test_epoch_cursor_is_before_everything():
    ts, nid = EPOCH_CURSOR
    assert ts < NOW and nid == UUID(int=0)


@pytest.mark.parametrize("bad", ["", "!!!", "abc", "dGhpcy1pcy1ub3QtYS1jdXJzb3I"])
def test_invalid_cursor_raises_value_error(bad):
    with pytest.raises(ValueError):
        decode_cursor(bad)


def test_cursor_without_timezone_rejected():
    import base64

    raw = f"2026-10-14T05:00:00|{uuid4()}"
    bad = base64.urlsafe_b64encode(raw.encode()).decode().rstrip("=")
    with pytest.raises(ValueError):
        decode_cursor(bad)


# ---------- Chặn đồng hồ nhanh ----------
def test_past_and_present_times_kept():
    past = NOW - timedelta(hours=3)
    assert clamp_updated_at(past, NOW) == past
    assert clamp_updated_at(NOW, NOW) == NOW


def test_small_future_skew_within_tolerance_kept():
    skew = NOW + CLOCK_TOLERANCE
    assert clamp_updated_at(skew, NOW) == skew


def test_far_future_clamped_to_server_time():
    assert clamp_updated_at(NOW + timedelta(days=365), NOW) == NOW
    assert clamp_updated_at(NOW + CLOCK_TOLERANCE + timedelta(seconds=1), NOW) == NOW


# ---------- Schema ghi chú ----------
def valid(**over):
    base = {
        "id": str(uuid4()),
        "category_id": "ca_phe",
        "title": "Cà phê muối",
        "lat": 10.7769,
        "lng": 106.7009,
        "created_at": "2026-10-14T01:00:00Z",
        "updated_at": "2026-10-14T02:00:00Z",
    }
    base.update(over)
    return base


def test_valid_note_defaults():
    n = NoteSync(**valid())
    assert n.is_public is False and n.deleted_at is None and n.journey_id is None


def test_title_is_trimmed():
    assert NoteSync(**valid(title="  Quán A  ")).title == "Quán A"


@pytest.mark.parametrize(
    "over",
    [
        {"title": ""},
        {"title": "   "},
        {"title": "a" * 121},
        {"rating": 0},
        {"rating": 6},
        {"lat": 91},
        {"lat": -91},
        {"lng": 181},
        {"category_id": "khong-co"},
        {"content": "a" * 5001},
        {"id": "khong-phai-uuid"},
        {"created_at": "2026-10-14T01:00:00"},  # thiếu múi giờ
        {"updated_at": "2026-10-14T02:00:00"},
        {"deleted_at": "2026-10-14T03:00:00"},
    ],
)
def test_invalid_notes_rejected(over):
    with pytest.raises(ValidationError):
        NoteSync(**valid(**over))


def test_boundary_values_accepted():
    NoteSync(**valid(title="a" * 120, rating=1, lat=90, lng=-180, content="a" * 5000))
    NoteSync(**valid(rating=5, lat=-90, lng=180))


def test_timezone_offset_accepted():
    n = NoteSync(**valid(updated_at="2026-10-14T09:00:00+07:00"))
    assert n.updated_at == datetime(2026, 10, 14, 2, 0, 0, tzinfo=timezone.utc)