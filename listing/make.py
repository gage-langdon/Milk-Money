# Renders the CurseForge banner and screenshot cards from HTML with headless Edge.
#   python listing/make.py
import os, subprocess
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
OUT = os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)

CSS = """
*{box-sizing:border-box;margin:0;padding:0}
html,body{width:%(w)dpx;height:%(h)dpx;overflow:hidden}
body{background:linear-gradient(180deg,#f3e6d6 0%%,#e2c7aa 100%%);
 font-family:'Segoe UI',system-ui,sans-serif;color:#5a3a28;position:relative}
.frame{position:absolute;inset:18px;border:1px solid rgba(255,255,255,.7);border-radius:14px;pointer-events:none}
.eyebrow{font-size:20px;letter-spacing:.28em;text-transform:uppercase;color:#9c6a43;font-weight:600}
h1{font-family:Georgia,'Times New Roman',serif;font-weight:normal;color:#5a3a28;letter-spacing:.01em}
h2{font-family:Georgia,'Times New Roman',serif;font-weight:normal;color:#5a3a28;font-size:46px;line-height:1.15;margin:14px 0 18px}
p{font-size:23px;line-height:1.55;color:#6e4b37}
.rule{width:72px;height:2px;background:#b98a5e;margin:22px 0}
.shot{border-radius:10px;box-shadow:0 18px 44px rgba(90,58,40,.45),0 0 0 1px rgba(90,58,40,.25)}
ul{list-style:none;margin-top:8px}
li{font-size:22px;line-height:1.5;color:#6e4b37;padding-left:26px;position:relative;margin:8px 0}
.hook{display:inline-block;margin-top:30px;padding:12px 22px;border-radius:999px;background:#5a3a28;color:#fbefdc;font-size:22px;font-weight:600;letter-spacing:.01em}
h2.big{font-size:58px}
ul.big li{font-size:30px;margin:14px 0;color:#5a3a28}
ul.big li:before{top:17px;width:11px;height:11px}
.point{display:inline-block;margin-right:34px;font-size:23px;font-weight:600;color:#5a3a28}
.point:before{content:'';display:inline-block;width:9px;height:9px;transform:rotate(45deg);background:#b98a5e;margin-right:12px;vertical-align:3px}
li:before{content:'';position:absolute;left:2px;top:14px;width:9px;height:9px;transform:rotate(45deg);background:#b98a5e}
"""

def page(name, w, h, body):
    drip = ("<svg style='position:absolute;left:0;top:0' width='%d' height='70' viewBox='0 0 1600 70' preserveAspectRatio='none'>"
            "<path fill='#fff' d='M0 0H1600V18C1560 18 1552 24 1548 40C1544 56 1528 56 1526 40C1522 24 1500 20 1420 20"
            "C1330 20 1322 26 1318 34C1314 44 1302 44 1298 34C1294 26 1280 20 1180 20C1080 20 1072 28 1068 50C1065 66 1048 66 1046 50"
            "C1042 28 1030 20 900 20C780 20 772 24 768 32C764 40 752 40 748 32C744 24 730 20 600 20C470 20 462 26 458 44"
            "C455 60 438 60 436 44C432 26 420 20 300 20C180 20 172 24 168 32C164 40 152 40 148 32C144 24 120 18 0 18Z'/></svg>") % w
    html = "<html><head><meta charset='utf-8'><style>%s</style></head><body>%s%s</body></html>" % (CSS % {"w": w, "h": h}, drip, body)
    src = os.path.join(HERE, "_" + name + ".html")
    open(src, "w", encoding="utf8").write(html)
    out = os.path.join(OUT, name + ".png")
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--window-size=%d,%d" % (w, h), "--screenshot=" + out, "file:///" + src.replace("\\", "/")],
                   check=True, capture_output=True)
    os.replace(src, os.path.join(os.environ.get("TEMP", HERE), "_rr_" + name + ".html"))
    print(out)


page("banner", 1600, 520, """
<div class="frame"></div>
<img src="logo.svg" style="position:absolute;left:90px;top:110px;width:300px;height:300px;border-radius:44px;box-shadow:0 14px 34px rgba(90,58,40,.45)">
<div style="position:absolute;left:450px;top:118px;width:620px">
  <div class="eyebrow">World of Warcraft addon</div>
  <h1 style="font-size:96px;margin-top:8px">Milk Money</h1>
  <div class="rule"></div>
  <p style="font-size:30px;color:#5a3a28">See what you're worth at a glance.</p>
</div>
<img class="shot" src="src/panel.png" style="position:absolute;right:110px;top:44px;width:331px;height:432px">
""")


# A card: what it is, the headline, the hook, and the screenshot at 1400 wide. points: a row of short promises.
def wide(name, eyebrow, title, hook, points=(), extra=""):
    w, h = Image.open(os.path.join(HERE, "src", name + ".png")).size
    h, w = round(h * 1400 / w), 1400
    top = 320 if points else 270
    row = "".join('<span class="point">%s</span>' % p for p in points)
    page(name, 1600, top + h + 70, """
<div class="frame"></div>
<div style="position:absolute;left:100px;top:84px;width:1400px">
  <div class="eyebrow">%s</div>
  <h2 class="big" style="margin:10px 0 0">%s</h2>
  <div style="margin-top:20px">%s</div>
</div>
<div class="hook" style="position:absolute;right:100px;top:100px;margin:0">%s</div>
<img class="shot" src="src/%s.png" style="position:absolute;left:100px;top:%dpx;width:%dpx;height:%dpx">%s
""" % (eyebrow, title, row, hook, name, top, w, h, extra))


