#!/usr/bin/env python3
"""Tải trước địa điểm từ OpenStreetMap (qua Overpass) quanh một vùng, ghi ra assets/places/places_seed.json.

Ứng dụng đọc tệp này lúc cài và dùng làm nguồn địa điểm chính, nên gợi ý AI và bộ lọc bán kính không
còn phụ thuộc vào máy chủ Overpass công cộng (hay quá tải hoặc không kết nối được từ điện thoại).

Chạy trên máy tính, một lần:
    python tools/fetch_places.py --center 10.8535,106.6400 --radius-km 12

Chia vùng thành các ô nhỏ, tải từng ô một cách lịch sự (nghỉ giữa các lần gọi, thử máy chủ khác khi
lỗi), lưu từng ô vào thư mục tạm nên chạy lại sẽ tiếp tục từ chỗ dừng. Không cần cài thêm thư viện.
"""
import argparse
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

DEFAULT_ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
]

# Phải khớp categoryFromTags trong lib/features/places/data/datasources/overpass_data_source.dart.
FOOD = {"restaurant", "fast_food", "bar", "pub", "food_court", "ice_cream"}
LODGING = {"hotel", "hostel", "guest_house", "apartment"}
SIGHT = {"attraction", "museum", "gallery", "viewpoint", "zoo", "theme_park"}
SHOPS = {"mall", "supermarket", "convenience", "department_store", "clothes", "books"}

# Lớp "landmarks": nơi để đặt tên cho điểm dừng (ngân hàng, nhà thờ, trường học...). Ứng dụng không dùng
# chúng để gợi ý đi chơi nên chúng thuộc nhóm "khac".
LANDMARK_AMENITY = {
    "bank", "place_of_worship", "school", "university", "college", "kindergarten", "hospital", "clinic",
    "pharmacy", "fuel", "cinema", "theatre", "library", "internet_cafe", "post_office", "marketplace",
    "community_centre",
}
LANDMARK_LEISURE = {"park", "fitness_centre", "sports_centre", "stadium"}

# Nhóm nào thuộc lớp nào: ghi một lớp thì giữ nguyên các lớp còn lại trong tệp kết quả.
LAYERS = {
    "main": {"an_uong", "ca_phe", "tham_quan", "luu_tru", "mua_sam"},
    "landmarks": {"khac"},
}

# Lớp "links": không thêm loại địa điểm mới mà tải THẺ ảnh của OSM (wikidata, wikimedia_commons) để máy chủ tìm ảnh
# chính xác. Địa điểm đã có thì chỉ được gắn thẻ; địa điểm chưa có chỉ được thêm khi thuộc một nhóm (xem parse_links).
LINKS_LAYER = "links"
HISTORIC_SIGHT = {"monument", "memorial", "castle", "ruins", "archaeological_site", "building"}
TOURISM_SIGHT = {"attraction", "museum", "gallery", "viewpoint"}
_QID = re.compile(r"^Q[0-9]+$")
MAX_COMMONS = 255

MAX_NAME = 120
USER_AGENT = "Diago-places-seed/1.0 (do an chuyen nganh; tai truoc dia diem mot lan)"
EARTH_R = 6371000.0


def category_of(tags, layer="main"):
    if layer == "landmarks":
        if tags.get("amenity") in LANDMARK_AMENITY or tags.get("leisure") in LANDMARK_LEISURE:
            return "khac"
        return None
    amenity, tourism, shop = tags.get("amenity"), tags.get("tourism"), tags.get("shop")
    if amenity == "cafe":
        return "ca_phe"
    if amenity in FOOD:
        return "an_uong"
    if tourism in LODGING:
        return "luu_tru"
    if tourism in SIGHT:
        return "tham_quan"
    if shop in SHOPS:
        return "mua_sam"
    return None


def place_name(tags):
    raw = tags.get("name:vi") or tags.get("name")
    if not isinstance(raw, str):
        return ""
    return raw.strip()[:MAX_NAME]


