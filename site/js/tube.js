/**
 * The monitor: turns screen memory into 800 x 400 pixels, and those into a glowing 9 inch P39 phosphor tube.
 */

import { COLUMNS, HIGHLIGHT, REVERSE, ROWS, SCREEN, UNDERLINE } from './machine.js';
import { BLUR, GLASS, PHOSPHOR, VERTEX } from './shaders.js';

const WIDTH = 800;
const HEIGHT = 400;
const CELL_WIDTH = 10;
const CELL_HEIGHT = 16;
const CELLS = COLUMNS * ROWS;
const STRIKE = 0x1000;

const PLAIN = 200;
const BRIGHT = 255;

/** Millimetres, from the service manual (picture) and a comparable tube (glass). */
export const PICTURE = { width: 150, height: 120 };
export const GLASS_SIZE = { width: 183, height: 140 };

/**
 * P39 with energy traps. Each redraw adds to a slowly emptying store, so a spot takes a few redraws to reach full
 * brightness and leaves a long faint tail. The curve is a sum of four exponentials, one per colour channel of a
 * floating point texture. It falls to a tenth 242 ms after a long-lit spot goes dark. See tools/phosphor.py.
 */
const DECAY = {
  weights: new Float32Array([-0.14273, 0.7869, 0.2915, 0.06433]),
  milliseconds: [4.27, 28.63, 138.31, 998.86],
  tenth: 242,
};

/** The Apricot drew 71.9 half pictures a second, odd and even lines in turn. */
const FIELD_MS = 1000 / 71.9;
const WHOLE_PICTURE = -2;
const BEAM_AWAY = -1;

