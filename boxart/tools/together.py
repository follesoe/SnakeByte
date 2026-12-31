"""Boxes and cartridges in one picture: together.py PICTURES SMALL, with the pictures that layout.py has made

SMALL is the folder for the readmes. They are JPEGs in ordinary Git, so that nobody has to load the large ones to read a page.
"""
import subprocess, sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

FOLDER, SMALL = Path(sys.argv[1]), Path(sys.argv[2])
S = 6.4  # dots in a millimetre


def load(name):
    if name in made:
        return made[name]
    return Image.open(FOLDER / f'{name}.png').convert('RGBA')


made = {}  # pictures that are only needed here


def onto(canvas, picture, corners, light=1.0):
    """Puts a picture on four corners, clockwise from the upper left."""
    w, h = picture.size
    rows, right = [], []
    for (u, v), (x, y) in zip(((0, 0), (w, 0), (w, h), (0, h)), corners):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        right += [u, v]
    flat = picture.transform(canvas.size, Image.PERSPECTIVE, np.linalg.solve(np.array(rows), np.array(right)), Image.BICUBIC)
    r, g, b, a = flat.split()
    flat = Image.merge('RGBA', [c.point(lambda n: min(255, int(n * light))) for c in (r, g, b)] + [a])
    canvas.alpha_composite(flat)


def shadow(canvas, shape, blur, strong):
    mask = Image.new('L', canvas.size)
    ImageDraw.Draw(mask).polygon(shape, fill=strong)
    canvas.paste((0, 0, 0, 255), mask=mask.filter(ImageFilter.GaussianBlur(blur)))


def box(canvas, name, x, ground, w, h, d):
    """Seen a little from the left: the side is narrow, and what is farther away is smaller."""
    k = S * 2
    w, h, d = w * k, h * k, d * k
    x, ground = x * 2, ground * 2
    front = [(x, ground - h), (x + w * 0.93, ground - h * 0.965 - h * 0.012), (x + w * 0.93, ground - h * 0.022), (x, ground)]
    back = x - d * 0.62
    side = [(back, ground - h * 0.965 - h * 0.012), (x, ground - h), (x, ground), (back, ground - h * 0.022)]
    shadow(canvas, [(back + 30, ground - 30), (x, ground + 6), (x + w * 0.95, ground - h * 0.02), (x + w * 1.12, ground - h * 0.02 - 90), (x + w * 0.9, ground - h * 0.2)], 34, 235)
    shadow(canvas, [(back, ground - h * 0.03), (x, ground), (x + w * 0.93, ground - h * 0.02), (x + w * 0.93, ground - h * 0.02 + 14), (x, ground + 16), (back, ground)], 8, 220)
    onto(canvas, load(f'{name}-side').rotate(-90, expand=True), side, 0.72)
    onto(canvas, load(f'{name}-front'), front)
    ImageDraw.Draw(canvas).line([side[1], side[2]], fill=(255, 255, 255, 120), width=3)


def drawn(svg, w, h):
    file = FOLDER / 'part'
    file.with_suffix('.svg').write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{svg}</svg>')
    subprocess.run(['rsvg-convert', '-w', str(round(w * S * 2)), '-h', str(round(h * S * 2)), '-o', file.with_suffix('.png'), file.with_suffix('.svg')], check=True)
    picture = Image.open(file.with_suffix('.png')).convert('RGBA')
    file.with_suffix('.svg').unlink()
    file.with_suffix('.png').unlink()
    return picture


