"""Biến diago_trips.json (chuyến thật ghi bằng app, có nhãn phương tiện) thành bảng cửa sổ cùng
định dạng với GeoLife, để huấn luyện và đánh giá chung. Cửa sổ không bao giờ vắt qua hai nhãn."""
import argparse
import json
import os

import numpy as np
import pandas as pd

from features import FEATURES, window_features

# Nhãn trong app -> nhóm của mô hình. "stay" không có cửa sổ (đứng yên thì app không ghi điểm).
MODE_MAP = {"walk": "walk", "bike": "bike", "bus": "bus", "motorbike": "motor", "car": "motor"}


def label_spans(labels, end_ms):
    labels = sorted(labels)
    return [(t, labels[i + 1][0] if i + 1 < len(labels) else end_ms, mode)
            for i, (t, mode) in enumerate(labels)]


def span_windows(t, lat, lon, label, trip, win):
    out = []
    if len(t) == 0:
        return out
    bins = ((t - t[0]) // win).astype(int)
    starts = np.flatnonzero(np.diff(bins, prepend=-1))
    bounds = list(starts) + [len(t)]
    for s, e in zip(bounds[:-1], bounds[1:]):
        if t[e - 1] - t[s] < 0.5 * win:
            continue
        f = window_features(lat[s:e], lon[s:e], t[s:e])
        if f is None:
            continue
        f.update(label=label, user="local", src=trip, t0=float(t[s]))
        out.append(f)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="tệp diago_trips.json (có thể nhiều tệp, cách nhau bằng dấu phẩy)")
    ap.add_argument("--out", default=os.path.join("out", "local_windows.csv"))
    ap.add_argument("--window", type=float, default=60.0)
    args = ap.parse_args()

    rows, seen = [], set()
    for path in args.data.split(","):
        with open(path.strip(), encoding="utf-8") as f:
            trips = json.load(f)["trips"]
        for trip in trips:
            if trip["id"] in seen:
                continue
            seen.add(trip["id"])
            pts = np.array(sorted(trip["points"]), dtype=float)
            if len(pts) < 2:
                continue
            t, lat, lon = pts[:, 0] / 1000.0, pts[:, 1], pts[:, 2]
            end_ms = trip.get("end_ms") or pts[-1, 0]
            for start_ms, stop_ms, mode in label_spans(trip["labels"], end_ms):
                if mode not in MODE_MAP:
                    continue
                m = (t >= start_ms / 1000.0) & (t <= stop_ms / 1000.0)
                rows.extend(span_windows(t[m], lat[m], lon[m], MODE_MAP[mode], trip["id"], args.window))

    df = pd.DataFrame(rows)
    if df.empty:
        raise SystemExit("Không có cửa sổ nào: chuyến quá ít điểm hoặc chưa gắn nhãn phương tiện.")
    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    df[FEATURES + ["label", "user", "src", "t0"]].to_csv(args.out, index=False)
    print(f"Đã ghi {len(df)} cửa sổ từ {df['src'].nunique()} chuyến vào {args.out}")
    print(df.groupby("label").agg(cua_so=("label", "size"), chuyen=("src", "nunique")).to_string())


if __name__ == "__main__":
    main()