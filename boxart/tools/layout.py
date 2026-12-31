"""Lays out the boxes and the labels, in millimetres: layout.py PAINTINGS OUT, and with xbox after it only those for the Xbox

PAINTINGS is the folder with what paint has painted. In OUT there will be a PDF in real size for each thing to print,
and a picture of each front. All letters become outlines, so the PDFs need no fonts.
"""
import base64, io, math, re, subprocess, sys
from pathlib import Path

import segno
import uharfbuzz as hb
from PIL import Image, ImageDraw

PAINTINGS, OUT = Path(sys.argv[1]), Path(sys.argv[2])
HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
PAGE = 'https://follesoe.github.io/SnakeByte/'
CREDIT = '© 2026 Claude & Jonas Follesoe'

# --- Sizes ------------------------------------------------------------------------------------------------------------
# Measure your own box, case and cartridge before you print. These are the only numbers to change.

GB_BOX = (125, 125, 21)  # width, height, depth
GB_LABEL = (42, 37, 1.5)  # width, height, radius of the corners
MD_COVER = (273, 181, 28)  # width of the whole cover, height, width of the spine
MD_LABEL = (74.7, 67.7, 7.7)  # width, height, how much of it is folded over the top edge
XBOX_COVER = (273, 183, 14)  # width of the whole cover, height, width of the spine
XBOX_DISC = (118, 22)  # across the disc, across the hole in its label
BLEED = 3

# --- Letters ----------------------------------------------------------------------------------------------------------

FONTS = Path('/System/Library/Fonts')


class Font:
    def __init__(self, file, number):
        self.face = hb.Face(hb.Blob.from_file_path(str(FONTS / file)), number)
        self.font = hb.Font(self.face)
        self.outlines = {}

    def shape(self, text):
        buffer = hb.Buffer()
        buffer.add_str(text)
        buffer.guess_segment_properties()
        hb.shape(self.font, buffer, {'kern': True, 'liga': False})
        return [(info.codepoint, place.x_advance / self.face.upem) for info, place in zip(buffer.glyph_infos, buffer.glyph_positions)]

    def width(self, text, size, tracking=0):
        glyphs = self.shape(text)
        return sum(a * size + tracking for _, a in glyphs) - tracking

    def outline(self, glyph):
        if glyph not in self.outlines:
            self.outlines[glyph] = self.font.draw_glyph_to_svg_path(glyph) if hasattr(self.font, 'draw_glyph_to_svg_path') else pen(self.font, glyph)
        return self.outlines[glyph]


def pen(font, glyph):
    parts = []
    draw = hb.DrawFuncs()
    draw.set_move_to_func(lambda x, y, d: d.append(f'M{x:g} {y:g}'))
    draw.set_line_to_func(lambda x, y, d: d.append(f'L{x:g} {y:g}'))
    draw.set_quadratic_to_func(lambda a, b, x, y, d: d.append(f'Q{a:g} {b:g} {x:g} {y:g}'))
    draw.set_cubic_to_func(lambda a, b, c, e, x, y, d: d.append(f'C{a:g} {b:g} {c:g} {e:g} {x:g} {y:g}'))
    draw.set_close_path_func(lambda d: d.append('Z'))
    font.draw_glyph(glyph, draw, parts)
    return ''.join(parts)


HEAVY = Font('HelveticaNeue.ttc', 9)
BOLD = Font('HelveticaNeue.ttc', 4)
PLAIN = Font('HelveticaNeue.ttc', 1)
TEXT = Font('Avenir Next Condensed.ttc', 5)
STRONG = Font('Avenir Next Condensed.ttc', 0)
FAT = Font('Supplemental/Futura.ttc', 4)


def text(font, words, x, y, size, fill, anchor='start', tracking=0, more=''):
    x -= {'start': 0, 'middle': 0.5, 'end': 1}[anchor] * font.width(words, size, tracking)
    scale, d = size / font.face.upem, []
    for glyph, advance in font.shape(words):
        if font.outline(glyph):
            d.append(f'<path transform="translate({x:.4f} {y:.4f}) scale({scale:.6f} {-scale:.6f})" d="{font.outline(glyph)}"/>')
        x += advance * size + tracking
    return f'<g fill="{fill}" {more}>{"".join(d)}</g>'


def outlined(font, words, x, y, size, fill, line, thick, anchor='start', tracking=0):
    around = f'stroke="{line}" stroke-width="{thick / size * font.face.upem:.2f}" stroke-linejoin="round"'
    return text(font, words, x, y, size, line, anchor, tracking, around) + text(font, words, x, y, size, fill, anchor, tracking)


def paragraph(font, words, x, y, width, size, fill, leading=1.28):
    lines, line = [], ''
    for word in words.split(' '):
        longer = f'{line} {word}'.strip()
        if font.width(longer, size) > width and line:
            lines.append(line)
            line = word
        else:
            line = longer
    lines.append(line)
    return ''.join(text(font, l, x, y + i * size * leading, size, fill) for i, l in enumerate(lines)), y + len(lines) * size * leading


def on_circle(font, words, x, y, radius, size, fill, tracking=0):
    """Around a circle, the middle of the words at the top"""
    angle, scale, d = -font.width(words, size, tracking) / 2 / radius, size / font.face.upem, []
    for glyph, advance in font.shape(words):
        half = advance * size / 2 / radius
        turn = angle + half
        d.append(
            f'<path transform="translate({x + radius * math.sin(turn):.4f} {y - radius * math.cos(turn):.4f}) rotate({math.degrees(turn):.3f})'
            f' translate({-advance * size / 2:.4f} 0) scale({scale:.6f} {-scale:.6f})" d="{font.outline(glyph)}"/>'
        )
        angle += 2 * half + tracking / radius
    return f'<g fill="{fill}">{"".join(d)}</g>'


# --- Pictures ---------------------------------------------------------------------------------------------------------

loaded = {}


def embed(picture, kind='JPEG'):
    data = io.BytesIO()
    picture.save(data, kind, **({'quality': 93, 'subsampling': 0} if kind == 'JPEG' else {'optimize': True}))
    return f'data:image/{kind.lower()};base64,{base64.b64encode(data.getvalue()).decode()}'


def painting(name):
    if name not in loaded:
        loaded[name] = Image.open(PAINTINGS / f'{name}.ppm').convert('RGB')
    return loaded[name]


def image(picture, x, y, w, h, kind='JPEG', more=''):
    return f'<image x="{x:.3f}" y="{y:.3f}" width="{w:.3f}" height="{h:.3f}" preserveAspectRatio="none" href="{embed(picture, kind)}" {more}/>'


def fill_with(picture, x, y, w, h, focus=0.5, level=0.5):
    """The part of a picture that fills this rectangle"""
    pw, ph = picture.size
    if pw / ph > w / h:
        cw = ph * w / h
        box = ((pw - cw) * focus, 0, (pw - cw) * focus + cw, ph)
    else:
        ch = pw * h / w
        box = (0, (ph - ch) * level, pw, (ph - ch) * level + ch)
    return image(picture.crop(tuple(round(v) for v in box)), x, y, w, h)


def shot(name):
    """A picture from the game, with sharp dots"""
    picture = Image.open(HERE.parent / 'shots' / f'{name}.png').convert('RGB')
    return picture.resize((picture.width * 5, picture.height * 5), Image.NEAREST)


# --- The name of the game, spelled by snakes as on the title screens ---------------------------------------------------

HEAD, TAIL, BODY = 188, 196, 204  # the first characters of each kind in SNAKE.CHR
STEP = [(0, -1), (-1, 0), (0, 1), (1, 0)]


def read_logo():
    source = (REPO / 'gameboy/src/mazes.c').read_text().split('logo[LOGO_ROWS]')[1]
    rows = [[int(n) for n in row.split(',')] for row in re.findall(r'\{([\d, ]+)\}', source)]
    snakes = []
    for top, row in enumerate(rows):
        for left, code in enumerate(row):
            if not TAIL <= code < BODY:
                continue
            x, y, way, cells = left, top, (code - TAIL) >> 1, [(left, top)]
            while True:
                x, y = x + STEP[way][0], y + STEP[way][1]
                following = rows[y][x]
                cells.append((x, y))
                if HEAD <= following < TAIL:
                    snakes.append((cells, way))
                    break
                # the drawing does not say in which direction the snake goes through a cell
                a, b = (following - BODY) >> 3, ((following - BODY) >> 1) & 3
                way = b if a == (way + 2) & 3 else a
    return snakes


SNAKES = read_logo()
LOGO = (30.2, 15.2)  # in cells
LINE = (56.2, 7.2)  # the same with both words on one line