def parse_elements(data, layer="main"):
    """Từ phản hồi Overpass ra danh sách [id, tên, nhóm, vĩ độ, kinh độ], bỏ phần tử thiếu tên, nhóm hoặc tọa độ.
    Lớp "links" trả thêm phần tử thứ 6 (xem parse_links)."""
    if layer == LINKS_LAYER:
        return parse_links(data)
    elements = data.get("elements") if isinstance(data, dict) else None
    if not isinstance(elements, list):
        raise ValueError('phản hồi Overpass thiếu "elements"')
    out, seen = [], set()
    for e in elements:
        if not isinstance(e, dict) or not isinstance(e.get("tags"), dict):
            continue
        tags = e["tags"]
        name, cat = place_name(tags), category_of(tags, layer)
        if not name or cat is None:
            continue
        center = e.get("center") if isinstance(e.get("center"), dict) else {}
        lat, lon = e.get("lat", center.get("lat")), e.get("lon", center.get("lon"))
        if not isinstance(lat, (int, float)) or not isinstance(lon, (int, float)):
            continue
        pid = f"{e.get('type')}/{e.get('id')}"
        if pid in seen:
            continue
        seen.add(pid)
        out.append([pid, name, cat, round(float(lat), 6), round(float(lon), 6)])
    return out


def link_tags(tags):
    """Thẻ ảnh hợp lệ của một phần tử OSM: {"wd": "Q123", "cm": "File:X.jpg"} (chỉ các khóa hợp lệ), có thể rỗng."""
    out = {}
    wd = tags.get("wikidata")
    if isinstance(wd, str) and _QID.match(wd.strip()):
        out["wd"] = wd.strip()
    cm = tags.get("wikimedia_commons")
    if isinstance(cm, str):
        cm = cm.strip()[:MAX_COMMONS]
        if cm.startswith(("File:", "Category:")):
            out["cm"] = cm
    return out


def link_category(tags):
    """Nhóm của địa điểm trong lớp links: theo lớp main, rồi landmarks; không thuộc thì xét historic/tourism
    (tham_quan); còn lại None (chỉ dùng để gắn thẻ cho địa điểm đã có, không thêm mới)."""
    cat = category_of(tags, "main") or category_of(tags, "landmarks")
    if cat is not None:
        return cat
    if tags.get("historic") in HISTORIC_SIGHT or tags.get("tourism") in TOURISM_SIGHT:
        return "tham_quan"
    return None


def parse_links(data):
    """Từ phản hồi Overpass ra [id, tên, nhóm hoặc None, vĩ độ, kinh độ, {"wd": ..., "cm": ...}].
    Bỏ phần tử thiếu tên, tọa độ hoặc không có thẻ ảnh hợp lệ nào."""
    elements = data.get("elements") if isinstance(data, dict) else None
    if not isinstance(elements, list):
        raise ValueError('phản hồi Overpass thiếu "elements"')
    out, seen = [], set()
    for e in elements:
        if not isinstance(e, dict) or not isinstance(e.get("tags"), dict):
            continue
        tags = e["tags"]
        name, links = place_name(tags), link_tags(tags)
        if not name or not links:
            continue
        center = e.get("center") if isinstance(e.get("center"), dict) else {}
        lat, lon = e.get("lat", center.get("lat")), e.get("lon", center.get("lon"))
        if not isinstance(lat, (int, float)) or not isinstance(lon, (int, float)):
            continue
        pid = f"{e.get('type')}/{e.get('id')}"
        if pid in seen:
            continue
        seen.add(pid)
        out.append([pid, name, link_category(tags), round(float(lat), 6), round(float(lon), 6), links])
    return out


def tile_query(s, w, n, e, layer="main"):
    box = f"({s:.5f},{w:.5f},{n:.5f},{e:.5f})"
    if layer == LINKS_LAYER:
        # Loại ranh giới hành chính: rất nặng và không cần.
        return (
            "[out:json][timeout:90];\n(\n"
            f'  nwr["wikidata"]["name"][!"boundary"][!"admin_level"]{box};\n'
            f'  nwr["wikimedia_commons"]["name"][!"boundary"][!"admin_level"]{box};\n'
            ");\nout center;"
        )
    if layer == "landmarks":
        return (
            "[out:json][timeout:90];\n(\n"
            f'  nwr["amenity"~"^({"|".join(sorted(LANDMARK_AMENITY))})$"]["name"]{box};\n'
            f'  nwr["leisure"~"^({"|".join(sorted(LANDMARK_LEISURE))})$"]["name"]{box};\n'
            ");\nout center;"
        )
    return (
        "[out:json][timeout:90];\n(\n"
        f'  nwr["amenity"~"^(restaurant|cafe|fast_food|bar|pub|food_court|ice_cream)$"]["name"]{box};\n'
        f'  nwr["tourism"~"^(attraction|museum|gallery|viewpoint|zoo|theme_park|hotel|hostel|guest_house|apartment)$"]["name"]{box};\n'
        f'  nwr["shop"~"^(mall|supermarket|convenience|department_store|clothes|books)$"]["name"]{box};\n'
        ");\nout center;"
    )


