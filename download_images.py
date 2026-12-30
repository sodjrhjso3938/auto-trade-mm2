import sys
from unittest.mock import MagicMock

sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import base64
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

# JS ищет все карточки с картинками (и <img>, и background-image)
JS_GET_IMAGES = """
return (() => {
    const items = [];
    const seen = new Set();
    const allEls = Array.from(document.querySelectorAll('div, li, article, tr'));

    for (const el of allEls) {
        const text = (el.innerText || '').trim();
        if (!text.includes('Value') && !text.includes('Rarity')) continue;
        const vCount = (text.match(/Value\\s*[-:]/gi) || []).length;
        if (vCount > 1) continue;

        let src = '';
        const img = el.querySelector('img');
        if (img) {
            src = img.getAttribute('data-src') || img.getAttribute('data-lazy-src') || img.currentSrc || img.src || '';
        }
        if (!src) {
            const bgEl = el.querySelector('[style*="background-image"]') || el;
            const bg = window.getComputedStyle(bgEl).backgroundImage;
            if (bg && bg.startsWith('url(')) {
                src = bg.slice(4, -1).replace(/["']/g, '');
            }
        }

        if (!src || src.startsWith('data:')) continue;
        if (src.startsWith('/')) src = window.location.origin + src;

        const firstLine = text.split('\\n')[0].split('|')[0].trim();
        if (!firstLine || firstLine.length > 60 || seen.has(firstLine)) continue;
        if (['Owner -', 'Award -', 'Class -', 'Your Inventory Value:'].includes(firstLine)) continue;

        seen.add(firstLine);
        items.push({ name: firstLine, url: src });
    }
    return items;
})();
"""

JS_FETCH_B64 = """
const url = arguments[0];
const cb = arguments[arguments.length - 1];
fetch(url)
    .then(r => r.blob())
    .then(blob => {
        const reader = new FileReader();
        reader.onloadend = () => cb(reader.result);
        reader.onerror = () => cb(null);
        reader.readAsDataURL(blob);
    })
    .catch(() => cb(null));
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

def download_all_images():
    saved_total = 0

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)
        sb.driver.set_script_timeout(20)

        for path in PATHS:
            url = BASE_URL + path
            category = path.split("/")[-1]
            cat_dir = os.path.join("images", category)
            os.makedirs(cat_dir, exist_ok=True)

            print(f"Картинки [{category}]: {url}", flush=True)
            try:
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                time.sleep(3)

                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    pass_cloudflare(sb)

                # Прокрутка всей страницы для загрузки картинок
                h = sb.execute_script("return document.body.scrollHeight || 3000;")
                for y in range(0, h + 600, 600):
                    sb.execute_script(f"window.scrollTo(0, {y});")
                    time.sleep(0.25)
                time.sleep(1.5)

                found = sb.execute_script(JS_GET_IMAGES)
                print(f"   Ссылок на фото найдено: {len(found)}", flush=True)

                for item in found:
                    fname = safe_filename(item["name"]) + ".png"
                    fpath = os.path.join(cat_dir, fname)

                    if os.path.exists(fpath):
                        continue

                    data_url = sb.driver.execute_async_script(JS_FETCH_B64, item["url"])
                    if data_url and "," in data_url:
                        raw = base64.b64decode(data_url.split(",", 1)[1])
                        if len(raw) > 100:
                            with open(fpath, "wb") as f:
                                f.write(raw)
                            saved_total += 1

            except Exception as e:
                print(f"Ошибка [{category}]: {e}", flush=True)

    print(f"✅ Всего скачано новых картинок: {saved_total}", flush=True)

if __name__ == "__main__":
    download_all_images()
