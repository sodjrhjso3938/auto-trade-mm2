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
    # headless=False под виртуальным экраном xvfb проходит Cloudflare намного лучше
    browser = p.chromium.launch(
        headless=False,
        args=["--disable-blink-features=AutomationControlled", "--no-sandbox"]
    )
    context = browser.new_context(
        viewport={"width": 1280, "height": 800},
        user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    )
    page = context.new_page()

    for category, url in CATEGORIES.items():
        print("Загружаю категорию:", category)
        try:
            page.goto(url, wait_until="domcontentloaded", timeout=25000)
            page.wait_for_timeout(6000)  # Даём 6 секунд на прохождение JS-проверки Cloudflare

            body_text = page.inner_text("body")
            if "just a moment" in body_text.lower() or "checking your browser" in body_text.lower():
                print(f"  [!] Cloudflare задержал страницу {category}, жду ещё 6 сек...")
                page.wait_for_timeout(6000)
                body_text = page.inner_text("body")

            lines = [line.strip() for line in body_text.split("\n") if line.strip()]
            count_before = len(database)

            for i, line in enumerate(lines):
                # Ищем каждую строчку вида "Value - 3,500" или "Value - x4 T1 Legendaries"
                if line.startswith("Value -"):
                    raw_val = line.replace("Value -", "").strip()
                    if not raw_val or raw_val == "N/A":
                        continue

                    # Название предмета находится на 1-2 строки выше "Value -"
                    name = lines[i - 1] if i >= 1 else "Unknown"
                    if name.startswith("Class -") or name.startswith("Owner -") or name.startswith("Award -"):
                        name = lines[i - 2] if i >= 2 else name

                    if name in ("Extra Features:", "Your Inventory Value:"):
                        continue

                    val_num = 0
                    unit_str = "Value"

                    if "t1" in raw_val.lower() or raw_val.lower().startswith("x"):
                        unit_str = raw_val
                    elif raw_val.lower() == "priceless":
                        val_num = 999999999
                        unit_str = "Priceless"
                    else:
                        nums = re.findall(r"[\d,]+", raw_val)
                        if nums:
                            val_num = int(nums[0].replace(",", ""))

                    # Ищем Stability и Demand в следующих 5 строках после цены
                    stability_str = "Stable"
                    demand_str = "N/A"
                    for j in range(i + 1, min(i + 7, len(lines))):
                        if lines[j].startswith("Stability -"):
                            stability_str = lines[j].replace("Stability -", "").strip()
                        elif lines[j].startswith("Demand -"):
                            # Строка вида "Demand - 5 Rarity - 4"
                            m = re.search(r"Demand -\s*([^\s]+)", lines[j])
                            if m:
                                demand_str = m.group(1)
                            break

                    database.append({
                        "name": name,
                        "category": category,
                        "value": val_num,
                        "unit": unit_str,
                        "demand": demand_str,
                        "stability": stability_str
                    })

            print(f"  -> Собрано из {category}: {len(database) - count_before} шт.")
        except Exception as e:
            print(f"Ошибка в категории {category}: {e}")

    browser.close()

if len(database) > 100:
    with open("data.json", "w", encoding="utf-8") as f:
        json.dump(database, f, ensure_ascii=False, indent=2)
    print("УСПЕХ! Всего сохранено предметов с Supreme Values:", len(database))
else:
    print("Мало данных (Cloudflare заблокировал IP сервера), оставляю старый data.json. Собрано:", len(database))
