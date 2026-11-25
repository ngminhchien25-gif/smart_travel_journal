import json, os, tempfile, unittest, urllib.error
import fetch_places as fp


def el(t, i, tags, lat=10.0, lon=106.0, center=False):
    e = {"type": t, "id": i, "tags": tags}
    if center:
        e["center"] = {"lat": lat, "lon": lon}
    else:
        e["lat"], e["lon"] = lat, lon
    return e


class Parse(unittest.TestCase):
    def test_categories_follow_the_dart_rules(self):
        data = {"elements": [
            el("node", 1, {"amenity": "cafe", "name": "A"}),
            el("node", 2, {"amenity": "restaurant", "name": "B"}),
            el("node", 3, {"tourism": "hotel", "name": "C"}),
            el("node", 4, {"tourism": "museum", "name": "D"}),
            el("node", 5, {"shop": "mall", "name": "E"}),
        ]}
        self.assertEqual([p[2] for p in fp.parse_elements(data)], ["ca_phe", "an_uong", "luu_tru", "tham_quan", "mua_sam"])

    def test_skips_unnamed_unknown_and_without_coordinates(self):
        data = {"elements": [
            el("node", 1, {"amenity": "cafe"}),
            el("node", 2, {"amenity": "bank", "name": "X"}),
            {"type": "node", "id": 3, "tags": {"amenity": "cafe", "name": "Y"}},
            el("node", 4, {"amenity": "cafe", "name": "   "}),
            el("node", 5, {"amenity": "cafe", "name": "OK"}),
        ]}
        self.assertEqual([p[1] for p in fp.parse_elements(data)], ["OK"])

    def test_way_uses_center_and_vietnamese_name_wins(self):
        data = {"elements": [el("way", 9, {"amenity": "cafe", "name": "Cafe", "name:vi": " Cà phê "}, 10.5, 106.5, center=True)]}
        p = fp.parse_elements(data)[0]
        self.assertEqual((p[0], p[1], p[3], p[4]), ("way/9", "Cà phê", 10.5, 106.5))

    def test_dedupes_and_truncates(self):
        data = {"elements": [el("node", 1, {"amenity": "cafe", "name": "x" * 300}), el("node", 1, {"amenity": "cafe", "name": "dup"})]}
        out = fp.parse_elements(data)
        self.assertEqual(len(out), 1)
        self.assertEqual(len(out[0][1]), 120)

    def test_missing_elements_raises(self):
        with self.assertRaises(ValueError):
            fp.parse_elements({"remark": "x"})


class Landmarks(unittest.TestCase):
    def test_landmarks_layer_maps_to_khac_and_ignores_the_main_categories(self):
        data = {"elements": [
            el("node", 1, {"amenity": "bank", "name": "Sacombank"}),
            el("node", 2, {"amenity": "place_of_worship", "name": "Nhà thờ"}),
            el("node", 3, {"leisure": "park", "name": "Công viên"}),
            el("node", 4, {"amenity": "cafe", "name": "Cà phê"}),
        ]}
        self.assertEqual([(p[1], p[2]) for p in fp.parse_elements(data, "landmarks")],
                         [("Sacombank", "khac"), ("Nhà thờ", "khac"), ("Công viên", "khac")])
        self.assertEqual([p[1] for p in fp.parse_elements(data, "main")], ["Cà phê"])

    def test_query_for_each_layer_asks_for_its_own_tags(self):
        q = fp.tile_query(10.0, 106.0, 10.03, 106.03, layer="landmarks")
        self.assertIn("place_of_worship", q)
        self.assertIn("bank", q)
        self.assertNotIn("restaurant", q)
        self.assertIn("restaurant", fp.tile_query(10.0, 106.0, 10.03, 106.03))
        self.assertNotIn("place_of_worship", fp.tile_query(10.0, 106.0, 10.03, 106.03))

    def test_layers_do_not_overlap(self):
        self.assertFalse(fp.LAYERS["main"] & fp.LAYERS["landmarks"])


