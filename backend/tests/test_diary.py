import json

import httpx
import pytest
from fastapi import HTTPException
from pydantic import ValidationError

from app import main
from app.diary import Diary, parse_diary

GOOD = json.dumps({"title": "Chiều ở quán net", "summary": "Mình đi bộ 5 phút rồi dừng 20 phút."})
SEGMENT = {"kind": "leg", "start": "08:05", "minutes": 5, "mode": "walk", "distance_m": 414}


@pytest.fixture(autouse=True)
def no_sleep(monkeypatch):
    monkeypatch.setattr(main, "RETRY_DELAY_S", 0)


def gemini(text: str) -> httpx.Response:
    return httpx.Response(200, json={"candidates": [{"content": {"parts": [{"text": text}]}}]})


async def run(handler):
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        return await main._gemini_json(client, "http://gemini.test", {}, {}, parse_diary, "rỗng")


class TestParseDiary:
    def test_valid(self):
        assert parse_diary(GOOD) == Diary("Chiều ở quán net", "Mình đi bộ 5 phút rồi dừng 20 phút.")

    def test_accepts_markdown_fence(self):
        assert parse_diary(f"```json\n{GOOD}\n```").title == "Chiều ở quán net"

    def test_collapses_whitespace_and_newlines(self):
        d = parse_diary(json.dumps({"title": "  A   B ", "summary": "x\n\ny"}))
        assert (d.title, d.summary) == ("A B", "x y")

    def test_truncates_long_text(self):
        d = parse_diary(json.dumps({"title": "t" * 500, "summary": "s" * 5000}))
        assert len(d.title) == 80 and len(d.summary) == 800

    @pytest.mark.parametrize(
        "obj",
        [{"title": "chỉ có tiêu đề"}, {"summary": "chỉ có nội dung"},
         {"title": "", "summary": "x"}, {"title": 1, "summary": "x"}, {"title": "a", "summary": None}],
    )
    def test_missing_or_bad_fields_raise(self, obj):
        with pytest.raises(ValueError):
            parse_diary(json.dumps(obj))

    def test_not_json_raises(self):
        with pytest.raises(ValueError):
            parse_diary("xin lỗi, tôi không thể")


class TestDiaryIn:
    def test_valid(self):
        main.DiaryIn.model_validate({"date": "2026-10-28", "segments": [SEGMENT]})

    @pytest.mark.parametrize("start", ["8:05", "24:00", "08:60", "abc"])
    def test_bad_time_rejected(self, start):
        with pytest.raises(ValidationError):
            main.DiaryIn.model_validate({"date": "2026-10-28", "segments": [{**SEGMENT, "start": start}]})

    def test_too_many_segments_rejected(self):
        with pytest.raises(ValidationError):
            main.DiaryIn.model_validate({"date": "2026-10-28", "segments": [SEGMENT] * 41})

    def test_empty_segments_rejected(self):
        with pytest.raises(ValidationError):
            main.DiaryIn.model_validate({"date": "2026-10-28", "segments": []})

    @pytest.mark.parametrize("extra", ["lat", "lng", "latitude", "position"])
    def test_coordinates_are_rejected(self, extra):
        with pytest.raises(ValidationError):
            main.DiaryIn.model_validate(
                {"date": "2026-10-28", "segments": [{**SEGMENT, extra: 10.85}]}
            )

    def test_unknown_mode_rejected(self):
        with pytest.raises(ValidationError):
            main.DiaryIn.model_validate({"date": "2026-10-28", "segments": [{**SEGMENT, "mode": "tàu"}]})


async def test_retries_invalid_output_then_succeeds():
    responses = iter([gemini('{"title": "a", "sum'), gemini(GOOD)])
    assert (await run(lambda request: next(responses))).title == "Chiều ở quán net"


async def test_gives_up_with_invalid_output_detail():
    with pytest.raises(HTTPException) as e:
        await run(lambda request: gemini("không phải json"))
    assert e.value.status_code == 502
    assert e.value.detail == "Phản hồi AI không hợp lệ"