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

JS_EXTRACT_ALL = """
return (() => {
    const results = [];
    const seen = new Set();

    const imgs = Array.from(document.querySelectorAll('img')).filter(img => {
        const src = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
        if (!src || src.startsWith('data:')) return false;
        const low = src.toLowerCase();
        if (low.includes('logo') || low.includes('discord') || low.includes('twitter') || low.includes('youtube') || low.includes('roblox')) return false;
        return true;
    });

    for (const img of imgs) {
        let card = img.parentElement;
        let validCard = null;

        for (let depth = 0; depth < 6 && card; depth++) {
            const text = (card.innerText || '').trim();
            if (text.includes('Your Inventory Value') || text.includes('MAIN PAGES')) break;

            const vMatches = (text.match(/Value\\s*[-:]/gi) || []).length;
            const rMatches = (text.match(/Rarity\\s*[-:]/gi) || []).length;

            if (vMatches > 1 || rMatches > 1) break;

            if ((vMatches === 1 || rMatches === 1) && text.split('\\n').filter(Boolean).length >= 2) {
                validCard = card;
            }
            card = card.parentElement;
        }

        if (!validCard) continue;

        const text = (validCard.innerText || '').trim();
        const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);

        let name = '';
        for (const line of lines) {
            const cleanLine = line.split('|')[0].trim();
            if (!cleanLine) continue;
            if (/^(Value|Range|Stability|Demand|Rarity|Class|Owner|Award|Contains|Change in Value|Inv\\. Controls|Extra Features)/i.test(cleanLine)) continue;
            name = cleanLine;
            break;
        }

        if (!name || seen.has(name) || name.length > 65) continue;

        let imgSrc = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
        if (imgSrc.startsWith('/')) imgSrc = window.location.origin + imgSrc;

        const flat = text.replace(/\\s+/g, ' ');
        const extract = (rx) => {
            const m = flat.match(rx);
            return m ? m[1].trim() : '';
        };

        const val = extract(/Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Range\\s*[-:]|Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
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
            imgUrl: imgSrc
        });
    }
    return results;
})();
"""

JS_GRAB_IMAGE = """
const url = arguments[0];
const callback = arguments[arguments.length - 1];

const toCanvasB64 = () => {
    try {
        const fileName = url.split('/').pop().split('?')[0];
        const img = Array.from(document.querySelectorAll('img')).find(i => (i.currentSrc || i.src || '').includes(fileName));
        if (!img) return null;
        img.scrollIntoView({ block: 'center' });
        if (!img.complete || img.naturalWidth === 0) return null;
        const canvas = document.createElement('canvas');
        canvas.width = img.naturalWidth;
        canvas.height = img.naturalHeight;
        const ctx = canvas.getContext('2d');
        ctx.drawImage(img, 0, 0);
        return canvas.toDataURL('image/png');
    } catch (e) {
        return null;
    }
};

fetch(url, { cache: 'force-cache' })
    .then(r => {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.blob();
    })
    .then(blob => {
        const reader = new FileReader();
        reader.onloadend = () => callback(reader.result);
        reader.onerror = () => callback(toCanvasB64());
        reader.readAsDataURL(blob);
    })
    .catch(() => callback(toCanvasB64()));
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

def full_scroll(sb):
    last_height = 0
    for _ in range(15):
        total_height = sb.execute_script("return document.body.scrollHeight || 3000;")
        for pos in range(last_height, total_height + 500, 500):
            sb.execute_script(f"window.scrollTo(0, {pos});")
            time.sleep(0.15)
        time.sleep(1.2)
        new_height = sb.execute_script("return document.body.scrollHeight || 3000;")
        if new_height == total_height:
            break
        last_height = total_height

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

                full_scroll(sb)

                html = sb.get_page_source()
                if "Just a moment..." in html or "Checking your browser" in html:
                    print(f"⚠️ Cloudflare не пустил на {url}. Пропускаем...", flush=True)
                    continue

                cards = sb.execute_script(JS_EXTRACT_ALL)
                print(f"   Найдено карточек: {len(cards)}", flush=True)

                for item in cards:
                    name = item["name"]
                    img_url = item["imgUrl"]
                    img_rel_path = ""

                    if img_url and img_url.startswith("http"):
                        fname = safe_filename(name) + ".png"
                        img_rel_path = f"images/{category}/{fname}"

                        if not os.path.exists(img_rel_path):
                            for _ in range(2):
                                data_url = sb.driver.execute_async_script(JS_GRAB_IMAGE, img_url)
                                if data_url and "," in data_url:
                                    b64_data = data_url.split(",", 1)[1]
                                    raw_bytes = base64.b64decode(b64_data)
                                    if len(raw_bytes) > 100:
                                        with open(img_rel_path, "wb") as img_f:
                                            img_f.write(raw_bytes)
                                        downloaded_imgs += 1
                                        break
                                time.sleep(0.3)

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