def logo(x, y, width, line=False, glow='#000'):
    """The heads all look the way they do in the game."""
    size = width / (LINE if line else LOGO)[0]
    paths, heads = [], []
    for cells, way in SNAKES:
        if line and cells[0][1] > 6:
            cells = [(a + 28, b - 8) for a, b in cells]
        points = [(a + 0.6, b + 0.6) for a, b in cells]
        corners = [points[0]] + [p for o, p, n in zip(points, points[1:], points[2:]) if (p[0] - o[0], p[1] - o[1]) != (n[0] - p[0], n[1] - p[1])] + [points[-1]]
        d = f'M{corners[0][0]:g} {corners[0][1]:g}'
        for o, p, n in zip(corners, corners[1:], corners[2:]):
            r = 0.42
            before = [p[i] + max(-r, min(r, o[i] - p[i])) for i in (0, 1)]
            after = [p[i] + max(-r, min(r, n[i] - p[i])) for i in (0, 1)]
            d += f'L{before[0]:g} {before[1]:g}Q{p[0]:g} {p[1]:g} {after[0]:g} {after[1]:g}'
        paths.append(d + f'L{corners[-1][0]:g} {corners[-1][1]:g}')
        heads.append((points[-1], way))
    d = ''.join(paths)

    def stroke(colour, thick, more=''):
        return f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{thick}" stroke-linecap="round" stroke-linejoin="round" {more}/>'

    def head(point, way, layer):
        turn = [0, -90, 180, 90][way]
        shape = 'M-.62 .55C-.86 .1 -.72 -.5 -.34 -.78C-.16 -.92 .16 -.92 .34 -.78C.72 -.5 .86 .1 .62 .55C.4 .86 -.4 .86 -.62 .55Z'
        place = f'<g transform="translate({point[0]:g} {point[1]:g}) rotate({turn})">'
        if layer == 'shadow':
            return place + f'<path d="{shape}" fill="{glow}" stroke="{glow}" stroke-width=".62"/></g>'
        if layer == 'rim':
            return place + f'<path d="{shape}" fill="#fff6c8" stroke="#fff6c8" stroke-width=".3"/></g>'
        return (
            place + f'<path d="{shape}" fill="#0a5a1e" stroke="#063a14" stroke-width=".1"/><path d="{shape}" transform="scale(.84)" fill="#3fc63a"/>'
            '<path d="M0 .5L-.2 .12L0 -.3L.2 .12Z" fill="#ffd23a"/>'
            '<circle cx="-.4" cy="-.18" r=".23" fill="#fff"/><circle cx=".4" cy="-.18" r=".23" fill="#fff"/>'
            '<circle cx="-.38" cy="-.24" r=".12" fill="#180c08"/><circle cx=".38" cy="-.24" r=".12" fill="#180c08"/>'
            '<circle cx="-.13" cy="-.66" r=".05" fill="#063a14"/><circle cx=".13" cy="-.66" r=".05" fill="#063a14"/></g>'
        )

    all_heads = lambda layer: ''.join(head(p, w, layer) for p, w in heads)
    return (
        f'<g transform="translate({x:.3f} {y:.3f}) scale({size:.5f})">'
        + f'<g opacity=".55" transform="translate(.28 .34)">{stroke(glow, 1.5)}{all_heads("shadow")}</g>'
        + stroke(glow, 1.5) + all_heads('shadow') + stroke('#fff6c8', 1.14) + all_heads('rim')
        + stroke('#063a14', 0.94) + stroke('#12802a', 0.82) + stroke('#2fae32', 0.62, 'transform="translate(-.05 -.06)"')
        + stroke('#0a5a1e', 0.46, 'stroke-dasharray=".02 .74" style="stroke-linecap:round"') + stroke('#ffd23a', 0.3, 'stroke-dasharray=".02 .74"')
        + stroke('#c8f56a', 0.1, 'transform="translate(-.25 -.27)" opacity=".85"') + all_heads('face') + '</g>'
    )


# --- Parts ------------------------------------------------------------------------------------------------------------

serial = 0


def named():
    global serial
    serial += 1
    return f'n{serial}'


def rect(x, y, w, h, fill, more=''):
    return f'<rect x="{x:.3f}" y="{y:.3f}" width="{w:.3f}" height="{h:.3f}" fill="{fill}" {more}/>'


def gradient(stops, x1=0, y1=0, x2=0, y2=1):
    name = named()
    inside = ''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return name, f'<linearGradient id="{name}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{inside}</linearGradient>'


def clipped(inside, shape):
    name = named()
    return f'<clipPath id="{name}">{shape}</clipPath><g clip-path="url(#{name})">{inside}</g>'


SILVER = [(0, '#b9bcc6'), (0.18, '#e6e8ee'), (0.42, '#cdd0d9'), (0.62, '#f1f2f6'), (0.85, '#c4c7d1'), (1, '#a9acb8')]


def silver(x, y, w, h, upright=True):
    """Brushed metal"""
    name, defs = gradient(SILVER, 0, 0, 1 if upright else 0, 0 if upright else 1)
    lines, length = '', w if upright else h
    for i in range(int(length / 0.7)):
        at, tone = 0.35 + i * 0.7, ['#fff', '#8f93a3', '#fff', '#a4a8b6'][i * 7 % 4]
        lines += f'<path d="{f"M{x + at:.2f} {y}v{h}" if upright else f"M{x} {y + at:.2f}h{w}"}" stroke="{tone}" stroke-width=".12" opacity=".55"/>'
    return defs + rect(x, y, w, h, f'url(#{name})') + lines


def grid(x, y, w, h, step=4.2, left=0, top=0):
    """The black covers with their fine lines"""
    lines = ''
    for i in range(math.ceil((x - left) / step), math.floor((x + w - left) / step) + 1):
        lines += f'M{left + i * step:.3f} {y}v{h}'
    for i in range(math.ceil((y - top) / step), math.floor((y + h - top) / step) + 1):
        lines += f'M{x} {top + i * step:.3f}h{w}'
    return rect(x, y, w, h, '#08090d') + f'<path d="{lines}" stroke="#7d828f" stroke-width=".16" opacity=".62"/>'


# --- The names of the consoles ----------------------------------------------------------------------------------------
# Drawn by hand after the originals, on European boxes. The names and the logos belong to Nintendo, SEGA and Microsoft.
# Where the makers have their own names, it says HOMEBREW here.

GAME_BOY = (4313, 43, 766)  # length, top and bottom of the letters
GAME_BOY_LETTERS = (
    # G
    'M652 55C600 36 540 24 472 24C370 24 280 55 195 107C65 185 0 300 0 455C0 520 9 560 25 597C73 705 190 773 330 773C405 773 475 752 533 716L553 672L593 409H318L297 545H412'
    'L399 618C376 627 352 631 325 631C270 631 225 612 195 578C165 545 147 495 147 447C147 370 190 300 260 243C325 195 405 176 495 176C545 176 590 184 630 202Z',
    # A
    'M829 43H1012L1133 766H973L935 549H764L667 766H511ZM885 269L822 409H912Z',
    # M
    'M1318 43H1465L1540 439L1711 43H1889L1943 766H1795L1728 318L1558 766H1459L1354 362L1225 766H1060Z',
    # E
    'M2058 43H2470L2446 198H2186L2167 328H2394L2370 483H2144L2123 612H2382L2358 766H1943Z',
    # B
    'M2704 43H2979C3058 43 3159 122 3159 230C3159 287 3127 350 3079 399C3126 445 3152 496 3152 546C3152 654 3034 766 2924 766H2589Z'
    'M2832 199L2809 335H2912C2966 335 2997 296 2997 259C2997 226 2974 199 2929 199ZM2785 484L2763 629H2897C2959 629 2995 591 2995 552C2995 518 2966 484 2911 484Z',
    # O
    'M3526 36C3688 36 3811 186 3811 382C3811 594 3656 773 3475 773C3318 773 3191 625 3191 440C3191 224 3346 36 3526 36Z'
    'M3530 178C3436 178 3341 306 3341 455C3341 553 3394 633 3472 633C3568 633 3660 507 3660 372C3660 262 3607 178 3530 178Z',
    # Y
    'M3731 43H3901L3993 279L4139 43H4313L4045 465L4001 766H3852L3906 425Z',
)  # fmt: skip


def game_boy(x, y, tall, turn=0, colour='#40378c', anchor='start'):
    """The letters are as high as tall, and stand on y."""
    length, top, bottom = GAME_BOY
    left = {'start': 0, 'middle': 0.5, 'end': 1}[anchor] * length
    scale = tall / (bottom - top)
    letters = ''.join(f'<path d="{d}"/>' for d in GAME_BOY_LETTERS)
    return f'<g transform="translate({x} {y}) rotate({turn}) scale({scale:.6f}) translate({-left} {-bottom})" fill="{colour}">{letters}</g>'


EMBLEM = (3840, 617)
MEGA_DRIVE_LETTERS = (
    # above the line, and below it
    'M435 344H799Q835 344 835 386H435ZM435 399H508V521H435ZM598 399H671V521H598ZM761 399H835V521H761Z'  # M
    'M877 344H1141V386H877ZM877 399H951Q951 416 966 416H1128V453H951Q951 480 966 480H1141V521H928Q877 521 877 478Z'  # E
    'M1179 386Q1179 344 1216 344H1490V386ZM1179 399H1253V469Q1253 480 1264 480H1400A13.5 13.5 0 0 0 1400 453H1311V416H1440Q1490 416 1490 468Q1490 521 1440 521H1228Q1179 521 1179 478Z'  # G
    'M1527 386Q1527 344 1565 344H1787Q1823 344 1823 386ZM1527 399H1601V521H1527ZM1749 399H1823V521H1749V484H1615V436H1749Z'  # A
    'M1996 344H2268Q2305 344 2305 386H1996ZM1996 399H2070V521H1996ZM2230 399H2305V478Q2305 521 2257 521H2081V480H2219Q2230 480 2230 468Z'  # D
    'M2354 386Q2354 344 2391 344H2618Q2655 344 2655 386ZM2354 399H2427V521H2354ZM2581 399H2655V425Q2655 456 2622 471L2673 521H2585L2547 484H2444V436H2569Q2581 436 2581 424Z'  # R
    'M2699 344H2772V386H2699ZM2699 399H2772V521H2699Z'  # I
    'M2799 340H2881L2911 386H2829ZM3048 340H3130L3099 386H3018ZM2838 399H2919L2964 466L3009 399H3091L3010 521H2919Z'  # V
    'M3158 344H3422V386H3158ZM3158 399H3232Q3232 416 3247 416H3409V453H3232Q3232 480 3247 480H3422V521H3209Q3158 521 3158 478Z'  # E
)
# the left halves, from the middle of the top to the middle of the bottom
EDGE = [(1920, 0), (1823, 3), (1721, 14), (1611, 41), (1501, 86), (1412, 139), (1309, 182), (1220, 206), (1093, 226), (941, 236), (780, 241), (552, 237), (372, 245), (254, 265), (169, 291), (85, 326), (25, 372), (0, 414), (13, 465), (85, 533), (169, 572), (254, 592), (355, 605), (507, 616), (900, 617), (1920, 617)]  # fmt: skip
RIM = [(1438, 184), (1427, 174), (1412, 179), (1309, 216), (1203, 241), (1076, 260), (941, 272), (803, 277), (592, 277), (440, 280), (338, 288), (254, 306), (194, 328), (135, 364), (99, 427), (118, 473), (169, 512), (220, 534), (304, 558), (406, 575), (507, 582), (823, 586), (1920, 586)]  # fmt: skip
UNDER_OVAL = [(1438, 184), (1468, 206), (1527, 235), (1611, 260), (1721, 277), (1823, 285), (1920, 287)]
INSIDE = [(609, 309.5), (473, 311), (372, 319), (304, 334), (237, 359), (194, 389), (174, 427), (190, 465), (237, 504), (304, 528), (380, 542), (507, 551), (609, 552.5)]