# The point of it all: the game shows coin, Milk Money shows everything you own.
def part(label, note):
    return ('<div style="display:flex;align-items:baseline;gap:18px;padding:13px 0;border-bottom:1px solid rgba(90,58,40,.18)">'
            '<span style="width:30px;font-size:30px;color:#b98a5e;font-weight:600">+</span>'
            '<span style="font-size:30px;font-weight:600;width:370px">%s</span>'
            '<span style="font-size:21px;color:#8a6247">%s</span></div>') % (label, note)


PARTS = "".join([part("Bag items to vendor", "what a merchant pays"),
                 part("Bag items to auction", "going price, less the cut"),
                 part("Auctions pending", "listed, not yet paid"),
                 part("In your mail", "gold and goods waiting"),
                 part("Your other characters", "bank alts and all")])

page("networth", 1600, 1000, """
<div class="frame"></div>
<div style="position:absolute;left:100px;top:86px;width:1400px">
  <div class="eyebrow">Net worth</div>
  <h2 style="font-size:68px;margin:10px 0 6px">How much gold are you sitting on?</h2>
  <p style="font-size:28px">The game shows your coin. It never adds up what you haven't sold yet.</p>
</div>
<div style="position:absolute;left:100px;top:310px;width:860px">
  <div style="display:flex;align-items:center;gap:18px;padding:0 0 13px;border-bottom:1px solid rgba(90,58,40,.18)">
    <span style="width:30px"></span><span style="font-size:30px;font-weight:600;width:370px">Your gold</span>
    <span style="font-size:19px;color:#fbefdc;background:#9c6a43;border-radius:999px;padding:4px 14px">all you saw before</span></div>
  """ + PARTS + """
  <div style="margin-top:22px;padding:18px 26px;border-radius:14px;background:#5a3a28;color:#fbefdc;display:flex;align-items:baseline;gap:20px">
    <span style="font-size:38px;color:#f2c14e">=</span>
    <span style="font-family:Georgia,serif;font-size:48px;color:#f2c14e">Your net worth</span>
    <span style="font-size:21px">every coin and every asset</span></div>
</div>
<img class="shot" src="src/panel.png" style="position:absolute;right:100px;top:300px;width:429px;height:560px">
<!-- Last loot, ringed and named: placed from the row's own pixels in the 312 x 407 shot, shown 1.376 times as big -->
<div style="position:absolute;left:1070px;top:737px;width:431px;height:41px;border:4px solid #f2c14e;border-radius:9px;box-shadow:0 0 0 2px #5a3a28,0 0 26px 6px rgba(242,193,78,.7)"></div>
<div style="position:absolute;right:100px;width:429px;top:884px;text-align:center;font-size:21px;line-height:1.35;color:#5a3a28"><b style="font-size:15px;letter-spacing:.14em;color:#fbefdc;background:#9c6a43;border-radius:999px;padding:3px 11px;margin-right:9px;vertical-align:2px">NEW</b><b>Last loot:</b> what you just made</div>
<div style="position:absolute;left:100px;width:860px;top:884px;text-align:center"><span class="hook" style="margin:0">Your bags are gold. Start counting it.</span></div>
""")


wide("overview", "Your net worth over time", "Watch what you own grow", "Without it, you only see your coin.",
     ["Gold plus everything unsold", "Every character, one total", "Hour by hour, day by day"])
wide("zones", "Zones", "Find your gold mine", "Stop grinding broke zones.")
wide("mobs", "Mobs", "Know what every kill is worth", "Stop killing for pocket change.")
wide("spending", "Spending", "Find where your gold leaks", "Repairs. Flights. Fees. All of it.")
wide("sellers", "Best sellers", "Farm what actually pays", "Stop farming for vendor prices.")
wide("items", "Items", "Sell smart. Keep what matters.", "Never vendor a fortune again.")

# The Sell button at a vendor, ringed. The ring is placed in the 961 wide crop's own pixels.
def ring(x, y, w, h):
    k = 1400 / 961
    return ('<div style="position:absolute;left:%dpx;top:%dpx;width:%dpx;height:%dpx;border:5px solid #f2c14e;border-radius:12px;'
            'box-shadow:0 0 0 3px #5a3a28,0 0 34px 8px rgba(242,193,78,.75)"></div>') % (
        100 + (x - 14) * k - 11, 320 + y * k - 11, w * k + 22, h * k + 22)


wide("sell", "One-click selling at any vendor", "Sell your loot in one click", "Junk is just the start.",
     ["Everything best sold to a vendor", "Kept items stay", "Better auction items stay"],
     extra=ring(111, 212, 323, 53))


# The panel's two layouts, last on the page.
def sized(name, width):
    w, h = Image.open(os.path.join(HERE, "src", name + ".png")).size
    return "width:%dpx;height:%dpx" % (width, round(h * width / w))


page("layouts", 1600, 960, """
<div class="frame"></div>
<div style="position:absolute;left:0;right:0;top:86px;text-align:center">
  <div class="eyebrow">Two layouts</div>
  <h2 class="big" style="margin:10px 0 6px">Your gold, your way</h2>
  <p style="font-size:28px">Show the panel as a list or as a single line.</p>
</div>
<img class="shot" src="src/list.png" style="position:absolute;left:624px;top:288px;""" + sized("list", 352) + """">
<div style="position:absolute;left:340px;width:230px;top:500px;text-align:right;font-family:Georgia,serif;font-size:38px">A list</div>
<img class="shot" src="src/line.png" style="position:absolute;left:50px;top:848px;""" + sized("line", 1500) + """">
<div style="position:absolute;left:0;right:0;top:784px;text-align:center;font-family:Georgia,serif;font-size:38px">or a single line</div>
""")
