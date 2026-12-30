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

# JS-скрипт: находит каждую отдельную карточку через её ценник, игнорируя верхнюю панель инвентаря
JS_EXTRACT_CARDS = """
return (() => {
    const results = [];
    const seen = new Set();
    
    // Ищем все элементы, где напрямую написан ценник "Value -" или "Value:"
    const allEls = Array.from(document.querySelectorAll('*'));
    const valueNodes = allEls.filter(el => {
        if (el.children.length > 3) return false;
        const t = (el.innerText || '').trim();
        return /^Value\\s*[-:]/i.test(t);
    });

    for (const vNode of valueNodes) {
        // Поднимаемся вверх по дереву, чтобы найти общую карточку предмета (с картинкой и названием)
        let card = vNode.parentElement;
        let foundCard = null;
        
        for (let depth = 0; depth < 6 && card; depth++) {
            const text = (card.innerText || '').trim();
            // Если поднялись слишком высоко и захватили шапку инвентаря или соседнюю карточку — стоп
            if (text.includes('Your Inventory Value') || text.includes('MAIN PAGES')) break;
            
            const vCount = (text.match(/Value\\s*[-:]/gi) || []).length;
            if (vCount > 1) break;
            
            const img = card.querySelector('img');
            const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);
            
            if (img && lines.length >= 2) {
                foundCard = card;
            }
            card = card.parentElement;
        }
        
        if (!foundCard) continue;
        
        const text = (foundCard.innerText || '').trim();
        const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);
        
        let name = lines[0].split('|')[0].trim();
        if (!name || seen.has(name)) continue;
        if (['Owner -', 'Award -', 'Class -', 'Extra Features:', 'Your Inventory Value:'].includes(name)) continue;
        
        const img = foundCard.querySelector('img');
        let imgSrc = '';
        if (img) {
            imgSrc = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
            if (imgSrc.startsWith('/')) {
                imgSrc = window.location.origin + imgSrc;
            }
        }
        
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

# JS-скрипт для скачивания картинки прямо из браузера с таймаутом
JS_DOWNLOAD_IMAGE = """
const url = arguments[0];
const callback = arguments[arguments.length - 1];
const controller = new AbortController();
const timer = setTimeout(() => controller.abort(), 10000);

fetch(url, { signal: controller.signal, cache: 'force-cache' })
    .then(r => {
        clearTimeout(timer);
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.blob();
    })
    .then(blob => {
        const reader = new FileReader();
        reader.onloadend = () => callback(reader.result);
        reader.onerror = () => callback(null);
        reader.readAsDataURL(blob);
    })
    .catch(() => {
        clearTimeout(timer);
        callback(null);
    });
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

def scroll_page_step_by_step(sb):
    total_height = sb.execute_script("return document.body.scrollHeight || 3000;")
    for pos in range(0, total_height + 600, 600):
        sb.execute_script(f"window.scrollTo(0, {pos});")
        time.sleep(0.25)
    time.sleep(1.5)

def scrape_supreme():
    all_rows = []
    downloaded_imgs = 0

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)
        sb.driver.set_script_timeout(25)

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

                # Пошаговый скролл, чтобы все ленивые картинки успели загрузиться
                scroll_page_step_by_step(sb)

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

                    if img_url and img_url.startswith("http") and not img_url.startswith("data:"):
                        ext = ".png"
                        if ".webp" in img_url.lower():
                            ext = ".webp"
                        elif ".jpg" in img_url.lower() or ".jpeg" in img_url.lower():
                            ext = ".jpg"

                        fname = safe_filename(name) + ext
                        img_rel_path = f"images/{category}/{fname}"

                        # Скачиваем с 2 попытками, если файла ещё нет
                        if not os.path.exists(img_rel_path):
                            for attempt in range(2):
                                data_url = sb.driver.execute_async_script(JS_DOWNLOAD_IMAGE, img_url)
                                if data_url and "," in data_url:
                                    b64_data = data_url.split(",", 1)[1]
                                    raw_bytes = base64.b64decode(b64_data)
                                    if len(raw_bytes) > 100:
                                        with open(img_rel_path, "wb") as img_f:
                                            img_f.write(raw_bytes)
                                        downloaded_imgs += 1
                                        break
                                time.sleep(0.5)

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
