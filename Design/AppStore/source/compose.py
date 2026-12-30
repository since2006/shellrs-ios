#!/usr/bin/env python3
"""The stores' pictures, from screenshots of the app: `../prompts/final-prompts.md` has the layout.

  compose.py <screenshots> <out> [iphone,ipad,duo,duo-cover,header,search,phone,tablet,feature]

<screenshots> holds zh/ and en/, each with <kind>-<page>.png: iphone, ipad, duo (iPhone Duo
open) and duo-cover (closed) for the App Store, phone and tablet for Google Play, and the
pages terminal, hosts, status, files and assistant. header and search, the App Store's
creative assets, are made from the iphone and ipad ones; feature, Google Play's feature graphic,
from the phone ones. Drawn by Chrome, without a window.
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
# The words of the creative assets: first, second, under them
ASSETS = {"zh": {"header": ("终端在手", "随时掌控", "SSH · 主机管理 · SFTP"),
                 "search": ("SSH · SFTP", "一手掌控", "主机管理 · 远程文件 · 端到端加密同步"),
                 "feature": ("终端在手", "随时掌控", "SSH · 服务器状态 · SFTP")},
          "en": {"header": ("Your terminal", "Anywhere", "SSH · Hosts · SFTP"),
                 "search": ("SSH & SFTP", "Within reach", "Hosts, files and end-to-end encrypted sync"),
                 "feature": ("Your terminal", "Anywhere", "SSH · Server status · SFTP")}}
# kind: width, height, the screenshot's width/height, tall layout?, the screen's corner
KINDS = {"iphone": (1206, 2622, 1206 / 2622, True, 118), "ipad": (2752, 2064, 4 / 3, False, 72), "duo": (2853, 2007, 2853 / 2007, False, 106),
         "duo-cover": (1398, 2034, 1398 / 2034, True, 150), "phone": (1080, 2160, 1080 / 2400, True, 64), "tablet": (2560, 1600, 1.6, False, 48),
         # Apple's safe areas: only what is in them shows everywhere, so the words are.
         "header": (3840, 1646, (1097, 493, 1646, 661)), "search": (3840, 2560, (836, 765, 2168, 1030)),
         "feature": (1024, 500)}
CSS = """*{margin:0;box-sizing:border-box}body{background:#F3F1EC;position:relative;overflow:hidden;-webkit-font-smoothing:antialiased}
div,img{position:absolute;white-space:nowrap}.t{font-weight:600;line-height:1}.b{font-family:'Helvetica Neue';font-weight:500;color:#1E2B32;line-height:1}.s{color:#4D565C;font-weight:500;line-height:1}"""


def device(x, top, sw, sh, edge, corners, shot):
    """A screenshot in a plain dark frame. [corners]: the screen's, from the top left clockwise."""
    outer = " ".join(f"{c + edge}px" for c in corners)
    inner = " ".join(f"{c}px" for c in corners)
    return f"""<div style="left:{x-edge}px;top:{top-edge}px;width:{sw+2*edge}px;height:{sh+2*edge}px;border-radius:{outer};background:#151719"></div><img src="file://{shot}" style="left:{x}px;top:{top}px;width:{sw}px;height:{sh}px;border-radius:{inner}">"""


def faces(lang):
    return ("'PingFang SC'", 600) if lang == "zh" else ("'Helvetica Neue'", 700)


def draw(kind, lang, n, name, body):
    """[body], on the background, to its picture."""
    w, h = KINDS[kind][:2]
    face, heavy = faces(lang)
    html = f"""<meta charset="utf-8"><style>{CSS}body{{width:{w}px;height:{h}px;font-family:{face}}}.t{{font-weight:{heavy}}}</style>{body}"""
    where = f"{OUT}/{'Google Play' if kind in ('phone', 'tablet', 'feature') else 'App Store'}/{kind}/{'zh-Hans' if lang == 'zh' else 'en'}"
    os.makedirs(where, exist_ok=True)
    src = f"{WORK}/page.html"
    open(src, "w").write(html)
    png = f"{where}/{n:02d}-{name}.png" if n else f"{where}/{name}.png"
    subprocess.run([CHROME, "--headless=new", f"--user-data-dir={WORK}/profile", "--no-first-run", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", f"--window-size={w},{h}", f"--screenshot={png}", f"file://{src}"], stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL, check=True)


def asset(kind, lang):
    """A creative asset: the words in the middle, an iPad under them and a phone on each side, off the bottom edge."""
    w, h, (sx, sy, sw, sh) = KINDS[kind]
    first, second, under = ASSETS[lang][kind]
    raw = f"{RAW}/{lang}"
    header = kind == "header"
    size = {"header": (188, 138), "search": (200, 176)}[kind][lang == "en"]
    small = {"header": 72, "search": 88}[kind]
    gap = size * 0.3
    # Words from the top of the safe area, the iPad right under them.
    words = f"""<div class="t" style="left:0;width:{w}px;text-align:center;top:{sy}px;font-size:{size}px;color:#1E2B32">{first}<span style="color:#007E73;margin-left:{gap}px">{second}</span></div>
<div class="s" style="left:0;width:{w}px;text-align:center;top:{sy+size+(48 if header else 62)}px;font-size:{small}px">{under}</div>"""
    top = sy + size + (48 if header else 62) + small + (92 if header else 130)
    pad = 1560 if header else 2080
    phone = 520 if header else 700
    side = 300 if header else 400
    left, right = ("hosts", "assistant") if header else ("status", "files")
    phones = "".join(device(x, side + 14, phone, phone * 2622 / 1206, 14, [118 * phone / 1206] * 4, f"{raw}/iphone-{name}.png")
                     for x, name in (((w - pad) / 2 - phone - 130, left), ((w + pad) / 2 + 130, right)))
    draw(kind, lang, 0, kind, phones + words + device((w - pad) / 2, top, pad, pad * 3 / 4, 20, [72 * pad / 2240] * 4, f"{raw}/ipad-files.png" if header else f"{raw}/ipad-hosts.png"))


def feature(lang):
    """Google Play's feature graphic: the words on the left, two phones on the right, off the bottom edge.
    No icon: Play shows it beside the graphic."""
    first, second, under = ASSETS[lang]["feature"]
    size, line = (88, 100) if lang == "zh" else (64, 74)
    left, top = 64, 118 if lang == "zh" else 138
    words = f"""<div class="b" style="left:{left}px;top:{top}px;font-size:34px">ShellRS</div>
<div class="t" style="left:{left-2}px;top:{top+58}px;font-size:{size}px;color:#1E2B32">{first}</div><div class="t" style="left:{left-2}px;top:{top+58+line}px;font-size:{size}px;color:#007E73">{second}</div>
<div class="s" style="left:{left}px;top:{top+58+2*line+14}px;font-size:25px">{under}</div>"""
    phone = 226
    phones = "".join(device(x, y, phone, phone * 2400 / 1080, 6, [64 * phone / 608] * 4, f"{RAW}/{lang}/phone-{name}.png")
                     for x, y, name in ((500, 52, "terminal"), (754, 100, "status")))
    draw("feature", lang, 0, "feature", words + phones)


def page(kind, lang, name):
    w, h, ratio, tall, corner = KINDS[kind]
    first, second, on_phone, on_tablet = PAGES[lang][name]
    shot = f"{RAW}/{lang}/{kind}-{name}.png"
    corners = None
    if kind == "duo-cover":
        # Too square for two lines of title over a whole device: one line, as wide as the device.
        top, edge = 492, 14
        sh = h - top - 64
        sw = sh * ratio
        x = (w - sw) / 2
        round_ = corner * sw / w
        # The spine's side is nearly square.
        corners = [18 * sw / w, round_, round_, 18 * sw / w]
        size = 118 if lang == "zh" else 84
        words = f"""<img src="file://{ICON}" style="left:{x-edge}px;top:{76}px;width:104px;border-radius:23px"><div class="b" style="left:{x+116}px;top:{95}px;font-size:66px">ShellRS</div>
<div class="t" style="left:{x-edge}px;top:{232}px;font-size:{size}px;color:#1E2B32">{first}<span style="color:#007E73;margin-left:{size*0.3}px">{second}</span></div><div class="s" style="left:{x-edge}px;top:{380 if lang == 'zh' else 356}px;font-size:46px">{on_phone}</div>"""
    elif tall:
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
    draw(kind, lang, list(PAGES[lang]).index(name) + 1, name, words + device(x, top, sw, sh, edge, corners or [round_] * 4, shot))


for kind in (sys.argv[3].split(",") if len(sys.argv) > 3 else KINDS):
    for lang in PAGES:
        if kind in ("header", "search"):
            asset(kind, lang)
        elif kind == "feature":
            feature(lang)
        else:
            for name in PAGES[lang]: page(kind, lang, name)
