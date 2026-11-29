"""The RaidFrames icon: the healer's cross, one arm's tip hurt.

Run from the addon folder: python -B .dev/make_icon.py media/RaidFrames-Icon.tga [preview folder]
(Pillow). It writes a 64x64 32-bit TGA, as the 1.12 client reads; with a
preview folder, two enlarged PNGs to look at. The look is the family's
(ActionBars' first): a dark round backdrop, the addons' orange, the part that
matters lit."""
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 256
ORANGE, ORANGE_HI, ORANGE_LO = (255, 158, 56), (255, 214, 150), (178, 110, 39)
DIM, DIM_HI, DIM_LO = (120, 92, 66), (170, 140, 110), (84, 64, 46)
BLACK = (0, 0, 0, 255)


def grid(d, g):  # RaidFrames: the healer's cross, one arm hurt
    arms = [(98, 40, 158, 216), (40, 98, 216, 158)]
    for x0, y0, x1, y1 in arms:
        d.rounded_rectangle((x0 - 7, y0 - 7, x1 + 7, y1 + 7), radius=16, fill=BLACK)
    for x0, y0, x1, y1 in arms:
        d.rounded_rectangle((x0, y0, x1, y1), radius=10, fill=ORANGE)
        g.rounded_rectangle((x0, y0, x1, y1), radius=10, fill=(255, 158, 56, 120))
    d.rounded_rectangle((184, 98, 216, 158), radius=10, fill=DIM)       # the right arm's tip: health missing
    d.rectangle((182, 98, 188, 158), fill=BLACK)
    d.rounded_rectangle((106, 48, 150, 62), radius=7, fill=ORANGE_HI)  # shine
    d.rounded_rectangle((48, 106, 92, 120), radius=7, fill=ORANGE_HI)


def render(draw):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(img).ellipse((6, 6, S - 6, S - 6), fill=(12, 10, 8, 235))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw(ImageDraw.Draw(layer), ImageDraw.Draw(glow))
    out = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(10)))
    out = Image.alpha_composite(out, layer)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((6, 6, S - 6, S - 6), fill=255)
    out.putalpha(Image.composite(out.getchannel("A"), Image.new("L", (S, S), 0), mask))
    return out.resize((64, 64), Image.LANCZOS)


small = render(grid)
small.save(sys.argv[1])
if len(sys.argv) < 3:
    sys.exit()
from pathlib import Path
out_dir = Path(sys.argv[2])
small.resize((256, 256), Image.NEAREST).save(out_dir / "preview_big.png")
# What the minimap shows: 20x20 on a green map.
bg = Image.new("RGBA", (40, 40), (90, 110, 80, 255))
bg.alpha_composite(small.resize((20, 20), Image.LANCZOS), (10, 10))
bg.resize((160, 160), Image.NEAREST).save(out_dir / "preview_minimap.png")
