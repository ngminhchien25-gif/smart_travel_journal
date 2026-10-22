import json

import pytest

from app.picks import parse_picks

IDS = {"node/1", "node/2", "way/3"}


def payload(*items) -> str:
    return json.dumps({"items": list(items)})


def item(pid="node/1", score=0.8, reason="Gần và hợp buổi sáng"):
    return {"place_id": pid, "score": score, "reason": reason}


def test_valid_items_sorted_by_score():
    out = parse_picks(payload(item("node/1", 0.5), item("node/2", 0.9)), IDS, 8)
    assert [p.place_id for p in out] == ["node/2", "node/1"]


def test_unknown_ids_are_dropped():
    out = parse_picks(payload(item("node/999"), item("node/1")), IDS, 8)
    assert [p.place_id for p in out] == ["node/1"]


def test_duplicates_keep_first():
    out = parse_picks(payload(item("node/1", 0.9), item("node/1", 0.1)), IDS, 8)
    assert len(out) == 1 and out[0].score == 0.9


def test_score_is_clamped():
    out = parse_picks(payload(item("node/1", 7), item("node/2", -3)), IDS, 8)
    assert {p.place_id: p.score for p in out} == {"node/1": 1.0, "node/2": 0.0}


def test_reason_is_trimmed_and_capped():
    out = parse_picks(payload(item(reason="  " + "a" * 500 + "  ")), IDS, 8)
    assert len(out[0].reason) == 200


@pytest.mark.parametrize(
    "bad",
    [
        {"place_id": "node/1", "score": "0.9", "reason": "x"}, 
        {"place_id": "node/1", "score": True, "reason": "x"},  
        {"place_id": "node/1", "score": 0.5, "reason": ""}, 
        {"place_id": "node/1", "score": 0.5, "reason": 5},  
        {"place_id": 1, "score": 0.5, "reason": "x"}, 
        "chuỗi rác",
    ],
)
def test_malformed_items_are_skipped(bad):
    assert parse_picks(payload(bad, item("node/2")), IDS, 8)[0].place_id == "node/2"


def test_non_finite_score_is_skipped():
    text = '{"items":[{"place_id":"node/1","score":NaN,"reason":"x"}]}'
    assert parse_picks(text, IDS, 8) == []


def test_top_k_limits_results():
    items = [item("node/1", 0.3), item("node/2", 0.9), item("way/3", 0.6)]
    out = parse_picks(payload(*items), IDS, 2)
    assert [p.place_id for p in out] == ["node/2", "way/3"]


def test_json_inside_code_fence():
    text = "```json\n" + payload(item()) + "\n```"
    assert parse_picks(text, IDS, 8)[0].place_id == "node/1"


def test_text_around_json_is_ignored():
    text = "Đây là kết quả: " + payload(item()) + " Hết."
    assert len(parse_picks(text, IDS, 8)) == 1


@pytest.mark.parametrize("text", ["không có json", "{", '{"items": "x"}', "[]"])
def test_invalid_output_raises(text):
    with pytest.raises(ValueError):
        parse_picks(text, IDS, 8)
# ---------- trường tùy chọn ----------
def test_optional_fields_are_trimmed_and_capped():
    out = parse_picks(
        payload({**item(), "best_for": "  nhóm bạn  ", "tip": "t" * 500}), IDS, 8
    )
    assert out[0].best_for == "nhóm bạn"
    assert len(out[0].tip) == 140


@pytest.mark.parametrize("bad", [None, 5, "", "   ", ["x"]])
def test_invalid_optional_fields_become_none(bad):
    out = parse_picks(payload({**item(), "best_for": bad, "tip": bad}), IDS, 8)
    assert out[0].best_for is None and out[0].tip is None


# ---------- đa dạng danh mục ----------
CATS = {
    "a1": "an_uong", "a2": "an_uong", "a3": "an_uong", "a4": "an_uong",
    "b1": "ca_phe", "b2": "ca_phe",
}
ALL = set(CATS)


def scored(*pairs):
    return payload(*[item(pid, score) for pid, score in pairs])


def test_diversity_limits_each_category_before_filling():
    text = scored(("a1", .9), ("a2", .8), ("a3", .7), ("a4", .6), ("b1", .5), ("b2", .4))
    out = parse_picks(text, ALL, 4, categories=CATS)
    # Không có đa dạng thì sẽ là a1..a4; có đa dạng thì mỗi danh mục chỉ giữ 2.
    assert [p.place_id for p in out] == ["a1", "a2", "b1", "b2"]


def test_diversity_fills_remaining_slots_when_a_category_runs_out():
    text = scored(("a1", .9), ("a2", .8), ("a3", .7), ("a4", .6), ("b1", .5))
    out = parse_picks(text, ALL, 4, categories=CATS)
    assert [p.place_id for p in out] == ["a1", "a2", "a3", "b1"]


def test_diversity_with_one_category_keeps_top_k():
    cats = {k: "an_uong" for k in ALL}
    text = scored(("a1", .9), ("a2", .8), ("a3", .7), ("a4", .6))
    out = parse_picks(text, ALL, 3, categories=cats)
    assert [p.place_id for p in out] == ["a1", "a2", "a3"]


def test_unknown_category_is_treated_as_other():
    text = scored(("a1", .9), ("b1", .5))
    out = parse_picks(text, ALL, 2, categories={"a1": "an_uong"})
    assert {p.place_id for p in out} == {"a1", "b1"}