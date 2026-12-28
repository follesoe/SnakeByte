"""A Mega Drive without a screen: runs the ROM in a libretro core, presses buttons and looks into its memory.

Works with Genesis Plus GX, https://github.com/libretro/Genesis-Plus-GX, and PicoDrive,
https://github.com/libretro/picodrive. Needs nothing but Python.
"""

import ctypes as c
import re
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).parent
ROM = HERE.parent / 'SnakeByte.bin'
SYMBOLS = HERE.parent / 'SnakeByte.sym'

# libretro's numbers for the buttons, by their names on the Mega Drive
BUTTONS = {'b': 0, 'a': 1, 'start': 3, 'up': 4, 'down': 5, 'left': 6, 'right': 7, 'c': 8}

ENVIRONMENT = c.CFUNCTYPE(c.c_bool, c.c_uint, c.c_void_p)
VIDEO = c.CFUNCTYPE(None, c.c_void_p, c.c_uint, c.c_uint, c.c_size_t)
AUDIO = c.CFUNCTYPE(None, c.c_int16, c.c_int16)
AUDIO_BATCH = c.CFUNCTYPE(c.c_size_t, c.c_void_p, c.c_size_t)
POLL = c.CFUNCTYPE(None)
STATE = c.CFUNCTYPE(c.c_int16, c.c_uint, c.c_uint, c.c_uint, c.c_uint)

SET_PIXEL_FORMAT, GET_VARIABLE, RGB565 = 10, 15, 2
WORK_RAM, SAVE_RAM = 2, 0


class Variable(c.Structure):
    _fields_ = [('key', c.c_char_p), ('value', c.c_char_p)]


class GameInfo(c.Structure):
    _fields_ = [('path', c.c_char_p), ('data', c.c_void_p), ('size', c.c_size_t), ('meta', c.c_char_p)]


class Console:
    """One console for each process: the core keeps its state in global variables."""

    def __init__(self, core, region='pal', rom=ROM):
        self.core = c.CDLL(str(core))
        pal = region == 'pal'
        self.region = {
            b'genesis_plus_gx_region_detect': b'pal' if pal else b'ntsc-u',
            b'picodrive_region': b'Europe' if pal else b'US',
        }
        self.held = set()
        self.sound = 0
        self.picture = (0, 0, 0, b'')
        self.callbacks = [
            ENVIRONMENT(self._environment),
            VIDEO(self._video),
            AUDIO(lambda left, right: None),
            AUDIO_BATCH(self._audio),
            POLL(lambda: None),
            STATE(lambda port, device, index, button: int(port == 0 and button in self.held)),
        ]
        names = 'environment', 'video_refresh', 'audio_sample', 'audio_sample_batch', 'input_poll', 'input_state'
        for name, callback in zip(names, self.callbacks):
            getattr(self.core, f'retro_set_{name}')(callback)
        self.core.retro_get_memory_data.restype = c.c_void_p
        self.core.retro_get_memory_data.argtypes = [c.c_uint]
        self.core.retro_init()
        self.rom = Path(rom).read_bytes()
        info = GameInfo(str(rom).encode(), c.cast(c.c_char_p(self.rom), c.c_void_p), len(self.rom), None)
        self.core.retro_load_game.argtypes = [c.POINTER(GameInfo)]
        self.core.retro_load_game.restype = c.c_bool
        assert self.core.retro_load_game(c.byref(info)), 'the core does not accept the ROM'
        self.memory = (c.c_uint8 * 0x10000).from_address(self.core.retro_get_memory_data(WORK_RAM))
        found = re.findall(r'^(FF\w{4}) (\S+)$', SYMBOLS.read_text(), re.M)
        self.symbols = {name: int(address, 16) for address, name in found}

    def _environment(self, command, data):
        if command == SET_PIXEL_FORMAT:
            return c.cast(data, c.POINTER(c.c_int))[0] == RGB565
        if command == GET_VARIABLE:
            variable = c.cast(data, c.POINTER(Variable))[0]
            # no answer means the default, but the core only sees that if the last answer is gone
            variable.value = self.region.get(variable.key)
            return variable.value is not None
        return False

    def _video(self, data, width, height, pitch):
        if data:
            self.picture = (width, height, pitch, data)

    def _audio(self, data, frames):
        samples = c.cast(data, c.POINTER(c.c_int16))
        self.sound = max([self.sound] + [abs(samples[i]) for i in range(0, frames * 2, 64)])
        return frames

    def run(self, frames=1, *buttons):
        """Runs for a number of pictures with these buttons held down."""
        self.held = {BUTTONS[name] for name in buttons}
        for _ in range(frames):
            self.core.retro_run()

    def press(self, *buttons):
        self.run(2, *buttons)
        self.run(2)

    def read(self, address, size):
        """The core keeps the memory as 16 bit numbers of the computer it runs on, so pairs of bytes are swapped."""
        start = address & 0xFFFF
        return bytes(self.memory[i ^ 1] for i in range(start, start + size))

    def write(self, name, data, offset=0):
        for i, value in enumerate(data):
            self.memory[(self.symbols[name] + offset + i & 0xFFFF) ^ 1] = value

    def long(self, name, offset=0):
        return struct.unpack('>I', self.read(self.symbols[name] + offset, 4))[0]

    def battery(self, size=0x4000):
        """The memory in the cartridge that keeps the high scores. It can also be written to."""
        return (c.c_uint8 * size).from_address(self.core.retro_get_memory_data(SAVE_RAM))

    def pixels(self):
        width, height, pitch, data = self.picture
        raw = c.string_at(data, pitch * height)
        rows = []
        for y in range(height):
            row = struct.unpack_from(f'<{width}H', raw, y * pitch)
            rows.append(b''.join(bytes((v >> 11 << 3, (v >> 5 & 63) << 2, (v & 31) << 3)) for v in row))
        return width, height, rows

    def screenshot(self, path):
        width, height, rows = self.pixels()
        chunk = lambda kind, data: struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
        Path(path).write_bytes(
            b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(b''.join(b'\0' + row for row in rows)))
            + chunk(b'IEND', b'')
        )
