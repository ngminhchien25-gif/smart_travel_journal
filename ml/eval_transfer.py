"""Đo hai điều, bằng dữ liệu địa phương (chuyến thật ghi bằng app):
  A. Mô hình huấn luyện CHỈ trên GeoLife áp dụng vào dữ liệu địa phương tốt đến đâu (chuyển miền).
  B. Thêm dữ liệu địa phương vào huấn luyện cải thiện bao nhiêu. Kiểm chứng "bỏ một chuyến ra":
     mỗi lần giữ lại một chuyến để kiểm tra, huấn luyện trên GeoLife + các chuyến còn lại.
  C. Chỉ dùng dữ liệu địa phương (cùng cách kiểm chứng), để so.
Mô hình, tham số và cách lấy mẫu GeoLife giống hệt export_tree.py.
Với --merge-bus: xác suất xe buýt được cộng vào xe cơ giới trước khi quyết định (3 nhóm), giống cách
ứng dụng hiển thị."""
import argparse
import json
import os

import numpy as np
import pandas as pd
from sklearn.metrics import accuracy_score, confusion_matrix, f1_score
from sklearn.tree import DecisionTreeClassifier

from features import FEATURES

CLASSES4 = ["walk", "bike", "bus", "motor"]
CLASSES3 = ["walk", "bike", "motor"]


def tree(depth):
    return DecisionTreeClassifier(max_depth=depth, min_samples_leaf=30,
                                  class_weight="balanced", random_state=0)


def proba4(model, X):
    """Xác suất đủ 4 cột, kể cả khi mô hình chỉ biết một phần các nhóm."""
    P = np.zeros((len(X), 4))
    P[:, model.classes_] = model.predict_proba(X)
    return P


def decide(P, merge):
    if merge:
        P = np.column_stack([P[:, 0], P[:, 1], P[:, 2] + P[:, 3]])
    return P.argmax(axis=1)


def metrics(y, pred, classes):
    present = sorted(set(y))
    recall = {classes[c]: float(np.mean(pred[y == c] == c)) for c in present}
    return {
        "windows": int(len(y)),
        "accuracy": float(accuracy_score(y, pred)),
        "macro_f1_present": float(f1_score(y, pred, labels=present, average="macro", zero_division=0)),
        "recall": recall,
    }


def show(name, m):
    rec = ", ".join(f"{k} {v:.2f}" for k, v in m["recall"].items())
    print(f"| {name} | {m['windows']} | {m['accuracy']:.3f} | {m['macro_f1_present']:.3f} | {rec} |")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--geolife", required=True)
    ap.add_argument("--local", required=True)
    ap.add_argument("--depth", type=int, default=5)
    ap.add_argument("--max-per-class", type=int, default=12000)
    ap.add_argument("--merge-bus", action="store_true", help="gộp xe buýt vào xe cơ giới (3 nhóm)")
    ap.add_argument("--local-share", type=float, default=0.2,
                    help="tổng trọng số dữ liệu địa phương = tỉ lệ này của số cửa sổ GeoLife")
    ap.add_argument("--out", default=os.path.join("out", "transfer.json"))
    args = ap.parse_args()
    classes = CLASSES3 if args.merge_bus else CLASSES4

    g = pd.read_csv(args.geolife).dropna(subset=FEATURES)
    g = pd.concat([x.sample(min(len(x), args.max_per_class), random_state=0)
                   for _, x in g.groupby("label")]).reset_index(drop=True)
    Xg = g[FEATURES].to_numpy()
    yg = g["label"].map({c: i for i, c in enumerate(CLASSES4)}).to_numpy()

    loc = pd.read_csv(args.local).dropna(subset=FEATURES).reset_index(drop=True)
    Xl = loc[FEATURES].to_numpy()
    yl4 = loc["label"].map({c: i for i, c in enumerate(CLASSES4)}).to_numpy()
    yl = np.minimum(yl4, 2) if args.merge_bus else yl4   # nhãn thật theo số nhóm đang đo
    trips = sorted(loc["src"].unique())
    print(f"GeoLife: {len(g)} cửa sổ. Địa phương: {len(loc)} cửa sổ, {len(trips)} chuyến, "
          f"theo nhóm: {loc['label'].value_counts().to_dict()}. Số nhóm đang đo: {len(classes)}\n")

    results = {}
    print("| Phương án | Cửa sổ kiểm tra | Accuracy | Macro-F1 (nhóm có mặt) | Recall từng nhóm |\n|---|---|---|---|---|")

    base = tree(args.depth).fit(Xg, yg)
    pred_a = decide(proba4(base, Xl), args.merge_bus)
    results["A_geolife_only"] = metrics(yl, pred_a, classes)
    show("A. Chỉ GeoLife", results["A_geolife_only"])

    if len(trips) >= 2:
        pred_b = np.zeros(len(loc), dtype=int)
        pred_c = np.full(len(loc), -1, dtype=int)
        for trip in trips:
            te = (loc["src"] == trip).to_numpy()
            tr = ~te
            w_local = args.local_share * len(g) / max(tr.sum(), 1)
            X = np.vstack([Xg, Xl[tr]])
            y = np.concatenate([yg, yl4[tr]])
            w = np.concatenate([np.ones(len(g)), np.full(tr.sum(), w_local)])
            pred_b[te] = decide(proba4(tree(args.depth).fit(X, y, sample_weight=w), Xl[te]), args.merge_bus)
            if len(set(yl4[tr])) >= 2:
                pred_c[te] = decide(proba4(tree(args.depth).fit(Xl[tr], yl4[tr]), Xl[te]), args.merge_bus)
        results["B_geolife_plus_local"] = metrics(yl, pred_b, classes)
        show(f"B. GeoLife + địa phương (trọng số {args.local_share:.0%})", results["B_geolife_plus_local"])
        ok = pred_c >= 0
        if ok.any():
            results["C_local_only"] = metrics(yl[ok], pred_c[ok], classes)
            show("C. Chỉ dữ liệu địa phương", results["C_local_only"])
    else:
        print("\n(Chỉ có 1 chuyến có cửa sổ: chưa thể kiểm chứng \"bỏ một chuyến ra\", cần thêm chuyến.)")

    cm = confusion_matrix(yl, pred_a, labels=list(range(len(classes))))
    print("\nMa trận nhầm lẫn của phương án A (hàng = thực tế, cột = dự đoán):")
    print(pd.DataFrame(cm, index=classes, columns=classes).to_string())
    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    out_path = args.out.replace(".json", "_3class.json") if args.merge_bus else args.out
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump({"classes": classes, "geolife_windows": int(len(g)), "local_windows": int(len(loc)),
                   "trips": [str(t) for t in trips], "results": results}, f, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()