def smooth(points, start='M'):
    """A soft line through all of the points"""
    p = [points[0], *points, points[-1]]
    d = f'{start}{p[1][0]:.1f} {p[1][1]:.1f}'
    for (ax, ay), (bx, by), (cx, cy), (dx, dy) in zip(p, p[1:], p[2:], p[3:]):
        d += f'C{bx + (cx - ax) / 6:.1f} {by + (cy - ay) / 6:.1f} {cx - (dx - bx) / 6:.1f} {cy - (dy - by) / 6:.1f} {cx:.1f} {cy:.1f}'
    return d


def mirrored(points):
    return [(EMBLEM[0] - x, y) for x, y in reversed(points)]


def chrome(stops):
    name, (top, bottom) = named(), (stops[0][0], stops[-1][0])
    inside = ''.join(f'<stop offset="{(y - top) / (bottom - top):.4f}" stop-color="{c}"/>' for y, c in stops)
    return f'url(#{name})', f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="0" y1="{top}" x2="0" y2="{bottom}">{inside}</linearGradient>'


def mega_drive(x, y, w):
    """The emblem of the console, w wide. The sky and the ground are mirrored in the chrome."""
    scale = w / EMBLEM[0]
    letters, a = chrome([(340, '#c9cfdd'), (386, '#dbe0e7'), (399, '#e2e7ea'), (432, '#f3f3f1'), (438, '#5f77b0'), (521, '#a4b0d3')])
    rim, b = chrome([(174, '#f5f5f2'), (262, '#a8b5d2'), (310, '#bcc6db'), (423, '#f0f1ee'), (429, '#5f77b0'), (545, '#c4cbdf'), (586, '#ebebed')])
    oval, c = chrome([(64, '#ecedec'), (210, '#a8b5d2'), (219, '#8c9dc6'), (228, '#5f77b0'), (246, '#7188bb')])
    outside = smooth(EDGE + mirrored(EDGE)[1:]) + 'Z'
    band = smooth(RIM + mirrored(RIM)[1:]) + smooth(mirrored(UNDER_OVAL)[::-1] + UNDER_OVAL[-2::-1], 'L') + 'Z'
    hollow = smooth(INSIDE) + smooth(mirrored(INSIDE), 'L') + 'Z'
    return (
        f'<g transform="translate({x} {y}) scale({scale:.6f})">{a}{b}{c}<path d="{outside}"/><path d="{band}" fill="{rim}"/><path d="{hollow}"/>'
        f'<ellipse cx="1920" cy="155" rx="385" ry="90.5" fill="{oval}"/>' + text(HEAVY, 'HOMEBREW', 1920, 199, 122, '#000', 'middle', 7)
        + ''.join(f'<circle cx="{at}" cy="427.5" r="47" fill="{letters}"/>' for at in (265.5, EMBLEM[0] - 265.5))
        + f'<path transform="translate(-8 0)" d="{MEGA_DRIVE_LETTERS}" fill="{letters}"/></g>'
    )


XBOX_LETTERS = (
    'M0 0H27L74.5 37L122 0H149L87 50L149 100H122L74.500 63L27 100H0L62 50Z',  # X
    'M173 0H276Q290 20 291 38L283 50L291 60Q289 82 276 100H173Q163 82 159.500 58H142V42H159.500Q163 18 173 0Z'
    'M184 16Q178 28 176 42H273Q272 28 266 16ZM176 58Q178 72 184 84H266Q272 72 273 58Z',  # B
    'M323 0H426Q458 50 426 100H323Q293 50 323 0ZM334 16Q315 50 334 84H415Q434 50 415 16Z',  # O
    'M450 0H477L524.5 37L572 0H599L537 50L599 100H572L524.500 63L477 100H450L512 50Z',  # X
)
XBOX_GREEN = '#9bd32b'


def xbox(x, y, tall, turn=0, anchor='start', colour=XBOX_GREEN):
    """The letters are as high as tall, and hang down from y."""
    left = {'start': 0, 'middle': 299.5, 'end': 599}[anchor]
    parts = ''.join(f'<path fill-rule="evenodd" d="{d}"/>' for d in XBOX_LETTERS)
    return f'<g transform="translate({x} {y}) rotate({turn}) scale({tall / 100:.5f}) translate({-left} 0)" fill="{colour}">{parts}</g>'


# The X, around 0: what of it is turned to the left, and its left leg. The right side is the same in a mirror.
X_WING = 'M-168 -143Q-88 -80 0 -52V22L-51 69V-20Q-104 -72 -168 -143Z'
X_LEG = 'M-51 -3V69Q-118 126 -206 177Q-122 96 -51 -3Z'
X_EDGE = 'M-168 -143Q-88 -84 0 -64V-52Q-88 -80 -168 -143Z'  # the upper edge, which catches the light
X_SIDE = 'M-51 -20V-3Q-122 96 -206 177Q-130 92 -51 -20Z'


def x_mark(x, y, w, turn=0):
    """The X beside the letters, w wide, cut like a stone"""
    mirror = 'transform="scale(-1 1)"'
    glow = named()
    left, a = gradient([(0, '#4f9a1c'), (0.5, '#8ccb2a'), (1, '#d6ea3f')], 0, 0, 0.6, 1)
    right, b = gradient([(0, '#2c7a1a'), (0.45, '#5fae24'), (1, '#c4e238')], 1, 0.1, 0.2, 1)
    leg, c = gradient([(0, '#2d6f14'), (0.45, '#77b826'), (1, '#c9e63a')], 1, 0, 0.2, 1)
    edge, d = gradient([(0, '#40502c'), (0.6, '#cfdccb'), (1, '#ffffff')], 0, 0, 1, 1)
    side, e = gradient([(0, '#e9f3e2'), (1, '#4f6b34')], 1, 0, 0, 1)
    return (
        f'<g transform="translate({x} {y}) rotate({turn}) scale({w / 414:.5f})">{a}{b}{c}{d}{e}'
        f'<radialGradient id="{glow}"><stop offset="0" stop-color="#dfe8dc" stop-opacity=".75"/><stop offset=".5" stop-color="#9aa89a" stop-opacity=".26"/><stop offset="1" stop-color="#000" stop-opacity="0"/></radialGradient>'
        f'<ellipse cx="34" cy="-52" rx="150" ry="112" fill="url(#{glow})"/>'
        f'<path d="{X_SIDE}" fill="url(#{side})"/><path d="{X_SIDE}" {mirror} fill="url(#{side})"/><path d="{X_LEG}" fill="url(#{leg})"/><path d="{X_LEG}" {mirror} fill="url(#{leg})"/>'
        f'<path d="{X_EDGE}" fill="url(#{edge})"/><path d="{X_EDGE}" {mirror} fill="url(#{edge})"/><path d="{X_WING}" fill="url(#{left})"/><path d="{X_WING}" {mirror} fill="url(#{right})"/></g>'
    )


def jewel(x, y, r):
    """The green stone in the corner of the cover, in its black ring. The X is cut into it."""
    base, light, gloss, soft = named(), named(), named(), named()
    mirror = 'transform="scale(-1 1)"'
    wing, a = gradient([(0, '#5b9f1e', ), (0.5, '#8fc52c'), (1, '#c2dc34')], 0, 0, 0.7, 1)
    dark, b = gradient([(0, '#a9cf35'), (0.55, '#6fb024'), (1, '#c9dd3a')], 0, 0, 0.8, 1)
    leg, c = gradient([(0, '#4f8f1c'), (0.5, '#a4cb33'), (1, '#e6ee52')], 1, 0, 0.3, 1)
    shape = 'M-68 -34C-86 -12 -92 6 -93 18C-84 -6 -62 -22 -32 -26C-46 -34 -56 -37 -68 -34Z'
    return (
        f'{a}{b}{c}<radialGradient id="{base}" cx=".62" cy=".62" r=".72"><stop offset="0" stop-color="#f7f56a"/><stop offset=".34" stop-color="#e2ec45"/><stop offset=".66" stop-color="#93c92f"/><stop offset=".92" stop-color="#4b9a20"/><stop offset="1" stop-color="#2c6c14"/></radialGradient>'
        f'<radialGradient id="{light}" cx=".72" cy=".74" r=".42"><stop offset="0" stop-color="#ffffff"/><stop offset=".35" stop-color="#ffffe4" stop-opacity=".92"/><stop offset="1" stop-color="#f6f668" stop-opacity="0"/></radialGradient>'
        f'<linearGradient id="{gloss}" x1="0" y1="0" x2="1" y2=".4"><stop offset="0" stop-color="#fff" stop-opacity=".85"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>'
        f'<linearGradient id="{soft}" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8a928a"/><stop offset=".3" stop-color="#2a2f2a"/><stop offset="1" stop-color="#101310"/></linearGradient>'
        f'<g transform="translate({x} {y}) scale({r / 100:.5f})"><circle r="117.500" fill="#050705" stroke="url(#{soft})" stroke-width="1.2"/><circle r="103" fill="none" stroke="#1c221c" stroke-width="3"/>'
        f'<circle r="100" fill="url(#{base})" stroke="#c6e04a" stroke-width="1.6"/><circle r="99" fill="url(#{light})"/>'
        f'<g transform="translate(0 -7) scale(.292)"><path d="{X_LEG}" fill="url(#{leg})" opacity=".92"/><path d="{X_LEG}" {mirror} fill="url(#{leg})" opacity=".8"/><path d="{X_WING}" fill="url(#{wing})" opacity=".95"/><path d="{X_WING}" {mirror} fill="url(#{dark})" opacity=".95"/>'
        '<path d="M-168 -143Q-88 -84 0 -56Q88 -84 168 -143" fill="none" stroke="#fdffd8" stroke-width="6" stroke-linejoin="round" opacity=".95"/><path d="M-206 177Q-126 94 -51 -12M206 177Q126 94 51 -12" fill="none" stroke="#fdffd8" stroke-width="6" stroke-linecap="round" opacity=".95"/>'
        f'<path d="M0 -52V22" stroke="#5c9a20" stroke-width="3" opacity=".7"/></g><path d="{shape}" transform="translate(0 -14)" fill="url(#{gloss})"/></g>'
    )


