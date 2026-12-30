import json
import requests

API_URL = "".join(["https://bloxultra.com/api/values/mm2"])

response = requests.get(API_URL, timeout=15)
data = response.json()

# Берём именно список внутри ключа "items"
raw_items = data.get("items", [])

database = []

for item in raw_items:
    database.append({
        "name": item.get("name", "Unknown"),
        "slug": item.get("slug", ""),
        "category": item.get("category", "Common"),
        "value": item.get("value", 0),
        "unit": item.get("valueUnit") or "Seers",  # Если null, значит цена в основной валюте
        "demand": item.get("demand", "0"),
        "url": item.get("url", "")
    })

with open("data.json", "w", encoding="utf-8") as f:
    json.dump(database, f, ensure_ascii=False, indent=2)
