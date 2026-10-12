import json
import math
from dataclasses import dataclass

MAX_REASON = 200


@dataclass(frozen=True)
class Pick:
    place_id: str
    score: float
    reason: str


def extract_json(text: str) -> dict:
    """Lấy đối tượng JSON đầu tiên trong phản hồi (có thể kèm rào ```json)."""
    start = text.find("{")
    end = text.rfind("}")
    if start == -1 or end <= start:
        raise ValueError("no JSON object in model output")
    data = json.loads(text[start : end + 1])
    if not isinstance(data, dict):
        raise ValueError("model output is not an object")
    return data


def parse_picks(text: str, allowed_ids: set[str], top_k: int) -> list[Pick]:
    data = extract_json(text)
    raw = data.get("items")
    if not isinstance(raw, list):
        raise ValueError("items must be a list")

    seen: set[str] = set()
    picks: list[Pick] = []
    for item in raw:
        if not isinstance(item, dict):
            continue
        place_id = item.get("place_id")
        score = item.get("score")
        reason = item.get("reason")

        if not isinstance(place_id, str) or place_id not in allowed_ids:
            continue
        if place_id in seen:
            continue
        if isinstance(score, bool) or not isinstance(score, (int, float)):
            continue
        if not math.isfinite(score):
            continue
        if not isinstance(reason, str) or not reason.strip():
            continue

        seen.add(place_id)
        picks.append(
            Pick(place_id, min(1.0, max(0.0, float(score))), reason.strip()[:MAX_REASON])
        )

    picks.sort(key=lambda p: p.score, reverse=True)
    return picks[:top_k]