def broad(words, x, y, size, fill, wider=1.32):
    return f'<g transform="translate({x} {y}) scale({wider} 1)">{text(PLAIN, words, 0, 0, size, fill)}</g>'


def apple(x, y, r):
    return (
        f'<g transform="translate({x} {y}) scale({r})"><path d="M0 -.55C-.3 -.95 -1 -.8 -1 0C-1 .7 -.5 1 -.2 .95Q0 .88 .2 .95C.5 1 1 .7 1 0C1 -.8 .3 -.95 0 -.55Z" fill="#d8121e" stroke="#4a0508" stroke-width=".12"/>'
        '<path d="M-.68 -.1C-.68 -.4 -.5 -.55 -.35 -.52" fill="none" stroke="#fff" stroke-width=".16" stroke-linecap="round" opacity=".85"/>'
        '<path d="M0 -.5Q0 -.85 .16 -1.12" fill="none" stroke="#4a2a10" stroke-width=".15" stroke-linecap="round"/>'
        '<path d="M.12 -.8Q.4 -1.25 .85 -1.05Q.6 -.7 .12 -.8Z" fill="#3fae2c" stroke="#0a3a10" stroke-width=".07"/></g>'
    )


def seal(x, y, r):
    """Of our own, and it says so"""
    a, defs = gradient([(0, '#fff3b0'), (0.35, '#d9a520'), (0.55, '#fbe28a'), (1, '#a87410')], 0, 0, 1, 1)
    points, teeth = '', 28
    words, size = 'HOMEBREW · MADE FOR FUN · 30 MAZES · ', r * 0.172
    tracking = (2 * math.pi * r * 0.632 - HEAVY.width(words, size)) / len(words)  # all the way around
    for i in range(teeth * 2):
        angle, away = math.pi * i / teeth, r * (1 if i % 2 else 0.92)
        points += f'{x + away * math.sin(angle):.3f},{y - away * math.cos(angle):.3f} '
    return (
        defs + f'<polygon points="{points}" fill="#000" opacity=".4" transform="translate({r * 0.05} {r * 0.07})"/><polygon points="{points}" fill="url(#{a})" stroke="#6b4806" stroke-width="{r * 0.025}"/>'
        f'<circle cx="{x}" cy="{y}" r="{r * 0.83}" fill="none" stroke="#6b4806" stroke-width="{r * 0.03}"/><circle cx="{x}" cy="{y}" r="{r * 0.56}" fill="#fffbe6" stroke="#6b4806" stroke-width="{r * 0.03}"/>'
        + on_circle(HEAVY, words, x, y, r * 0.632, size, '#3d2903', tracking) + apple(x, y + r * 0.06, r * 0.34)
    )


def pill(x, y, w, h, words, colour='#c8102e', back='none'):
    size = h * 0.62
    return rect(x, y, w, h, back, f'rx="{h / 2}" stroke="{colour}" stroke-width="{h * 0.09}"') + text(HEAVY, words, x + w / 2, y + h / 2 + size * 0.36, size, colour, 'middle', size * 0.02)


def code(x, y, size):
    """The way to the page, as a QR code"""
    rows = [list(row) for row in segno.make(PAGE, error='m', boost_error=False).matrix]
    cell, d = size / (len(rows) + 6), ''
    for j, row in enumerate(rows):
        i = 0
        while i < len(row):
            if row[i]:
                n = next((k for k in range(i, len(row)) if not row[k]), len(row)) - i
                d += f'M{x + (i + 3) * cell:.4f} {y + (j + 3) * cell:.4f}h{n * cell:.4f}v{cell:.4f}h{-n * cell:.4f}z'
                i += n
            i += 1
    return rect(x, y, size, size, '#fff', 'rx=".6"') + f'<path d="{d}" fill="#000"/>'


def framed(name, x, y, w, edge='#e9ebf0', caption='', turn=0, colour='#fff', size=2.5):
    picture = shot(name)
    h = w * picture.height / picture.width
    inside = rect(x - 0.55 + 0.5, y - 0.55 + 0.6, w + 1.1, h + 1.1, '#000', 'opacity=".45"') + rect(x - 0.55, y - 0.55, w + 1.1, h + 1.1, edge) + image(picture, x, y, w, h, 'PNG')
    if caption:
        inside += text(HEAVY, caption, x + w / 2, y + h + 0.55 + size * 1.15, size, colour, 'middle', 0.06)
    return f'<g transform="rotate({turn} {x + w / 2} {y + h / 2})">{inside}</g>'


# --- Words ------------------------------------------------------------------------------------------------------------

STORY = {
    'EN': ('EAT. GROW. CLIMB.', 'Night has fallen over the castle, and you are hungry. Steer the snake through 30 mazes, from the gate to the moon above the roof. Eat all the apples, and the way up opens. But every bite makes you longer, and you must never bite yourself!'),
    'DE': ('FRESSEN. WACHSEN. KLETTERN.', 'Nacht liegt über dem Schloss, und du hast Hunger. Steuere die Schlange durch 30 Labyrinthe, vom Tor bis zum Mond über dem Dach. Sind alle Äpfel gefressen, öffnet sich der Weg nach oben. Aber mit jedem Bissen wirst du länger, und dich selbst darfst du niemals beißen!'),
    'FR': ('MANGE. GRANDIS. GRIMPE.', 'La nuit est tombée sur le château, et tu as faim. Guide le serpent à travers 30 labyrinthes, de la porte jusqu’à la lune au-dessus du toit. Mange toutes les pommes, et le passage vers le haut s’ouvre. Mais chaque bouchée t’allonge, et tu ne dois jamais te mordre !'),
    'NO': ('SPIS. VOKS. KLATRE.', 'Natten har senket seg over borgen, og du er sulten. Styr slangen gjennom 30 labyrinter, fra porten til månen over taket. Spis alle eplene, så åpner veien opp seg. Men du blir lengre for hver bit, og du må aldri bite deg selv!'),
}  # fmt: skip


def stories(x, y, width, columns, gap, size, head, body, head_size=None):
    out, w, bottom = '', (width - gap * (columns - 1)) / columns, y
    head_size = head_size or size * 1.12
    top = y
    for i, (title, words) in enumerate(STORY.values()):
        left = x + i % columns * (w + gap)
        if i and i % columns == 0:
            top = bottom + size * 1.1
        out += text(HEAVY, title, left, top, head_size, head)
        block, end = paragraph(TEXT, words, left, top + size * 1.4, w, size, body)
        out, bottom = out + block, max(bottom if i % columns else 0, end)
    return out, bottom


def small_print(x, y, width, size, fill, trademarks):
    block, y = paragraph(TEXT, f'{CREDIT}. After Snake-Byte for the Apricot PC, by Roland Jakobs, 1983. Music by Bach, Mussorgsky, Grieg and Chopin.', x, y, width, size, fill)
    more, y = paragraph(TEXT, trademarks, x, y, width, size, fill)
    return block + more, y


# --- The Game Boy -----------------------------------------------------------------------------------------------------

BLUE = '#40378c'


def gb_front(w, h):
    band = 22.5
    tall = 18.6
    art = fill_with(painting('tower'), band, 0, w - band, h, 0.5, 1)
    title = 82
    badge = 15.5
    bx, by = w - badge - 4.5, h * 0.415
    return (
        art + silver(-1, 0, band + 1, h) + rect(band, 0, 0.5, h, '#171a4a') + rect(band + 0.9, 0, 0.18, h, '#e6e8ee')
        + game_boy((band + tall) / 2, h - 1.8, tall, -90)
        + pill(1.95, 2, band - 3.9, 4.9, 'HOMEBREW')
        + logo(band + (w - band - title) / 2, 5, title)
        + rect(bx, by, badge, badge, '#0b0b10', 'stroke="#c9ccd6" stroke-width=".5"') + rect(bx + 0.9, by + 0.9, badge - 1.8, badge - 1.8, 'none', 'stroke="#c9ccd6" stroke-width=".18"')
        + text(HEAVY, '3 IN 1', bx + badge / 2, by + 5.3, 4.1, '#fff', 'middle', 0.05)
        + ''.join(text(BOLD, t, bx + badge / 2, by + 8 + i * 2.1, 1.75, '#d5d8e2', 'middle', 0.04) for i, t in enumerate(('GAME BOY', 'GAME BOY COLOR', 'SUPER GAME BOY')))
        + outlined(HEAVY, 'CLAUDE &', band + 4, h - 8.1, 4, '#e8132b', '#fff', 0.8, tracking=0.05) + outlined(HEAVY, 'JONAS FOLLESOE', band + 4, h - 4.3, 4, '#e8132b', '#fff', 0.8, tracking=0.05)
        + seal(w - 13, h - 13, 9.3)
    )


def night(x, y, w, h, scene='tower', veil='#0b0a30', strength=0.8, **where):
    return fill_with(painting(scene), x, y, w, h, **where) + rect(x, y, w, h, veil, f'opacity="{strength}"')


def gb_back(w, h):
    m, line = 7, 92
    names = ('gameboy', 'gameboy-color', 'gameboy-super')
    tall = (w - 2 * m - 8) / sum(shot(n).width / shot(n).height for n in names)
    x, shots = m, ''
    for name, caption in zip(names, ('GAME BOY', 'GAME BOY COLOR', 'SUPER GAME BOY')):
        across = tall * shot(name).width / shot(name).height
        shots += framed(name, x, 21.5, across, caption=caption)
        x += across + 4
    words, bottom = stories(m, 62, w - 2 * m, 2, 5, 2.36, '#ffd23a', '#ffffff')
    small, _ = small_print(m + 18.5, h - 17.6, w - 2 * m - 18.5, 1.75, '#c9cbe6', 'Homebrew, made by fans for fun. Not made, licensed or endorsed by Nintendo. Game Boy, Game Boy Color and Super Game Boy are trademarks of Nintendo.')
    x, chips = m + 18.5, ''
    for fact in ('1 PLAYER', '30 MAZES', 'KEEPS HIGH SCORES'):
        width = HEAVY.width(fact, 2.1, 0.05) + 3.6
        chips += pill(x, h - 8.4, width, 3.4, fact, '#ffd23a')
        x += width + 1.8
    return night(0, 0, w, h) + logo((w - line) / 2, 5, line, True, '#05041c') + shots + words + code(m, h - 20.5, 15.5) + small + chips


