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
from selenium.webdriver.common.by import By
from seleniumbase import SB

BASE_URL = "https://" + "supremevalues" + ".com"

PATHS = [
    "/mm2/sets", "/mm2/uniques", "/mm2/evos", "/mm2/ancients",
    "/mm2/vintages", "/mm2/chromas", "/mm2/godlies", "/mm2/legendaries",
    "/mm2/rares", "/mm2/uncommons", "/mm2/commons", "/mm2/pets",
    "/mm2/misc", "/mm2/untradables", "/mm2/events"
]

# JS находит карточки и напрямую привязывает img.itemimage по классу и alt
JS_EXTRACT_CARDS = """
return (() => {
    const rawBlocks = [];
    const seen = new Set();
    let uid = 1;

    document.querySelectorAll('[data-grab-id]').forEach(e => e.removeAttribute('data-grab-id'));

    // Собираем карту всех img.itemimage по их атрибуту alt
    const itemImgs = Array.from(document.querySelectorAll('img.itemimage'));
    const altMap = new Map();
    for (const img of itemImgs) {
        const altName = (img.getAttribute('alt') || '').trim();
        if (altName && !altMap.has(altName.toLowerCase())) {
            altMap.set(altName.toLowerCase(), img);
        }
    }

    const nodes = Array.from(document.querySelectorAll('*')).filter(el => {
        if (el.children.length > 4) return false;
        const t = (el.innerText || '').trim();
        return /Value\\s*[-:]/i.test(t) || /Rarity\\s*[-:]/i.test(t);
    });

    for (const node of nodes) {
        let card = node;
        let bestCard = null;

        for (let d = 0; d < 6 && card; d++) {
            const t = (card.innerText || '').trim();
            if (t.includes('Your Inventory Value') || t.includes('MAIN PAGES')) break;

            const vCount = (t.match(/Value\\s*[-:]/gi) || []).length;
            const rCount = (t.match(/Rarity\\s*[-:]/gi) || []).length;
            if (vCount > 1 || rCount > 1) break;

            if (t.split('\\n').filter(Boolean).length >= 2) {
                bestCard = card;
            }
            card = card.parentElement;
        }

        if (!bestCard) continue;

        const text = (bestCard.innerText || '').trim();
        const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);

        let name = '';
        for (const line of lines) {
            const clean = line.split('|')[0].trim();
            if (!clean) continue;
            if (/^(Value|Range|Stability|Demand|Rarity|Class|Owner|Award|Contains|Change in Value|Inv\\. Controls|Extra Features|Your Inventory)/i.test(clean)) continue;
            name = clean;
            break;
        }

        if (!name || seen.has(name) || name.length > 65) continue;

        const flat = text.replace(/\\s+/g, ' ');
        const pick = (rx) => {
            const m = flat.match(rx);
            return m ? m[1].trim() : '';
        };

        const val = pick(/Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Range\\s*[-:]|Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const rangeVal = pick(/Range\\s*[-:]\\s*(.+?)(?=\\s*(?:Stability\\s*[-:]|Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const stability = pick(/Stability\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Rarity\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const demand = pick(/Demand\\s*[-:]\\s*(.+?)(?=\\s*(?:Rarity\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const rarity = pick(/Rarity\\s*[-:]\\s*(.+?)(?=\\s*(?:Demand\\s*[-:]|Stability\\s*[-:]|Change in Value|Inv\\. Controls|\\||$))/i);
        const contains = pick(/Contains\\s*[-:]\\s*(.+?)(?=\\s*(?:Value\\s*[-:]|Class\\s*[-:]|\\||$))/i);
        const changeVal = pick(/Change in Value\\s*[-:]\\s*(.+?)(?=\\s*(?:Inv\\. Controls|\\||$))/i);

        if (!val && !rarity) continue;

        // 1. Ищем img.itemimage внутри самой карточки
        let targetImg = bestCard.querySelector('img.itemimage');
        // 2. Если картинка вынесена в соседний блок — ищем по точному совпадению alt === name
        if (!targetImg && altMap.has(name.toLowerCase())) {
            targetImg = altMap.get(name.toLowerCase());
        }

        let grabId = '';
        let imgUrl = '';
        if (targetImg) {
            grabId = 'item_' + (uid++);
            targetImg.setAttribute('data-grab-id', grabId);
            imgUrl = targetImg.currentSrc || targetImg.src || '';
        }

        seen.add(name);
        rawBlocks.push({
            grabId: grabId,
            imgUrl: imgUrl,
            name: name,
            value: val,
            range: rangeVal,
            demand: demand,
            rarity: rarity,
            stability: stability,
            contains: contains,
            change: changeVal
        });
    }
    return { items: rawBlocks, totalImgTags: itemImgs.length };
})();
"""

