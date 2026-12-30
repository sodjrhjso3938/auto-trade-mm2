import sys
from unittest.mock import MagicMock

sys.modules["pyautogui"] = MagicMock()
sys.modules["mouseinfo"] = MagicMock()

import json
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

# JS-скрипт, который выполняется прямо в "консоли" открытой страницы
JS_EXTRACT_SCRIPT = """
return (() => {
    const res = {};
    const text = document.body ? document.body.innerText : "";
    const lines = text.split('\\n').map(l => l.trim()).filter(Boolean);
    
    for (let i = 0; i < lines.length; i++) {
        if (/^Value\\s*[-:]/i.test(lines[i])) {
            const val = lines[i].replace(/^Value\\s*[-:]\\s*/i, '').trim();
            if (!val || i === 0) continue;
            let name = lines[i - 1];
            if (/^(Class|Owner|Award)\\s*[-:]/i.test(name) && i >= 2) {
                name = lines[i - 2];
            }
            if (!['Owner -', 'Award -', 'Class -', 'Extra Features:'].includes(name)) {
                res[name] = val;
            }
        }
    }
    return {
        items: res,
        preview: lines.slice(0, 25).join(' | '),
        totalLines: lines.length
    };
})();
"""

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
    items_db = {}
    total_count = 0

    with SB(uc=True, test=True, xvfb=True, proxy="socks5://127.0.0.1:40000") as sb:
        sb.set_window_size(1920, 1080)

        for idx, path in enumerate(PATHS):
            url = BASE_URL + path
            category = path.split("/")[-1]
            items_db[category] = {}

            print(f"Загрузка [{category}]: {url}", flush=True)
            try:
                sb.uc_open_with_reconnect(url, reconnect_time=6)
                time.sleep(4)

                if "Just a moment" in sb.get_title() or "Checking" in sb.get_page_source():
                    print("   Пробуем пройти капчу Cloudflare...", flush=True)
                    pass_cloudflare(sb)

                # Ждем появления текста и скроллим страницу
                sb.execute_script("window.scrollTo(0, document.body.scrollHeight);")
                time.sleep(2)

                data = sb.execute_script(JS_EXTRACT_SCRIPT)
                parsed = data.get("items", {})
                items_db[category] = parsed
                total_count += len(parsed)
                print(f"   Найдено предметов: {len(parsed)} (всего строк на стр: {data.get('totalLines')})", flush=True)

                # Если на первой странице 0 предметов, выводим что именно видит браузер
                if idx == 0 and len(parsed) == 0:
                    print(f"   [DEBUG] Текст страницы: {data.get('preview')}", flush=True)

                time.sleep(1)

            except Exception as e:
                print(f"Ошибка при обработке {url}: {e}", flush=True)

    if total_count > 0:
        with open("data.json", "w", encoding="utf-8") as f:
            json.dump(items_db, f, ensure_ascii=False, indent=2)
        print(f"✅ Успешно сохранено {total_count} предметов в data.json", flush=True)
    else:
        print("❌ Данные не собраны, файл data.json оставлен без изменений.", flush=True)

if __name__ == "__main__":
    scrape_supreme()
