"""Tìm ảnh cho một địa điểm từ Wikimedia Commons (ảnh giấy phép mở).

Ưu tiên độ chính xác hơn độ phủ: thà không có ảnh còn hơn hiện nhầm ảnh của nơi khác. Thứ tự thử:
1. thẻ `wikimedia_commons` của OSM (tệp, hoặc thư mục ảnh),
2. ảnh đại diện (P18) của mục Wikidata gắn với địa điểm,
3. ảnh Commons nằm trong vòng GEO_RADIUS_M quanh địa điểm VÀ có tên khớp với tên địa điểm.

Hàm không tự gọi mạng: nhận `get_json(url, params)` để dễ kiểm thử. Lỗi mạng được ném ra (người gọi không nên
ghi nhớ "không có ảnh" khi đó), còn "không tìm thấy" trả về None.
"""
import html
import os
import re
import unicodedata
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

import httpx

COMMONS_API = "https://commons.wikimedia.org/w/api.php"
WIKIDATA_API = "https://www.wikidata.org/w/api.php"

# Một trong các cỡ thumbnail chuẩn của Wikimedia; cỡ lạ bị máy chủ ảnh giới hạn tần suất chặt hơn.
THUMB_WIDTH = 500
GEO_RADIUS_M = 60
MIN_NAME_SCORE = 0.6
MAX_TEXT = 160
CATEGORY_MEMBERS = 5

GetJson = Callable[[str, dict], Awaitable[dict]]

_IMAGE_MIMES = {"image/jpeg", "image/png", "image/webp"}
_STOPWORDS = {
    "quan", "nha", "hang", "cafe", "coffee", "ca", "phe", "tiem", "cua", "shop", "the", "cong", "ty", "tnhh",
    "and", "of", "bar", "pub", "hotel", "khach", "san",
}
_QID = re.compile(r"^Q\d+$")


class PhotosNotConfigured(RuntimeError):
    """Chưa đặt WIKIMEDIA_USER_AGENT. Wikimedia yêu cầu User-Agent nêu rõ ứng dụng và cách liên hệ."""


class RateLimited(RuntimeError):
    def __init__(self, retry_after: float | None):
        super().__init__("Wikimedia đang giới hạn tần suất")
        self.retry_after = retry_after


@dataclass(frozen=True)
class Photo:
    title: str
    thumb_url: str
    page_url: str
    license: str
    author: str
    method: str  # commons_tag | wikidata | geosearch

    @property
    def attribution(self) -> str:
        who = f"{self.author} · " if self.author else ""
        return f"Ảnh: {who}{self.license} · Wikimedia Commons"


# ---------------------------------------------------------------- văn bản và giấy phép
def strip_html(value: object, limit: int = MAX_TEXT) -> str:
    """Trường Artist của Commons là HTML: bỏ thẻ, giải mã ký tự, gộp khoảng trắng."""
    if not isinstance(value, str):
        return ""
    text = html.unescape(re.sub(r"<[^>]*>", " ", value))
    return " ".join(text.split())[:limit]


def license_ok(short_name: object) -> bool:
    """Chỉ nhận giấy phép cho phép dùng lại kèm ghi công: CC0, miền công cộng, CC BY, CC BY-SA.
    Loại NC (phi thương mại), ND (không dẫn xuất), GFDL và giấy phép không rõ."""
    if not isinstance(short_name, str):
        return False
    tokens = [t for t in re.split(r"[\s\-_]+", short_name.lower()) if t]
    if not tokens or "nc" in tokens or "nd" in tokens:
        return False
    if tokens[0] in {"cc0", "pd", "public"}:
        return True
    return tokens[0] == "cc" and len(tokens) > 1 and tokens[1] in {"by", "0", "zero"}


def normalize(text: str) -> list[str]:
    """Chữ thường, bỏ dấu tiếng Việt, tách thành các từ chữ-số."""
    text = text.replace("đ", "d").replace("Đ", "d")
    text = unicodedata.normalize("NFD", text)
    text = "".join(c for c in text if not unicodedata.combining(c))
    return re.findall(r"[a-z0-9]+", text.lower())


def name_score(place_name: str, *candidate_texts: str) -> float:
    """Tỉ lệ các từ đặc trưng của tên địa điểm có mặt trong tên tệp / mô tả ảnh. 0 nếu tên quá chung để kiểm chứng."""
    wanted = [t for t in normalize(place_name) if len(t) >= 2 and t not in _STOPWORDS]
    if not wanted:
        return 0.0
    have = set(normalize(" ".join(candidate_texts)))
    return sum(1 for t in wanted if t in have) / len(wanted)


# ---------------------------------------------------------------- Commons
_IMAGEINFO = {
    "action": "query",
    "format": "json",
    "formatversion": "2",
    "prop": "imageinfo",
    "iiprop": "url|mime|extmetadata",
    "iiurlwidth": str(THUMB_WIDTH),
    "iiextmetadatafilter": "Artist|LicenseShortName|ImageDescription|ObjectName",
}


def _meta(info: dict, key: str) -> object:
    entry = (info.get("extmetadata") or {}).get(key)
    return entry.get("value") if isinstance(entry, dict) else None


