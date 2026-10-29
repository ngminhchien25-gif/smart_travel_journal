"""Đặc trưng chuyển động của một cửa sổ GPS.

Công thức ở đây là CHUẨN: bản Dart phải cho cùng kết quả (sẽ có test đối chiếu).
- độ lệch chuẩn là độ lệch chuẩn tổng thể (ddof = 0)
- phân vị dùng nội suy tuyến tính (mặc định của numpy)
"""
import numpy as np

EARTH_R = 6371000.0

FEATURES = [
    "v_mean", "v_median", "v_p85", "v_max", "v_std",
    "a_abs_mean", "a_std", "heading_rate", "stop_ratio", "sinuosity",
]

MAX_SPEED = 70.0    
STOP_SPEED = 0.5    
MOVING_SPEED = 1.0  
MIN_POINTS = 6


def haversine(lat1, lon1, lat2, lon2):
    p1, p2 = np.radians(lat1), np.radians(lat2)
    dphi = p2 - p1
    dl = np.radians(lon2 - lon1)
    a = np.sin(dphi / 2) ** 2 + np.cos(p1) * np.cos(p2) * np.sin(dl / 2) ** 2
    return 2 * EARTH_R * np.arcsin(np.sqrt(a))


def bearing(lat1, lon1, lat2, lon2):
    p1, p2 = np.radians(lat1), np.radians(lat2)
    dl = np.radians(lon2 - lon1)
    y = np.sin(dl) * np.cos(p2)
    x = np.cos(p1) * np.sin(p2) - np.sin(p1) * np.cos(p2) * np.cos(dl)
    return np.degrees(np.arctan2(y, x))


def window_features(lat, lon, t):
    """lat, lon: độ; t: giây, tăng dần. Trả về dict đặc trưng, hoặc None nếu dữ liệu không đủ."""
    lat = np.asarray(lat, dtype=float)
    lon = np.asarray(lon, dtype=float)
    t = np.asarray(t, dtype=float)
    if len(t) < MIN_POINTS:
        return None

    dt = np.diff(t)
    d = haversine(lat[:-1], lon[:-1], lat[1:], lon[1:])
    brg = bearing(lat[:-1], lon[:-1], lat[1:], lon[1:])
    v = np.divide(d, dt, out=np.full_like(d, np.inf), where=dt > 0)
    ok = (dt > 0) & (v < MAX_SPEED)
    dt, d, brg, v = dt[ok], d[ok], brg[ok], v[ok]
    if len(v) < 4:
        return None

    mid = (dt[1:] + dt[:-1]) / 2.0                    
    a = np.diff(v) / mid                                 
    turn = np.abs((np.diff(brg) + 180.0) % 360.0 - 180.0) / mid  
    moving = (v[1:] > MOVING_SPEED) & (v[:-1] > MOVING_SPEED)
    heading_rate = float(turn[moving].mean()) if moving.any() else 0.0

    path = float(d.sum())
    straight = float(haversine(lat[0], lon[0], lat[-1], lon[-1]))
    return {
        "v_mean": float(v.mean()),
        "v_median": float(np.median(v)),
        "v_p85": float(np.percentile(v, 85)),
        "v_max": float(v.max()),
        "v_std": float(v.std()),
        "a_abs_mean": float(np.abs(a).mean()),
        "a_std": float(a.std()),
        "heading_rate": heading_rate,
        "stop_ratio": float(np.mean(v < STOP_SPEED)),
        "sinuosity": min(path / max(straight, 1.0), 10.0),
    }