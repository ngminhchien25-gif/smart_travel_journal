"""Sinh tệp đối chiếu Python <-> Dart: cửa sổ GPS giả lập, đặc trưng, dự đoán và xác suất của cây
scikit-learn. Test Dart đọc tệp này và phải cho kết quả giống từng số."""
import json
import os

import numpy as np
from sklearn.tree import DecisionTreeClassifier

from features import FEATURES, window_features

CLASSES = ["walk", "bike", "bus", "motor"]
SPEEDS = {"walk": (1.4, 0.3), "bike": (4.5, 1.0), "bus": (7.0, 4.0), "motor": (11.0, 3.5)}


def synth_window(rng, mode):
    mean, sd = SPEEDS[mode]
    n = int(rng.integers(8, 14))
    lat, lon, t = [10.78], [106.70], [1_700_000_000.0]
    heading = float(rng.uniform(0, 2 * np.pi))
    for _ in range(n - 1):
        dt = float(rng.uniform(3, 8))
        speed = max(0.0, float(rng.normal(mean, sd)))
        if mode == "bus" and rng.random() < 0.2:
            speed = 0.0
        heading += float(rng.normal(0, 0.25 if mode in ("walk", "bike") else 0.1))
        d = speed * dt
        lat.append(float(lat[-1] + d * np.cos(heading) / 111320.0))
        lon.append(float(lon[-1] + d * np.sin(heading) / (111320.0 * np.cos(np.radians(lat[-1])))))
        t.append(t[-1] + dt)
    return lat, lon, t


def main():
    rng = np.random.default_rng(7)
    windows, X, y = [], [], []
    for ci, mode in enumerate(CLASSES):
        for _ in range(40):
            lat, lon, t = synth_window(rng, mode)
            f = window_features(lat, lon, t)
            if f is None:
                continue
            vec = [float(f[k]) for k in FEATURES]
            windows.append({"lat": lat, "lon": lon, "t": t, "features": vec})
            X.append(vec)
            y.append(ci)

    model = DecisionTreeClassifier(
        max_depth=4, min_samples_leaf=5, class_weight="balanced", random_state=0
    ).fit(np.array(X), np.array(y))
    assert list(model.classes_) == [0, 1, 2, 3]
    pred = model.predict(np.array(X))
    proba = model.predict_proba(np.array(X))
    for w, p, pr in zip(windows, pred, proba):
        w["predicted"] = int(p)
        w["proba"] = [float(v) for v in pr]

    tr = model.tree_
    leaf = tr.children_left == -1
    value = tr.value[:, 0, :]
    out = {
        "feature_names": FEATURES,
        "classes": CLASSES,
        "windows": windows,
        "tree": {
            "feature": [int(v) for v in np.where(leaf, -1, tr.feature)],
            "threshold": [float(v) for v in tr.threshold],
            "left": [int(v) for v in tr.children_left],
            "right": [int(v) for v in tr.children_right],
            "klass": [int(v) for v in value.argmax(axis=1)],
            "proba": (value / value.sum(axis=1, keepdims=True)).tolist(),
        },
    }
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "test", "fixtures", "mode_parity.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f)
    print(f"Đã ghi {len(windows)} cửa sổ, cây {len(out['tree']['feature'])} nút -> {os.path.normpath(path)}")


if __name__ == "__main__":
    main()