import json

import httpx
import pytest
from fastapi import HTTPException

from app import main

IDS = {"node/1", "node/2"}
CATS = {"node/1": "an_uong", "node/2": "ca_phe"}
GOOD = json.dumps({"items": [{"place_id": "node/1", "score": 0.9, "reason": "Gần bạn"}]})


@pytest.fixture(autouse=True)
def no_sleep(monkeypatch):
    monkeypatch.setattr(main, "RETRY_DELAY_S", 0)


def gemini(text: str) -> httpx.Response:
    return httpx.Response(200, json={"candidates": [{"content": {"parts": [{"text": text}]}}]})


async def run(handler):
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        return await main._generate_picks(client, "http://gemini.test", {}, {}, IDS, 5, CATS)


async def test_success_on_first_try_calls_once():
    calls = []

    def handler(request):
        calls.append(1)
        return gemini(GOOD)

    picks = await run(handler)
    assert [p.place_id for p in picks] == ["node/1"]
    assert len(calls) == 1


async def test_transient_error_then_success_is_retried():
    responses = iter([httpx.Response(503), gemini(GOOD)])
    picks = await run(lambda request: next(responses))
    assert len(picks) == 1


async def test_non_retryable_status_is_not_retried():
    calls = []

    def handler(request):
        calls.append(1)
        return httpx.Response(400)

    with pytest.raises(HTTPException) as e:
        await run(handler)
    assert e.value.status_code == 502
    assert len(calls) == 1


async def test_gives_up_after_max_attempts():
    calls = []

    def handler(request):
        calls.append(1)
        return httpx.Response(503)

    with pytest.raises(HTTPException) as e:
        await run(handler)
    assert e.value.detail == "Dịch vụ AI trả lỗi"
    assert len(calls) == main.MAX_ATTEMPTS


async def test_invalid_json_then_good_output_is_retried():
    responses = iter([gemini('{"items": [ {"place_id": '), gemini(GOOD)])
    picks = await run(lambda request: next(responses))
    assert len(picks) == 1


async def test_no_valid_picks_twice_gives_specific_error():
    empty = json.dumps({"items": []})
    with pytest.raises(HTTPException) as e:
        await run(lambda request: gemini(empty))
    assert e.value.detail == "AI không đưa ra được gợi ý hợp lệ"


async def test_network_error_then_success_is_retried():
    state = {"n": 0}

    def handler(request):
        state["n"] += 1
        if state["n"] == 1:
            raise httpx.ConnectError("boom")
        return gemini(GOOD)

    assert len(await run(handler)) == 1