class Merge(unittest.TestCase):
    HEAD = {"v": 1, "center": [10.85, 106.64], "radius_m": 9000}

    def seed(self, places, v=2):
        return {**self.HEAD, "v": v, "places": places}

    def test_without_existing_file_returns_the_new_seed(self):
        s = self.seed([["node/1", "A", "khac", 10.0, 106.0]])
        self.assertEqual(fp.merge_layers(None, s, "landmarks"), s)

    def test_running_one_layer_keeps_the_other_layer(self):
        existing = {**self.HEAD, "places": [["node/1", "Cà phê", "ca_phe", 10.0, 106.0], ["node/2", "Cũ", "khac", 10.0, 106.0]]}
        new = self.seed([["node/3", "Sacombank", "khac", 10.0, 106.0]])
        merged = fp.merge_layers(existing, new, "landmarks")
        self.assertEqual([p[0] for p in merged["places"]], ["node/1", "node/3"])  # lớp main giữ, lớp landmarks được thay
        self.assertEqual(merged["v"], 2)

    def test_landmarks_run_does_not_turn_a_main_place_into_khac(self):
        existing = {**self.HEAD, "places": [["way/9", "Nhà thờ", "tham_quan", 10.0, 106.0]]}
        new = self.seed([["way/9", "Nhà thờ", "khac", 10.0, 106.0], ["node/3", "Sacombank", "khac", 10.0, 106.0]])
        merged = fp.merge_layers(existing, new, "landmarks")
        self.assertEqual({p[0]: p[2] for p in merged["places"]}, {"way/9": "tham_quan", "node/3": "khac"})

    def test_main_run_restores_the_main_category_of_a_shared_place(self):
        existing = {**self.HEAD, "places": [["way/9", "Nhà thờ", "khac", 10.0, 106.0]]}  # lỗi của bản script cũ
        new = self.seed([["way/9", "Nhà thờ", "tham_quan", 10.0, 106.0]])
        merged = fp.merge_layers(existing, new, "main")
        self.assertEqual([p[2] for p in merged["places"]], ["tham_quan"])

    def test_header_mismatch_is_rejected(self):
        existing = {"v": 1, "center": [10.77, 106.7], "radius_m": 9000, "places": []}
        with self.assertRaises(ValueError):
            fp.merge_layers(existing, self.seed([]), "landmarks")


class Tiles(unittest.TestCase):
    def test_tiles_cover_the_circle_and_exclude_far_corners(self):
        c, r = (10.78, 106.7), 10000
        tiles = fp.tiles_in_circle(c, r, 0.03)
        self.assertTrue(any(s <= c[0] <= n and w <= c[1] <= e for s, w, n, e in tiles))
        for s, w, n, e in tiles:
            nl, no = min(max(c[0], s), n), min(max(c[1], w), e)
            self.assertLessEqual(fp.haversine_m(c[0], c[1], nl, no), r)
        # điểm bất kỳ trong vòng tròn phải thuộc một ô
        import random
        random.seed(1)
        for _ in range(500):
            dlat, dlon = random.uniform(-1, 1) * 0.08, random.uniform(-1, 1) * 0.08
            p = (c[0] + dlat, c[1] + dlon)
            if fp.haversine_m(c[0], c[1], p[0], p[1]) <= r:
                self.assertTrue(any(s <= p[0] < n and w <= p[1] < e for s, w, n, e in tiles))

    def test_bigger_radius_means_more_tiles(self):
        self.assertGreater(len(fp.tiles_in_circle((10.78, 106.7), 20000, 0.03)), len(fp.tiles_in_circle((10.78, 106.7), 5000, 0.03)))


import re

BBOX = re.compile(r"\((-?\d+\.\d+),(-?\d+\.\d+),(-?\d+\.\d+),(-?\d+\.\d+)\)")


def bbox_of(q):
    s, w, n, e = (float(x) for x in BBOX.search(q).groups())
    return s, w, n, e


def http(code):
    return urllib.error.HTTPError("https://x/y", code, "err", {}, None)


QUIET = dict(sleep=lambda s: None, log=lambda *a: None)


