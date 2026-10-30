from dataclasses import dataclass

from .picks import extract_json

MAX_TITLE = 80
MAX_SUMMARY = 800


@dataclass(frozen=True)
class Diary:
    title: str
    summary: str


def _text(value, limit: int) -> str | None:
    """Chuỗi do AI trả: không phải chuỗi hoặc rỗng thì bỏ, gộp khoảng trắng, quá dài thì cắt."""
    if not isinstance(value, str):
        return None
    value = " ".join(value.split())
    return value[:limit] if value else None


def parse_diary(text: str) -> Diary:
    """Ném ValueError nếu đầu ra không phải JSON hợp lệ hoặc thiếu title/summary."""
    data = extract_json(text)
    title = _text(data.get("title"), MAX_TITLE)
    summary = _text(data.get("summary"), MAX_SUMMARY)
    if title is None or summary is None:
        raise ValueError("diary needs a title and a summary")
    return Diary(title, summary)