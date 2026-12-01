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


# The first image: seen while scrolling, so it says what the addon does, in large words, beside the three views
# that matter most: the Overview, the sorting window and the panel.
def offer(n, title, note):
    return ('<div style="display:flex;align-items:center;gap:18px;height:82px;margin-bottom:12px;padding:0 18px;'
            'border-radius:16px;background:rgba(255,255,255,.55);box-shadow:0 4px 14px rgba(90,58,40,.14)">'
            '<span style="flex:none;width:50px;height:50px;border-radius:50%%;background:#5a3a28;color:#f2c14e;'
            'font:700 27px/1 Arial,sans-serif;font-variant-numeric:lining-nums;display:flex;align-items:center;justify-content:center">%d</span>'
            '<span><span style="display:block;font-size:29px;font-weight:700;line-height:1.2;color:#4a2e1f">%s</span>'
            '<span style="display:block;font-size:20px;line-height:1.35;color:#7a553d">%s</span></span></div>') % (n, title, note)


OFFERS = "".join(offer(i + 1, title, note) for i, (title, note) in enumerate([
    ("Know what to vendor or auction", "Your loot is sorted for you"),
    ("Sell and mail your loot fast", "To a vendor, or onto a letter to your bank alt"),
    ("See where gold comes and goes", "What you earn and what you spend"),
    ("Find what pays you most", "Your best zones, mobs and sellers"),
]))

# The big one: loot counts at once, because the total is gold and items together.
def term(words, strong=False):
    return '<span style="padding:7px 15px;border-radius:10px;font-size:27px;font-weight:700;%s">%s</span>' % (
        'background:#f2c14e;color:#3d2416' if strong else 'background:rgba(251,239,220,.14);color:#fbefdc', words)


def sign(mark):
    return '<span style="font-size:32px;font-weight:700;color:#f2c14e">%s</span>' % mark


HERO = ('<div style="height:214px;margin-bottom:16px;padding:18px 22px;border-radius:18px;background:#5a3a28;'
        'box-shadow:0 10px 26px rgba(60,35,20,.4)">'
        '<div style="font-size:36px;font-weight:700;line-height:1.22;color:#fbefdc">Watch your net worth grow<br>'
        'with <span style="color:#f2c14e">every item you loot</span></div>'
        '<div style="display:flex;align-items:center;gap:11px;margin-top:16px">'
        + term("Gold") + sign("+") + term("Items") + sign("=") + term("Net worth", True) +
        '</div><div style="margin-top:9px;font-size:19px;color:#e9cfae">Items count before you sell them</div></div>')


# keep: how much of the screenshot's height to show, from its top, in its own pixels
def view(src, left, top, width, keep=None):
    w, h = Image.open(os.path.join(HERE, "src", src + ".png")).size
    return ('<div class="shot" style="position:absolute;left:%dpx;top:%dpx;width:%dpx;height:%dpx;overflow:hidden;'
            'outline:3px solid rgba(255,255,255,.85);box-shadow:0 22px 48px rgba(60,35,20,.55)">'
            '<img src="src/%s.png" style="display:block;width:%dpx"></div>'
            ) % (left, top, width, round((keep or h) * width / w), src, width)


page("banner", 1600, 900, """
<div class="frame"></div>
<div style="position:absolute;left:60px;top:88px;display:flex;align-items:center;gap:24px">
  <img src="logo.svg" style="width:122px;height:122px;border-radius:25px;box-shadow:0 10px 24px rgba(90,58,40,.45)">
  <div>
    <h1 style="font-size:78px;line-height:1.1">Milk Money</h1>
    <div style="font-size:24px;font-weight:700;color:#9c6a43;white-space:nowrap">Your personal finance app for Azeroth</div>
  </div>
</div>
<div style="position:absolute;left:60px;top:240px;width:610px">""" + HERO + OFFERS + """</div>
""" + view("overview", 710, 76, 830, 800) + view("sorting", 1078, 506, 480) + view("panel", 708, 298, 420).replace("outline:3px solid rgba(255,255,255,.85);box-shadow:0 22px 48px rgba(60,35,20,.55)", "outline:6px solid #f2c14e;box-shadow:0 0 0 9px #5a3a28,0 0 44px 14px rgba(242,193,78,.65),0 30px 60px rgba(60,35,20,.6)"))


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
<img class="shot" src="src/panel.png" style="position:absolute;right:100px;top:320px;width:429px;height:508px">
<!-- Last loot, ringed and named: placed from the row's own pixels in the 338 x 400 shot, shown 1.269 times as big -->
<div style="position:absolute;left:1070px;top:713px;width:431px;height:40px;border:4px solid #f2c14e;border-radius:9px;box-shadow:0 0 0 2px #5a3a28,0 0 26px 6px rgba(242,193,78,.7)"></div>
<div style="position:absolute;right:100px;width:429px;top:884px;text-align:center;font-size:21px;line-height:1.35;color:#5a3a28"><b style="font-size:15px;letter-spacing:.14em;color:#fbefdc;background:#9c6a43;border-radius:999px;padding:3px 11px;margin-right:9px;vertical-align:2px">NEW</b><b>Last loot:</b> what you just made</div>
<div style="position:absolute;left:100px;width:860px;top:884px;text-align:center"><span class="hook" style="margin:0">Your bags are gold. Start counting it.</span></div>
""")


wide("overview", "Your net worth over time", "Watch what you own grow", "Without it, you only see your coin.",
     ["Gold plus everything unsold", "Every character, one total", "Hour by hour, day by day"])
wide("stats", "Stats", "Everything you've done, counted", "Every grind adds up.")
wide("zones", "Zones", "Find your gold mine", "Stop grinding broke zones.")
wide("mobs", "Mobs", "Know what every kill is worth", "Stop killing for pocket change.")
wide("spending", "Spending", "Find where your gold leaks", "Repairs. Flights. Fees. All of it.")
wide("sellers", "Best sellers", "Farm what actually pays", "Stop farming for vendor prices.")
wide("sorting", "Sell and sort", "Sorted for you, right when you need it", "Nothing sells by itself.")
wide("items", "Items", "Sell smart. Keep what matters.", "Never vendor a fortune again.")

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
<img class="shot" src="src/list.png" style="position:absolute;left:624px;top:306px;""" + sized("list", 352) + """">
<div style="position:absolute;left:340px;width:230px;top:500px;text-align:right;font-family:Georgia,serif;font-size:38px">A list</div>
<img class="shot" src="src/line.png" style="position:absolute;left:40px;top:848px;""" + sized("line", 1520) + """">
<div style="position:absolute;left:0;right:0;top:784px;text-align:center;font-family:Georgia,serif;font-size:38px">or a single line</div>
""")