class Fetch(unittest.TestCase):
    def test_falls_back_to_next_endpoint_on_connection_failure(self):
        calls = []

        def post(endpoint, q, t):
            calls.append(endpoint)
            if endpoint == "https://a/x":
                raise urllib.error.URLError("down")
            return {"elements": [el("node", 1, {"amenity": "cafe", "name": "A"})]}

        pool = fp.EndpointPool(["https://a/x", "https://b/x"])
        got = fp.fetch_tile(pool, "q", 5, 2, post=post, **QUIET)
        self.assertEqual(len(got), 1)
        self.assertEqual(calls, ["https://a/x", "https://a/x", "https://b/x"])

    def test_dead_endpoint_is_skipped_from_then_on(self):
        calls = []

        def post(endpoint, q, t):
            calls.append(endpoint)
            if endpoint == "https://dead/x":
                raise urllib.error.URLError("timed out")
            return {"elements": []}

        pool = fp.EndpointPool(["https://dead/x", "https://ok/x"])
        fp.fetch_tile(pool, "q", 5, 2, post=post, **QUIET)
        calls.clear()
        fp.fetch_tile(pool, "q", 5, 2, post=post, **QUIET)
        self.assertEqual(calls, ["https://ok/x"])  # không chờ lại máy chủ đã hỏng
        self.assertEqual(pool.active(), ["https://ok/x"])

    def test_overload_is_retried_and_allows_splitting(self):
        def post(e, q, t):
            raise http(502)

        with self.assertRaises(fp.TileFailed) as cm:
            fp.fetch_tile(fp.EndpointPool(["https://a/x"]), "q", 5, 2, post=post, **QUIET)
        self.assertTrue(cm.exception.split_ok)

    def test_overload_does_not_disable_the_primary_endpoint(self):
        pool = fp.EndpointPool(["https://a/x"])

        def post(e, q, t):
            raise http(502)

        for _ in range(3):
            with self.assertRaises(fp.TileFailed):
                fp.fetch_tile(pool, "q", 5, 2, post=post, **QUIET)
        self.assertEqual(pool.active(), ["https://a/x"])

    def test_read_timeout_allows_splitting(self):
        def post(e, q, t):
            raise TimeoutError("read timed out")

        with self.assertRaises(fp.TileFailed) as cm:
            fp.fetch_tile(fp.EndpointPool(["https://a/x"]), "q", 5, 1, post=post, **QUIET)
        self.assertTrue(cm.exception.split_ok)

    def test_pure_connection_failure_does_not_allow_splitting(self):
        def post(e, q, t):
            raise urllib.error.URLError("unreachable")

        with self.assertRaises(fp.TileFailed) as cm:
            fp.fetch_tile(fp.EndpointPool(["https://a/x"]), "q", 5, 2, post=post, **QUIET)
        self.assertFalse(cm.exception.split_ok)

    def test_bad_request_is_not_retried(self):
        calls = []

        def post(e, q, t):
            calls.append(1)
            raise http(400)

        with self.assertRaises(fp.TileFailed):
            fp.fetch_tile(fp.EndpointPool(["https://a/x"]), "q", 5, 3, post=post, **QUIET)
        self.assertEqual(len(calls), 1)

    def test_runtime_error_remark_counts_as_failure_and_allows_splitting(self):
        def post(e, q, t):
            return {"elements": [], "remark": "runtime error: Query timed out"}

        with self.assertRaises(fp.TileFailed) as cm:
            fp.fetch_tile(fp.EndpointPool(["https://a/x"]), "q", 5, 1, post=post, **QUIET)
        self.assertTrue(cm.exception.split_ok)


