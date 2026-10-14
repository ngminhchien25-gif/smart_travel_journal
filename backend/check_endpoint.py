# backend/check_endpoint.py
"""Gọi thẳng endpoint /ai/recommend của backend đang chạy và đo thời gian.
Chạy (đã kích hoạt .venv, backend đang chạy):  python check_endpoint.py --places 40
Ứng dụng chỉ chờ tối đa 45 giây."""
import argparse
import os
import sys
import time

import httpx
from dotenv import load_dotenv

load_dotenv()

CATEGORIES = ["an_uong", "ca_phe", "tham_quan", "luu_tru", "mua_sam", "khac"]


def make_places(n: int) -> list[dict]:
    return [
        {
            "id": f"node/{i}",
            "name": f"Địa điểm {i}",
            "category": CATEGORIES[i % len(CATEGORIES)],
            "distance_m": 50 + i * 20,
        }
        for i in range(1, n + 1)
    ]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--places", type=int, default=40)
    parser.add_argument("--url", default="http://127.0.0.1:8000/ai/recommend")
    parser.add_argument("--timeout", type=float, default=120)
    args = parser.parse_args()

    secret = os.getenv("APP_SHARED_SECRET", "")
    if not secret:
        print("APP_SHARED_SECRET trống: kiểm tra backend/.env")
        return 1

    body = {
        "hour": 8,
        "time_slot": "morning",
        "profile": None,
        "places": make_places(args.places),
        "top_k": 8,
    }
    started = time.perf_counter()
    try:
        res = httpx.post(
            args.url, headers={"X-App-Key": secret}, json=body, timeout=args.timeout
        )
    except httpx.HTTPError as e:
        print(f"Không kết nối được: {type(e).__name__}: {e}")
        return 1
    elapsed = time.perf_counter() - started

    print(f"{args.places} địa điểm -> status {res.status_code} sau {elapsed:.1f} s")
    if res.status_code != 200:
        print(res.text[:300])
        return 1

    items = res.json().get("items", [])
    valid_ids = {p["id"] for p in body["places"]}
    valid = [i for i in items if i.get("place_id") in valid_ids]
    print(f"{len(items)} gợi ý, trong đó {len(valid)} có place_id hợp lệ")
    for item in valid[:3]:
        print(f"  {item['place_id']}  {item['score']:.2f}  {item['reason']}")

    if elapsed > 45:
        print("CẢNH BÁO: lâu hơn 45 s nên ứng dụng sẽ báo không kết nối được.")
    if not valid:
        print("CẢNH BÁO: không có id hợp lệ nào, ứng dụng sẽ hiện 'không tìm thấy'.")
    return 0


if __name__ == "__main__":
    sys.exit(main())