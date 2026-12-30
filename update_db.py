import json
import re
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

def parse_items_from_html(html):
    soup = BeautifulSoup(html, "html.parser")
    # Получаем весь текст страницы построчно
    lines = [line.strip() for line in soup.get_text("\n").split("\n") if line.strip()]
    
    category_items = {}
    for i, line in enumerate(lines):
        # Ищем строки вида "Value - 4,300" или "Value - x3 T1 Legendaries"
        if line.startswith("Value -"):
            val = line.replace("Value -", "").strip()
            # Пропускаем пустой шаблон в шапке сайта ("Extra Features: Value -")
            if not val or i == 0:
                continue
                
            # Название предмета идет перед строкой "Value -" (иногда через строку "Class - ...")
            name = lines[i - 1]
            if name.startswith("Class -") and i >= 2:
                name = lines[i - 2]
                
            # Отсекаем системные заголовки
            if name not in ["Owner -", "Award -", "Class -", "Extra Features:"]:
                category_items[name] = val
                
    return category_items

def scrape_supreme():
    items_db = {}
    total_count = 0

    # Запускаем браузер в режиме UC (Undetected) с виртуальным дисплеем (xvfb=True)
    with SB(uc=True, test=True, xvfb=True) as sb:
        for path in PATHS:
            url = BASE_URL + path
            category = path.split("/")[-1]
            items_db[category] = {}
            
            print(f"Загрузка [{category}]: {url}")
            try:
                # Открываем с автоматической попыткой пройти проверку Cloudflare
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                
                # Если висит капча, пробуем кликнуть по ней
                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    sb.uc_gui_click_captcha()
                    time.sleep(5)

                html = sb.get_page_source()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare не пустил на {url}. Пропускаем...")
                    continue

                parsed = parse_items_from_html(html)
                items_db[category] = parsed
                total_count += len(parsed)
                print(f"   Найдено предметов: {len(parsed)}")
                
                time.sleep(2)
                
            except Exception as e:
                print(f"Ошибка при обработке {url}: {e}")

    if total_count > 0:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(items_db, f, ensure_ascii=False, indent=2)
        print(f"✅ Успешно сохранено {total_count} предметов в data.json")
    else:
        print("❌ Данные не собраны, файл data.json оставлен без изменений.")

if __name__ == "__main__":
    scrape_supreme()