class Adaptive(unittest.TestCase):
    TILE = (10.74, 106.65, 10.77, 106.68)

    def run_tile(self, post, cache, max_depth=3, endpoints=("https://a/x",)):
        return fp.fetch_tile_adaptive(self.TILE, fp.EndpointPool(list(endpoints)), cache, 5, 1, 0,
                                      max_depth, post=post, **QUIET)

    def heavy_server(self, calls):
        """Ô lớn (cạnh >= 0,02°) thì quá tải; ô nhỏ hơn thì trả về một địa điểm ở tâm ô."""
        def post(endpoint, q, t):
            s, w, n, e = bbox_of(q)
            calls.append(round(n - s, 4))
            if n - s > 0.02:
                raise http(502)
            return {"elements": [el("node", int(s * 1e5 + w * 1e3), {"amenity": "cafe", "name": f"P{s:.4f}"}, (s + n) / 2, (w + e) / 2)]}
        return post

    def test_heavy_tile_is_split_and_results_are_merged(self):
        calls = []
        with tempfile.TemporaryDirectory() as d:
            places, failed = self.run_tile(self.heavy_server(calls), d)
        self.assertEqual(failed, [])
        self.assertEqual(len(places), 4)           # 4 ô con, mỗi ô 1 địa điểm
        self.assertEqual(calls, [0.03] + [0.015] * 4)

    def test_rerun_resumes_from_split_marker_without_asking_the_big_tile_again(self):
        calls = []
        with tempfile.TemporaryDirectory() as d:
            self.run_tile(self.heavy_server(calls), d)
            calls.clear()
            places, failed = self.run_tile(self.heavy_server(calls), d)
        self.assertEqual((len(places), failed), (4, []))
        self.assertEqual(calls, [])                # tất cả đã có trong bộ nhớ tạm

    def test_rerun_retries_only_the_failed_sub_tiles(self):
        bad_once = {"fail": True}
        calls = []

        def post(endpoint, q, t):
            s, w, n, e = bbox_of(q)
            calls.append((round(s, 4), round(w, 4), round(n - s, 4)))
            if n - s > 0.02:
                raise http(502)
            if bad_once["fail"] and (round(s, 4), round(w, 4)) == (10.755, 106.665):
                raise http(502)
            return {"elements": [el("node", int(s * 1e5 + w * 1e3), {"amenity": "cafe", "name": "x"}, (s + n) / 2, (w + e) / 2)]}

        with tempfile.TemporaryDirectory() as d:
            _, failed = self.run_tile(post, d, max_depth=1)
            self.assertEqual(len(failed), 1)
            bad_once["fail"] = False
            calls.clear()
            places, failed = self.run_tile(post, d, max_depth=1)
        self.assertEqual(failed, [])
        self.assertEqual(len(places), 4)
        self.assertEqual(len(calls), 1)            # chỉ ô con lỗi được tải lại

    def test_gives_up_after_max_depth_and_reports_the_leaf_tiles(self):
        def post(e, q, t):
            raise http(502)

        with tempfile.TemporaryDirectory() as d:
            places, failed = self.run_tile(post, d, max_depth=1)
        self.assertEqual(places, [])
        self.assertEqual(len(failed), 4)

    def test_connection_failure_does_not_trigger_splitting(self):
        calls = []

        def post(e, q, t):
            calls.append(1)
            raise urllib.error.URLError("unreachable")

        with tempfile.TemporaryDirectory() as d:
            places, failed = self.run_tile(post, d)
        self.assertEqual((places, failed), ([], [self.TILE]))
        self.assertLessEqual(len(calls), 2)        # không đẻ ra hàng chục yêu cầu vô ích


class Build(unittest.TestCase):
    def run_build(self, post, cache, **kw):
        return fp.build_seed((10.8535, 106.6400), 4, 0.03, ["https://a/x"], cache, post=post,
                             now=lambda: 1234567, pause=0, retries=1, **QUIET, **kw)

    def test_header_rounds_center_and_shrinks_radius(self):
        with tempfile.TemporaryDirectory() as d:
            seed, failed = self.run_build(lambda e, q, t: {"elements": [el("node", 1, {"amenity": "cafe", "name": "A"})]}, d)
        self.assertEqual(seed["center"], [10.85, 106.64])
        shift = fp.haversine_m(10.8535, 106.64, 10.85, 106.64)
        self.assertEqual(seed["radius_m"], int(4000 - shift))
        self.assertLess(seed["radius_m"], 4000)
        self.assertEqual((seed["v"], failed), (1234567, []))
        self.assertEqual([p[0] for p in seed["places"]], ["node/1"])  # trùng giữa các ô được gộp

    def test_resume_does_not_download_cached_tiles_again(self):
        with tempfile.TemporaryDirectory() as d:
            n = []
            post = lambda e, q, t: (n.append(1), {"elements": []})[1]
            self.run_build(post, d)
            first = len(n)
            self.run_build(post, d)
            self.assertEqual(len(n), first)

    def test_stops_early_when_no_endpoint_is_reachable(self):
        calls = []

        def post(e, q, t):
            calls.append(1)
            raise urllib.error.URLError("down")

        with tempfile.TemporaryDirectory() as d:
            seed, failed = fp.build_seed((10.8535, 106.64), 4, 0.03, ["https://a/x"], d, post=post,
                                         pause=0, retries=2, **QUIET)
            self.assertEqual(os.listdir(d), [])
        self.assertEqual(seed["places"], [])
        self.assertTrue(failed)
        self.assertEqual(len(calls), 2)            # hai lần thử ở ô đầu tiên rồi dừng, không thử từng ô một

    def test_output_is_valid_json_with_the_columns_the_app_reads(self):
        with tempfile.TemporaryDirectory() as d:
            seed, _ = self.run_build(lambda e, q, t: {"elements": [el("node", 7, {"amenity": "cafe", "name": "Cà phê"})]}, d)
        text = json.dumps(seed, separators=(",", ":"), ensure_ascii=False)
        self.assertTrue(text.startswith('{"v":'))
        self.assertEqual(json.loads(text)["places"][0], ["node/7", "Cà phê", "ca_phe", 10.0, 106.0])


