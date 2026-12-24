"""Assemble les catalogues d'images à partir des ciels rendus par Tools/scenes/sky.c."""
import json, pathlib, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
src, root = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).resolve().parent.parent
SCENES = "clear-day clear-night partly-day partly-night cloudy fog rain snow storm".split()
INFO = {"info": {"author": "xcode", "version": 1}}
def grade(image, mode, strength, gain=1.0):
    """Comprime les hautes lumières des ciels sombres pour garder le texte lisible."""
    if mode != "dark": return image
    a = np.asarray(image).astype(np.float32); peak = a.max(2, keepdims=True) / 255
    return Image.fromarray((a * (1 - strength * peak ** .8) * gain).round().astype(np.uint8))
def dump(path, value):
    path.parent.mkdir(parents=True, exist_ok=True); path.write_text(json.dumps(value, indent=2) + "\n")
def imageset(catalog, name, image, quality):
    folder = catalog / f"{name}.imageset"; folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / f"{name}.jpg", quality=quality, subsampling=0)
    dump(folder / "Contents.json", {"images": [{"filename": f"{name}.jpg", "idiom": "universal"}], **INFO})
app, shared = root / "App/Assets.xcassets", root / "Shared/Assets.xcassets"
dump(app / "Contents.json", INFO); dump(shared / "Contents.json", INFO)
for scene in SCENES:
    gain = .80 if scene == "snow" else 1.0  # la neige est le ciel le plus lumineux
    for mode in ("dark", "light"):
        imageset(app, f"sky-{scene}-{mode}", grade(Image.open(src / f"a-{scene}-{mode}.ppm"), mode, .26, gain), 84)
        imageset(shared, f"w-{scene}-{mode}", grade(Image.open(src / f"w-{scene}-{mode}.ppm"), mode, .42, gain), 86)
# Icône : un hublot ouvert sur le ciel, cerclé d'argent.
S = 2048
sky = Image.open(src / "icon.ppm").resize((1340, 1340), Image.LANCZOS)
icon = Image.new("RGB", (S, S), (8, 10, 13))
mask = Image.new("L", (1340 * 2, 1340 * 2), 0); ImageDraw.Draw(mask).ellipse((4, 4, 2675, 2675), fill=255)
at = (S - 1340) // 2
icon.paste(sky, (at, at), mask.resize((1340, 1340), Image.LANCZOS))
ring = Image.new("L", (S * 2, S * 2), 0); c = S; r = 1340 + 6
ImageDraw.Draw(ring).ellipse((c - r, c - r, c + r, c + r), outline=255, width=20)
icon.paste((174, 182, 194), (0, 0), ring.resize((S, S), Image.LANCZOS))
icon = icon.resize((1024, 1024), Image.LANCZOS)
folder = app / "AppIcon.appiconset"; folder.mkdir(exist_ok=True); icon.save(folder / "icon.png")
dump(folder / "Contents.json", {"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}], **INFO})
