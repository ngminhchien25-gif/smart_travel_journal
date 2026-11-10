import httpx
import pytest

from app import photos
from app.photos import Photo, license_ok, name_score, normalize, parse_candidates, resolve_photo, strip_html


def page(title, *, thumb="https://upload.wikimedia.org/t.jpg", mime="image/jpeg", lic="CC BY-SA 4.0",
         artist="<a href='x'>Nguyễn  Văn A</a>", desc="", index=0):
    return {
        "title": title, "index": index,
        "imageinfo": [{
            "thumburl": thumb, "mime": mime, "descriptionurl": f"https://commons.wikimedia.org/wiki/{title}",
            "extmetadata": {
                "LicenseShortName": {"value": lic}, "Artist": {"value": artist},
                "ImageDescription": {"value": desc},
            },
        }],
    }


def reply(*pages):
    return {"query": {"pages": list(pages)}}


class Fake:
    """get_json giả: ghi lại các lần gọi, trả lời theo hàm `handler(url, params)`."""

    def __init__(self, handler):
        self.handler, self.calls = handler, []

    async def __call__(self, url, params):
        self.calls.append((url, params))
        return self.handler(url, params)


# ---------------------------------------------------------------- giấy phép, văn bản
@pytest.mark.parametrize("name", ["CC0", "CC BY 4.0", "CC BY-SA 3.0", "CC BY-SA 4.0", "Public domain", "PD-old", "cc-by-sa-2.0"])
def test_open_licenses_are_accepted(name):
    assert license_ok(name)


@pytest.mark.parametrize("name", ["CC BY-NC 4.0", "CC BY-ND 2.0", "CC BY-NC-SA 3.0", "GFDL", "Fair use", "", None, 5, "All rights reserved"])
def test_other_licenses_are_rejected(name):
    assert not license_ok(name)


def test_strip_html_removes_tags_entities_and_extra_spaces():
    assert strip_html("<a href='x'>Nguyễn  &amp; Văn</a><br/>A") == "Nguyễn & Văn A"
    assert strip_html(None) == ""
    assert len(strip_html("x" * 500, 80)) == 80


def test_normalize_drops_vietnamese_marks():
    assert normalize("Nhà thờ Đức Bà") == ["nha", "tho", "duc", "ba"]


def test_name_score_matches_and_rejects():
    assert name_score("Nhà thờ Đức Bà", "File:Nha tho Duc Ba Saigon.jpg") == 1.0
    assert name_score("Nhà thờ Đức Bà", "File:Cho Ben Thanh.jpg") == 0.0
    assert name_score("Nhà thờ Đức Bà", "File:Nha tho Duc Ba.jpg") == 1.0
    assert 0 < name_score("Quán Cà phê Mười", "File:Muoi garden.jpg") <= 1


def test_name_score_is_zero_when_name_is_too_generic_to_verify():
    assert name_score("Cafe", "File:Cafe.jpg") == 0.0
    assert name_score("Quán", "File:Quan.jpg") == 0.0


# ---------------------------------------------------------------- phân tích phản hồi
def test_parse_candidates_filters_bad_mime_license_and_thumb():
    data = reply(
        page("File:ok.jpg"),
        page("File:vec.svg", mime="image/svg+xml"),
        page("File:nc.jpg", lic="CC BY-NC 4.0"),
        page("File:http.jpg", thumb="http://insecure/t.jpg"),
        {"title": "File:noinfo.jpg"},
    )
    assert [c["title"] for c in parse_candidates(data)] == ["File:ok.jpg"]


def test_parse_candidates_extracts_and_cleans_fields():
    c = parse_candidates(reply(page("File:ok.jpg", desc="<b>Mô tả</b>")))[0]
    assert (c["license"], c["author"]) == ("CC BY-SA 4.0", "Nguyễn Văn A")
    assert "Mô tả" in c["text"]


@pytest.mark.parametrize("data", [{}, {"query": {}}, {"query": {"pages": {"1": {}}}}, {"query": {"pages": []}}])
def test_parse_candidates_tolerates_odd_responses(data):
    assert parse_candidates(data) == []


def test_parse_candidates_orders_by_search_index():
    out = parse_candidates(reply(page("File:b.jpg", index=2), page("File:a.jpg", index=1)))
    assert [c["title"] for c in out] == ["File:a.jpg", "File:b.jpg"]


# ---------------------------------------------------------------- tìm ảnh
async def test_commons_file_tag_is_used_first_and_stops_there():
    fake = Fake(lambda u, p: reply(page("File:Direct.jpg")))
    got = await resolve_photo(fake, name="X", lat=10, lon=106, commons="File:Direct.jpg", wikidata="Q1")
    assert (got.title, got.method) == ("File:Direct.jpg", "commons_tag")
    assert len(fake.calls) == 1 and fake.calls[0][1]["titles"] == "File:Direct.jpg"


async def test_commons_category_tag_takes_first_usable_member():
    fake = Fake(lambda u, p: reply(page("File:bad.jpg", lic="CC BY-NC 4.0", index=1), page("File:good.jpg", index=2)))
    got = await resolve_photo(fake, name="X", lat=10, lon=106, commons="Category:Nha tho")
    assert got.title == "File:good.jpg"
    params = fake.calls[0][1]
    assert (params["generator"], params["gcmtitle"], params["gcmtype"]) == ("categorymembers", "Category:Nha tho", "file")


async def test_unknown_commons_tag_is_ignored_without_a_call():
    fake = Fake(lambda u, p: reply())
    await resolve_photo(fake, name="Cafe", lat=10, lon=106, commons="https://example.com/x.jpg")
    assert all(p.get("generator") == "geosearch" for _, p in fake.calls)


