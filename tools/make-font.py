"""Makes site/fonts/snake-byte.woff2 out of the characters in original/SNAKE.CHR.

Needs: pip install fonttools brotli

Each character is 16 rows of 16-bit words. The lowest 10 bits are the dots, bit 0 to the left. The Apricot's dots were
taller than wide: 80 x 25 characters of 10 x 16 dots fill a 150 x 120 mm picture.
"""

from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

ROOT = Path(__file__).resolve().parent.parent
CHARACTERS = (ROOT / 'original/SNAKE.CHR').read_bytes()[128:]
WIDTH, HEIGHT, BASELINE = 10, 16, 13
DOT_WIDTH, DOT_HEIGHT = 40, 64  # font units


def rows(code):
    data = CHARACTERS[code * 32:code * 32 + 32]
    return [data[i * 2] | data[i * 2 + 1] << 8 for i in range(HEIGHT)]


def glyph(code):
    pen = TTGlyphPen(None)
    for y, row in enumerate(rows(code) if code else []):
        x = 0
        while x < WIDTH:
            start = x
            while x < WIDTH and row >> x & 1:
                x += 1
            if x > start:
                left, right = start * DOT_WIDTH, x * DOT_WIDTH
                top, bottom = (BASELINE - y) * DOT_HEIGHT, (BASELINE - y - 1) * DOT_HEIGHT
                pen.moveTo((left, bottom))
                pen.lineTo((left, top))
                pen.lineTo((right, top))
                pen.lineTo((right, bottom))
                pen.closePath()
            x += 1
    return pen.glyph()


codes = {f'c{code}': code for code in range(32, 127)}
font = FontBuilder(HEIGHT * DOT_HEIGHT, isTTF=True)
font.setupGlyphOrder(['.notdef', *codes])
font.setupCharacterMap({code: name for name, code in codes.items()})
font.setupGlyf({'.notdef': glyph(0), **{name: glyph(code) for name, code in codes.items()}})
font.setupHorizontalMetrics({name: (WIDTH * DOT_WIDTH, 0) for name in ['.notdef', *codes]})
ascent, descent = BASELINE * DOT_HEIGHT, (BASELINE - HEIGHT) * DOT_HEIGHT
font.setupHorizontalHeader(ascent=ascent, descent=descent)
font.setupOS2(sTypoAscender=ascent, sTypoDescender=descent, usWinAscent=ascent, usWinDescent=-descent)
font.setupNameTable({'familyName': 'Snake-Byte', 'styleName': 'Regular'})
font.setupPost()
font.font.flavor = 'woff2'
font.save(ROOT / 'site/fonts/snake-byte.woff2')