def haversine_m(lat1, lon1, lat2, lon2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    a = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(math.radians(lon2 - lon1) / 2) ** 2
    return 2 * EARTH_R * math.asin(math.sqrt(a))


def tiles_in_circle(center, radius_m, tile_deg):
    """Các ô vuông (nam, tây, bắc, đông) giao với hình tròn, lưới căn theo bội số của tile_deg."""
    lat0, lon0 = center
    dlat = radius_m / 111320.0
    dlon = radius_m / (111320.0 * math.cos(math.radians(lat0)))
    i0, i1 = math.floor((lat0 - dlat) / tile_deg), math.floor((lat0 + dlat) / tile_deg)
    j0, j1 = math.floor((lon0 - dlon) / tile_deg), math.floor((lon0 + dlon) / tile_deg)
    tiles = []
    for i in range(i0, i1 + 1):
        for j in range(j0, j1 + 1):
            s, n = i * tile_deg, (i + 1) * tile_deg
            w, e = j * tile_deg, (j + 1) * tile_deg
            nearest_lat = min(max(lat0, s), n)
            nearest_lon = min(max(lon0, w), e)
            if haversine_m(lat0, lon0, nearest_lat, nearest_lon) <= radius_m:
                tiles.append((s, w, n, e))
    return tiles


def post_overpass(endpoint, query, timeout):
    body = urllib.parse.urlencode({"data": query}).encode("utf-8")
    req = urllib.request.Request(endpoint, data=body, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as res:
        return json.loads(res.read().decode("utf-8"))


class EndpointPool:
    """Danh sách máy chủ Overpass. Máy chủ liên tục không kết nối được thì bị bỏ qua trong phần còn lại của lần chạy,
    để không phải chờ hết thời gian ở mỗi ô."""

    def __init__(self, endpoints, max_failures=2):
        self.endpoints = list(endpoints)
        self.max_failures = max_failures
        self.failures = {e: 0 for e in self.endpoints}

    def active(self):
        return [e for e in self.endpoints if self.failures[e] < self.max_failures]

    def network_failure(self, endpoint):
        self.failures[endpoint] += 1

    def success(self, endpoint):
        self.failures[endpoint] = 0


class TileFailed(RuntimeError):
    """Không tải được một ô. split_ok = True khi máy chủ có phản hồi nhưng quá tải (5xx, 429, quá thời gian
    chờ đọc): chia nhỏ ô thường giúp ích. False khi là lỗi kết nối: chia nhỏ cũng vô ích."""

    def __init__(self, message, split_ok):
        super().__init__(message)
        self.split_ok = split_ok


OVERLOAD_CODES = (429, 502, 503, 504)


def fetch_tile(pool, query, timeout, retries, post=post_overpass, sleep=time.sleep, log=print, layer="main"):
    """Thử lần lượt các máy chủ còn dùng được, mỗi máy chủ tối đa `retries` lần, nghỉ dài dần giữa các lần."""
    last, split_ok = None, False
    for endpoint in pool.active():
        per_try = timeout if endpoint == pool.endpoints[0] else min(timeout, 40)
        for attempt in range(retries):
            host = endpoint.split("/")[2]
            try:
                data = post(endpoint, query, per_try)
                if isinstance(data, dict) and isinstance(data.get("remark"), str) and "runtime error" in data["remark"].lower():
                    raise RuntimeError(data["remark"])
                places = parse_elements(data, layer)
                pool.success(endpoint)
                return places
            except urllib.error.HTTPError as exc:
                # Máy chủ có phản hồi. 5xx và 429 là quá tải; mã khác (ví dụ 400) thì thử lại cũng vô ích.
                last = exc
                log(f"    lỗi ({host}, lần {attempt + 1}/{retries}): HTTP {exc.code}")
                if exc.code not in OVERLOAD_CODES:
                    break
                split_ok = True
                sleep(min(8 * (attempt + 1), 30))
            except TimeoutError as exc:
                # Hết thời gian chờ ĐỌC: máy chủ nhận yêu cầu nhưng trả lời quá chậm (truy vấn nặng).
                last = exc
                split_ok = True
                log(f"    lỗi ({host}, lần {attempt + 1}/{retries}): quá thời gian chờ phản hồi")
                sleep(min(5 * (attempt + 1), 20))
            except (urllib.error.URLError, OSError) as exc:
                # Không kết nối được (kể cả hết thời gian khi kết nối).
                last = exc
                pool.network_failure(endpoint)
                log(f"    lỗi ({host}, lần {attempt + 1}/{retries}): không kết nối được ({exc})")
                if endpoint not in pool.active():
                    log(f"    bỏ qua {host} trong phần còn lại của lần chạy")
                    break
                sleep(min(5 * (attempt + 1), 20))
            except (ValueError, RuntimeError) as exc:
                last = exc
                split_ok = True  # truy vấn chạy quá lâu trên máy chủ hoặc phản hồi hỏng: chia nhỏ ô
                log(f"    lỗi ({host}, lần {attempt + 1}/{retries}): {exc}")
                sleep(min(5 * (attempt + 1), 20))
    raise TileFailed(f"Mọi máy chủ đều lỗi: {last}", split_ok)


def split_tile(tile):
    s, w, n, e = tile
    ms, mw = (s + n) / 2, (w + e) / 2
    return [(s, w, ms, mw), (s, mw, ms, e), (ms, w, n, mw), (ms, mw, n, e)]


def tile_cache_path(cache_dir, tile):
    s, w, n, e = tile
    return os.path.join(cache_dir, f"{s:.5f}_{w:.5f}_{n - s:.5f}.json")


def fetch_tile_adaptive(tile, pool, cache_dir, timeout, retries, pause, max_depth, depth=0,
                        post=post_overpass, sleep=time.sleep, log=print, layer="main"):
    """Tải một ô; nếu máy chủ quá tải thì chia làm 4 ô nhỏ hơn rồi tải từng ô (tối đa max_depth lần chia).
    Trả về (danh sách địa điểm, danh sách ô cuối cùng vẫn không tải được). Kết quả từng ô được lưu để chạy lại thì tiếp tục."""
    path = tile_cache_path(cache_dir, tile)
    split_marker = False
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            cached = json.load(f)
        if isinstance(cached, list):
            return cached, []
        split_marker = True  # lần trước ô này đã phải chia nhỏ: đi thẳng xuống các ô con

    if not split_marker:
        try:
            got = fetch_tile(pool, tile_query(*tile, layer=layer), timeout, retries, post=post, sleep=sleep,
                             log=log, layer=layer)
        except TileFailed as exc:
            if not exc.split_ok or depth >= max_depth:
                return [], [tile]
            log(f"    chia ô {tile[0]:.4f},{tile[1]:.4f} thành 4 ô nhỏ hơn (mức {depth + 1}/{max_depth})")
            with open(path, "w", encoding="utf-8") as f:
                json.dump({"split": True}, f)
            split_marker = True
        else:
            with open(path, "w", encoding="utf-8") as f:
                json.dump(got, f, ensure_ascii=False)
            sleep(pause)
            return got, []

    places, failed = [], []
    for sub in split_tile(tile):
        got, bad = fetch_tile_adaptive(sub, pool, cache_dir, timeout, retries, pause, max_depth,
                                       depth + 1, post=post, sleep=sleep, log=log, layer=layer)
        places.extend(got)
        failed.extend(bad)
    return places, failed


def round_center(center):
    return round(center[0], 2), round(center[1], 2)


def build_seed(center, radius_km, tile_deg, endpoints, cache_dir, timeout=100, retries=2,
               pause=2.0, max_depth=3, post=post_overpass, sleep=time.sleep, log=print, now=time.time,
               layer="main"):
    tiles = tiles_in_circle(center, radius_km * 1000.0, tile_deg)
    log(f"{len(tiles)} ô, mỗi ô {tile_deg}° (~{tile_deg * 111:.1f} km); ô nặng sẽ tự chia nhỏ")
    os.makedirs(cache_dir, exist_ok=True)
    pool = EndpointPool(endpoints)
    places, failed = {}, []
    for k, tile in enumerate(tiles, 1):
        got, bad = fetch_tile_adaptive(tile, pool, cache_dir, timeout, retries, pause, max_depth,
                                       post=post, sleep=sleep, log=log, layer=layer)
        status = f"{len(got)} địa điểm" + (f", {len(bad)} ô con CHƯA TẢI ĐƯỢC" if bad else "")
        log(f"[{k}/{len(tiles)}] {tile[0]:.3f},{tile[1]:.3f}: {status}")
        failed.extend(bad)
        for p in got:
            places.setdefault(p[0], p)
        if not pool.active():
            log("Không còn máy chủ nào kết nối được; dừng. Kiểm tra mạng rồi chạy lại để tiếp tục.")
            failed.extend(t for t in tiles[k:])
            break

    # Ghi tâm làm tròn tới 0,01° (~1 km) để tệp không lộ vị trí chính xác; thu nhỏ bán kính tương ứng
    # để vùng ghi trong tệp luôn nằm trọn trong vùng đã tải.
    rc = round_center(center)
    shift = haversine_m(center[0], center[1], rc[0], rc[1])
    seed = {
        "v": int(now()),
        "center": [rc[0], rc[1]],
        "radius_m": max(0, int(radius_km * 1000 - shift)),
        "places": sorted(places.values(), key=lambda p: p[0]),
    }
    return seed, failed


# Một địa điểm vừa thuộc lớp "main" vừa thuộc lớp "landmarks" (ví dụ nhà thờ gắn thêm tourism=attraction) giữ nhóm
# của lớp "main" để vẫn được gợi ý đi chơi. Số nhỏ hơn = ưu tiên hơn.
PRIORITY = {"main": 0, "landmarks": 1}


def layer_of(category):
    for name, cats in LAYERS.items():
        if category in cats:
            return name
    return None


def check_same_area(existing, seed):
    """Hai lần chạy phải dùng cùng --center và --radius-km, vì tệp chỉ có một vùng phủ."""
    if existing.get("center") != seed["center"] or existing.get("radius_m") != seed["radius_m"]:
        raise ValueError(
            "Tệp đã có được tải với vùng khác (tâm %s, bán kính %s m) so với lần này (tâm %s, bán kính %s m). "
            "Hãy dùng đúng --center và --radius-km như lần trước, hoặc xóa tệp cũ để tải lại từ đầu."
            % (existing.get("center"), existing.get("radius_m"), seed["center"], seed["radius_m"])
        )


def tags_of(place):
    """Phần tử thứ 6 (thẻ ảnh) của một địa điểm trong tệp, hoặc {} nếu không có."""
    return place[5] if len(place) > 5 and isinstance(place[5], dict) else {}


def merge_layers(existing, seed, layer):
    """Ghép kết quả của `layer` vào tệp đã có: giữ nguyên địa điểm của các lớp khác, thay địa điểm của lớp này.
    Thẻ ảnh (phần tử thứ 6) đã gắn từ lớp links được giữ lại khi địa điểm bị thay."""
    if not existing:
        return seed
    check_same_area(existing, seed)
    mine = LAYERS[layer]
    old_places = [p for p in existing.get("places", []) if isinstance(p, list) and len(p) >= 5]
    kept = [p for p in old_places if p[2] not in mine]
    byid = {p[0]: p for p in kept}
    for p in seed["places"]:
        old = byid.get(p[0])
        if old is None or PRIORITY[layer] <= PRIORITY.get(layer_of(old[2]), 0):
            byid[p[0]] = p
    saved = {p[0]: tags_of(p) for p in old_places if tags_of(p)}
    for pid, p in list(byid.items()):
        if pid in saved and not tags_of(p):
            byid[pid] = [*p[:5], saved[pid]]
    return {**seed, "places": sorted(byid.values(), key=lambda p: p[0])}


def merge_links(existing, links_seed):
    """Ghép kết quả lớp links vào tệp đã có:
    - id đã có: chỉ gắn/gộp thẻ ảnh (phần tử thứ 6), KHÔNG đổi tên, nhóm, tọa độ;
    - id chưa có và có nhóm: thêm mới (kèm thẻ);
    - id chưa có và nhóm None: bỏ.
    Hai lần chạy phải dùng cùng --center và --radius-km."""
    if not existing:
        return {**links_seed, "places": sorted((p for p in links_seed["places"] if p[2] is not None), key=lambda p: p[0])}
    check_same_area(existing, links_seed)
    byid = {p[0]: p for p in existing.get("places", []) if isinstance(p, list) and len(p) >= 5}
    for p in links_seed["places"]:
        old = byid.get(p[0])
        if old is not None:
            byid[p[0]] = [*old[:5], {**tags_of(old), **p[5]}]
        elif p[2] is not None:
            byid[p[0]] = p
    return {**links_seed, "places": sorted(byid.values(), key=lambda p: p[0])}


def count_links(seed):
    """(số địa điểm có wd, có cm) trong tệp kết quả."""
    return (sum(1 for p in seed["places"] if "wd" in tags_of(p)),
            sum(1 for p in seed["places"] if "cm" in tags_of(p)))


def main(argv=None):
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--center", default="10.7769,106.7009", help="vĩ độ,kinh độ (mặc định: trung tâm TP.HCM)")
    ap.add_argument("--radius-km", type=float, default=10.0)
    ap.add_argument("--tile-deg", type=float, default=0.03, help="cạnh mỗi ô (độ); nhỏ hơn = nhẹ hơn cho máy chủ")
    ap.add_argument("--endpoints", default=",".join(DEFAULT_ENDPOINTS), help="các máy chủ Overpass, cách nhau bằng dấu phẩy")
    ap.add_argument("--out", default=os.path.join(root, "assets", "places", "places_seed.json"))
    ap.add_argument("--layer", choices=sorted(LAYERS) + [LINKS_LAYER], default="main",
                    help="main: quán ăn, cà phê, tham quan, lưu trú, mua sắm. landmarks: ngân hàng, nhà thờ, trường học... "
                         "(để đặt tên điểm dừng). links: thẻ wikidata/wikimedia_commons để tìm ảnh chính xác "
                         "(gắn vào địa điểm đã có, thêm địa điểm tham quan mới). Chạy lớp nào cũng giữ nguyên các lớp khác.")
    ap.add_argument("--cache", default=None, help="thư mục lưu tạm (mặc định riêng cho từng lớp)")
    ap.add_argument("--pause", type=float, default=2.0, help="giây nghỉ giữa hai lần gọi")
    ap.add_argument("--split-depth", type=int, default=3, help="số lần tối đa chia nhỏ một ô khi máy chủ quá tải")
    args = ap.parse_args(argv)

    try:
        lat, lon = (float(x) for x in args.center.split(","))
    except ValueError:
        sys.exit('--center phải có dạng "vĩ độ,kinh độ", ví dụ 10.7769,106.7009')
    endpoints = [u.strip() for u in args.endpoints.split(",") if u.strip()]
    cache = args.cache or os.path.join(here, ".places_cache" if args.layer == "main" else f".places_cache_{args.layer}")

    try:
        seed, failed = build_seed((lat, lon), args.radius_km, args.tile_deg, endpoints, cache,
                                  pause=args.pause, max_depth=args.split_depth, layer=args.layer)
    except KeyboardInterrupt:
        sys.exit("\nĐã dừng. Các ô đã tải xong được lưu lại; chạy lại đúng lệnh này để tiếp tục.")
    if not seed["places"]:
        sys.exit("Không tải được địa điểm nào. Kiểm tra mạng của máy tính (thử mở https://overpass-api.de/api/status).")
    if failed:
        print(f"\nCẢNH BÁO: {len(failed)} ô chưa tải được. Chạy lại cùng lệnh sau ít phút để tải nốt các ô này.")

    existing = None
    if os.path.exists(args.out):
        try:
            with open(args.out, encoding="utf-8") as f:
                existing = json.load(f)
        except (OSError, ValueError):
            existing = None
    try:
        seed = merge_links(existing, seed) if args.layer == LINKS_LAYER else merge_layers(existing, seed, args.layer)
    except ValueError as exc:
        sys.exit(f"\n{exc}")

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(seed, f, ensure_ascii=False, separators=(",", ":"))
    by_cat = {}
    for p in seed["places"]:
        by_cat[p[2]] = by_cat.get(p[2], 0) + 1
    print(f"\nĐã ghi {len(seed['places'])} địa điểm vào {args.out} ({os.path.getsize(args.out) / 1e6:.2f} MB)")
    print("Theo nhóm:", by_cat)
    if args.layer == LINKS_LAYER:
        n_wd, n_cm = count_links(seed)
        before = len(existing["places"]) if isinstance(existing, dict) and isinstance(existing.get("places"), list) else 0
        print(f"Thẻ ảnh: {n_wd} địa điểm có wikidata (wd), {n_cm} có wikimedia_commons (cm); "
              f"thêm mới {len(seed['places']) - before} địa điểm")
    if failed:
        sys.exit(2)


if __name__ == "__main__":
    main()