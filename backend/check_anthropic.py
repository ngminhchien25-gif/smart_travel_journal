import os
import socket
import sys

import httpx
from dotenv import load_dotenv

load_dotenv()

HOST = "api.anthropic.com"
URL = f"https://{HOST}/v1/messages"


def main() -> int:
    try:
        ips = sorted({info[4][0] for info in socket.getaddrinfo(HOST, 443)})
    except OSError as e:
        print(f"[DNS] Không phân giải được {HOST}: {e}")
        return 1
    print(f"[DNS] {HOST} -> {', '.join(ips)}")
    if any(ip.startswith("127.") or ip in ("::1", "0.0.0.0") for ip in ips):
        print("      DNS của mạng trỏ tên miền này về máy bạn (bị chặn).")
        print("      Đổi DNS sang 1.1.1.1 và 8.8.8.8 rồi chạy lại.")
        return 1

    key = os.getenv("ANTHROPIC_API_KEY", "")
    cleaned = key.strip().strip('"').strip("'")
    print(
        f"[KEY] có giá trị={bool(key)}, bắt đầu bằng sk-ant-={key.startswith('sk-ant-')}, "
        f"độ dài={len(key)}, thừa nháy/khoảng trắng={cleaned != key}"
    )
    if not key:
        print("      ANTHROPIC_API_KEY trống: kiểm tra file backend/.env")
        return 1

    model = os.getenv("ANTHROPIC_MODEL", "claude-haiku-4-5-20251001")
    try:
        res = httpx.post(
            URL,
            headers={
                "x-api-key": key,
                "anthropic-version": "2023-06-01",
                "content-type": "application/json",
            },
            json={
                "model": model,
                "max_tokens": 20,
                "messages": [{"role": "user", "content": "Trả lời đúng một từ: ok"}],
            },
            timeout=30,
        )
    except httpx.HTTPError as e:
        print(f"[HTTP] Không kết nối được: {type(e).__name__}: {e}")
        return 1

    print(f"[HTTP] status {res.status_code}")
    try:
        body = res.json()
    except ValueError:
        print(f"      Phản hồi không phải JSON: {res.text[:300]!r}")
        return 1

    if res.status_code == 200:
        text = "".join(
            b.get("text", "") for b in body.get("content", []) if b.get("type") == "text"
        )
        print(f"[OK] model={model} trả lời: {text!r}")
        return 0

    err = body.get("error", {})
    print(f"[LỖI] type={err.get('type')}  message={err.get('message')}")
    return 1


if __name__ == "__main__":
    sys.exit(main())