import sys
from unittest.mock import MagicMock

sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import json
import subprocess
import time
from bs4 import BeautifulSoup
from seleniumbase import SB

PROTOCOL = "https://"
DOMAIN = "supremevalues.com"
BASE_URL = PROTOCOL + DOMAIN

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

def parse_items_from_html(html, debug=False):
    soup = BeautifulSoup(html, "html.parser")
    lines = [line.strip() for line in soup.get_text("\n").split("\n") if line.strip()]
    
    if debug:
        print("--- ТЕКСТ СТРАНИЦЫ (первые 35 строк) ---", flush=True)
        for idx, l in enumerate(lines[:35]):
            print(f"{idx}: {l}", flush=True)
        print("-----------------------------------------", flush=True)

    category_items = {}
    for i, line in enumerate(lines):
        if line.startswith("Value -"):
            val = line.replace("Value -", "").strip()
            if not val or i == 0:
                continue
                
            name = lines[i - 1]
            if name.startswith("Class -") and i >= 2:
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
        
        for index, path in enumerate(PATHS):
            url = BASE_URL + path
            category = path.split("/")[-1]
            items_db[category] = {}
            
            print(f"Загрузка [{category}]: {url}", flush=True)
            try:
                sb.uc_open_with_reconnect(url, reconnect_time=5)
                time.sleep(3)

                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    print("   Пробуем пройти капчу Cloudflare...", flush=True)
                    pass_cloudflare(sb)

                html = sb.get_page_source()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare не пустил на {url}. Пропускаем...", flush=True)
                    continue

                parsed = parse_items_from_html(html, debug=(index == 0))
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
