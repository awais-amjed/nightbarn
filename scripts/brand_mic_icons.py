"""Draws the mic badge (the Windows taskbar overlay) and the tray icon with it.

python3 scripts/brand_mic_icons.py TILE_PNG SMALL_TILE_PNG MATERIAL_ICONS_OTF

The tiles are nightbarn-tile.svg and nightbarn-tile-small.svg rendered at
2048px. Run by brand_icons.sh. Needs Pillow.
"""
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

RESOURCES = 'windows/runner/resources'
GREEN = (0x22, 0xC5, 0x5E, 255)  # CustomColors.success
INK = (0x05, 0x2E, 0x16, 255)  # CustomColors.onSuccess
MIC = chr(0xF8BD)  # Icons.mic_rounded
SS = 8  # supersampling
OVERLAY = 0.7  # the taskbar badge's disc, of Windows' fixed 16px slot
TRAY = 0.45  # the tray icon's badge, of the icon
SIZES = [16, 20, 24, 32, 40, 48, 64]


def badge(px, font_path, fill=1.0):
    """A green disc with the mic on a px-wide canvas, drawn large then shrunk."""
    big = px * SS
    image = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    disc = int(big * fill)
    o = (big - disc) / 2
    draw.ellipse((o, o, o + disc - 1, o + disc - 1), fill=GREEN)
    font = ImageFont.truetype(font_path, int(disc * 0.78))
    l, t, r, b = draw.textbbox((0, 0), MIC, font=font)
    at = (o + (disc - (r - l)) / 2 - l, o + (disc - (b - t)) / 2 - t)
    draw.text(at, MIC, font=font, fill=INK)
    return image.resize((px, px), Image.LANCZOS)


def tray(px, tile, font_path):
    """The tray icon with the badge in its bottom-right corner, and a clear
    ring round the badge so it reads apart from the logo."""
    big = px * SS
    base = tile.resize((big, big), Image.LANCZOS)
    size = int(big * TRAY)
    gap = max(int(big * 0.07), SS)
    x0 = big - size
    cut = Image.new('L', (big, big), 255)
    ImageDraw.Draw(cut).ellipse((x0 - gap, x0 - gap, big + gap, big + gap), fill=0)
    base.putalpha(ImageChops.multiply(base.getchannel('A'), cut))
    disc = badge(size // SS, font_path).resize((size, size), Image.LANCZOS)
    base.alpha_composite(disc, (x0, x0))
    return base.resize((px, px), Image.LANCZOS)


def save(frames, name):
    frames[-1].save(
        f'{RESOURCES}/{name}',
        sizes=[f.size for f in frames],
        append_images=frames[:-1],
    )


tile, small, font = sys.argv[1:]
tile = Image.open(tile).convert('RGBA')
small = Image.open(small).convert('RGBA')
save([badge(s, font, OVERLAY) for s in SIZES], 'mic_badge.ico')
save(
    [tray(s, small if s <= 24 else tile, font) for s in SIZES + [256]],
    'tray_icon_mic.ico',
)