export class Tube {
  constructor(canvas) {
    this.canvas = canvas;
    this.cssWidth = 0;
    this.cssHeight = 0;
    this.look = { interlace: true, ghosting: 120, glow: 0.3, scanLines: 0.7, curve: 0.3, brightness: 1 };

    this.pixels = new Uint8Array(WIDTH * HEIGHT);
    this.memory = null;
    this.words = null; // the same memory, 16 bits at a time
    this.drawnCells = new Uint16Array(CELLS);
    this.drawnRows = new Uint16Array(CELLS * CELL_HEIGHT);

    this.frameTime = 16.7; // the viewer's own frame rate, smoothed
    this.pace = 16.7; // the same, but also counting slow frames
    this.frames = 0;
    this.decay = new Float32Array(4);

    this.gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false });
    if (this.gl) {
      try {
        this.setUp();
      } catch (error) {
        console.warn(error);
        this.gl = null;
      }
      canvas.addEventListener('webglcontextlost', (event) => event.preventDefault());
      canvas.addEventListener('webglcontextrestored', () => this.setUp());
    }
    if (!this.gl) {
      this.flat = canvas.getContext('2d');
      this.flatImage = this.flat && new ImageData(WIDTH, HEIGHT);
    }
  }

  /** The size of the canvas on the page. Passed in, so that drawing never has to ask for the layout. */
  resize(cssWidth, cssHeight) {
    this.cssWidth = cssWidth;
    this.cssHeight = cssHeight;
  }

  /** The character cell under a point on the canvas (0 to 1), with the same bend as in the shader. */
  cellAt(x, y) {
    const { curve } = this.look;
    const a = x * 2 - 1;
    const b = 1 - y * 2;
    const u = (a * (1 + curve * b * b * 0.035)) / (PICTURE.width / GLASS_SIZE.width);
    const v = (b * (1 + curve * a * a * 0.05)) / (PICTURE.height / GLASS_SIZE.height);
    return [(u + 1) * (COLUMNS / 2), (1 - v) * (ROWS / 2)];
  }

  /** Draws the picture in memory, `elapsed` milliseconds after the previous one. */
  draw(memory, elapsed) {
    const changed = this.rasterise(memory);
    if (!this.gl) {
      if (changed) this.drawFlat();
      return;
    }
    if (!this.gl.isContextLost()) this.drawTube(changed, elapsed);
  }

  /**
   * Draws the character cells into this.pixels. Each screen word points at a 10 x 16 character shape in main
   * memory, which the game may redefine at any time, so both are compared with what was drawn before.
   */
  rasterise(memory) {
    if (memory !== this.memory) {
      this.memory = memory;
      this.words = new Uint16Array(memory.buffer);
    }
    const { words, pixels, drawnCells, drawnRows } = this;
    let changed = false;

    for (let cell = 0; cell < CELLS; cell++) {
      const word = words[(SCREEN >> 1) + cell];
      const glyph = (word & 0x7ff) * CELL_HEIGHT;
      const cache = cell * CELL_HEIGHT;
      let same = word === drawnCells[cell];
      for (let y = 0; same && y < CELL_HEIGHT; y++) same = words[glyph + y] === drawnRows[cache + y];
      if (same) continue;

      changed = true;
      drawnCells[cell] = word;
      const light = word & HIGHLIGHT ? BRIGHT : PLAIN;
      let out = ((cell / COLUMNS) | 0) * CELL_HEIGHT * WIDTH + (cell % COLUMNS) * CELL_WIDTH;
      for (let y = 0; y < CELL_HEIGHT; y++, out += WIDTH) {
        let row = words[glyph + y];
        drawnRows[cache + y] = row;
        // bits 15 and 14 of a row say where underline and strike-through go
        if ((word & UNDERLINE && row & 0x8000) || (word & STRIKE && row & 0x4000)) row = 0x3ff;
        if (word & REVERSE) row = ~row;
        for (let x = 0; x < CELL_WIDTH; x++) pixels[out + x] = (row >> x) & 1 ? light : 0;
      }
    }
    return changed;
  }

  // --- WebGL -----------------------------------------------------------------------------------------------

  setUp() {
    const { gl } = this;
    this.floats = !!(gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'));
    this.phosphor = this.program(PHOSPHOR);
    this.blur = this.program(BLUR);
    this.glass = this.program(GLASS);

    gl.bindVertexArray(gl.createVertexArray());
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    gl.clearColor(0, 0, 0, 0);

    this.source = this.texture(gl.NEAREST);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, WIDTH, HEIGHT, 0, gl.RED, gl.UNSIGNED_BYTE, this.pixels);
    this.lit = this.target(WIDTH, HEIGHT);
    this.litBefore = this.target(WIDTH, HEIGHT);
    this.near = [this.target(400, 200), this.target(400, 200)];
    this.far = [this.target(100, 50), this.target(100, 50)];
  }

  program(fragment) {
    const { gl } = this;
    const program = gl.createProgram();
    for (const [type, source] of [
      [gl.VERTEX_SHADER, VERTEX],
      [gl.FRAGMENT_SHADER, fragment],
    ]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS) && !gl.isContextLost()) {
      throw new Error(gl.getProgramInfoLog(program) || 'Shader failed to link');
    }
    const uniforms = {};
    for (let i = 0; i < gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS); i++) {
      const { name } = gl.getActiveUniform(program, i);
      uniforms[name] = gl.getUniformLocation(program, name);
    }
    gl.useProgram(program);
    ['first', 'second', 'third'].forEach((name, unit) => {
      if (uniforms[name]) gl.uniform1i(uniforms[name], unit);
    });
    return { program, uniforms };
  }

  texture(filter) {
    const { gl } = this;
    const texture = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return texture;
  }

  target(width, height) {
    const { gl } = this;
    const texture = this.texture(gl.LINEAR);
    const [format, type] = this.floats ? [gl.RGBA16F, gl.HALF_FLOAT] : [gl.RGBA8, gl.UNSIGNED_BYTE];
    gl.texImage2D(gl.TEXTURE_2D, 0, format, width, height, 0, gl.RGBA, type, null);
    const buffer = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, buffer);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    return { texture, buffer, width, height };
  }

  /** Selects a program, where it draws to (null: the page) and up to three textures to read. */
  begin({ program, uniforms }, target, first, second, third) {
    const { gl, canvas } = this;
    gl.useProgram(program);
    gl.bindFramebuffer(gl.FRAMEBUFFER, target && target.buffer);
    gl.viewport(0, 0, target ? target.width : canvas.width, target ? target.height : canvas.height);
    this.bind(gl.TEXTURE0, first);
    if (second) this.bind(gl.TEXTURE1, second);
    if (third) this.bind(gl.TEXTURE2, third);
    return uniforms;
  }

  bind(unit, texture) {
    this.gl.activeTexture(unit);
    this.gl.bindTexture(this.gl.TEXTURE_2D, texture);
  }

  drawTube(changed, elapsed) {
    const { gl, canvas, look, near, far } = this;
    const ratio = Math.min(devicePixelRatio || 1, 3);
    const width = Math.max(320, Math.round(this.cssWidth * ratio));
    const height = Math.max(240, Math.round(this.cssHeight * ratio));
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    if (changed) {
      this.bind(gl.TEXTURE0, this.source);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, WIDTH, HEIGHT, gl.RED, gl.UNSIGNED_BYTE, this.pixels);
    }

    this.glowAndFade(elapsed);
    this.soften(this.lit.texture, near, 0.8);
    this.soften(near[0].texture, far, 1);

    const uniforms = this.begin(this.glass, null, this.lit.texture, near[0].texture, far[0].texture);
    gl.uniform1f(uniforms.glow, look.glow);
    gl.uniform1f(uniforms.scanLines, look.scanLines);
    gl.uniform1f(uniforms.curve, look.curve);
    gl.uniform1f(uniforms.brightness, look.brightness);
    gl.uniform1f(uniforms.linePixels, (height * (PICTURE.height / GLASS_SIZE.height)) / HEIGHT);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  /** One frame of phosphor: what was lit fades, and the beam lights up the lines it passes. */
  glowAndFade(elapsed) {
    const { gl, look, decay } = this;
    [this.lit, this.litBefore] = [this.litBefore, this.lit];

    // Each half picture gets the nearest whole number of the viewer's own frames, so that the two never drift
    // against each other. A device too slow to show both halves in time gets whole pictures instead.
    if (elapsed > 3 && elapsed < 40) this.frameTime += (elapsed - this.frameTime) * 0.05;
    this.pace += (Math.min(elapsed, 200) - this.pace) * 0.1;
    const framesPerField = Math.max(1, Math.round(FIELD_MS / this.frameTime));
    const frame = this.frames++ % (framesPerField * 2);
    let field = frame / framesPerField;
    if (frame % framesPerField) field = BEAM_AWAY;
    if (!look.interlace || this.pace > 32) field = WHOLE_PICTURE;

    // look.ghosting is the time to fade to a tenth; gain keeps the average as bright as a whole picture
    let gain = framesPerField * 2;
    if (this.floats) {
      const scale = look.ghosting / DECAY.tenth;
      for (let i = 0; i < 4; i++) decay[i] = scale > 0 ? Math.exp(-elapsed / (DECAY.milliseconds[i] * scale)) : 0;
    } else {
      const left = look.ghosting > 0 ? Math.exp((-elapsed * Math.LN10) / look.ghosting) : 0;
      decay.fill(left);
      gain = left > 0 && left < 1 ? (gain * (1 - left)) / (1 - left ** gain) : 1;
    }

    const uniforms = this.begin(this.phosphor, this.lit, this.source, this.litBefore.texture);
    gl.uniform1i(uniforms.traps, this.floats ? 1 : 0);
    gl.uniform1i(uniforms.field, field);
    gl.uniform1f(uniforms.gain, gain);
    gl.uniform4fv(uniforms.weights, DECAY.weights);
    gl.uniform4fv(uniforms.decay, decay);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  /** Blurs a texture into pair[0], sideways and then downwards. */
  soften(texture, pair, radius) {
    const { gl } = this;
    let uniforms = this.begin(this.blur, pair[1], texture);
    gl.uniform2f(uniforms.direction, radius / pair[0].width, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    uniforms = this.begin(this.blur, pair[0], pair[1].texture);
    gl.uniform2f(uniforms.direction, 0, radius / pair[0].height);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  // --- Without WebGL: plain green pixels -------------------------------------------------------------------

  drawFlat() {
    if (!this.flat) return;
    const { data } = this.flatImage;
    for (let i = 0, o = 0; i < WIDTH * HEIGHT; i++, o += 4) {
      const light = this.pixels[i] / 255;
      data[o] = 60 * light;
      data[o + 1] = 12 + 243 * light;
      data[o + 2] = 90 * light;
      data[o + 3] = 255;
    }
    if (this.canvas.width !== WIDTH) {
      this.canvas.width = WIDTH;
      this.canvas.height = HEIGHT;
    }
    this.flat.putImageData(this.flatImage, 0, 0);
  }
}
