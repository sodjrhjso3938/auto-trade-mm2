import sys
from unittest.mock import MagicMock

# Отключаем GUI-модули, вызывающие сбой Xlib на серверах GitHub
sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import json
import re
import subprocess
import time
from bs4 import BeautifulSoup
from seleniumbase import SB

P_PROTO = "https"
P_HOST = "supremevalues"
P_ZONE = "com"
BASE_URL = f"{P_PROTO}://{P_HOST}.{P_ZONE}"

PATHS = [
    "/mm2/sets",
    "/mm2/uniques",
    "/mm2/evos",
    "/mm2/ancients",
    "/mm2/vintages",
    "/mm2/chromas",
    "/mm2/godlies",
    "/mm2/legendaries",
    "/mm2/rares",
    "/mm2/uncommons",
    "/mm2/commons",
    "/mm2/pets",
    "/mm2/misc",
    "/mm2/untradables",
    "/mm2/events"
]

def parse_items_from_html(html):
    soup = BeautifulSoup(html, "html.parser")
    category_items = {}

    # 1. Пробуем парсить через карточки предметов (актуальная верстка Supreme Values)
    cards = soup.select(".item, .item-card, .card, [class*='item']")
    for card in cards:
        text = card.get_text("\n", strip=True)
        if "Value" in text:
            lines = [l.strip() for l in text.split("\n") if l.strip()]
            name = None
            val = None
            for line in lines:
                if line.startswith("Value"):
                    val = re.sub(r"^Value\s*[-:]\s*", "", line).strip()
                elif not name and not line.startswith(("Class", "Owner", "Award", "Rarity", "Demand", "Stability")):
                    name = line
            if name and val and name != val:
                category_items[name] = val

    # 2. Если карточки не сработали, идем по сплошному тексту страницы
    if not category_items:
        lines = [line.strip() for line in soup.get_text("\n").split("\n") if line.strip()]
        for i, line in enumerate(lines):
            if re.match(r"^Value\s*[-:]", line):
                val = re.sub(r"^Value\s*[-:]\s*", "", line).strip()
                if not val or i == 0:
                    continue
                name = lines[i - 1]
                if name.startswith(("Class", "Owner", "Award")) and i >= 2:
                    name = lines[i - 2]
                if name not in ["Owner -", "Award -", "Class -", "Extra Features:"]:
                    category_items[name] = val

    return category_items

def pass_cloudflare(sb):
    try:
        sb.solve_captcha()
        time.sleep(3)
    except Exception:
        pass

    if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
        for x, y in [(530, 310), (540, 330), (520, 290), (260, 310)]:
            subprocess.run(["xdotool", "mousemove", str(x), str(y), "click", "1"], check=False)
            time.sleep(0.8)
        time.sleep(4)

def scrape_supreme():
    items_db = {}
    total_count = 0

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)

        for path in PATHS:
            url = BASE_URL + path
            category = path.split("/")[-1]
            items_db[category] = {}

            print(f"Загрузка [{category}]: {url}", flush=True)
            try:
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                time.sleep(3)

                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    print("   Пробуем пройти капчу Cloudflare...", flush=True)
                    pass_cloudflare(sb)

                # Прокручиваем страницу вниз, чтобы подгрузились все JS-блоки
                sb.execute_script("window.scrollTo(0, document.body.scrollHeight);")
                time.sleep(1.5)

                html = sb.get_page_source()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare не пустил на {url}. Пропускаем...", flush=True)
                    continue

                parsed = parse_items_from_html(html)
                items_db[category] = parsed
                total_count += len(parsed)
                print(f"   Найдено предметов: {len(parsed)}", flush=True)

                time.sleep(1)

            except Exception as e:
                print(f"Ошибка при обработке {url}: {e}", flush=True)

    if total_count > 0:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(items_db, f, ensure_ascii=False, indent=2)
        print(f"✅ Успешно сохранено {total_count} предметов в data.json", flush=True)
    else:
        print("❌ Данные не собраны, файл data.json оставлен без изменений.", flush=True)

if __name__ == "__main__":
    scrape_supreme()
