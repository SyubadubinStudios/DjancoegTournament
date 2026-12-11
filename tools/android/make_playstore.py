"""
Builds the Google Play store graphics in distribution/playstore/metadata/android/<locale>/images
(fastlane "supply" layout, also fine for uploading by hand in Play Console):

  featureGraphic.png        1024x500, required
  phoneScreenshots/*.png    1920x(capture height + 150), e.g. 1920x1350 from a 16:10 tablet; real Android captures
                            from distribution/playstore/captures/ (Play allows up to 2:1, sides 320..3840 px)
  sevenInchScreenshots/     same images (Play wants >= 1080 px on the short side for tablets)
  tenInchScreenshots/
  icon.png                  512x512 (made by tools/android/make_icons.py)

    python tools/android/make_playstore.py

Captures are taken on a device with installer/android/capture-screens.ps1. Each capture gets a caption ribbon in the
listing's language so the gallery reads like a feature list. Dibuat oleh Ariana Mischa Fadhila dari Syubadubin Studios.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "marketing"))
import make_marketing as mm  # noqa: E402  (shared lettering helpers and brand colours)
from PIL import Image  # noqa: E402

ROOT = mm.ROOT
PLAY = os.path.join(ROOT, "distribution", "playstore")
CAPTURES = os.path.join(PLAY, "captures")
LOCALES = {"en": "en-US", "id": "id"}

# capture file -> caption per language; order = gallery order (the first two are what most people see).
SHOTS = [
    ("menu.png", {"en": "Indonesia's most chaotic arena shooter", "id": "Arena tawuran paling rusuh se-Nusantara"}),
    ("game.png", {"en": "Touch controls built for thumbs", "id": "Kontrol sentuh pas di jempol"}),
    ("game-tps.png", {"en": "First and third person", "id": "Orang pertama & orang ketiga"}),
    ("campaign.png", {"en": "20-stage island campaign, 6 bosses", "id": "Kampanye 20 tahap, 6 bos"}),
    ("fighters.png", {"en": "17 fighters from legends to memes", "id": "17 jagoan, dari legenda sampai meme"}),
    ("setup.png", {"en": "Play offline against bots", "id": "Main offline lawan bot"}),
    ("browser.png", {"en": "LAN and online multiplayer", "id": "Main bareng via LAN & online"}),
    ("cutscene.png", {"en": "Illustrated, narrated story", "id": "Cerita bergambar & bernarasi"}),
]


def feature_graphic(lang):
    """1024x500. Play may overlay a play button in the middle and crops nothing, but keep text off the far edges."""
    wide = mm.trim_flat(mm.load("wide.jpg"))
    img = mm.cover(wide, 1024, 500, focus_y=0.45).convert("RGBA")
    # Left-to-right darkening behind the wordmark.
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    for x in range(560):
        a = int(190 * (1 - x / 560) ** 1.4)
        over.paste((10, 14, 40, a), (x, 0, x + 1, 500))
    img.alpha_composite(over)
    mm.sign_text(img, "DJANCOEG", (285, 175), 88)
    mm.sign_text(img, "TOURNAMENT", (285, 262), 40, fill=mm.KAPUR, shadow=mm.TARP)
    mm.plain_text(img, mm.TEXT[lang]["tagline"], (285, 318), 21, stroke=2)
    mm.ribbon(img, "ANDROID" if lang == "en" else "KINI DI ANDROID", (285, 392), 20, bg=mm.CABE)
    return img.convert("RGB")


BAND = 150  # caption band above the capture


def captioned(path, caption):
    """The whole capture (nothing of the HUD or touch controls cropped or covered) under a tarp-blue caption band."""
    shot = Image.open(path).convert("RGBA")
    h = round(shot.height * 1920 / shot.width)
    shot = shot.resize((1920, h), Image.LANCZOS)
    img = Image.new("RGBA", (1920, h + BAND), mm.TARP + (255,))
    img.paste(shot, (0, BAND))
    mm.ribbon(img, caption, (960, BAND // 2), 48, bg=mm.KUNING, fg=mm.ASPAL)
    return img.convert("RGB")


def main():
    for lang, locale in LOCALES.items():
        images = os.path.join(PLAY, "metadata", "android", locale, "images")
        os.makedirs(images, exist_ok=True)
        fg = feature_graphic(lang)
        fg.save(os.path.join(images, "featureGraphic.png"))
        print("wrote", os.path.relpath(os.path.join(images, "featureGraphic.png"), ROOT))
        n = 0
        for name, captions in SHOTS:
            src = os.path.join(CAPTURES, lang, name)
            if not os.path.exists(src):
                src = os.path.join(CAPTURES, name)
            if not os.path.exists(src):
                print("  (missing capture)", name)
                continue
            n += 1
            img = captioned(src, captions[lang])
            for kind in ("phoneScreenshots", "sevenInchScreenshots", "tenInchScreenshots"):
                d = os.path.join(images, kind)
                os.makedirs(d, exist_ok=True)
                img.save(os.path.join(d, f"{n}_{lang}.png"))
        print(f"{locale}: {n} screenshots")


if __name__ == "__main__":
    main()
