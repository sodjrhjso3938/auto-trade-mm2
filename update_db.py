import sys
from unittest.mock import MagicMock

sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import base64
import json
import os
import re
import subprocess
import time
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

# JS-скрипт: находит каждую карточку предмета, разбирает все поля и берет ссылку на <img>
JS_EXTRACT_CARDS = """
return (() => {
    const results = [];
    const seen = new Set();
    
    // Ищем блоки-карточки, содержащие Value и картинку
    const candidates = Array.from(document.querySelectorAll('div, li, article, tr'));
    
    for (const el of candidates) {
        const text = (el.innerText || '').trim();
        if (!text.includes('Value -') && !text.includes('Value:')) continue;
        // Отсекаем слишком крупные родительские контейнеры (где больше 1 карточки)
        const valueMatches = text.match(/Value\\s*[-:]/g);
        if (!valueMatches || valueMatches.length !== 1) continue;
        
        const img = el.querySelector('img');
        const imgSrc = img ? (img.currentSrc || img.src || '') : '';
        
        const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);
        if (lines.length < 2) continue;
        
        // Первая строка — название предмета (очищаем от "| Contains - ...")
        let rawFirst = lines[0];
        let name = rawFirst.split('|')[0].trim();
        if (!name || seen.has(name) || ['Owner -', 'Award -', 'Class -', 'Extra Features:'].includes(name)) continue;
        
        // Собираем весь текст карточки в одну строку для точного разбора полей
        const flat = text.replace(/\\s+/g, ' ');
        
        const extractField = (regex) => {
            const m = flat.match(regex);
            return m ? m[1].trim() : '';
        };
        
        const val = extractField(/Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Range\\s*[-:]|Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const rangeVal = extractField(/Range\\s*[-:]\\s*(.+?)(?=\\s*(?:Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const stability = extractField(/Stability\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const demand = extractField(/Demand\\s*[-:]\\s*(.+?)(?=\\s*(?:Rarity\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const rarity = extractField(/Rarity\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const contains = extractField(/Contains\\s*[-:]\\s*(.+?)(?=\\s*(?:Value\\s*[-:]|Class\\s*[-:]|\\||$))/i);
        const changeVal = extractField(/Change in Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Inv\\. Controls|\\||$))/i);
        
        if (!val && !rarity) continue;
        
        seen.add(name);
        results.push({
            name: name,
            value: val,
            range: rangeVal,
            demand: demand,
            rarity: rarity,
            stability: stability,
            contains: contains,
            change: changeVal,
            imgUrl: imgSrc
        });
    }
    return results;
})();
"""

# JS-скрипт для скачивания картинки прямо из сессии браузера (в обход Cloudflare)
JS_DOWNLOAD_IMAGE = """
const url = arguments[0];
const callback = arguments[arguments.length - 1];
fetch(url)
    .then(r => r.blob())
    .then(blob => {
        const reader = new FileReader();
        reader.onloadend = () => callback(reader.result);
        reader.readAsDataURL(blob);
    })
    .catch(() => callback(null));
"""

def safe_filename(name):
    clean = re.sub(r'[\\/*?:"<>|]', "", name).strip()
    clean = re.sub(r'\s+', "_", clean)
    return clean or "item"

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
    all_rows = []
    downloaded_imgs = 0

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)
        sb.driver.set_script_timeout(20)

        for path in PATHS:
            url = BASE_URL + path
            category = path.split("/")[-1]
            cat_img_dir = os.path.join("images", category)
            os.makedirs(cat_img_dir, exist_ok=True)

            print(f"Загрузка [{category}]: {url}", flush=True)
            try:
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                time.sleep(3)

                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    print("   Пробуем пройти капчу Cloudflare...", flush=True)
                    pass_cloudflare(sb)

                # Плавный скролл страницы вниз, чтобы прогрузились lazy-load картинки
                sb.execute_script("window.scrollTo(0, document.body.scrollHeight / 2);")
                time.sleep(1)
                sb.execute_script("window.scrollTo(0, document.body.scrollHeight);")
                time.sleep(2)

                html = sb.get_page_source()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare не пустил на {url}. Пропускаем...", flush=True)
                    continue

                cards = sb.execute_script(JS_EXTRACT_CARDS)
                print(f"   Найдено карточек: {len(cards)}", flush=True)

                for item in cards:
                    name = item["name"]
                    img_url = item["imgUrl"]
                    img_rel_path = ""

                    if img_url and img_url.startswith("http"):
                        ext = ".png"
                        if ".webp" in img_url.lower():
                            ext = ".webp"
                        elif ".jpg" in img_url.lower() or ".jpeg" in img_url.lower():
                            ext = ".jpg"

                        fname = safe_filename(name) + ext
                        img_rel_path = f"images/{category}/{fname}"

                        # Скачиваем картинку только если её еще нет в репозитории
                        if not os.path.exists(img_rel_path):
                            data_url = sb.driver.execute_async_script(JS_DOWNLOAD_IMAGE, img_url)
                            if data_url and "," in data_url:
                                b64_data = data_url.split(",", 1)[1]
                                with open(img_rel_path, "wb") as img_f:
                                    img_f.write(base64.b64decode(b64_data))
                                downloaded_imgs += 1

                    # Формируем строку ровно в нужном формате списка полей
                    row = [
                        category,
                        name,
                        item["value"],
                        item["range"],
                        item["demand"],
                        item["rarity"],
                        item["stability"],
                        item["contains"],
                        item["change"],
                        img_rel_path
                    ]
                    all_rows.append(row)

                time.sleep(1)

            except Exception as e:
                print(f"Ошибка при обработке {url}: {e}", flush=True)

    if all_rows:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(all_rows, f, ensure_ascii=False, indent=2)
        print(f"✅ Сохранено {len(all_rows)} предметов в data.json (новых картинок: {downloaded_imgs})", flush=True)
    else:
        print("❌ Данные не собраны, файл data.json оставлен без изменений.", flush=True)

if __name__ == "__main__":
    scrape_supreme()