async def test_wikidata_image_is_looked_up_then_resolved():
    def handler(url, params):
        if url == photos.WIKIDATA_API:
            return {"claims": {"P18": [{"mainsnak": {"datavalue": {"value": "Notre Dame.jpg"}}}]}}
        return reply(page("File:Notre Dame.jpg"))

    fake = Fake(handler)
    got = await resolve_photo(fake, name="X", lat=10, lon=106, wikidata="Q42")
    assert (got.title, got.method) == ("File:Notre Dame.jpg", "wikidata")
    assert fake.calls[0][1]["entity"] == "Q42" and fake.calls[1][1]["titles"] == "File:Notre Dame.jpg"


@pytest.mark.parametrize("qid", ["", "42", "Q", "Q1; drop", "q42"])
async def test_invalid_wikidata_id_makes_no_wikidata_call(qid):
    fake = Fake(lambda u, p: reply())
    await resolve_photo(fake, name="Cafe", lat=10, lon=106, wikidata=qid)
    assert all(u == photos.COMMONS_API for u, _ in fake.calls)


async def test_wikidata_without_image_falls_back_to_geosearch():
    def handler(url, params):
        if url == photos.WIKIDATA_API:
            return {"claims": {}}
        return reply(page("File:Nha tho Duc Ba.jpg"))

    got = await resolve_photo(Fake(handler), name="Nhà thờ Đức Bà", lat=10.78, lon=106.69, wikidata="Q9")
    assert got.method == "geosearch"


async def test_geosearch_accepts_a_name_match_and_asks_for_the_right_area():
    fake = Fake(lambda u, p: reply(page("File:Street.jpg", index=1), page("File:Cho Ben Thanh market.jpg", index=2)))
    got = await resolve_photo(fake, name="Chợ Bến Thành", lat=10.7725, lon=106.698)
    assert got.title == "File:Cho Ben Thanh market.jpg"
    p = fake.calls[0][1]
    assert (p["generator"], p["ggsradius"], p["ggsnamespace"], p["iiurlwidth"]) == ("geosearch", "60", "6", "500")
    assert p["ggscoord"] == "10.772500|106.698000"


async def test_geosearch_rejects_photos_that_do_not_match_the_name():
    fake = Fake(lambda u, p: reply(page("File:Random street.jpg"), page("File:Another bike.jpg")))
    assert await resolve_photo(fake, name="Chợ Bến Thành", lat=10.77, lon=106.69) is None


async def test_geosearch_never_matches_a_generic_name():
    fake = Fake(lambda u, p: reply(page("File:Cafe.jpg")))
    assert await resolve_photo(fake, name="Cafe", lat=10.77, lon=106.69) is None


async def test_network_errors_propagate_so_callers_do_not_cache_a_miss():
    async def boom(url, params):
        raise httpx.ConnectError("down")

    with pytest.raises(httpx.ConnectError):
        await resolve_photo(boom, name="Chợ Bến Thành", lat=10.77, lon=106.69)


async def test_malformed_wikidata_reply_means_no_image_not_a_crash():
    def handler(url, params):
        return {"claims": {"P18": [{"mainsnak": {}}]}} if url == photos.WIKIDATA_API else reply()

    assert await resolve_photo(Fake(handler), name="Cafe", lat=10, lon=106, wikidata="Q5") is None


def test_attribution_text():
    p = Photo("File:a.jpg", "https://t", "https://p", "CC BY-SA 4.0", "Nguyễn Văn A", "geosearch")
    assert p.attribution == "Ảnh: Nguyễn Văn A · CC BY-SA 4.0 · Wikimedia Commons"
    assert Photo("t", "u", "p", "CC0", "", "wikidata").attribution == "Ảnh: CC0 · Wikimedia Commons"


# ---------------------------------------------------------------- mạng
def test_user_agent_is_required(monkeypatch):
    monkeypatch.delenv("WIKIMEDIA_USER_AGENT", raising=False)
    with pytest.raises(photos.PhotosNotConfigured):
        photos.user_agent_from_env()
    monkeypatch.setenv("WIKIMEDIA_USER_AGENT", "  DiagoThesis/1.0 (a@b.vn) ")
    assert photos.user_agent_from_env() == "DiagoThesis/1.0 (a@b.vn)"


async def test_requests_carry_the_user_agent_and_params():
    seen = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["ua"], seen["q"] = request.headers["user-agent"], dict(request.url.params)
        return httpx.Response(200, json={"ok": True})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        data = await photos.make_get_json(client, "DiagoThesis/1.0 (a@b.vn)")(photos.COMMONS_API, {"a": "1"})
    assert data == {"ok": True}
    assert seen == {"ua": "DiagoThesis/1.0 (a@b.vn)", "q": {"a": "1"}}


async def test_429_is_reported_with_retry_after():
    handler = lambda request: httpx.Response(429, headers={"Retry-After": "12"})
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        with pytest.raises(photos.RateLimited) as e:
            await photos.make_get_json(client, "ua")(photos.COMMONS_API, {})
    assert e.value.retry_after == 12


async def test_server_error_and_non_object_json_raise():
    async with httpx.AsyncClient(transport=httpx.MockTransport(lambda r: httpx.Response(503))) as client:
        with pytest.raises(httpx.HTTPStatusError):
            await photos.make_get_json(client, "ua")(photos.COMMONS_API, {})
    async with httpx.AsyncClient(transport=httpx.MockTransport(lambda r: httpx.Response(200, json=[1]))) as client:
        with pytest.raises(ValueError):
            await photos.make_get_json(client, "ua")(photos.COMMONS_API, {})