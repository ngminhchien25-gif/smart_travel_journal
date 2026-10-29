"""Biến GeoLife (có nhãn phương tiện) thành bảng đặc trưng theo cửa sổ thời gian.

Dữ liệu được làm thưa giống cách ứng dụng thu thập: chỉ giữ điểm cách điểm đã giữ gần nhất ít nhất
--min-dist mét VÀ ít nhất --min-interval giây (app yêu cầu vị trí mỗi 5 giây, thực tế đo được
trung vị khoảng 7 giây). Nếu không làm thưa theo thời gian, các đặc trưng gia tốc và đổi hướng của
GeoLife (lấy mẫu 1-5 giây) sẽ khác hẳn dữ liệu của app.
"""
import argparse
import glob
import math
import os

import numpy as np
import pandas as pd

from features import window_features

# Bỏ: subway, train, airplane, boat, run (ứng dụng không có nhóm tương ứng).
MODE_MAP = {
    "walk": "walk",
    "bike": "bike",
    "bus": "bus",
    "car": "motor",
    "taxi": "motor",
    "motorcycle": "motor",
}


def find_data_root(start):
    """Tìm thư mục "Data": cha của các thư mục người dùng (000, 001, ...) có chứa "Trajectory"."""
    if not os.path.isdir(start):
        return None
    for cur, dirs, _ in os.walk(start):
        if "Trajectory" in dirs:
            return os.path.dirname(cur)
    return None


def to_sec(ts) -> float:
    return float(pd.Timestamp(ts).to_datetime64().astype("datetime64[s]").astype("int64"))


def read_labels(path):
    df = pd.read_csv(path, sep="\t")
    df.columns = ["start", "end", "mode"]
    df["start"] = pd.to_datetime(df["start"], format="%Y/%m/%d %H:%M:%S")
    df["end"] = pd.to_datetime(df["end"], format="%Y/%m/%d %H:%M:%S")
    df["mode"] = df["mode"].astype(str).str.strip().str.lower().map(MODE_MAP)
    return df.dropna(subset=["mode"])


def read_plt(path):
    """Đọc một tệp .plt: 6 dòng đầu là tiêu đề; cột 0, 1 = vĩ độ, kinh độ; cột 5, 6 = ngày, giờ."""
    df = pd.read_csv(
        path, skiprows=6, header=None, usecols=[0, 1, 5, 6],
        names=["lat", "lon", "date", "time"],
    )
    ts = pd.to_datetime(df["date"] + " " + df["time"], format="%Y-%m-%d %H:%M:%S", errors="coerce")
    good = ts.notna()
    df, ts = df.loc[good], ts.loc[good]
    if df.empty:
        return None
    t = ts.to_numpy().astype("datetime64[s]").astype("int64").astype(float)
    order = np.argsort(t, kind="stable")
    return df["lat"].to_numpy(float)[order], df["lon"].to_numpy(float)[order], t[order]


def thin(lat, lon, t, min_dist, min_interval):
    """Mô phỏng thu thập của app: giữ điểm chỉ khi cách điểm đã giữ gần nhất ít nhất min_dist mét
    và ít nhất min_interval giây."""
    if (min_dist <= 0 and min_interval <= 0) or len(t) == 0:
        return lat, lon, t
    keep = [0]
    la0, lo0, t0 = math.radians(lat[0]), math.radians(lon[0]), t[0]
    for i in range(1, len(t)):
        if t[i] - t0 < min_interval:
            continue
        la, lo = math.radians(lat[i]), math.radians(lon[i])
        a = (math.sin((la - la0) / 2) ** 2
             + math.cos(la0) * math.cos(la) * math.sin((lo - lo0) / 2) ** 2)
        if 2 * 6371000.0 * math.asin(math.sqrt(min(1.0, a))) >= min_dist:
            keep.append(i)
            la0, lo0, t0 = la, lo, t[i]
    idx = np.array(keep)
    return lat[idx], lon[idx], t[idx]


