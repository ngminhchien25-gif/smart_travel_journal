import json
import math
from dataclasses import dataclass

MAX_REASON = 200
MAX_BEST_FOR = 80
MAX_TIP = 140

MIN_CATEGORY_CAP = 2


@dataclass(frozen=True)
class Pick:
    place_id: str
    score: float
    reason: str
    best_for: str | None = None
    tip: str | None = None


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


def _clean(value, limit: int) -> str | None:
    """Chuỗi tùy chọn của AI: không phải chuỗi hoặc rỗng thì bỏ, quá dài thì cắt."""
    if not isinstance(value, str):
        return None
    value = value.strip()
    return value[:limit] if value else None


def diversify(picks: list[Pick], categories: dict[str, str], top_k: int) -> list[Pick]:
    """Chọn tối đa top_k gợi ý, trải đều các danh mục.

    Vòng 1: mỗi danh mục tối đa `cap` nơi điểm cao nhất, với cap = ceil(top_k / số danh mục)
    (tối thiểu 2). Vòng 2: nếu còn chỗ, lấp bằng các nơi bị bỏ qua theo điểm giảm dần, nên khi
    chỉ có ít danh mục thì không mất kết quả. `picks` phải đã sắp theo điểm giảm dần.
    """
    n_categories = max(1, len(set(categories.values())))
    cap = max(MIN_CATEGORY_CAP, math.ceil(top_k / n_categories))

    count: dict[str, int] = {}
    chosen: list[Pick] = []
    skipped: list[Pick] = []
    for p in picks:
        category = categories.get(p.place_id, "khac")
        if len(chosen) < top_k and count.get(category, 0) < cap:
            chosen.append(p)
            count[category] = count.get(category, 0) + 1
        else:
            skipped.append(p)
    for p in skipped:
        if len(chosen) >= top_k:
            break
        chosen.append(p)

    chosen.sort(key=lambda p: p.score, reverse=True)
    return chosen


def parse_picks(
    text: str,
    allowed_ids: set[str],
    top_k: int,
    categories: dict[str, str] | None = None,
) -> list[Pick]:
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
            Pick(
                place_id,
                min(1.0, max(0.0, float(score))),
                reason.strip()[:MAX_REASON],
                _clean(item.get("best_for"), MAX_BEST_FOR),
                _clean(item.get("tip"), MAX_TIP),
            )
        )

    picks.sort(key=lambda p: p.score, reverse=True)
    if categories:
        return diversify(picks, categories, top_k)
    return picks[:top_k]