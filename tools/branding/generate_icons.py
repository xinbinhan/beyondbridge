"""Convert supplied artwork to platform icon formats. Requires Pillow."""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SOURCE = Path(__file__).with_name("app-icon.png")
im = Image.open(SOURCE).convert("RGBA")
resample = Image.Resampling.LANCZOS

def png(path, size):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    im.resize((size, size), resample).save(path)

for path in ("tools/beyondbridge/assets/beyondbridge.ico", "tools/beyondbridge-viewer/beyondbridge-viewer.ico"):
    im.resize((256, 256), resample).save(ROOT / path, sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
# macOS expects an inset rounded tile with transparent padding. Opaque full-canvas
# artwork gets an extra system mask/bezel; baking a black matte into alpha also
# produces dark fringes. Define the tile geometry here, without editing the mark.
def macos_icon():
    size, supersample = 1024, 4
    inset, radius = 100, 184
    canvas = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    canvas.paste(im.resize((size - 2 * inset, size - 2 * inset), resample), (inset, inset))
    alpha = Image.new("L", (size * supersample, size * supersample), 0)
    ImageDraw.Draw(alpha).rounded_rectangle(
        (inset * supersample, inset * supersample,
         (size - inset) * supersample - 1, (size - inset) * supersample - 1),
        radius=radius * supersample, fill=255,
    )
    canvas.putalpha(alpha.resize((size, size), resample))
    return canvas

mac_icon = macos_icon()
mac_icon.save(ROOT / "tools/branding/macos-app-icon.png")
for path in ("tools/beyondbridge/assets/appicon.icns", "tools/beyondbridge-streamer-macos/Support/viewericon.icns"):
    mac_icon.save(ROOT / path)
png("tools/beyondbridge/frontend/icon.png", 512)
png("tools/beyondbridge/assets/beyondbridge-32.png", 32)

# Platform tray templates represent the artwork's colored mark as alpha.
r, g, b, _ = im.split()
maxc = ImageChops.lighter(ImageChops.lighter(r, g), b)
minc = ImageChops.darker(ImageChops.darker(r, g), b)
mask = ImageChops.subtract(maxc, minc).point(lambda v: 0 if v < 40 else min(255, (v - 40) * 4))
android_mono = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
android_mono.putalpha(mask.resize((512, 512), resample))
mono_path = ROOT / "app/src/main/res/drawable-nodpi/bb_launcher_monochrome.png"
mono_path.parent.mkdir(parents=True, exist_ok=True)
android_mono.save(mono_path)
traydir = ROOT / "tools/beyondbridge/assets/tray"
traydir.mkdir(parents=True, exist_ok=True)
for size in (16, 18, 20, 24, 32, 36, 48, 64):
    alpha = mask.resize((size, size), resample)
    color = im.resize((size, size), resample)
    color.putalpha(alpha)
    color.save(traydir / f"online-{size}.png")
    standby = Image.new("RGBA", (size, size), (148, 163, 184, 0))
    standby.putalpha(alpha)
    standby.save(traydir / f"standby-{size}.png")
    mono = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mono.putalpha(alpha)
    mono.save(traydir / f"template-{size}.png")

for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    folder = ROOT / f"app/src/main/res/mipmap-{density}"
    for name in ("ic_launcher.webp", "ic_launcher_round.webp"):
        im.resize((size, size), resample).save(folder / name, lossless=True)
png("app/src/main/res/drawable-nodpi/bb_launcher_artwork.png", 512)
print("Generated Windows, macOS, Android, frontend and tray icons from supplied artwork.")