def gameboy_cartridge():
    ribs = ''.join(f'<path d="M{x} 1.5v10" stroke="#8a8c92" stroke-width=".5"/><path d="M{x + 0.5} 1.5v10" stroke="#c6c8ce" stroke-width=".3"/>' for x in (3, 4.8, 6.6, 47.4, 49.2))
    c = drawn(
        '<defs><linearGradient id="g" x2="1" y2="1"><stop offset="0" stop-color="#c2c4ca"/><stop offset="1" stop-color="#96989f"/></linearGradient></defs>'
        '<path d="M2.5 0H51V4.5H57V62.5Q57 65 54.5 65H2.5Q0 65 0 62.5V2.5Q0 0 2.5 0Z" fill="url(#g)" stroke="#6d6f76" stroke-width=".5"/>' + ribs
        + '<rect x="9" y="3" width="36" height="8.5" rx="4.2" fill="#a2a4ab" stroke="#83858c" stroke-width=".4"/>'
        '<rect x="6.3" y="15.8" width="44.4" height="39.4" rx="2.4" fill="#83858c"/><path d="M24.5 58.2h8l-4 4.6z" fill="#85878e" stroke="#c6c8ce" stroke-width=".25"/>', 57, 65,
    )  # fmt: skip
    return stuck(c, 'gameboy-label', 7.5, 17, 42, 37, 1.5)


def megadrive_cartridge():
    c = drawn(
        '<defs><linearGradient id="g" y2="1" x2="0"><stop offset="0" stop-color="#3a3c42"/><stop offset=".12" stop-color="#1c1d21"/><stop offset="1" stop-color="#101114"/></linearGradient></defs>'
        '<path d="M7 0H103Q110 0 110 7Q110 26 103.5 38Q101 43 101 50V72H9V50Q9 43 6.5 38Q0 26 0 7Q0 0 7 0Z" fill="url(#g)" stroke="#44464d" stroke-width=".7"/>'
        '<path d="M8 3H102" stroke="#5a5c64" stroke-width=".5"/><rect x="16.6" y="-2" width="76.8" height="65" rx="1.8" fill="#050506" stroke="#3a3c42" stroke-width=".3"/>'
        + ''.join(f'<path d="M{x} 9v24" stroke="#33353b" stroke-width="1.1"/>' for x in (5.5, 8.5, 11.5, 98.5, 101.5, 104.5)), 110, 72,
    )  # fmt: skip
    # the upper strip of the label is folded away over the top
    return stuck(c, 'megadrive-label', 17.65, 1.4 - 7.7, 74.7, 67.7, 1.5)


def stuck(cartridge, label, x, y, w, h, radius):
    k = S * 2
    paper = load(label).resize((round(w * k), round(h * k)), Image.LANCZOS)
    mask = Image.new('L', paper.size)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *paper.size), radius * k, fill=255)
    paper.putalpha(mask)
    layer = Image.new('RGBA', cartridge.size)
    layer.paste(paper, (round(x * k), round(y * k)))
    layer.paste((0, 0, 0, 0), (0, 0, layer.width, round(1.4 * k)))
    layer.putalpha(ImageChops.multiply(layer.getchannel('A'), cartridge.getchannel('A').point(lambda a: 255 if a > 200 else 0)))
    return Image.alpha_composite(cartridge, layer)


def xbox_case():
    """The case is made of green plastic that light goes through, and the cover is behind a clear sheet."""
    w, h, d, edge, k = 135, 190, 14, 3.2, 9.6
    plastic = '<defs><linearGradient id="g" x2="1" y2="1"><stop offset="0" stop-color="#7ddc3c"/><stop offset=".3" stop-color="#2f8f16"/><stop offset=".7" stop-color="#1f6e10"/><stop offset="1" stop-color="#4fb524"/></linearGradient></defs>'
    size = lambda a, b: (round(a * k), round(b * k))
    front = drawn(plastic + f'<rect width="{w}" height="{h}" rx="2" fill="url(#g)"/><rect x=".5" y=".5" width="{w - 1}" height="{h - 1}" rx="1.6" fill="none" stroke="#b9f58a" stroke-width=".35" opacity=".7"/>', w, h).resize(size(w, h), Image.LANCZOS)
    cover = load('xbox-front')
    cw, ch = w - edge - 0.8, h - 2 * edge
    front.paste(cover.resize(size(cw, ch), Image.LANCZOS), size(0.8, edge))
    shine = Image.new('L', front.size)
    ImageDraw.Draw(shine).polygon([size(w * 0.60, 0), size(w * 0.86, 0), size(w * 0.30, h), size(w * 0.04, h)], fill=15)
    front.paste((255, 255, 255, 255), mask=ImageChops.multiply(shine.filter(ImageFilter.GaussianBlur(26)), front.getchannel('A')))
    side = drawn(plastic + f'<rect width="{h}" height="{d}" fill="url(#g)"/>', h, d).resize(size(h, d), Image.LANCZOS)
    side.paste(load('xbox-side').resize(size(h - 2 * edge, d - 0.8), Image.LANCZOS), size(edge, 0.4))
    made['xbox-case-front'], made['xbox-case-side'] = front, side
    return 'xbox-case', w, h, d


