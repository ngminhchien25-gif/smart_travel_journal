"""Gộp nhiều tệp xuất chuyến đi (diago_trips*.json) thành một tệp, bỏ trùng theo id chuyến.

Mỗi lần xuất từ app chỉ chứa các chuyến còn trong app. Hãy đặt tên mỗi tệp xuất khác nhau
(ví dụ diago_trips_20261108.json) rồi gộp ở đây, đừng ghi đè tệp cũ.

    python merge_trips.py data\\diago_trips_*.json --out data\\diago_trips.json
"""
import argparse
import glob
import json
import os
import sys


def merge(paths):
    trips, seen, skipped = [], {}, 0
    for path in paths:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict) or not isinstance(data.get("trips"), list):
            raise ValueError(f"{path}: không phải tệp xuất của Diago (thiếu khóa trips)")
        for t in data["trips"]:
            tid = t.get("id")
            if tid in seen:
                # Cùng một chuyến ở hai tệp: giữ bản có nhiều thông tin hơn (nhãn, sửa, fix_stats).
                old = trips[seen[tid]]
                score = lambda x: len(x.get("labels", [])) + len(x.get("corrections", [])) + (1 if "fix_stats" in x else 0)
                if score(t) > score(old):
                    trips[seen[tid]] = t
                skipped += 1
                continue
            seen[tid] = len(trips)
            trips.append(t)
    trips.sort(key=lambda x: x.get("start_ms", 0))
    return {"app": "diago", "schema": 1, "trips": trips}, skipped


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="+")
    ap.add_argument("--out", default=os.path.join("data", "diago_trips.json"))
    args = ap.parse_args(argv)
    paths = sorted({p for pat in args.files for p in (glob.glob(pat) or [pat])})
    paths = [p for p in paths if os.path.abspath(p) != os.path.abspath(args.out)] or paths
    if not paths:
        sys.exit("Không có tệp nào.")
    merged, dup = merge(paths)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(merged, f, ensure_ascii=False)
    print(f"Gộp {len(paths)} tệp: {len(merged['trips'])} chuyến ({dup} bản trùng bị bỏ) -> {args.out}")
    for t in merged["trips"]:
        print(f"  {t.get('name')}  {len(t.get('points', []))} điểm, {len(t.get('labels', []))} nhãn, "
              f"fix_stats: {'có' if 'fix_stats' in t else 'KHÔNG'}")


if __name__ == "__main__":
    main()