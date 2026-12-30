import json
import os
import requests

API_URL = "https://" + "bloxultra.com" + "/api/values/mm2"
IMG_BASE = "https://" + "https://githubusercontent.com" + "/sodjrhjso3938/auto-trade-mm2/main/images/"

IMAGES_DIR = "images"
os.makedirs(IMAGES_DIR, exist_ok=True)

response = requests.get(API_URL, timeout=15)
items = response.json()

database = []

for item in items:
    name = item.get("name", "Unknown")
    safe_name = "".join(c for c in name if c.isalnum() or c in (" ", "-", "_")).rstrip().replace(" ", "_")
    img_url = item.get("image") or item.get("thumbnail")
    local_img_path = ""

    if img_url:
        filename = f"{safe_name}.png"
        filepath = os.path.join(IMAGES_DIR, filename)
        if not os.path.exists(filepath):
            try:
                img_data = requests.get(img_url, timeout=10).content
                with open(filepath, "wb") as f:
                    f.write(img_data)
            except Exception:
                pass
        local_img_path = IMG_BASE + filename

    database.append({
        "name": name,
        "category": item.get("category", "Godly"),
        "value": item.get("value", 0),
        "demand": item.get("demand", "N/A"),
        "stability": item.get("stability", "Stable"),
        "image_url": local_img_path
    })

with open("data.json", "w", encoding="utf-8") as f:
    json.dump(database, f, ensure_ascii=False, indent=2)