JS_FETCH_WEBP = """
const url = arguments[0];
const cb = arguments[arguments.length - 1];
fetch(url, { credentials: 'include' })
    .then(r => r.ok ? r.blob() : Promise.reject())
    .then(b => {
        const rd = new FileReader();
        rd.onloadend = () => cb(rd.result);
        rd.onerror = () => cb(null);
        rd.readAsDataURL(b);
    })
    .catch(() => cb(null));
"""

def safe_name(name):
    return re.sub(r'\s+', "_", re.sub(r'[\\/*?:"<>|]', "", name).strip()) or "item"

def pass_cf(sb):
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

def scroll_all(sb):
    last_h = 0
    for _ in range(15):
        h = sb.execute_script("return document.body.scrollHeight || 3000;")
        for p in range(last_h, h + 500, 500):
            sb.execute_script(f"window.scrollTo(0, {p});")
            time.sleep(0.15)
        time.sleep(1.2)
        if sb.execute_script("return document.body.scrollHeight || 3000;") == h:
            break
        last_h = h

def scrape():
    rows, imgs_cnt = [], 0
    os.makedirs("database", exist_ok=True)

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)
        sb.driver.set_script_timeout(15)

        for path in PATHS:
            url = BASE_URL + path
            cat = path.split("/")[-1]
            cat_dir = os.path.join("database", "images", cat)
            os.makedirs(cat_dir, exist_ok=True)
            print(f"Загрузка [{cat}]...", flush=True)

            try:
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                time.sleep(3)
                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    pass_cf(sb)
                scroll_all(sb)

                if "Just a moment..." in sb.get_page_source():
                    print(f"⚠️ Пропуск {cat}", flush=True)
                    continue

                res = sb.execute_script(JS_EXTRACT_CARDS)
                cards = res.get("items", [])
                print(f"   Карточек: {len(cards)} | img.itemimage на стр: {res.get('totalImgTags')}", flush=True)

                for it in cards:
                    img_rel_path = ""
                    grab_id = it.get("grabId", "")
                    img_url = it.get("imgUrl", "")

                    if grab_id and "N_A.webp" not in img_url:
                        fname = f"{safe_name(it['name'])}.webp"
                        full_img_path = os.path.join(cat_dir, fname)
                        img_rel_path = f"database/images/{cat}/{fname}"

                        if not os.path.exists(full_img_path):
                            saved = False
                            # 1. Пробуем скачать оригинальный .webp через сессию браузера
                            if img_url.startswith("http"):
                                b64 = sb.driver.execute_async_script(JS_FETCH_WEBP, img_url)
                                if b64 and "," in b64:
                                    raw = base64.b64decode(b64.split(",", 1)[1])
                                    if len(raw) > 200:
                                        with open(full_img_path, "wb") as out:
                                            out.write(raw)
                                        saved = True

                            # 2. Запасной вариант — скриншот самой картинки
                            if not saved:
                                try:
                                    img_el = sb.driver.find_element(By.CSS_SELECTOR, f"img[data-grab-id='{grab_id}']")
                                    sb.execute_script("arguments[0].scrollIntoView({block: 'center'});", img_el)
                                    time.sleep(0.1)
                                    png_bytes = img_el.screenshot_as_png
                                    if png_bytes and len(png_bytes) > 200:
                                        fname = f"{safe_name(it['name'])}.png"
                                        full_img_path = os.path.join(cat_dir, fname)
                                        img_rel_path = f"database/images/{cat}/{fname}"
                                        with open(full_img_path, "wb") as out:
                                            out.write(png_bytes)
                                        saved = True
                                except Exception:
                                    pass

                            if saved:
                                imgs_cnt += 1
                            else:
                                img_rel_path = ""

                    rows.append([cat, it["name"], it["value"], it["range"],
it["demand"], it["rarity"], it["stability"],
it["contains"], it["change"], img_rel_path
])
except Exception as e:
print(f"Ошибка {cat}: {e}", flush=True)
if rows:
db_file = os.path.join("database", "data.json")
with open(db_file, "w", encoding="utf-8") as f:
json.dump(rows, f, ensure_ascii=False, indent=2)
print(f"✅ Готово: {len(rows)} шт. в {db_file}, новых фото: {imgs_cnt}", flush=True)
if name == "main":
scrape()
