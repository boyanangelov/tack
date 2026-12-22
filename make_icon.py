"""
Generate the Tack app icon in the Cybernetic style: a square-cornered sticky note
in ink hairlines with a diagonal-hatched tack header strip and note lines, on a
paper tile laid out on Apple's icon grid. Emits Resources/AppIcon.icns and
Resources/icon-1024.png.
"""
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw

PAPER = (255, 255, 255)
INK = (26, 26, 26)
EDGE = (205, 205, 205)  # keeps the white tile visible on light backgrounds

CANVAS = 1024


def _master():
    S = CANVAS * 2  # draw at 2x, downscale with Lanczos for crisp edges

    def box(*v):
        return [x * 2 for x in v]

    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Apple squircle tile (matching Apostil & Tasks Desktop)
    d.rounded_rectangle(box(100, 100, 924, 924), radius=370, fill=PAPER, outline=EDGE, width=8)

    # Square sticky note frame
    note = box(256, 240, 768, 784)
    header_bottom = 384 * 2

    # Diagonal-hatched top strip (the sticky tack band)
    band = [note[0], note[1], note[2], header_bottom]
    w, h = band[2] - band[0], band[3] - band[1]
    hatch = Image.new("RGBA", (w, h), PAPER)
    hd = ImageDraw.Draw(hatch)
    for x in range(-h, w, 72):
        hd.line([(x, h), (x + h, 0)], fill=INK, width=24)
    img.paste(hatch, band[:2])

    # Crisp square note border & header divider
    d.rectangle(note, outline=INK, width=56)
    d.line([(note[0], header_bottom), (note[2], header_bottom)], fill=INK, width=48)

    # Minimal ink note lines inside the sticky
    d.rectangle(box(336, 476, 688, 520), fill=INK)
    d.rectangle(box(336, 576, 616, 620), fill=INK)
    d.rectangle(box(336, 676, 512, 720), fill=INK)

    return img


_MASTER = None


def draw_icon(size):
    global _MASTER
    if _MASTER is None:
        _MASTER = _master()
    return _MASTER.resize((size, size), Image.LANCZOS)


def build_icns(output_path):
    output_path.parent.mkdir(parents=True, exist_ok=True)
    iconset = output_path.parent / "AppIcon.iconset"
    if iconset.exists():
        shutil.rmtree(iconset)
    iconset.mkdir()

    specs = [
        ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
    ]
    for name, size in specs:
        draw_icon(size).save(iconset / name)

    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(output_path)], check=True)
    shutil.rmtree(iconset)
    print(f"Icon saved to: {output_path}")


if __name__ == "__main__":
    here = Path(__file__).parent
    res = here / "Resources"
    res.mkdir(exist_ok=True)
    draw_icon(1024).save(res / "icon-1024.png")
    build_icns(res / "AppIcon.icns")
