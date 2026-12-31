import sys
from unittest.mock import MagicMock
sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import base64, json, os, re, subprocess, time
from selenium.webdriver.common.by import By
from seleniumbase import SB

BASE_URL = "https://" + "supremevalues" + ".com"
PATHS = [
    "/mm2/sets", "/mm2/uniques", "/mm2/evos", "/mm2/ancients",
    "/mm2/vintages", "/mm2/chromas", "/mm2/godlies", "/mm2/legendaries",
    "/mm2/rares", "/mm2/uncommons", "/mm2/commons", "/mm2/pets",
    "/mm2/misc", "/mm2/untradables", "/mm2/events"
]

JS_PARSE_EXACT = """
return (() => {
    const items = [], seen = new Set();
    let uid = 1;
    document.querySelectorAll('[data-grab-id]').forEach(e => e.removeAttribute('data-grab-id'));
    const cards = Array.from(document.querySelectorAll('.itemcolumn'));
    for (const card of cards) {
        const linkEl = card.querySelector('.itemlink');
        const headEl = card.querySelector('.itemhead');
        const btnEl = card.querySelector('button[data-name]');
        const cellEl = card.querySelector('.itemcell, .itemcell-exp');

        // Берем полное уникальное имя (из data-name с тегом ивента/года или из заголовка)
        const rawTitle = (linkEl ? linkEl.innerText : (headEl ? headEl.innerText : '')).trim();
        const fullBtnName = btnEl ? (btnEl.getAttribute('data-name') || '').trim() : '';
        const displayName = fullBtnName || rawTitle;
        if (!displayName) continue;

        // Уникальный ID карточки на сайте (например, Stickers_2025_Thanksgiving) — гарантирует 0 перезаписей
        const cellId = cellEl ? (cellEl.getAttribute('id') || '').trim() : '';
        const uniqueId = cellId || `${displayName}_${uid}`;
        if (seen.has(uniqueId)) continue;

        const bodyEl = card.querySelector('.itembody');
        const flatBody = (bodyEl ? bodyEl.innerText : '').replace(/\\s+/g, ' ');
        const valEl = card.querySelector('.itemvalue');
        const rangeEl = card.querySelector('.itemrange');
        const stabEl = card.querySelector('.itemstability');
        const containsEl = card.querySelector('.item-contains-row i');
        const originEl = card.querySelector('.itemorigin');
        const pctEl = card.querySelector('.sv-pctchange');
        const diffEl = card.querySelector('[class*="sv-diff-"]');

        const val = valEl ? valEl.innerText.trim() : (card.getAttribute('data-value') || '');
        const rangeVal = rangeEl ? rangeEl.innerText.trim() : '';
        const stability = stabEl ? stabEl.innerText.trim() : (card.getAttribute('data-stability') || '');
        const demand = card.getAttribute('data-demand') || '';
        let rarity = card.getAttribute('data-rarity') || '';
        if (!rarity) {
            const rMatch = flatBody.match(/Rarity\\s*[-:]\\s*([^\\s|]+)/i);
            if (rMatch) rarity = rMatch[1].trim();
        }
        let contains = containsEl ? containsEl.innerText.trim() : '';
        if (!contains && originEl) contains = 'Origin: ' + originEl.innerText.trim();
        let changeVal = '';
        if (diffEl && pctEl && diffEl !== pctEl) {
            changeVal = `(${diffEl.innerText.trim()}) ${pctEl.innerText.trim()}`;
        } else if (pctEl) {
            changeVal = pctEl.innerText.trim();
        }

        let imgUrl = '';
        const dataImg = btnEl ? (btnEl.getAttribute('data-image') || '').trim() : '';
        if (dataImg) {
            const cleanDataImg = dataImg.replace(/^\\/+/, '');
            imgUrl = window.location.origin + '/media/' + (cleanDataImg.endsWith('.webp') ? cleanDataImg : cleanDataImg + '.webp');
        }
        const imgEl = card.querySelector('img.itemimage');
        let grabId = '';
        if (imgEl) {
            grabId = 'item_' + (uid++);
            imgEl.setAttribute('data-grab-id', grabId);
            if (!imgUrl) {
                const rawSrc = imgEl.getAttribute('src') || '';
                if (rawSrc && !rawSrc.includes('N_A.webp')) imgUrl = new URL(rawSrc, window.location.href).href;
            }
        }

        seen.add(uniqueId);
        items.push({
            grabId, imgUrl, name: displayName, fileBaseName: uniqueId,
            value: val, range: rangeVal, demand, rarity, stability, contains, change: changeVal
        });
    }
    return items;
})();
"""

JS_FETCH_WEBP = """
const url = arguments[0], cb = arguments[arguments.length - 1];
fetch(url, { credentials: 'include' })
    .then(r => r.ok ? r.blob() : Promise.reject())
    .then(b => { const rd = new FileReader(); rd.onloadend = () => cb(rd.result); rd.onerror = () => cb(null); rd.readAsDataURL(b); })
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
                cards = sb.execute_script(JS_PARSE_EXACT)
                print(f"   Найдено карточек: {len(cards)}", flush=True)
                for it in cards:
                    img_rel_path = ""
                    grab_id = it.get("grabId", "")
                    img_url = it.get("imgUrl", "")
                    base_fn = safe_name(it.get("fileBaseName", it["name"]))
                    if img_url and "N_A.webp" not in img_url:
                        fname_webp = f"{base_fn}.webp"
                        fname_png = f"{base_fn}.png"
                        full_webp = os.path.join(cat_dir, fname_webp)
                        full_png = os.path.join(cat_dir, fname_png)
                        if os.path.exists(full_webp):
                            img_rel_path = f"database/images/{cat}/{fname_webp}"
                        elif os.path.exists(full_png):
                            img_rel_path = f"database/images/{cat}/{fname_png}"
                        else:
                            saved = False
                            for _ in range(2):
                                b64 = sb.driver.execute_async_script(JS_FETCH_WEBP, img_url)
                                if b64 and "," in b64:
                                    raw = base64.b64decode(b64.split(",", 1)[1])
                                    if len(raw) > 200:
                                        with open(full_webp, "wb") as out:
                                            out.write(raw)
                                        img_rel_path = f"database/images/{cat}/{fname_webp}"
                                        saved = True
                                        break
                                time.sleep(0.3)
                            if not saved and grab_id:
                                try:
                                    img_el = sb.driver.find_element(By.CSS_SELECTOR, f"img[data-grab-id='{grab_id}']")
                                    sb.execute_script("arguments[0].scrollIntoView({block: 'center'});", img_el)
                                    time.sleep(0.1)
                                    png_bytes = img_el.screenshot_as_png
                                    if png_bytes and len(png_bytes) > 200:
                                        with open(full_png, "wb") as out:
                                            out.write(png_bytes)
                                        img_rel_path = f"database/images/{cat}/{fname_png}"
                                        saved = True
                                except Exception:
                                    pass
                            if saved:
                                imgs_cnt += 1
                    rows.append([cat, it["name"], it["value"], it["range"], it["demand"], it["rarity"], it["stability"], it["contains"], it["change"], img_rel_path])
            except Exception as e:
                print(f"Ошибка {cat}: {e}", flush=True)
    if rows:
        db_file = os.path.join("database", "data.json")
        with open(db_file, "w", encoding="utf-8") as f:
            json.dump(rows, f, ensure_ascii=False, indent=2)
        print(f"✅ Готово: {len(rows)} шт. в {db_file}, новых фото: {imgs_cnt}", flush=True)

if __name__ == "__main__":
    scrape()