def parse_candidates(data: dict) -> list[dict]:
    """Các tệp dùng được (đúng loại ảnh, có thumbnail, giấy phép cho phép) từ phản hồi imageinfo."""
    pages = (data.get("query") or {}).get("pages")
    if not isinstance(pages, list):
        return []
    out = []
    for page in pages:
        infos = page.get("imageinfo") if isinstance(page, dict) else None
        if not infos or not isinstance(infos[0], dict):
            continue
        info = infos[0]
        thumb, license_name = info.get("thumburl"), _meta(info, "LicenseShortName")
        if info.get("mime") not in _IMAGE_MIMES or not isinstance(thumb, str) or not thumb.startswith("https://"):
            continue
        if not license_ok(license_name):
            continue
        out.append({
            "title": str(page.get("title", "")),
            "thumb_url": thumb,
            "page_url": str(info.get("descriptionurl", "")),
            "license": str(license_name).strip()[:40],
            "author": strip_html(_meta(info, "Artist"), 80),
            "text": " ".join([
                str(page.get("title", "")),
                strip_html(_meta(info, "ImageDescription")),
                strip_html(_meta(info, "ObjectName")),
            ]),
            "index": page.get("index", 0),
        })
    out.sort(key=lambda c: c["index"] if isinstance(c["index"], int) else 0)
    return out


def _photo(c: dict, method: str) -> Photo:
    return Photo(c["title"], c["thumb_url"], c["page_url"], c["license"], c["author"], method)


async def _from_commons_tag(get_json: GetJson, value: str) -> Photo | None:
    value = value.strip()
    if len(value) > 255:
        return None
    if value.startswith("File:"):
        params = {**_IMAGEINFO, "titles": value}
    elif value.startswith("Category:"):
        params = {**_IMAGEINFO, "generator": "categorymembers", "gcmtitle": value,
                  "gcmnamespace": "6", "gcmtype": "file", "gcmlimit": str(CATEGORY_MEMBERS)}
    else:
        return None
    candidates = parse_candidates(await get_json(COMMONS_API, params))
    return _photo(candidates[0], "commons_tag") if candidates else None


async def _from_wikidata(get_json: GetJson, qid: str) -> Photo | None:
    if not _QID.match(qid):
        return None
    data = await get_json(WIKIDATA_API, {
        "action": "wbgetclaims", "format": "json", "entity": qid, "property": "P18",
    })
    try:
        filename = data["claims"]["P18"][0]["mainsnak"]["datavalue"]["value"]
    except (KeyError, IndexError, TypeError):
        return None
    if not isinstance(filename, str) or not filename.strip() or len(filename) > 250:
        return None
    candidates = parse_candidates(
        await get_json(COMMONS_API, {**_IMAGEINFO, "titles": f"File:{filename.strip()}"})
    )
    return _photo(candidates[0], "wikidata") if candidates else None


async def _from_geosearch(get_json: GetJson, name: str, lat: float, lon: float) -> Photo | None:
    data = await get_json(COMMONS_API, {
        **_IMAGEINFO,
        "generator": "geosearch", "ggscoord": f"{lat:.6f}|{lon:.6f}", "ggsradius": str(GEO_RADIUS_M),
        "ggsnamespace": "6", "ggslimit": "10", "ggsprimary": "all",
    })
    best, best_score = None, 0.0
    for c in parse_candidates(data):
        score = name_score(name, c["text"])
        if score > best_score:
            best, best_score = c, score
    return _photo(best, "geosearch") if best is not None and best_score >= MIN_NAME_SCORE else None


async def resolve_photo(
    get_json: GetJson,
    *,
    name: str,
    lat: float,
    lon: float,
    wikidata: str | None = None,
    commons: str | None = None,
) -> Photo | None:
    """Ảnh phù hợp nhất cho địa điểm, hoặc None nếu không có ảnh đủ tin cậy. Lỗi mạng được ném ra."""
    if commons:
        photo = await _from_commons_tag(get_json, commons)
        if photo:
            return photo
    if wikidata:
        photo = await _from_wikidata(get_json, wikidata.strip())
        if photo:
            return photo
    return await _from_geosearch(get_json, name, lat, lon)


# ---------------------------------------------------------------- mạng
def user_agent_from_env() -> str:
    ua = os.getenv("WIKIMEDIA_USER_AGENT", "").strip()
    if not ua:
        raise PhotosNotConfigured(
            'Đặt WIKIMEDIA_USER_AGENT, ví dụ "DiagoThesis/1.0 (email-cua-ban@example.com)"'
        )
    return ua


def make_get_json(client: httpx.AsyncClient, user_agent: str) -> GetJson:
    async def get_json(url: str, params: dict) -> dict:
        res = await client.get(url, params=params, headers={"User-Agent": user_agent})
        if res.status_code == 429:
            try:
                retry = float(res.headers.get("Retry-After", ""))
            except ValueError:
                retry = None
            raise RateLimited(retry)
        res.raise_for_status()
        data = res.json()
        if not isinstance(data, dict):
            raise ValueError("phản hồi Wikimedia không phải đối tượng JSON")
        return data

    return get_json