def windows(lat, lon, t, label, user, src, win):
    out = []
    if len(t) == 0:
        return out
    bins = ((t - t[0]) // win).astype(int)
    starts = np.flatnonzero(np.diff(bins, prepend=-1))
    bounds = list(starts) + [len(t)]
    for s, e in zip(bounds[:-1], bounds[1:]):
        if t[e - 1] - t[s] < 0.5 * win:      # cửa sổ quá ngắn
            continue
        f = window_features(lat[s:e], lon[s:e], t[s:e])
        if f is None:
            continue
        f.update(label=label, user=user, src=src, t0=float(t[s]))
        out.append(f)
    return out


def process_user(user_dir, user, win, min_dist, min_interval):
    labels_path = os.path.join(user_dir, "labels.txt")
    if not os.path.exists(labels_path):
        return []
    labels = read_labels(labels_path)
    if labels.empty:
        return []
    rows = []
    for plt_path in glob.glob(os.path.join(user_dir, "Trajectory", "*.plt")):
        pts = read_plt(plt_path)
        if pts is None:
            continue
        lat, lon, t = pts
        sel = labels[(labels["end"].map(to_sec) >= t[0]) & (labels["start"].map(to_sec) <= t[-1])]
        for _, lab in sel.iterrows():
            a = np.searchsorted(t, to_sec(lab["start"]), side="left")
            b = np.searchsorted(t, to_sec(lab["end"]), side="right")
            la, lo, tt = thin(lat[a:b], lon[a:b], t[a:b], min_dist, min_interval)
            rows.extend(windows(la, lo, tt, lab["mode"], user, os.path.basename(plt_path), win))
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True,
                    help="thư mục đã giải nén GeoLife (hoặc bất kỳ thư mục nào bên trong nó)")
    ap.add_argument("--out", default=os.path.join("out", "geolife_windows.csv"))
    ap.add_argument("--window", type=float, default=60.0, help="độ dài cửa sổ (giây)")
    ap.add_argument("--min-dist", type=float, default=10.0,
                    help="khoảng cách tối thiểu giữa hai điểm giữ lại, như bộ lọc của app (mét)")
    ap.add_argument("--min-interval", type=float, default=7.0,
                    help="khoảng thời gian tối thiểu giữa hai điểm giữ lại (giây); trung vị đo được "
                         "trên dữ liệu thật của app là 7,2 giây; 0 = không làm thưa theo thời gian")
    ap.add_argument("--max-users", type=int, default=0, help="0 = tất cả; dùng số nhỏ để chạy thử")
    args = ap.parse_args()

    root = find_data_root(args.root)
    if root is None:
        here = os.path.abspath(args.root)
        print(f"Không tìm thấy dữ liệu GeoLife trong: {here}")
        print("Thư mục hiện tại:", os.getcwd())
        parent = os.path.dirname(here)
        if os.path.isdir(parent):
            print(f"Nội dung của {parent}:", ", ".join(sorted(os.listdir(parent))[:20]))
        raise SystemExit("Hãy chỉ --root tới thư mục đã giải nén (chứa các thư mục 000, 001, ...).")
    print("Dùng thư mục dữ liệu:", root)
    print(f"Làm thưa: >= {args.min_dist:g} m và >= {args.min_interval:g} s giữa hai điểm")

    users = sorted(d for d in os.listdir(root) if os.path.isdir(os.path.join(root, d)))
    rows, done = [], 0
    for u in users:
        r = process_user(os.path.join(root, u), u, args.window, args.min_dist, args.min_interval)
        if r:
            rows.extend(r)
            done += 1
            print(f"người dùng {u}: {len(r)} cửa sổ", flush=True)
        if args.max_users and done >= args.max_users:
            break

    df = pd.DataFrame(rows)
    if df.empty:
        raise SystemExit("Không có cửa sổ nào. Kiểm tra --root và múi giờ của nhãn.")
    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    df.to_csv(args.out, index=False)
    print(f"\nĐã ghi {len(df)} cửa sổ vào {args.out}")
    print(df.groupby("label").agg(cua_so=("label", "size"), nguoi_dung=("user", "nunique")))


if __name__ == "__main__":
    main()