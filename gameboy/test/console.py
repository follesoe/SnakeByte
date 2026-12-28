"""A Game Boy without a screen: runs the ROM in a libretro core, presses buttons and looks into its memory.

Works with SameBoy, https://github.com/LIJI32/SameBoy, with Gambatte, https://github.com/libretro/gambatte-libretro, which has no
Super Game Boy, and with mGBA, https://github.com/mgba-emu/mgba, for that one. Needs nothing but Python.
"""

import ctypes as c
import re
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).parent
ROM = HERE.parent / 'SnakeByte.gb'
SYMBOLS = HERE.parent / 'SnakeByte.sym'

# libretro's numbers for the buttons, by their names on the Game Boy
BUTTONS = {'b': 0, 'select': 2, 'start': 3, 'up': 4, 'down': 5, 'left': 6, 'right': 7, 'a': 8}

ENVIRONMENT = c.CFUNCTYPE(c.c_bool, c.c_uint, c.c_void_p)
VIDEO = c.CFUNCTYPE(None, c.c_void_p, c.c_uint, c.c_uint, c.c_size_t)
AUDIO = c.CFUNCTYPE(None, c.c_int16, c.c_int16)
AUDIO_BATCH = c.CFUNCTYPE(c.c_size_t, c.c_void_p, c.c_size_t)
POLL = c.CFUNCTYPE(None)
STATE = c.CFUNCTYPE(c.c_int16, c.c_uint, c.c_uint, c.c_uint, c.c_uint)

CAN_DUPE, SET_PIXEL_FORMAT, GET_VARIABLE = 3, 10, 15
XRGB8888, RGB565 = 1, 2
SAVE_RAM, WORK_RAM = 0, 2

# Every core has its own colours, unless it is asked for shades of grey, or for those of the cartridge.
OPTIONS = {
    b'sameboy_model': b'Game Boy',
    b'sameboy_mono_palette': b'greyscale',
    b'sameboy_color_correction_mode': b'off',
    b'sameboy_border': b'never',
    b'gambatte_gb_colorization': b'disabled',
    b'gambatte_gb_hwmode': b'GB',
    b'gambatte_gbc_color_correction': b'disabled',
}
# The consoles that the cartridge is for, by the names of the tests for them
MODELS = {
    'gameboy': {},
    'color': {b'sameboy_model': b'Game Boy Color', b'gambatte_gb_hwmode': b'GBC'},
    'super': {b'sameboy_model': b'Super Game Boy', b'mgba_gb_model': b'Super Game Boy', b'mgba_sgb_borders': b'OFF'},
    'super2': {b'sameboy_model': b'Super Game Boy 2'},
}
# The first Super Game Boy has the clock of its host. The others take this long for a picture, in milliseconds.
PICTURE = {model: 154 * 456 / (4295.454 if model == 'super' else 4194.304) for model in MODELS}


class Variable(c.Structure):
    _fields_ = [('key', c.c_char_p), ('value', c.c_char_p)]


class GameInfo(c.Structure):
    _fields_ = [('path', c.c_char_p), ('data', c.c_void_p), ('size', c.c_size_t), ('meta', c.c_char_p)]


