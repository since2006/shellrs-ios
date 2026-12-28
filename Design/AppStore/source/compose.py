#!/usr/bin/env python3
"""The stores' pictures, from screenshots of the app: `../prompts/final-prompts.md` has the layout.

  compose.py <screenshots> <out> [iphone,ipad,phone,tablet]

<screenshots> holds zh/ and en/, each with <kind>-<page>.png: the kinds above (iphone
and ipad for the App Store, phone and tablet for Google Play), and the pages terminal,
hosts, status, files and assistant. Drawn by Chrome, without a window.
"""
import os
import subprocess
import sys
import tempfile

RAW, OUT = map(os.path.abspath, sys.argv[1:3])
ICON = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../../ShellRS/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
WORK = tempfile.mkdtemp()
PAGES = {  # name: (first, second, under it on a phone, on a tablet)
    "zh": {"terminal": ("终端在手", "随时掌控", "随身 SSH 终端，连接你的服务器", "大屏终端，工具就在右边"),
           "hosts": ("所有主机", "井然有序", "分组管理，搜索直达，轻点连接", "分组管理，详情就在列表旁边"),
           "status": ("服务器状态", "一目了然", "CPU、内存、磁盘和网络，实时更新", "CPU、内存、磁盘和网络，实时更新"),
           "files": ("远程文件", "轻松打理", "SFTP 浏览、上传与下载，一站完成", "终端与 SFTP 文件，同屏协作"),
           "assistant": ("AI 助手", "就在终端旁", "查日志、找原因，用你自己的模型服务", "查日志、找原因，用你自己的模型服务")},
    "en": {"terminal": ("Your terminal", "Anywhere", "Connect to your servers with SSH.", "Room to work, with the tools on the right."),
           "hosts": ("Every host", "Organized", "Group, search, and connect in a tap.", "In groups, with details beside the list."),
           "status": ("Every server", "At a glance", "CPU, memory, disk and network, live.", "CPU, memory, disk and network, live."),
           "files": ("Remote files", "Made simple", "Browse, upload, and download with SFTP.", "Your terminal and SFTP files, side by side."),
           "assistant": ("AI assistant", "By your side", "Reads your logs. Uses your own model.", "Reads your logs. Uses your own model.")}}
# kind: width, height, the screenshot's width/height, tall layout?, the screen's corner
KINDS = {"iphone": (1206, 2622, 1206 / 2622, True, 118), "ipad": (2752, 2064, 4 / 3, False, 72), "phone": (1080, 2160, 1080 / 2400, True, 64), "tablet": (2560, 1600, 1.6, False, 48)}
CSS = """*{margin:0;box-sizing:border-box}body{background:#F3F1EC;position:relative;overflow:hidden;-webkit-font-smoothing:antialiased}
div,img{position:absolute;white-space:nowrap}.t{font-weight:600;line-height:1}.b{font-family:'Helvetica Neue';font-weight:500;color:#1E2B32;line-height:1}.s{color:#4D565C;font-weight:500;line-height:1}"""
def page(kind, lang, name):
    w, h, ratio, tall, corner = KINDS[kind]
    first, second, on_phone, on_tablet = PAGES[lang][name]
    shot = f"{RAW}/{lang}/{kind}-{name}.png"
    face = "'PingFang SC'" if lang == "zh" else "'Helvetica Neue'"
    heavy = 600 if lang == "zh" else 700
    if tall:
        k = w / 1206
        size = 202 * k if lang == "zh" else 164 * k
        lines = [314 * k, 314 * k + (206 if lang == "zh" else 184) * k]
        under = 750 * k if lang == "zh" else 712 * k
        if len(first) > 4 and lang == "zh": size = 190 * k
        top = 837 * k
        sh = h - top - 65 * k
        sw = sh * ratio
        x = (w - sw) / 2
        edge = 14 * k
        round_ = corner * sw / w
        words = f"""<img src="file://{ICON}" style="left:{110*k}px;top:{120*k}px;width:{142*k}px;border-radius:{32*k}px"><div class="b" style="left:{284*k}px;top:{151*k}px;font-size:{80*k}px">ShellRS</div>
<div class="t" style="left:{104*k}px;top:{lines[0]}px;font-size:{size}px;color:#1E2B32">{first}</div><div class="t" style="left:{104*k}px;top:{lines[1]}px;font-size:{size}px;color:#007E73">{second}</div>
<div class="s" style="left:{110*k}px;top:{under}px;font-size:{(49 if lang == 'zh' else 46)*k}px">{on_phone}</div>"""
    else:
        k = w / 2752
        size = (105 if lang == "zh" else 96) * k
        top = 322 * k
        sh = h - top - 62 * k
        sw = sh * ratio
        x = (w - sw) / 2
        edge = 22 * k
        round_ = corner * k
        words = f"""<img src="file://{ICON}" style="left:{x-edge}px;top:{88*k}px;width:{112*k}px;border-radius:{25*k}px"><div class="b" style="left:{x+130*k}px;top:{100*k}px;font-size:{94*k}px">ShellRS</div>
<div class="t" style="right:{x-edge}px;top:{80*k}px;font-size:{size}px;color:#1E2B32">{first}<span style="color:#007E73;margin-left:{44*k}px">{second}</span></div><div class="s" style="right:{x-edge}px;top:{212*k}px;font-size:{42*k}px">{on_tablet}</div>"""
    html = f"""<meta charset="utf-8"><style>{CSS}body{{width:{w}px;height:{h}px;font-family:{face}}}.t{{font-weight:{heavy}}}</style>{words}
<div style="left:{x-edge}px;top:{top-edge}px;width:{sw+2*edge}px;height:{sh+2*edge}px;border-radius:{round_+edge}px;background:#151719"></div><img src="file://{shot}" style="left:{x}px;top:{top}px;width:{sw}px;height:{sh}px;border-radius:{round_}px">"""
    where = f"{OUT}/{'App Store' if kind in ('iphone', 'ipad') else 'Google Play'}/{kind}/{'zh-Hans' if lang == 'zh' else 'en'}"
    os.makedirs(where, exist_ok=True)
    n = list(PAGES[lang]).index(name) + 1
    src = f"{WORK}/page.html"
    open(src, "w").write(html)
    png = f"{where}/{n:02d}-{name}.png"
    subprocess.run([CHROME, "--headless=new", f"--user-data-dir={WORK}/profile", "--no-first-run", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", f"--window-size={w},{h}", f"--screenshot={png}", f"file://{src}"], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL, check=True)
for kind in (sys.argv[3].split(",") if len(sys.argv) > 3 else KINDS):
    for lang in PAGES:
        for name in PAGES[lang]: page(kind, lang, name)
