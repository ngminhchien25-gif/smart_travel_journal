"""Đánh giá làm mượt theo thời gian: nhãn phương tiện hiếm khi đổi mỗi phút, nên dự đoán của các
cửa sổ liền kề nên thống nhất với nhau. Chia kiểm chứng theo NGƯỜI DÙNG, đánh giá trên TOÀN BỘ
cửa sổ (không cân bằng lại) vì cần giữ nguyên chuỗi liên tục."""
import argparse
import json

import numpy as np
import pandas as pd
from sklearn.metrics import accuracy_score, confusion_matrix, f1_score
from sklearn.model_selection import GroupKFold, cross_val_predict
from sklearn.tree import DecisionTreeClassifier

from features import FEATURES

CLASSES = ["walk", "bike", "bus", "motor"]
MAX_GAP_SEC = 150.0  


def sequences(df):
    """Trả về danh sách mảng chỉ số, mỗi mảng là một chuỗi cửa sổ liên tiếp của cùng một tệp quỹ đạo."""
    order = df.sort_values(["user", "src", "t0"]).index.to_numpy()
    seqs, cur = [], [order[0]]
    for a, b in zip(order[:-1], order[1:]):
        same = df.at[a, "user"] == df.at[b, "user"] and df.at[a, "src"] == df.at[b, "src"]
        if same and df.at[b, "t0"] - df.at[a, "t0"] <= MAX_GAP_SEC:
            cur.append(b)
        else:
            seqs.append(np.array(cur)); cur = [b]
    seqs.append(np.array(cur))
    return seqs


def majority(pred, seqs, k):
    out = pred.copy()
    for s in seqs:
        p = pred[s]
        for i in range(len(s)):
            w = p[max(0, i - k): i + k + 1]
            out[s[i]] = np.bincount(w, minlength=4).argmax()
    return out


def viterbi(logp, seqs, stay):
    """Làm mượt bằng HMM: giữ nguyên phương tiện với xác suất `stay`, đổi sang nhóm khác chia đều phần còn lại."""
    n = logp.shape[1]
    trans = np.full((n, n), np.log((1 - stay) / (n - 1)))
    np.fill_diagonal(trans, np.log(stay))
    out = np.zeros(len(logp), dtype=int)
    for s in seqs:
        L = logp[s]
        T = len(s)
        dp = np.zeros((T, n)); bp = np.zeros((T, n), dtype=int)
        dp[0] = L[0]
        for t in range(1, T):
            cand = dp[t - 1][:, None] + trans
            bp[t] = cand.argmax(axis=0)
            dp[t] = cand.max(axis=0) + L[t]
        path = np.zeros(T, dtype=int)
        path[-1] = dp[-1].argmax()
        for t in range(T - 2, -1, -1):
            path[t] = bp[t + 1][path[t + 1]]
        out[s] = path
    return out


def report(name, y, pred):
    return {"name": name, "accuracy": float(accuracy_score(y, pred)),
            "macro_f1": float(f1_score(y, pred, average="macro")),
            "f1_per_class": {c: float(v) for c, v in zip(CLASSES, f1_score(y, pred, average=None, labels=[0, 1, 2, 3]))}}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--depth", type=int, default=5)
    ap.add_argument("--out", default="out/smoothing.json")
    args = ap.parse_args()

    df = pd.read_csv(args.data).dropna(subset=FEATURES).reset_index(drop=True)
    X = df[FEATURES].to_numpy()
    y = df["label"].map({c: i for i, c in enumerate(CLASSES)}).to_numpy()
    groups = df["user"].astype(str).to_numpy()
    seqs = sequences(df)
    print(f"{len(df)} cửa sổ, {df['user'].nunique()} người dùng, {len(seqs)} chuỗi liên tục, "
          f"dài trung bình {len(df) / len(seqs):.1f} cửa sổ")

    model = DecisionTreeClassifier(max_depth=args.depth, min_samples_leaf=30,
                                   class_weight="balanced", random_state=0)
    proba = cross_val_predict(model, X, y, groups=groups, cv=GroupKFold(5), method="predict_proba")
    raw = proba.argmax(axis=1)
    prior = np.bincount(y, minlength=4) / len(y)
    logp = np.log(np.clip(proba, 1e-3, 1))

    rows = [report("Không làm mượt", y, raw)]
    for k in (1, 2, 3, 5):
        rows.append(report(f"Bỏ phiếu đa số ±{k} cửa sổ", y, majority(raw, seqs, k)))
    for stay in (0.9, 0.95, 0.98):
        rows.append(report(f"HMM Viterbi (xác suất giữ nguyên {stay})", y, viterbi(logp, seqs, stay)))

    print("\n| Phương pháp | Accuracy | Macro-F1 | walk | bike | bus | motor |\n|---|---|---|---|---|---|---|")
    for r in rows:
        f = r["f1_per_class"]
        print(f"| {r['name']} | {r['accuracy']:.3f} | {r['macro_f1']:.3f} | "
              f"{f['walk']:.2f} | {f['bike']:.2f} | {f['bus']:.2f} | {f['motor']:.2f} |")
    best = max(rows[1:], key=lambda r: r["macro_f1"])
    cm = confusion_matrix(y, majority(raw, seqs, 3), labels=[0, 1, 2, 3], normalize="true")
    print("\nMa trận nhầm lẫn (hàng = thực tế, cột = dự đoán) sau bỏ phiếu ±3:")
    print(pd.DataFrame(cm.round(2), index=CLASSES, columns=CLASSES).to_string())
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"n_sequences": len(seqs), "results": rows, "best": best["name"]}, f, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()