class Console:
    """One console for each process: the core keeps its state in global variables."""

    def __init__(self, core, model='gameboy', rom=ROM):
        self.core = c.CDLL(str(core))
        self.options = {**OPTIONS, **MODELS[model]}
        self.format = 0
        self.held = set()
        self.sound = 0
        self.picture = (0, 0, 0, None)
        self.callbacks = [
            ENVIRONMENT(self._environment),
            VIDEO(self._video),
            AUDIO(lambda left, right: None),
            AUDIO_BATCH(self._audio),
            POLL(lambda: None),
            STATE(lambda port, device, index, button: port == 0 and button in self.held),
        ]
        names = 'environment', 'video_refresh', 'audio_sample', 'audio_sample_batch', 'input_poll', 'input_state'
        for name, callback in zip(names, self.callbacks):
            getattr(self.core, f'retro_set_{name}')(callback)
        self.core.retro_get_memory_data.restype = c.c_void_p
        self.core.retro_get_memory_data.argtypes = [c.c_uint]
        self.core.retro_get_memory_size.restype = c.c_size_t
        self.core.retro_get_memory_size.argtypes = [c.c_uint]
        self.core.retro_init()
        self.rom = Path(rom).read_bytes()
        info = GameInfo(str(rom).encode(), c.cast(c.c_char_p(self.rom), c.c_void_p), len(self.rom), None)
        self.core.retro_load_game.argtypes = [c.POINTER(GameInfo)]
        self.core.retro_load_game.restype = c.c_bool
        assert self.core.retro_load_game(c.byref(info)), 'the core does not accept the ROM'
        # SameBoy imitates that the contacts of the buttons bounce, so some presses arrive a picture late. No thumb would
        # notice, but at top speed a recording has less time than that.
        if hasattr(self.core, 'GB_set_emulate_joypad_bouncing') and hasattr(self.core, 'gameboy'):
            consoles = c.c_char.in_dll(self.core, 'gameboy')
            self.core.GB_set_emulate_joypad_bouncing(c.byref(consoles), False)
        found = re.findall(r'^00:(\w{4}) (\w+)$', SYMBOLS.read_text(), re.M)
        self.symbols = {name: int(address, 16) for address, name in found}
        # where the variables end
        self.variables = self.symbols['s__INITIALIZED'] + self.symbols['l__INITIALIZED']

    def _environment(self, command, data):
        if command == SET_PIXEL_FORMAT:
            self.format = c.cast(data, c.POINTER(c.c_int))[0]
            return self.format in (XRGB8888, RGB565)
        if command == CAN_DUPE:
            c.cast(data, c.POINTER(c.c_bool))[0] = True
            return True
        if command == GET_VARIABLE:
            variable = c.cast(data, c.POINTER(Variable))[0]
            # no answer means the default, but the core only sees that if the last answer is gone
            variable.value = self.options.get(variable.key)
            return variable.value is not None
        return False

    def _video(self, data, width, height, pitch):
        if data:
            self.picture = (width, height, pitch, c.string_at(data, pitch * height))

    def _audio(self, data, frames):
        samples = c.cast(data, c.POINTER(c.c_int16))
        self.sound = max([self.sound] + [abs(samples[i]) for i in range(0, frames * 2, 64)])
        return frames

    def turn_on_again(self):
        """Off and on: the battery keeps its memory."""
        saved = bytes(self.battery())
        self.core.retro_reset()
        c.memmove(self.core.retro_get_memory_data(SAVE_RAM), saved, len(saved))

    def run(self, frames=1, *buttons):
        """Runs for a number of pictures with these buttons held down."""
        self.held = {BUTTONS[name] for name in buttons}
        for _ in range(frames):
            self.core.retro_run()

    def press(self, *buttons):
        self.run(3, *buttons)
        self.run(3)

    def read(self, name, size, offset=0):
        # SameBoy moves its memory when the first picture begins, so ask every time
        start = self.core.retro_get_memory_data(WORK_RAM) + self.symbols[name] + offset - 0xC000
        return c.string_at(start, size)

    def write(self, name, data, offset=0):
        c.memmove(self.core.retro_get_memory_data(WORK_RAM) + self.symbols[name] + offset - 0xC000, data, len(data))

    def number(self, name, size, offset=0):
        return int.from_bytes(self.read(name, size, offset), 'little')

    def spare_stack(self):
        """How many bytes below the stack have never been used. They are still 0."""
        unused = c.string_at(self.core.retro_get_memory_data(WORK_RAM) + self.variables - 0xC000, 0xD000 - self.variables)
        return len(unused) - len(unused.lstrip(b'\0'))

    def battery(self, size=0x2000):
        """The memory in the cartridge that keeps the high scores. It can also be written to."""
        return (c.c_uint8 * size).from_address(self.core.retro_get_memory_data(SAVE_RAM))

    def shades(self):
        """The picture as rows of shades, from 0 for the lightest to 3."""
        width, height, pitch, data = self.picture
        rows = []
        for y in range(height):
            if self.format == XRGB8888:
                light = data[y * pitch + 1 : y * pitch + width * 4 : 4]
            else:
                light = bytes((v >> 5 & 63) << 2 for v in struct.unpack_from(f'<{width}H', data, y * pitch))
            rows.append(bytes(3 - (v + 42) // 85 for v in light))
        return rows

    def colours(self):
        """The picture as rows of dots, each with 5 bits of red, green and blue."""
        width, height, pitch, data = self.picture
        rows = []
        for y in range(height):
            if self.format == XRGB8888:
                dots = struct.unpack_from(f'<{width}I', data, y * pitch)
                rows.append([(v >> 19 & 31, v >> 11 & 31, v >> 3 & 31) for v in dots])
            else:
                dots = struct.unpack_from(f'<{width}H', data, y * pitch)
                rows.append([(v >> 11, v >> 6 & 31, v & 31) for v in dots])
        return rows

    def screenshot(self, path, zoom=1):
        rows = [b''.join(bytes(v * 255 // 31 for v in dot) * zoom for dot in row) for row in self.colours() for _ in range(zoom)]
        chunk = lambda kind, data: struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
        Path(path).write_bytes(
            b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>IIBBBBB', len(rows[0]) // 3, len(rows), 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(b''.join(b'\0' + row for row in rows)))
            + chunk(b'IEND', b'')
        )
