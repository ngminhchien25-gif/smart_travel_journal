import json

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app import main as m
from app.search_intent import (
    ALLOWED_CATEGORIES,
    INTENT_PROMPT,
    MAX_KEYWORDS,
    MAX_SUMMARY,
    Intent,
    parse_intent,
)


# ---------------------------------------------------------------- parse_intent
def ok(**kw):
    data = {"categories": ["ca_phe"], "keywords": [], "quality": False, "summary": "Bạn tìm quán cà phê"}
    data.update(kw)
    return json.dumps(data, ensure_ascii=False)


def test_valid_output_is_read():
    intent = parse_intent(ok(categories=["an_uong", "ca_phe"], keywords=["pizza"], quality=True))
    assert intent == Intent(("an_uong", "ca_phe"), ("pizza",), True, "Bạn tìm quán cà phê")


def test_markdown_fence_is_tolerated():
    assert parse_intent("```json\n" + ok() + "\n```").categories == ("ca_phe",)
    assert parse_intent("```\n" + ok() + "\n```").categories == ("ca_phe",)


def test_unknown_and_repeated_categories_are_dropped_and_capped_at_three():
    intent = parse_intent(ok(categories=["hack", "ca_phe", "ca_phe", "canh_bao", 5, "an_uong", "tham_quan", "luu_tru"]))
    assert intent.categories == ("ca_phe", "an_uong", "tham_quan")  # canh_bao không hợp lệ, tối đa 3


def test_no_usable_category_returns_none():
    assert parse_intent(ok(categories=[])) is None
    assert parse_intent(ok(categories=["hack"])) is None
    assert parse_intent('{"keywords": ["a"]}') is None
    assert parse_intent(ok(categories="ca_phe")) is None


def test_allowed_categories_match_the_app():
    assert set(ALLOWED_CATEGORIES) == {"an_uong", "ca_phe", "tham_quan", "luu_tru", "mua_sam", "khac"}


def test_keywords_are_cleaned_deduped_and_capped():
    intent = parse_intent(ok(keywords=["  Pizza ", "pizza", "", "x" * 31, 7, None, "lẩu\tbò", "a", "b", "c", "d", "e"]))
    assert intent.keywords == ("Pizza", "lẩu bò", "a", "b", "c")
    assert len(intent.keywords) == MAX_KEYWORDS


def test_control_characters_and_overlong_summary_are_neutralised():
    intent = parse_intent(ok(summary="Dòng\x00 một\n\nhai " + "x" * 300))
    assert "\x00" not in intent.summary and "\n" not in intent.summary
    assert len(intent.summary) == MAX_SUMMARY


def test_quality_is_true_only_for_a_real_boolean():
    assert parse_intent(ok(quality=True)).quality is True
    for value in ("true", 1, None, "yes"):
        assert parse_intent(ok(quality=value)).quality is False


def test_missing_or_wrong_type_summary_is_empty():
    assert parse_intent(ok(summary=None)).summary == ""
    assert parse_intent('{"categories": ["khac"]}').summary == ""


@pytest.mark.parametrize("text", ["", "   ", "không phải json", "[1, 2]", '"chuỗi"', "```json\n```"])
def test_broken_output_raises_so_the_caller_can_retry(text):
    with pytest.raises(ValueError):
        parse_intent(text)


def test_prompt_treats_the_query_as_untrusted_and_forbids_claiming_quality():
    assert "KHÔNG ĐÁNG TIN" in INTENT_PROMPT
    assert "KHÔNG có dữ liệu về chất lượng" in INTENT_PROMPT
    for c in ALLOWED_CATEGORIES:
        assert c in INTENT_PROMPT


# ---------------------------------------------------------------- endpoint
@pytest.fixture
def client(monkeypatch):
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    m.app.dependency_overrides[m.require_user_or_app_key] = lambda: None
    if hasattr(m, "ai_rate_limit"):
        m.app.dependency_overrides[m.ai_rate_limit] = lambda: None
    yield TestClient(m.app)  # không dùng "with": không chạy lifespan nên không cần cơ sở dữ liệu
    m.app.dependency_overrides.clear()


@pytest.fixture
def gemini(monkeypatch):
    """Thay lời gọi Gemini: ghi lại tham số và trả về ý định cho sẵn (hoặc ném lỗi)."""
    calls = []
    state = {"result": Intent(("ca_phe",), ("trà sữa",), True, "Bạn tìm quán trà sữa"), "error": None}

    async def fake(client, url, headers, payload, parse, empty_detail):
        calls.append({"url": url, "headers": headers, "payload": payload, "parse": parse, "empty": empty_detail})
        if state["error"] is not None:
            raise state["error"]
        return state["result"]

    monkeypatch.setattr(m, "_gemini_json", fake)
    return type("G", (), {"calls": calls, "state": state})


@pytest.mark.parametrize("path", ["/ai/search-intent", "/api/v1/ai/search-intent"])
def test_both_routes_return_the_intent(client, gemini, path):
    res = client.post(path, json={"query": "quán trà sữa ngon"})

    assert res.status_code == 200
    assert res.json() == {"categories": ["ca_phe"], "keywords": ["trà sữa"], "quality": True, "summary": "Bạn tìm quán trà sữa"}


def test_only_the_cleaned_query_reaches_gemini_with_the_intent_prompt(client, gemini):
    client.post("/ai/search-intent", json={"query": "   địa điểm   hẹn hò  "})

    call = gemini.calls[0]
    body = call["payload"]
    assert json.loads(body["contents"][0]["parts"][0]["text"]) == {"query": "địa điểm hẹn hò"}
    assert body["systemInstruction"]["parts"][0]["text"] == INTENT_PROMPT
    assert body["generationConfig"]["responseMimeType"] == "application/json"
    assert call["headers"]["x-goog-api-key"] == "test-key"
    assert call["parse"] is parse_intent


@pytest.mark.parametrize("body", [
    {},
    {"query": ""},
    {"query": "a"},
    {"query": "x" * 201},
    {"query": 5},
    {"query": "nhà thờ", "lat": 10.78, "lng": 106.7},          # tọa độ bị từ chối
    {"query": "nhà thờ", "places": [{"id": "node/1"}]},
])
def test_invalid_requests_are_rejected_before_calling_the_ai(client, gemini, body):
    res = client.post("/ai/search-intent", json=body)

    assert res.status_code == 422
    assert gemini.calls == []


def test_whitespace_only_query_is_rejected(client, gemini):
    res = client.post("/ai/search-intent", json={"query": "        "})

    assert res.status_code == 422
    assert gemini.calls == []


def test_missing_ai_key_gives_503_without_calling_the_ai(client, gemini, monkeypatch):
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)

    res = client.post("/ai/search-intent", json={"query": "nhà thờ"})

    assert res.status_code == 503
    assert gemini.calls == []


def test_ai_failure_is_passed_through_as_its_http_error(client, gemini):
    gemini.state["error"] = HTTPException(502, "Dịch vụ AI trả lỗi")

    res = client.post("/ai/search-intent", json={"query": "nhà thờ"})

    assert res.status_code == 502
    assert res.json()["detail"] == "Dịch vụ AI trả lỗi"


def test_login_is_required(gemini):
    m.app.dependency_overrides.clear()

    res = TestClient(m.app).post("/ai/search-intent", json={"query": "nhà thờ"})

    assert res.status_code == 401
    assert gemini.calls == []