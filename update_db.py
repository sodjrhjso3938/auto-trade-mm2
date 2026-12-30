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

BASE_URL = "https://" + "supremevalues" + ".com"

PATHS = [
    "/mm2/sets", "/mm2/uniques", "/mm2/evos", "/mm2/ancients",
    "/mm2/vintages", "/mm2/chromas", "/mm2/godlies", "/mm2/legendaries",
    "/mm2/rares", "/mm2/uncommons", "/mm2/commons", "/mm2/pets",
    "/mm2/misc", "/mm2/untradables", "/mm2/events"
]

JS_EXTRACT_ALL = """
return (() => {
    const rawBlocks = [];
    const seen = new Set();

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

        let imgSrc = '';
        const imgs = Array.from(bestCard.querySelectorAll('img'));
        for (const img of imgs) {
            const s = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
            if (!s || s.startsWith('data:')) continue;
            const low = s.toLowerCase();
            if (low.includes('logo') || low.includes('discord') || low.includes('twitter') || low.includes('roblox')) continue;
            imgSrc = s.startsWith('/') ? (window.location.origin + s) : s;
            break;
        }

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

        seen.add(name);
        rawBlocks.push({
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
    return rawBlocks;
})();
"""

JS_GRAB_IMG = """
const url = arguments[0];
const cb = arguments[arguments.length - 1];
const toCanvas = () => {
    try {
        const fn = url.split('/').pop().split('?')[0];
        const img = Array.from(document.querySelectorAll('img')).find(i => (i.currentSrc || i.src || '').includes(fn));
        if (!img) return null;
        img.scrollIntoView({ block: 'center' });
        if (!img.complete || img.naturalWidth === 0) return null;
        const c = document.createElement('canvas');
        c.width = img.naturalWidth; c.height = img.naturalHeight;
        c.getContext('2d').drawImage(img, 0, 0);
        return c.toDataURL('image/png');
    } catch (e) { return null; }
};
fetch(url, { cache: 'force-cache' })
    .then(r => r.ok ? r.blob() : Promise.reject())
    .then(b => { const rd = new FileReader(); rd.onloadend = () => cb(rd.result); rd.onerror = () => cb(toCanvas()); rd.readAsDataURL(b); })
    .catch(() => cb(toCanvas()));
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
    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)
        sb.driver.set_script_timeout(20)
        for path in PATHS:
            url = BASE_URL + path
            cat = path.split("/")[-1]
            os.makedirs(os.path.join("images", cat), exist_ok=True)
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
                cards = sb.execute_script(JS_EXTRACT_ALL)
                print(f"   Карточек: {len(cards)}", flush=True)
                for it in cards:
                    img_path = ""
                    if it["imgUrl"].startswith("http"):
                        img_path = f"images/{cat}/{safe_name(it['name'])}.png"
                        if not os.path.exists(img_path):
                            for _ in range(2):
                                b64 = sb.driver.execute_async_script(JS_GRAB_IMG, it["imgUrl"])
                                if b64 and "," in b64:
                                    raw = base64.b64decode(b64.split(",", 1)[1])
                                    if len(raw) > 100:
                                        with open(img_path, "wb") as out:
                                            out.write(raw)
                                        imgs_cnt += 1
                                        break
                                time.sleep(0.3)
                    rows.append([cat, it["name"], it["value"], it["range"], it["demand"], it["rarity"], it["stability"], it["contains"], it["change"], img_path])
            except Exception as e:
                print(f"Ошибка {cat}: {e}", flush=True)
    if rows:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(rows, f, ensure_ascii=False, indent=2)
        print(f"✅ Готово: {len(rows)} шт., новых фото: {imgs_cnt}", flush=True)

if __name__ == "__main__":
    scrape()