def lying(canvas, picture, x, ground, turn):
    picture = picture.rotate(turn, Image.BICUBIC, expand=True)
    at = (round(x * 2), round(ground * 2 - picture.height))
    for away, blur, strong in ((26, 26, 0.75), (8, 7, 0.8)):
        mask = Image.new('L', canvas.size)
        mask.paste(picture.getchannel('A').point(lambda a: int(a * strong)), (at[0] + away // 2, at[1] + away))
        canvas.paste((0, 0, 0, 255), mask=mask.filter(ImageFilter.GaussianBlur(blur)))
    canvas.alpha_composite(picture, at)


def scene(w, h, *things):
    """An evening light on a wall and a table, and what is in front of it. Everything is drawn twice as large first."""
    y, x = np.mgrid[0 : h * 2, 0 : w * 2].astype(np.float32)
    glow = np.exp(-(((x / w - 1) / 0.75) ** 2 + ((y / h - 0.9) / 0.62) ** 2))
    floor = 1 / (1 + np.exp(-(y / h - 1.5) * 26))
    wall = np.stack([22 + 62 * glow, 20 + 46 * glow, 48 + 92 * glow], -1)
    ground = np.stack([26 + 40 * glow, 24 + 34 * glow, 44 + 52 * glow], -1)
    noise = np.random.default_rng(1983).normal(0, 1.6, (h * 2, w * 2, 1))
    canvas = Image.fromarray(np.clip(wall * (1 - floor[..., None]) + ground * floor[..., None] + noise, 0, 255).astype(np.uint8)).convert('RGBA')
    for put, *where in things:
        put(canvas, *where)
    return canvas.convert('RGB').resize((w, h), Image.LANCZOS)


def small(picture, name, width=1760):
    height = round(picture.height * width / picture.width)
    picture.convert('RGB').resize((width, height), Image.LANCZOS).save(SMALL / f'{name}.jpg', quality=88, subsampling=0, optimize=True)


def side_by_side(*names):
    """Unfolded: the back, the side and the front"""
    parts = [load(name) for name in names]
    parts[1] = parts[1].rotate(-90, expand=True)
    flat = Image.new('RGB', (sum(part.width for part in parts), parts[0].height))
    x = 0
    for part in parts:
        flat.paste(part.convert('RGB'), (x, 0))
        x += part.width
    return flat


together = scene(
    2900, 1500, (box, 'megadrive', 270, 1290, 122.5, 181, 28), (box, 'gameboy', 1790, 1200, 125, 125, 21),
    (lying, megadrive_cartridge(), 985, 1425, 4), (lying, gameboy_cartridge(), 2465, 1415, -7),
)  # fmt: skip
together.save(FOLDER / 'together.png', optimize=True)
small(together, 'boxes')
small(scene(1840, 1330, (box, 'megadrive', 210, 1225, 122.5, 181, 28), (lying, megadrive_cartridge(), 985, 1255, 4)), 'megadrive-box')
small(scene(1500, 1040, (box, 'gameboy', 230, 920, 125, 125, 21), (lying, gameboy_cartridge(), 1045, 965, -7)), 'gameboy-box', 1500)
small(load('megadrive-cover'), 'megadrive-cover')
name, *measures = xbox_case()
disc = load('xbox-disc').resize((round(118 * S * 2),) * 2, Image.LANCZOS)
xbox = scene(1840, 1390, (box, name, 170, 1285, *measures), (lying, disc, 1010, 1318, -9))
xbox.save(FOLDER / 'xbox.png', optimize=True)
small(xbox, 'xbox-box')
small(load('xbox-cover'), 'xbox-cover')
small(side_by_side('gameboy-back', 'gameboy-side', 'gameboy-front'), 'gameboy-cover')