def gb_spine(w, h):
    """w is the depth of the box. Read from top to bottom"""
    line = 64
    inside = (
        silver(0, -w, h, w, False) + logo(22.5, -w / 2 - line / LINE[0] * LINE[1] / 2, line, True, '#171a4a')
        + game_boy(h - 4.5, -w / 2 + 2.3, 4.6, 0, BLUE, 'end')
        + clipped(image(painting('tower').crop((560, 800, 1400, 1640)).resize((360, 360), Image.LANCZOS).rotate(90), 4, -w / 2 - 7.5, 15, 15), f'<circle cx="11.5" cy="{-w / 2}" r="7.5"/>')
        + f'<circle cx="11.5" cy="{-w / 2}" r="7.5" fill="none" stroke="#171a4a" stroke-width=".7"/>'
    )
    return f'<g transform="rotate(90)">{inside}</g>'


def gb_lid(w, d):
    line = 66
    return silver(0, 0, w, d, False) + logo(6, d / 2 - line / LINE[0] * LINE[1] / 2, line, True, '#171a4a') + game_boy(w - 6, d / 2 + 3, 6, 0, BLUE, 'end')


def gb_bottom(w, d):
    return (
        silver(0, 0, w, d, False) + text(HEAVY, 'SB-GB-EUR', 6, d / 2 + 0.9, 3.2, BLUE, tracking=0.1)
        + text(TEXT, f'{CREDIT}  ·  Homebrew. Not made, licensed or endorsed by Nintendo.', w - 6, d / 2 + 0.8, 2.3, BLUE, 'end')
    )


def gb_box():
    w, h, d = GB_BOX
    glue, tuck, dust = 11, 14, 16
    top = d + tuck
    pw, ph = glue + 2 * w + 2 * d, h + 2 * top
    x0, x1, x2, x3 = glue, glue + w, glue + w + d, glue + 2 * w + d
    x4 = x3 + d
    at = lambda x, y, inside: f'<g transform="translate({x} {y})">{inside}</g>'
    B = BLEED
    b = 1.2  # the colours go this far around the folds
    out = (
        silver(x0 - b, top - d - tuck - B, w + 2 * b, d + tuck + B, False) + silver(x0 - b, top + h, w + 2 * b, d + tuck + B, False)
        + silver(x1, top - dust - B, d, dust + B + b, True) + silver(x1, top + h - b, d, dust + B + b, True) + silver(x3, top - dust - B, d + B, dust + B + b, True) + silver(x3, top + h - b, d + B, dust + B + b, True)
        + silver(x3, top, d + B, h, True) + night(x0 - 4, top, 5, h)
        + at(x0, top, gb_back(w, h)) + at(x1, top, gb_spine(d, h)) + at(x2, top, gb_front(w, h)) + at(x3, top, gb_spine(d, h))
        # the lid is seen from above when the front is towards you, the bottom from below
        + f'<g transform="translate({x0 + w} {top}) rotate(180)">{gb_lid(w, d)}</g>' + at(x0, top + h, gb_bottom(w, d))
    )
    t, r = 0.9, 5  # flaps are a little narrower than what they go into
    left_down = (
        f'M{x0} {top}L{x0 - glue + 1} {top + 5}V{top + h - 5}L{x0} {top + h}'  # glue
        f'V{top + h + d}L{x0 + t} {top + h + d}V{top + h + d + tuck - r}Q{x0 + t} {top + h + d + tuck} {x0 + t + r} {top + h + d + tuck}H{x1 - t - r}Q{x1 - t} {top + h + d + tuck} {x1 - t} {top + h + d + tuck - r}V{top + h + d}L{x1} {top + h + d}V{top + h}'
        f'L{x1 + t} {top + h + 2}V{top + h + dust - 3}L{x1 + 3} {top + h + dust}H{x2 - 3}L{x2 - t} {top + h + dust - 3}V{top + h + 2}L{x2} {top + h}'
    )
    right = (
        f'H{x3}L{x3 + t} {top + h + 2}V{top + h + dust - 3}L{x3 + 3} {top + h + dust}H{x4 - 3}L{x4 - t} {top + h + dust - 3}V{top + h + 2}L{x4} {top + h}V{top}'
        f'L{x4 - t} {top - 2}V{top - dust + 3}L{x4 - 3} {top - dust}H{x3 + 3}L{x3 + t} {top - dust + 3}V{top - 2}L{x3} {top}H{x2}'
    )
    left_up = (
        f'L{x2 - t} {top - 2}V{top - dust + 3}L{x2 - 3} {top - dust}H{x1 + 3}L{x1 + t} {top - dust + 3}V{top - 2}L{x1} {top}'
        f'V{top - d}L{x1 - t} {top - d}V{top - d - tuck + r}Q{x1 - t} {top - d - tuck} {x1 - t - r} {top - d - tuck}H{x0 + t + r}Q{x0 + t} {top - d - tuck} {x0 + t} {top - d - tuck + r}V{top - d}L{x0} {top - d}Z'
    )
    folds = [((x, top), (x, top + h)) for x in (x0, x1, x2, x3)]
    folds += [((x0, y), (x1, y)) for y in (top - d, top, top + h, top + h + d)] + [((a, y), (c, y)) for a, c in ((x1, x2), (x3, x4)) for y in (top, top + h)]
    # for A4 it comes in two parts, with one more strip to glue
    strip = f'L{x2 + glue - 1} {top + h - 5}V{top + 5}L{x2} {top}'
    parts = [(0, x2 + glue, left_down + strip + left_up), (x2, x4, f'M{x2} {top + h}{right}Z')]
    return pw, ph, out, left_down + right + left_up, folds, parts


def gb_label():
    w, h, r = GB_LABEL
    b = 1
    title = 30.5
    out = (
        fill_with(painting('tower-wide'), -b, -b, w + 2 * b, h + 2 * b) + logo((w - title) / 2, 1.5, title)
        + rect(-b, h - 3.5, w + 2 * b, 3.5 + b, '#0b0a30', 'opacity=".86"') + text(BOLD, CREDIT, 1.8, h - 1.15, 1.75, '#fff', tracking=0.02) + text(BOLD, 'SB-GB-EUR', w - 1.8, h - 1.15, 1.75, '#ffd23a', 'end', 0.03)
    )
    return w, h, out, r, b


# --- The Mega Drive ---------------------------------------------------------------------------------------------------


def window(x, y, w, h, cut):
    return f'M{x + cut} {y}H{x + w - cut}L{x + w} {y + cut}V{y + h}H{x}V{y + cut}Z'


def md_picture(scene, x, y, w, h, cut, reach):
    """The painting in its frame. The snake and the apple come out of it at the bottom, as far as reach."""
    whole, (pw, ph) = painting(scene), painting(scene).size
    cw = min(pw, ph * w / (h + reach))
    left, scale = (pw - cw) / 2, w / cw
    inside = whole.crop((round(left), 0, round(left + cw), round(h / scale)))
    mask = Image.open(PAINTINGS / f'{scene}.pgm').convert('L').resize((pw, ph), Image.LANCZOS)
    edge = round((h - 1.1) / scale)
    out = whole.convert('RGBA')
    out.putalpha(mask)
    out = out.crop((round(left), edge, round(left + cw), ph))
    shape = window(x, y, w, h, cut)
    metal, defs = gradient([(0, '#f4f6fa'), (0.5, '#9298a5'), (1, '#dfe2e9')], 0, 0, 1, 1)
    return (
        defs + f'<path d="{shape}" fill="#000" stroke="#000" stroke-width="3"/>' + clipped(image(inside, x, y, w, h), f'<path d="{shape}"/>')
        + f'<path d="{shape}" fill="none" stroke="#10131c" stroke-width="1.9"/><path d="{shape}" fill="none" stroke="url(#{metal})" stroke-width="1.1"/>'
        + image(out, x, y + edge * scale, w, out.height * scale, 'PNG')
    )


def md_front(w, h):
    x, y, pw = 7.25, 24.5, w - 14.5
    title = 70
    return (
        mega_drive((w - 90) / 2, 5.4, 90) + md_picture('maze', x, y, pw, 111.5, 9, 10) + logo(6.2, 139.1, title) + seal(w - 19.5, h - 21.5, 12.2)
        + broad('16-BIT CARTRIDGE', 6.4, h - 2.7, 3.1, '#ffffff') + text(BOLD, 'CLAUDE & JONAS FOLLESOE', w - 7.25, h - 2.7, 2.1, '#aeb3bf', 'end', 0.25)
    )