class Links(unittest.TestCase):
    HEAD = {"center": [10.85, 106.64], "radius_m": 9000}

    def seed(self, places, v=3):
        return {**self.HEAD, "v": v, "places": places}

    def test_query_asks_for_photo_tags_and_excludes_boundaries(self):
        q = fp.tile_query(10.0, 106.0, 10.03, 106.03, layer="links")
        self.assertIn('["wikidata"]["name"]', q)
        self.assertIn('["wikimedia_commons"]["name"]', q)
        self.assertEqual(q.count('[!"boundary"][!"admin_level"]'), 2)
        self.assertIn("out center;", q)
        self.assertNotIn("restaurant", q)

    def test_parse_links_keeps_only_valid_tags(self):
        data = {"elements": [
            el("node", 1, {"name": "A", "amenity": "cafe", "wikidata": "Q123", "wikimedia_commons": "File:A.jpg"}),
            el("node", 2, {"name": "B", "amenity": "cafe", "wikidata": "Q9; DROP", "wikimedia_commons": "http://x"}),
            el("node", 3, {"name": "C", "amenity": "cafe", "wikidata": "q5", "wikimedia_commons": "Category:C photos"}),
            el("node", 4, {"name": "D", "amenity": "cafe", "wikidata": " Q77 "}),
            el("node", 5, {"name": "E", "amenity": "cafe"}),
        ]}
        got = {p[0]: p[5] for p in fp.parse_links(data)}
        self.assertEqual(got, {"node/1": {"wd": "Q123", "cm": "File:A.jpg"},
                               "node/3": {"cm": "Category:C photos"},
                               "node/4": {"wd": "Q77"}})

    def test_parse_links_skips_unnamed_without_coordinates_and_duplicates(self):
        data = {"elements": [
            el("node", 1, {"wikidata": "Q1"}),
            {"type": "node", "id": 2, "tags": {"name": "X", "wikidata": "Q2"}},
            el("node", 3, {"name": "Y", "wikidata": "Q3"}),
            el("node", 3, {"name": "Y2", "wikidata": "Q3"}),
            el("way", 4, {"name": "Z", "wikidata": "Q4"}, 10.5, 106.5, center=True),
        ]}
        out = fp.parse_links(data)
        self.assertEqual([(p[0], p[1], p[3], p[4]) for p in out],
                         [("node/3", "Y", 10.0, 106.0), ("way/4", "Z", 10.5, 106.5)])
        with self.assertRaises(ValueError):
            fp.parse_links({"remark": "x"})

    def test_parse_links_categories(self):
        def cat(tags):
            return fp.parse_links({"elements": [el("node", 1, {"name": "N", "wikidata": "Q1", **tags})]})[0][2]
        self.assertEqual(cat({"amenity": "cafe"}), "ca_phe")                       # nhóm của lớp main
        self.assertEqual(cat({"amenity": "place_of_worship"}), "khac")             # nhóm của lớp landmarks
        self.assertEqual(cat({"amenity": "place_of_worship", "tourism": "attraction"}), "tham_quan")  # main thắng
        self.assertEqual(cat({"historic": "monument"}), "tham_quan")
        self.assertEqual(cat({"historic": "ruins"}), "tham_quan")
        self.assertEqual(cat({"tourism": "viewpoint"}), "tham_quan")
        self.assertIsNone(cat({"historic": "wayside_shrine"}))
        self.assertIsNone(cat({"highway": "residential"}))

    def test_merge_attaches_tags_without_touching_name_category_or_position(self):
        existing = {**self.HEAD, "v": 1, "places": [["node/1", "Quán Cà Phê Mười", "ca_phe", 10.78, 106.7],
                                                    ["node/2", "Đã có thẻ", "tham_quan", 10.0, 106.0, {"wd": "Q1"}]]}
        links = self.seed([["node/1", "Tên khác", "khac", 10.9, 106.9, {"wd": "Q5", "cm": "File:A.jpg"}],
                           ["node/2", "Đã có thẻ", "tham_quan", 10.0, 106.0, {"cm": "File:B.jpg"}]])
        merged = fp.merge_links(existing, links)
        by_id = {p[0]: p for p in merged["places"]}
        self.assertEqual(by_id["node/1"], ["node/1", "Quán Cà Phê Mười", "ca_phe", 10.78, 106.7,
                                           {"wd": "Q5", "cm": "File:A.jpg"}])
        self.assertEqual(by_id["node/2"][5], {"wd": "Q1", "cm": "File:B.jpg"})   # gộp, không mất thẻ cũ
        self.assertEqual(merged["v"], 3)

    def test_merge_adds_new_places_with_a_category_and_drops_the_rest(self):
        existing = {**self.HEAD, "v": 1, "places": [["node/1", "Cũ", "ca_phe", 10.0, 106.0]]}
        links = self.seed([["way/9", "Tượng đài", "tham_quan", 10.1, 106.1, {"wd": "Q9"}],
                           ["way/10", "Cái gì đó", None, 10.2, 106.2, {"wd": "Q10"}]])
        merged = fp.merge_links(existing, links)
        self.assertEqual([p[0] for p in merged["places"]], ["node/1", "way/9"])
        self.assertEqual(merged["places"][1], ["way/9", "Tượng đài", "tham_quan", 10.1, 106.1, {"wd": "Q9"}])
        self.assertEqual(len(merged["places"][0]), 5)   # địa điểm không có thẻ giữ nguyên 5 cột

    def test_merge_without_an_existing_file_adds_only_places_with_a_category(self):
        links = self.seed([["way/9", "A", "tham_quan", 10.1, 106.1, {"wd": "Q9"}], ["way/10", "B", None, 10.2, 106.2, {"wd": "Q10"}]])
        self.assertEqual([p[0] for p in fp.merge_links(None, links)["places"]], ["way/9"])

    def test_merge_rejects_a_different_area(self):
        existing = {"v": 1, "center": [10.77, 106.7], "radius_m": 9000, "places": []}
        with self.assertRaises(ValueError) as ctx:
            fp.merge_links(existing, self.seed([]))
        self.assertIn("--center", str(ctx.exception))

    def test_rerunning_main_or_landmarks_keeps_the_photo_tags(self):
        existing = {**self.HEAD, "v": 1, "places": [["node/1", "Cà phê", "ca_phe", 10.0, 106.0, {"wd": "Q5"}],
                                                    ["node/2", "Nhà thờ", "khac", 10.0, 106.0, {"cm": "File:N.jpg"}]]}
        main_run = self.seed([["node/1", "Cà phê mới tên", "ca_phe", 10.0, 106.0]])
        merged = fp.merge_layers(existing, main_run, "main")
        by_id = {p[0]: p for p in merged["places"]}
        self.assertEqual(by_id["node/1"][1:], ["Cà phê mới tên", "ca_phe", 10.0, 106.0, {"wd": "Q5"}])
        self.assertEqual(by_id["node/2"][5], {"cm": "File:N.jpg"})
        landmarks_run = self.seed([["node/2", "Nhà thờ", "khac", 10.0, 106.0]])
        merged = fp.merge_layers(existing, landmarks_run, "landmarks")
        self.assertEqual({p[0]: p for p in merged["places"]}["node/2"][5], {"cm": "File:N.jpg"})

    def test_count_links(self):
        seed = self.seed([["a", "A", "ca_phe", 1, 1, {"wd": "Q1", "cm": "File:A.jpg"}], ["b", "B", "ca_phe", 1, 1, {"wd": "Q2"}],
                          ["c", "C", "ca_phe", 1, 1]])
        self.assertEqual(fp.count_links(seed), (2, 1))

    def test_full_layer_run_with_a_fake_server(self):
        def post(endpoint, query, timeout):
            self.assertIn('["wikidata"]', query)
            return {"elements": [
                el("node", 1, {"name": "Quán A", "amenity": "cafe", "wikidata": "Q1"}),
                el("way", 2, {"name": "Đài tưởng niệm", "historic": "memorial", "wikimedia_commons": "File:D.jpg"}, 10.0, 106.0, center=True),
                el("node", 3, {"name": "Không nhóm", "wikidata": "Q3"}),
            ]}

        with tempfile.TemporaryDirectory() as d:
            seed, failed = fp.build_seed((10.8535, 106.6400), 4, 0.03, ["https://a/x"], d, post=post,
                                         now=lambda: 99, pause=0, retries=1, layer="links", **QUIET)
        self.assertEqual(failed, [])
        existing = {"v": 1, "center": seed["center"], "radius_m": seed["radius_m"],
                    "places": [["node/1", "Quán A", "ca_phe", 10.0, 106.0]]}
        merged = fp.merge_links(existing, seed)
        self.assertEqual({p[0]: (p[2], p[5]) for p in merged["places"]},
                         {"node/1": ("ca_phe", {"wd": "Q1"}), "way/2": ("tham_quan", {"cm": "File:D.jpg"})})
        self.assertEqual(fp.count_links(merged), (1, 1))


if __name__ == "__main__":
    unittest.main()