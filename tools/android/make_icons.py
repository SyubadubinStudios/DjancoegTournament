"""Builds the Android launcher icons (legacy + adaptive) and the 512 px Play Store icon from assets/icon/djancoeg-icon.png.

    python tools/android/make_icons.py
"""
from pathlib import Path
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/icon/djancoeg-icon.png"
RES = ROOT / "src/Djancoeg.Android/Resources"
PLAY = ROOT / "distribution/playstore/metadata/android"

src = Image.open(SRC).convert("RGBA")
W = src.width
# The icon is a blue rounded square on white; its blue field starts ~4% in.
inset = round(W * 0.045)
square = src.crop((inset, inset, W - inset, W - inset))
blue = square.getpixel((square.width // 2, round(square.height * 0.06)))[:3]


def up(img: Image.Image, size: int) -> Image.Image:
    out = img.resize((size, size), Image.LANCZOS)
    return out.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2)) if size > img.width else out


def rounded(img: Image.Image, radius_frac: float) -> Image.Image:
    from PIL import ImageDraw
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius=round(img.width * radius_frac), fill=255)
    out = img.copy()
    out.putalpha(mask)
    return out


def circle(img: Image.Image) -> Image.Image:
    from PIL import ImageDraw
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, img.width - 1, img.height - 1), fill=255)
    out = img.copy()
    out.putalpha(mask)
    return out


densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
for name, k in densities.items():
    d = RES / f"mipmap-{name}"
    d.mkdir(parents=True, exist_ok=True)
    legacy = round(48 * k)
    rounded(up(square, legacy), 0.16).save(d / "ic_launcher.png")
    circle(up(square, legacy)).save(d / "ic_launcher_round.png")
    # Adaptive foreground: 108 dp canvas, artwork inside the 72 dp safe zone (a little over, the badge is round).
    fg_size = round(108 * k)
    art = up(square, round(80 * k))
    fg = Image.new("RGBA", (fg_size, fg_size), blue + (255,))
    fg.paste(art, ((fg_size - art.width) // 2, (fg_size - art.height) // 2))
    fg.save(d / "ic_launcher_foreground.png")

anydpi = RES / "mipmap-anydpi-v26"
anydpi.mkdir(parents=True, exist_ok=True)
xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""
(anydpi / "ic_launcher.xml").write_text(xml, encoding="utf-8")
(anydpi / "ic_launcher_round.xml").write_text(xml, encoding="utf-8")
values = RES / "values"
values.mkdir(parents=True, exist_ok=True)
(values / "ic_launcher_background.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#%02X%02X%02X</color>\n</resources>\n' % blue,
    encoding="utf-8")

# Play Store hi-res icon: 512x512 32-bit PNG, full square (Play applies its own mask and shadow).
for lang in ("en-US", "id"):
    out = PLAY / lang / "images"
    out.mkdir(parents=True, exist_ok=True)
    up(square, 512).convert("RGB").save(out / "icon.png")
print("blue", blue)
