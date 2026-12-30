import json
import re
from playwright.sync_api import sync_playwright

BASE = "".join(["https:", "//", "supremevalues", ".com/"])
CATEGORIES = {
    "Unique": BASE + "mm2/uniques",
    "Ancient": BASE + "mm2/ancients",
    "Chroma": BASE + "mm2/chromas",
    "Godly": BASE + "mm2/godlies",
    "Vintage": BASE + "mm2/vintages",
    "Legendary": BASE + "mm2/legendaries",
    "Rare": BASE + "mm2/rares",
    "Uncommon": BASE + "mm2/uncommons",
    "Common": BASE + "mm2/commons",
    "Pet": BASE + "mm2/pets",
    "Misc": BASE + "mm2/misc"
}

database = []

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    context = browser.new_context(
        user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    )
    page = context.new_page()

    for category, url in CATEGORIES.items():
        print("Загружаю категорию:", category)
        try:
            # Используем domcontentloaded вместо networkidle, чтобы не ловить тайм-аут на рекламе
            page.goto(url, wait_until="domcontentloaded", timeout=20000)
            page.wait_for_timeout(3500)

            cards = page.query_selector_all(".item, [class*='card'], [class*='item-box']")
            for card in cards:
                lines = [line.strip() for line in card.inner_text().split("\n") if line.strip()]
                if len(lines) >= 2:
                    name = lines[0]
                    val_num = 0
                    unit_str = "Value"
                    demand_str = "N/A"
                    stability_str = "Stable"

                    for line in lines[1:]:
                        if "value" in line.lower():
                            # Обрабатываем мелкие предметы вида "x4 T1 Legendaries"
                            if "t1" in line.lower():
                                val_num = 0
                                unit_str = line.split("-")[-1].strip()
                            else:
                                nums = re.findall(r"[\d,]+", line)
                                if nums:
                                    val_num = int(nums[0].replace(",", ""))
                        elif "demand" in line.lower():
                            demand_str = line.split("-")[-1].strip()
                        elif "stability" in line.lower():
                            stability_str = line.split("-")[-1].strip()

                    if val_num > 0 or unit_str != "Value":
                        database.append({
                            "name": name,
                            "category": category,
                            "value": val_num,
                            "unit": unit_str,
                            "demand": demand_str,
                            "stability": stability_str
                        })
        except Exception as e:
            print(f"Ошибка в категории {category}: {e}")

    browser.close()

if len(database) > 50:
    with open("data.json", "w", encoding="utf-8") as f:
        json.dump(database, f, ensure_ascii=False, indent=2)
    print("Успешно сохранено предметов:", len(database))
else:
    print("Мало данных (возможно, сработала проверка Cloudflare), оставляю старый data.json")
