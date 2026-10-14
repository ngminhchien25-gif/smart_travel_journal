import os
from pathlib import Path
from dotenv import load_dotenv
from google import genai

load_dotenv(Path(__file__).parent / ".env")  # đường dẫn tuyệt đối, không phụ thuộc thư mục chạy

key = os.getenv("GEMINI_API_KEY", "").strip()
print(f"[KEY] có giá trị={bool(key)}, bắt đầu bằng AIza={key.startswith('AIza')}, độ dài={len(key)}")
if not key:
    raise SystemExit("GEMINI_API_KEY trống: kiểm tra backend/.env")

client = genai.Client(api_key=key)
resp = client.models.generate_content(
    model="gemini-3.5-flash-lite",
    contents="Trả lời ngắn: ok",
)
print("[OK]", resp.text)