def md_back(w, h):
    m = 8
    s = (w - 2 * m - 5) / 2
    words, bottom = stories(m, 102.4, w - 2 * m, 2, 6, 2.7, '#ffd23a', '#f2f3f7')
    small, _ = small_print(m + 23, h - 19.6, w - 2 * m - 23, 1.95, '#aeb3bf', 'Homebrew, made by fans for fun. Not made, licensed or endorsed by SEGA. Mega Drive is a trademark of SEGA.')
    x, chips = m + 23, ''
    for fact in ('1 PLAYER', '30 MAZES', 'KEEPS HIGH SCORES', '50 & 60 HZ'):
        width = HEAVY.width(fact, 2.2, 0.05) + 4
        chips += pill(x, h - 11.4, width, 3.6, fact, '#ffd23a')
        x += width + 1.6
    shots, place = ('title', 'chapel', 'clockwork', 'roof'), s * 224 / 320
    return (
        ''.join(framed(f'megadrive-{n}', m + i % 2 * (s + 5), 21 + i // 2 * (place + 4.5), s) for i, n in enumerate(shots))
        + outlined(FAT, '30 MAZES. ONE HUNGRY SNAKE.', w / 2, 14.6, 6.6, '#ffd23a', '#7a1010', 0.9, 'middle', 0.12)
        + rect(m - 1.5, 98.6, w - 2 * m + 3, bottom - 98.6, '#08090d', 'opacity=".85"') + words + code(m, h - 26.5, 19.5) + small + chips
    )


def md_spine(w, h):
    line = 100
    inside = (
        logo(45, -w / 2 - line / LINE[0] * LINE[1] / 2, line, True)
        + clipped(image(painting('maze').crop((250, 1010, 930, 1690)).resize((480, 480), Image.LANCZOS).rotate(90), h - 28, -w / 2 - 10, 20, 20), f'<circle cx="{h - 18}" cy="{-w / 2}" r="10"/>')
        + f'<circle cx="{h - 18}" cy="{-w / 2}" r="10" fill="none" stroke="#c9ccd6" stroke-width=".9"/>' + mega_drive(3.5, -w / 2 - 3.6, 38)
    )
    return f'<g transform="rotate(90)">{inside}</g>'


def md_cover():
    w, h, spine = MD_COVER
    front = (w - spine) / 2
    B = BLEED
    at = lambda x, inside: f'<g transform="translate({x} 0)">{inside}</g>'
    out = grid(-B, -B, w + 2 * B, h + 2 * B, left=w / 2) + at(0, md_back(front, h)) + at(front, md_spine(spine, h)) + at(front + spine, md_front(front, h))
    return w, h, out, None, [((x, 0), (x, h)) for x in (front, front + spine)]


def md_label():
    w, h, fold = MD_LABEL
    b = 1.6
    x, y = 3.4, fold + 3
    title = 37
    out = (
        grid(-b, -b, w + 2 * b, h + 2 * b, 3.1, w / 2, fold)
        + logo(3.4, (fold - 36 / LINE[0] * LINE[1]) / 2 + 0.3, 36, True) + mega_drive(w - 3.4 - 28, 1.5, 28)
        + md_picture('maze-wide', x, y, w - 2 * x, 41, 4.5, 4.6) + logo(4, 48, title)
        + mega_drive(w - 34.4, 57, 31) + text(BOLD, CREDIT, w - 3.5, 65.5, 1.75, '#fff', 'end', 0.02)
    )
    return w, h, out, 1.5, b, fold


# --- The Xbox ---------------------------------------------------------------------------------------------------------

# The letters of the title screen as lines, 4 wide and 6 high
TUBES = {
    'S': [[(4, 1), (3, 0), (1, 0), (0, 1), (0, 2), (1, 3), (3, 3), (4, 4), (4, 5), (3, 6), (1, 6), (0, 5)]],
    'N': [[(0, 6), (0, 0), (0.8, 0), (3.2, 6), (4, 6), (4, 0)]],
    'A': [[(0, 6), (0, 1.5), (1.5, 0), (2.5, 0), (4, 1.5), (4, 6)], [(0, 3.8), (4, 3.8)]],
    'K': [[(0, 0), (0, 6)], [(4, 0), (1.2, 3), (4, 6)], [(0, 3), (1.2, 3)]],
    'E': [[(4, 0), (1, 0), (0, 1), (0, 5), (1, 6), (4, 6)], [(0, 3), (3.2, 3)]],
    'B': [[(0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (4, 4), (4, 5), (3, 6), (0, 6), (0, 0), (0.5, 0)], [(0, 3), (3, 3)]],
    'Y': [[(0, 0), (0, 1), (2, 3), (4, 1), (4, 0)], [(2, 3), (2, 6)]],
    'T': [[(0, 0), (4, 0)], [(2, 0), (2, 6)]],
    '-': [[(0, 3), (1.4, 3)]],
}
WORDS = (51.0, 7.5)  # the name on one line, with the thickness of the letters
PAIR = (27.9, 16.0)  # on two lines


def steel(x, y, width, line=True):
    """The name in steel, with the green light of the title screen inside"""
    scale = width / (WORDS if line else PAIR)[0]
    d, extra = '', ''
    rows = [('SNAKE-BYTE', 0, 0)] if line else [('SNAKE', 0, 0), ('BYTE', 2.8, 8.4)]
    for words, at, down in rows:
        for letter in words:
            for tube in TUBES[letter]:
                d += 'M' + 'L'.join(f'{at + a:g} {down + b:g}' for a, b in tube)
            at += 3.05 if letter == '-' else 5.35
    metal, defs = named(), ''
    stops = [(0, '#ffffff'), (0.18, '#c9d6d2'), (0.44, '#8b9d98'), (0.5, '#22302b'), (0.56, '#53645e'), (0.8, '#d5e0dc'), (1, '#f8fffb')]
    for i, (_, _, down) in enumerate(rows):
        inside = ''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
        defs += f'<linearGradient id="{metal}{i}" gradientUnits="userSpaceOnUse" x1="0" y1="{down - 0.75}" x2="0" y2="{down + 6.75}">{inside}</linearGradient>'
    split = d if line else None

    def stroke(colour, thick, more='', path=None):
        return f'<path d="{path or d}" fill="none" stroke="{colour}" stroke-width="{thick}" stroke-linejoin="miter" stroke-miterlimit="6" stroke-linecap="square" {more}/>'

    glow = ''.join(stroke('#59e01c', 1.9 + i * 0.34, f'opacity="{0.10 * (1 - i / 12):.3f}" style="stroke-linejoin:round;stroke-linecap:round"') for i in range(12))
    deep = ''.join(stroke(c, 1.62, f'transform="translate({k * 0.055:.3f} {k * 0.075:.3f})"') for k, c in zip(range(9, 0, -1), ['#020503'] * 2 + ['#0f1a15', '#16241d', '#1d2f26', '#24392e', '#2b4437', '#324f40', '#395a49']))
    if split:
        face = stroke(f'url(#{metal}0)', 1.36)
    else:
        first = d[: d.index('M2.8 8.4') if 'M2.8 8.4' in d else len(d)]
        face = stroke(f'url(#{metal}0)', 1.36, path=first) + stroke(f'url(#{metal}1)', 1.36, path=d[len(first):])
    return (
        f'<g transform="translate({x + 0.72 * scale:.3f} {y + 0.75 * scale:.3f}) scale({scale:.5f})">{defs}{glow}{deep}{stroke("#030605", 1.78)}{stroke("#ffffff", 1.5, 'opacity=".85"')}{face}'
        + stroke('#0b130f', 0.66) + stroke('#1f7a08', 0.5) + stroke('#57e01a', 0.34) + stroke('#eaffc8', 0.13) + '</g>'
    )


def techno(x, y, w, h, step=5.2, stream=7):
    """Black, with a machine in the dark"""
    lines, random = '', stream
    a = named()
    for i in range(int(w * h / 95)):
        random = (random * 1103515245 + 12345) & 0x7FFFFFFF
        px, py = x + (random >> 8) % 1000 / 1000 * w, y + (random >> 13) % 1000 / 1000 * h
        long, turn = 6 + (random >> 5) % 23, 1 if random >> 17 & 1 else -1
        c = 2 + (random >> 9) % 4
        lines += f'M{px:.2f} {py:.2f}h{long}l{c} {c * turn}h{long * 0.6:.2f}' if random >> 11 & 1 else f'M{px:.2f} {py:.2f}v{long}l{c * turn} {c}v{long * 0.6:.2f}'
    return (
        f'<radialGradient id="{a}" cx=".5" cy=".32" r=".85"><stop offset="0" stop-color="#14300f"/><stop offset=".55" stop-color="#091408"/><stop offset="1" stop-color="#030503"/></radialGradient>'
        + rect(x, y, w, h, f'url(#{a})') + f'<path d="{lines}" fill="none" stroke="#5fae1c" stroke-width=".22" opacity=".30"/><path d="{lines}" transform="translate(.35 .35)" fill="none" stroke="#000" stroke-width=".3" opacity=".6"/>'
    )


def plate(x, y, w, h, cut=3.2, fill='#050a06', veil=0.86, line='#7fcf1e'):
    """A dark plate with two corners cut off"""
    d = f'M{x + cut} {y}H{x + w}V{y + h - cut}L{x + w - cut} {y + h}H{x}V{y + cut}Z'
    return f'<path d="{d}" fill="{fill}" opacity="{veil}"/><path d="{d}" fill="none" stroke="{line}" stroke-width=".3"/><path d="M{x} {y + cut + 7}V{y + cut}L{x + cut} {y}H{x + cut + 14}" fill="none" stroke="#c6f25a" stroke-width=".75"/>'


def seen(name, x, y, w, cut=2.2):
    """A picture from the console, which has enough dots of its own"""
    picture = Image.open(HERE.parent / 'shots' / f'{name}.jpg').convert('RGB')
    h = w * picture.height / picture.width
    d = f'M{x + cut} {y}H{x + w}V{y + h - cut}L{x + w - cut} {y + h}H{x}V{y + cut}Z'
    return clipped(image(picture, x, y, w, h), f'<path d="{d}"/>') + f'<path d="{d}" fill="none" stroke="#000" stroke-width="1"/><path d="{d}" fill="none" stroke="#9be02c" stroke-width=".4"/>', h


HEADER = 18.1


def xbox_header(w):
    ribs = ''.join(f'M{-BLEED} {y / 100:.2f}H{w + BLEED}' for y in range(-290, int(HEADER * 100) - 20, 62))
    x, badge, fade = 60, 29, named()
    slanted = f'M{x + 2.6} 5.400H{x + badge + 2.6}L{x + badge} 12.900H{x}Z'
    return (
        rect(-BLEED, -BLEED, w + 2 * BLEED, HEADER + BLEED, '#070807') + f'<path d="{ribs}" stroke="#2f312d" stroke-width=".3"/>'
        + f'<linearGradient id="{fade}" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#070807"/><stop offset=".55" stop-color="#070807" stop-opacity=".9"/><stop offset="1" stop-color="#070807" stop-opacity="0"/></linearGradient>'
        + rect(-BLEED, -BLEED, 80 + BLEED, HEADER + BLEED, f'url(#{fade})')
        + x_mark(13.1, 9.9, 14.4) + xbox(21.8, 7.8, 5)
        + f'<path d="{slanted}" fill="#070807" stroke="#a9b83c" stroke-width=".45"/>' + f'<g transform="translate({x + badge / 2 + 1.3} 10.600) skewX(-19)">{text(HEAVY, "HOMEBREW", 0, 0, 3.9, "#c3d048", "middle", 0.2)}</g>'
        + clipped(jewel(w - 11.9, 8.3, 15.7), f'<path d="M{w - 45} {-BLEED}H{w + BLEED}V{HEADER}H{w - 45}Z"/>')
        + rect(-BLEED, HEADER - 0.12, w + 2 * BLEED, 0.24, '#8d948b')
    )


def xbox_front(w, h):
    high = h - HEADER + BLEED
    dark, defs = named(), ''
    defs = f'<linearGradient id="{dark}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#010302" stop-opacity="0"/><stop offset=".55" stop-color="#010302" stop-opacity=".62"/><stop offset="1" stop-color="#010302" stop-opacity=".93"/></linearGradient>'
    title = 112
    return (
        fill_with(painting('roof'), 0, HEADER, w + BLEED, high, 0.5, 0.5) + defs + rect(0, h - 48, w + BLEED, 48 + BLEED, f'url(#{dark})')
        + steel((w - title) / 2, h - 34.5, title)
        + text(BOLD, '30 MAZES. ONE HUNGRY SNAKE. NO WAY BACK.', w / 2, h - 12.6, 3.1, '#d9f7a6', 'middle', 0.42)
        + text(BOLD, 'CLAUDE & JONAS FOLLESOE', 6.5, h - 5, 2.2, '#c3cfc6', 'start', 0.24) + text(BOLD, '1 PLAYER', w - 6.5, h - 5, 2.2, '#c3cfc6', 'end', 0.24)
        + xbox_header(w)
    )


XBOX_FACTS = ('Players 1', 'High scores on the hard disk', 'Controller that shakes', 'Widescreen', 'HDTV 720p')
XBOX_NUMBERS = (('30', 'MAZES IN 3D'), ('6', 'METAL TUNES'), ('3', 'CAMERAS'))


def xbox_back(w, h):
    m, top = 7, 6.5
    wide = 91.5
    big, tall = seen('xbox-climb', m, 26.6, wide, 4)
    side, room = m + wide + 3, w - 2 * m - wide - 3
    each = (tall - 2 * 2.6) / 3
    for i, (number, words) in enumerate(XBOX_NUMBERS):
        y = 26.6 + i * (each + 2.6)
        big += plate(side, y, room, each, 2.2) + text(HEAVY, number, side + room / 2, y + 9.6, 10, '#c6f25a', 'middle') + text(HEAVY, words, side + room / 2, y + 13.2, 2.1, '#f1f6ee', 'middle', 0.05)
    y = 26.6 + tall + 3
    across = (w - 2 * m - 6) / 3
    small = ''
    for i, (name, words) in enumerate((('xbox-behind', 'Get close to the snake'), ('xbox-names', 'Beat the high scores'), ('xbox-moon', 'And reach the moon'))):
        picture, low = seen(name, m + i * (across + 3), y, across)
        small += picture + text(STRONG, words, m + i * (across + 3) + across / 2, y + low + 3.2, 2.5, '#d9f7a6', 'middle')
    y += low + 5.6
    words, bottom = stories(m + 3, y + 5, w - 2 * m - 6, 2, 5, 2.4, '#b7ef3e', '#f1f6ee', 2.85)
    foot, name = h - 23.2, 27
    size, pad = 1.95, 1.3
    widths = [BOLD.width(fact, size, 0.02) + 2 * pad for fact in XBOX_FACTS]
    gap, x, chips = (w - 2 * m - sum(widths)) / (len(widths) - 1), m, ''
    for fact, long in zip(XBOX_FACTS, widths):
        chips += rect(x, foot, long, 3.6, '#000', 'stroke="#7fcf1e" stroke-width=".2"') + text(BOLD, fact, x + long / 2, foot + 2.5, size, '#ffffff', 'middle', 0.02)
        x += long + gap
    print_, end = paragraph(TEXT, f'{CREDIT}. Music by Beethoven, Grieg, Bach, Vivaldi and Dvořák, turned up to metal.', m, foot + 7.4, w - 2 * m - name, 1.95, '#b9c4ba')
    more, _ = paragraph(TEXT, 'Homebrew, made by fans for fun. Not made, licensed or endorsed by Microsoft. It needs an Xbox that starts homebrew. Xbox is a trademark of Microsoft.', m, end, w - 2 * m - name, 1.95, '#b9c4ba')
    return (
        techno(-BLEED, -BLEED, w + BLEED, h + 2 * BLEED) + steel(m, top, 78) + text(BOLD, 'THE CASTLE IS DARK. THE APPLES GLOW.', m + 0.4, top + 15.9, 2.5, '#d9f7a6', tracking=0.24)
        + code(w - m - 17.6, 5, 17.6) + big + small + plate(m, y, w - 2 * m, bottom - y - 0.4) + words + chips + print_ + more + x_mark(w - m - 20.2, foot + 9.1, 8.6) + xbox(w - m - 15.2, foot + 7.9, 2.5)
    )


def xbox_spine(w, h):
    """Read from top to bottom"""
    line = 76
    inside = (
        rect(-BLEED, -w, h + 2 * BLEED, w, '#040704') + rect(-BLEED, -w, h + 2 * BLEED, 0.25, '#3c6a14') + rect(-BLEED, -0.25, h + 2 * BLEED, 0.25, '#3c6a14')
        + x_mark(10.6, -w / 2, 9.6) + xbox(18.2, -w / 2 - 1.8, 3.6) + steel(66, -w / 2 - line / WORDS[0] * WORDS[1] / 2 - 0.2, line)
        + text(BOLD, 'SB-001', h - 7, -w / 2 + 0.95, 2.6, '#9fb09f', 'end', 0.2)
    )
    return f'<g transform="rotate(90)">{clipped(inside, rect(-BLEED, -w, h + 2 * BLEED, w, "#000"))}</g>'


def xbox_cover():
    w, h, spine = XBOX_COVER
    front = (w - spine) / 2
    B = BLEED
    at = lambda x, inside: f'<g transform="translate({x} 0)">{inside}</g>'
    out = rect(-B, -B, w + 2 * B, h + 2 * B, '#040704') + at(0, xbox_back(front, h)) + at(front + spine, clipped(xbox_front(front, h), rect(0, -B, front + B, h + 2 * B, '#000'))) + at(front, xbox_spine(spine, h))
    return w, h, out, [((x, 0), (x, h)) for x in (front, front + spine)]


def below(words, radius, size, fill, tracking=0):
    """Around the lower rim, read from the left to the right"""
    angle, scale, d = -TEXT.width(words, size, tracking) / 2 / radius, size / TEXT.face.upem, []
    for glyph, advance in TEXT.shape(words):
        half = advance * size / 2 / radius
        turn = angle + half
        d.append(f'<path transform="translate({radius * math.sin(turn):.4f} {radius * math.cos(turn):.4f}) rotate({-math.degrees(turn):.3f}) translate({-advance * size / 2:.4f} 0) scale({scale:.6f} {-scale:.6f})" d="{TEXT.outline(glyph)}"/>')
        angle += 2 * half + tracking / radius
    return f'<g fill="{fill}">{"".join(d)}</g>'


def xbox_disc():
    """Around 0"""
    across, hole = XBOX_DISC
    r, side = across / 2, 122
    sky = 25.5
    black, defs = gradient([(0, '#000000'), (0.6, '#040a04'), (1, '#0c1d08')])
    arc = f'M{-r - 4} {-r - 4}H{r + 4}V{-sky + 9}Q0 {-sky - 12.5} {-r - 4} {-sky + 9}Z'
    title = 76
    # the head comes out over the arc
    whole = painting('coil').convert('RGBA')
    whole.putalpha(Image.open(PAINTINGS / 'coil.pgm').convert('L'))
    dots = whole.width / side
    part = tuple(round((a + side / 2) * dots) for a in (-r, -36, -20, -8))
    over = image(whole.crop(part), part[0] / dots - side / 2, part[1] / dots - side / 2, (part[2] - part[0]) / dots, (part[3] - part[1]) / dots, 'PNG')
    metal, more = gradient([(0, '#f4f8f5'), (0.5, '#8d9a92'), (1, '#e2e9e4')], 0, 0, 1, 1)
    teeth = ''.join(f'<path d="M0 -13.200V-16.800" transform="rotate({i * 6})" stroke="#4c5a50" stroke-width=".35"/>' for i in range(60))
    return (
        defs + more + image(painting('coil'), -side / 2, -side / 2, side, side) + f'<path d="{arc}" fill="url(#{black})"/><path d="M{-r - 4} {-sky + 9}Q0 {-sky - 12.5} {r + 4} {-sky + 9}" fill="none" stroke="#f4fff0" stroke-width="1.1"/>'
        + xbox(0, -53.6, 6.4, anchor='middle') + steel(-title / 2, -43.2, title) + over
        + f'<circle r="17.6" fill="#0a120b"/><circle r="17" fill="url(#{metal})"/>{teeth}<circle r="13" fill="none" stroke="#33403a" stroke-width=".3"/><circle r="17.1" fill="none" stroke="#8ed21f" stroke-width=".5"/>'
        + below(f'{CREDIT}. Homebrew, made by fans for fun. Not made, licensed or endorsed by Microsoft. Xbox is a trademark of Microsoft.', r - 2.2, 2.0, '#eef5ee', 0.05)
    )


# --- Paper ------------------------------------------------------------------------------------------------------------


def sheet(name, pw, ph, inside):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{pw}mm" height="{ph}mm" viewBox="0 0 {pw} {ph}">{rect(0, 0, pw, ph, "#fff")}{inside}</svg>'
    file = PAINTINGS / f'{name}.svg'
    file.write_text(svg)
    return file


def convert(files, to, *options):
    subprocess.run(['rsvg-convert', '--unlimited', *options, '-o', str(to), *map(str, files)], check=True)


def to_pdf(files, to):
    """The paintings are stored as very good JPEGs, and the pictures from the game without any loss."""
    large = PAINTINGS / to.name
    convert(files, large, '-f', 'pdf')
    quality = '<< /QFactor 0.15 /Blend 1 /HSamples [1 1 1 1] /VSamples [1 1 1 1] >>'
    subprocess.run(
        ['gs', '-q', '-dNOPAUSE', '-dBATCH', '-dSAFER', '-sDEVICE=pdfwrite', '-dCompatibilityLevel=1.6', '-dAutoRotatePages=/None', '-dColorConversionStrategy=/LeaveColorUnchanged',
         '-dDownsampleColorImages=false', '-dDownsampleGrayImages=false', f'-sOutputFile={to}', '-c', f'<< /ColorACSImageDict {quality} /ColorImageDict {quality} >> setdistillerparams', '-f', str(large)],
        check=True,
    )  # fmt: skip


def ruler(x, y):
    ticks = ''.join(f'M{x + i} {y}v{-3 if i % 10 == 0 else -1.6}' for i in range(51))
    return f'<path d="M{x} {y}h50{ticks}" stroke="#000" stroke-width=".15" fill="none"/>' + text(TEXT, 'Print at 100 %, not fitted to the page. This must be 5 cm.', x + 52, y, 2.6, '#000')


def marks(x, y, w, h, away):
    d = ''
    for a in (x, x + w):
        d += f'M{a} {y - away}v-4M{a} {y + h + away}v4'
    for a in (y, y + h):
        d += f'M{x - away} {a}h-4M{x + w + away} {a}h4'
    return f'<path d="{d}" stroke="#000" stroke-width=".12"/>'


def fold_marks(folds, x, y, top, bottom, away):
    """Dashes outside of the picture, for folds that go all the way through"""
    d = ''.join(f'M{x + a[0]} {y + top - away}v-5M{x + a[0]} {y + bottom + away}v5' for a, _ in folds)
    return f'<path d="{d}" stroke="#d0006f" stroke-width=".2" stroke-dasharray=".8 .5"/>'


def picture(name, w, h, inside, dots):
    """A picture for the screen"""
    file = sheet(f'{name}-picture', w, h, inside)
    convert([file], OUT / f'{name}.png', '-w', str(round(w * dots)), '-h', str(round(h * dots)))


def xbox_paper(A4):
    w, h, art, folds = xbox_cover()
    x, y = (A4[0] - w) / 2, (A4[1] - h) / 2 - 1.5
    cover = clipped(art, f'<rect x="{-BLEED}" y="{-BLEED}" width="{w + 2 * BLEED}" height="{h + 2 * BLEED}"/>')
    body = f'<g transform="translate({x} {y})">{cover}</g>' + marks(x, y, w, h, BLEED + 0.5) + fold_marks(folds, x, y, 0, h, BLEED + 0.5)
    to_pdf([sheet('xbox-cover', *A4, body + ruler(x + 6, y + h + BLEED + 6))], OUT / 'xbox-cover.pdf')
    front = (w - XBOX_COVER[2]) / 2
    picture('xbox-cover', w, h, art, 9.6)
    picture('xbox-side', h, XBOX_COVER[2], f'<g transform="translate(0 {XBOX_COVER[2]}) rotate(-90)"><g transform="translate({-front} 0)">{art}</g></g>', 9.6)
    picture('xbox-front', front, h, f'<g transform="translate({-w + front} 0)">{art}</g>', 9.6)

    across, hole = XBOX_DISC
    disc, b = xbox_disc(), 1.5
    inside = text(STRONG, 'Labels for the disc, the same twice. Cut along the thin circles.', 15, 12, 4, '#000') + ruler(15, 22)
    for i in range(2):
        cx, cy = A4[1] / 2, 90 + i * (across + 2 * b + 14)
        ring = f'M{-across / 2 - b} 0A{across / 2 + b} {across / 2 + b} 0 1 0 {across / 2 + b} 0A{across / 2 + b} {across / 2 + b} 0 1 0 {-across / 2 - b} 0Z'
        inside += f'<g transform="translate({cx} {cy})">{clipped(disc, f"<path d={chr(34)}{ring}{chr(34)}/>")}<circle r="{across / 2}" fill="none" stroke="#000" stroke-width=".1"/><circle r="{hole / 2}" fill="#fff" stroke="#000" stroke-width=".1"/></g>'
    to_pdf([sheet('xbox-disc', A4[1], A4[0], inside)], OUT / 'xbox-disc.pdf')
    dots = 14
    picture('xbox-disc', across, across, f'<g transform="translate({across / 2} {across / 2})">{disc}</g>', dots)
    # what is outside of the disc and in the hole is not there
    flat = Image.open(OUT / 'xbox-disc.png').convert('RGBA')
    size = flat.width
    mask = Image.new('L', (size * 2, size * 2))
    ImageDraw.Draw(mask).ellipse((0, 0, size * 2 - 1, size * 2 - 1), fill=255)
    ImageDraw.Draw(mask).ellipse([size + s * hole * dots for s in (-1, -1, 1, 1)], fill=0)
    flat.putalpha(mask.resize((size, size), Image.LANCZOS))
    flat.save(OUT / 'xbox-disc.png', optimize=True)


def main():
    OUT.mkdir(exist_ok=True)
    A4, A3 = (297, 210), (420, 297)

    w, h, d = GB_BOX
    pw, ph, art, cut, folds, parts = gb_box()
    ticks = ''.join(f'M{a[0]} {a[1]}L{b[0]} {b[1]}' for a, b in folds)

    def box(x, y, cut, white=''):
        guide = f'<path d="{ticks}" stroke="#fff" stroke-width=".12" stroke-dasharray=".6 1.8" opacity=".5"/>'
        return f'<g transform="translate({x} {y})">{clipped(art + white + guide, f"""<path d="{cut}"/>""")}<path d="{cut}" fill="none" stroke="#000" stroke-width=".15"/></g>'

    x, y = (A3[0] - pw) / 2, (A3[1] - ph) / 2
    note = text(TEXT, 'Game Boy box. Cut along the black line, fold along the dots, and glue the narrow strip on the left behind the last side.', x, y - 9, 3, '#000')
    to_pdf([sheet('gameboy-box', *A3, box(x, y, cut) + note + ruler(x, y + ph + 9))], OUT / 'gameboy-box-a3.pdf')
    pages = []
    for i, (left, right, cut) in enumerate(parts):
        x, y = (A4[1] - (right - left)) / 2, (A4[0] - ph) / 2
        words = f'Game Boy box, part {i + 1} of 2. Cut along the black line and fold along the dots.', ('Glue the strip on the right behind the front (part 2).', 'Glue the narrow strip of part 1 behind the side on the right.')[i]
        note = ''.join(text(TEXT, line, 21, y - 16 + j * 4.2, 3, '#000') for j, line in enumerate(words))
        pages.append(sheet(f'gameboy-box-{i + 1}', A4[1], A4[0], box(x - left, y, cut, '' if i else rect(right - 9.8, 0, 11, ph, '#fff')) + note + ruler(21, y + ph + 12)))
    to_pdf(pages, OUT / 'gameboy-box-a4.pdf')
    picture('gameboy-front', w, h, gb_front(w, h), 9.6)
    picture('gameboy-back', w, h, gb_back(w, h), 9.6)
    picture('gameboy-side', h, d, f'<g transform="translate(0 {d}) rotate(-90)">{gb_spine(d, h)}</g>', 9.6)

    w, h, art, _, folds = md_cover()
    x, y = (A4[0] - w) / 2, (A4[1] - h) / 2
    cover = clipped(art, f'<rect x="{-BLEED}" y="{-BLEED}" width="{w + 2 * BLEED}" height="{h + 2 * BLEED}"/>')
    body = f'<g transform="translate({x} {y})">{cover}</g>' + marks(x, y, w, h, BLEED + 0.5) + fold_marks(folds, x, y, 0, h, BLEED + 0.5)
    to_pdf([sheet('megadrive-cover', *A4, body + ruler(x + 6, y + h + BLEED + 5.5))], OUT / 'megadrive-cover.pdf')
    front = (w - MD_COVER[2]) / 2
    picture('megadrive-cover', w, h, art, 7.2)
    picture('megadrive-side', h, MD_COVER[2], f'<g transform="translate(0 {MD_COVER[2]}) rotate(-90)"><g transform="translate({-front} 0)">{art}</g></g>', 9.6)
    picture('megadrive-front', front, h, f'<g transform="translate({-w + front} 0)">{art}</g>', 9.6)

    inside, y = text(STRONG, 'Labels for the cartridges, twice each. Cut along the marks.', 15, 14, 4, '#000') + ruler(15, 24), 38
    gw, gh, gb, gr, gbleed = gb_label()
    mw, mh, md, mr, mbleed, fold = md_label()
    for i in range(2):
        mx, my = 15 + i * 92, y
        inside += f'<g transform="translate({mx} {my})">{clipped(md, rect(-mbleed, -mbleed, mw + 2 * mbleed, mh + 2 * mbleed, "#000"))}</g>' + marks(mx, my, mw, mh, mbleed + 0.6)
        inside += f'<path d="M{mx - mbleed - 0.6} {my + fold}h-4M{mx + mw + mbleed + 0.6} {my + fold}h4" stroke="#d0006f" stroke-width=".2" stroke-dasharray=".8 .5"/>'
        gx, gy = 208, y + i * 60
        inside += f'<g transform="translate({gx} {gy})">{clipped(gb, rect(-gbleed, -gbleed, gw + 2 * gbleed, gh + 2 * gbleed, "#000"))}</g>' + marks(gx, gy, gw, gh, gbleed + 0.6)
    inside += text(TEXT, 'Mega Drive: fold the upper strip over the top edge of the cartridge.', 15, y + mh + 14, 3, '#000') + text(TEXT, 'Game Boy: the corners have a radius of 1.5 mm.', 208, y + 60 + gh + 14, 3, '#000')
    to_pdf([sheet('labels', *A4, inside)], OUT / 'labels.pdf')
    picture('gameboy-label', gw, gh, gb, 28)
    picture('megadrive-label', mw, mh, md, 17)
    xbox_paper(A4)


if __name__ == '__main__':
    if len(sys.argv) > 3:  # only what is for the Xbox
        OUT.mkdir(exist_ok=True)
        xbox_paper((297, 210))
    else:
        main()
