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

JS_EXTRACT_CARDS = """
return (() => {
    const results = [];
    const seen = new Set();
    
    const imgMap = new Map();
    const allImgs = Array.from(document.querySelectorAll('img'));
    for (const img of allImgs) {
        let src = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
        if (!src || src.startsWith('data:')) continue;
        if (src.startsWith('/')) src = window.location.origin + src;
        
        let parent = img.parentElement;
        for (let d = 0; d < 4 && parent; d++) {
            const pText = (parent.innerText || '').trim();
            if (pText.includes('Value') && (pText.match(/Value\\s*[-:]/gi) || []).length === 1) {
                const firstLine = pText.split('\\n')[0].split('|')[0].trim();
                if (firstLine && !imgMap.has(firstLine)) {
                    imgMap.set(firstLine, src);
                }
                break;
            }
            parent = parent.parentElement;
        }
    }

    const text = document.body ? document.body.innerText : "";
    const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);
    
    const ignoreNames = new Set([
        'Owner -', 'Award -', 'Class -', 'Extra Features:', 
        'Your Inventory Value:', 'MAIN PAGES:', 'TRADING:', 'CATEGORIES:'
    ]);

    for (let i = 0; i < lines.length; i++) {
        if (/Value\\s*[-:]/i.test(lines[i])) {
            const curLine = lines[i];
            if (curLine.includes('Your Inventory Value')) continue;
            
            let name = '';
            if (!/^Value\\s*[-:]/i.test(curLine) && curLine.includes('|')) {
                name = curLine.split('|')[0].trim();
            } else if (i > 0) {
                name = lines[i - 1].split('|')[0].trim();
                if (/^(Class|Owner|Award|Contains)\\s*[-:]/i.test(name) && i >= 2) {
                    name = lines[i - 2].split('|')[0].trim();
                }
            }
            
            if (!name || seen.has(name) || ignoreNames.has(name) || name.length > 60) continue;
            
            const block = lines.slice(Math.max(0, i - 2), Math.min(lines.length, i + 6)).join(' | ');
            
            const extract = (rx) => {
                const m = block.match(rx);
                return m ? m[1].trim() : '';
            };
            
            const val = extract(/Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Range\\s*[-:]|Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
            if (!val || val === '[N/A] View Inventory') continue;
            
            const rangeVal = extract(/Range\\s*[-:]\\s*(.+?)(?=\\s*(?:Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
            const stability = extract(/Stability\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
            const demand = extract(/Demand\\s*[-:]\\s*(.+?)(?=\\s*(?:Rarity\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
            const rarity = extract(/Rarity\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
            const contains = extract(/Contains\\s*[-:]\\s*(.+?)(?=\\s*(?:Value\\s*[-:]|Class\\s*[-:]|\\||$))/i);
            const changeVal = extract(/Change in Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Inv\\. Controls|\\||$))/i);
            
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
                imgUrl: imgMap.get(name) || ''
            });
        }
    }
    return results;
})();
"""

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
        time.sleep(0.2)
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

                    if img_url and img_url.startswith("http"):
                        ext = ".png"
                        if ".webp" in img_url.lower():
                            ext = ".webp"
                        elif ".jpg" in img_url.lower() or ".jpeg" in img_url.lower():
                            ext = ".jpg"

                        fname = safe_filename(name) + ext
                        img_rel_path = f"images/{category}/{fname}"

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
                                time.sleep(0.4)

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
