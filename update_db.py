import json
import time
from bs4 import BeautifulSoup
from playwright.sync_api import sync_playwright

# Базовый адрес собираем по частям
PROTOCOL = "https://"
DOMAIN = "supremevalues.com"
BASE_URL = PROTOCOL + DOMAIN

# Список разделов сайта (можно добавить или убрать нужные)
PATHS = [
    "/mm2/godlies",
    "/mm2/ancients",
    "/mm2/vintages",
    "/mm2/chromas",
    "/mm2/pets",
    "/mm2/legendaries",
    "/mm2/rares",
    "/mm2/uncommons",
    "/mm2/commons",
    "/mm2/misc"
]

# Итоговый список полных ссылок
URLS = [BASE_URL + path for path in PATHS]


def scrape_supreme():
    items_db = {}
    
    with sync_playwright() as p:
        browser = p.chromium.launch(
            headless=True,
            args=[
                "--disable-blink-features=AutomationControlled",
                "--no-sandbox",
                "--disable-dev-shm-usage"
            ]
        )
        
        context = browser.new_context(
            user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            viewport={"width": 1920, "height": 1080}
        )
        
        context.add_init_script("Object.defineProperty(navigator, 'webdriver', {get: () => undefined})")
        page = context.new_page()

        for url in URLS:
            print(f"Загрузка: {url}")
            try:
                page.goto(url, wait_until="domcontentloaded", timeout=60000)
                page.wait_for_timeout(7000) 
                
                html = page.content()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare заблокировал доступ к {url}. Пропускаем...")
                    continue

                soup = BeautifulSoup(html, "html.parser")
                
                cards = soup.select(".item-card, .card, .item")
                for card in cards:
                    name_el = card.select_one(".item-name, h3, .title")
                    val_el = card.select_one(".item-value, .value, b")
                    
                    if name_el and val_el:
                        name = name_el.get_text(strip=True)
                        raw_val = val_el.get_text(strip=True).replace("Value:", "").strip()
                        items_db[name] = raw_val
                        
                time.sleep(2)
                
            except Exception as e:
                print(f"Ошибка при обработке {url}: {e}")

        browser.close()

    if items_db:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(items_db, f, ensure_ascii=False, indent=2)
        print(f"✅ Успешно сохранено {len(items_db)} предметов в data.json")
    else:
        print("❌ Данные не собраны, файл data.json оставлен без изменений.")

if __name__ == "__main__":
    scrape_supreme()
