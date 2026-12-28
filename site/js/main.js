/** Puts the computer, the monitor, the menu and the keys together, and draws every frame. */

import { Computer, FONT } from './computer.js';
import { adjust, cardWidth, pixelsPerMm } from './display-size.js';
import { listenToKeyboard, listenToPointer } from './input.js';
import { Menu } from './menu.js';
import { change, reset, settings } from './settings.js';
import { GLASS_SIZE, Tube } from './tube.js';

const MOVE_MS = 98; // one move of the snake at the start of a maze
const LOOK_MS = 100;
const CURSOR_MS = 800;
const IDLE_MS = 2500;
const LONGEST_FRAME = 200;
const RULER_STEP = 0.005;

const element = (id) => document.getElementById(id);
const canvas = element('tube');
const menuButton = element('menu');
const card = element('ruler');
const focusScreen = () => canvas.focus({ preventScroll: true });

const tube = new Tube(canvas);
const computer = new Computer({ language: settings.language, speed: settings.speed / 100 });

// --- Starting ------------------------------------------------------------------------------------------------

function greeting() {
  if (matchMedia('(pointer: coarse)').matches) return 'Tap the screen to start SNAKE.';
  return `${document.hasFocus() ? 'Type' : 'Click here, then type'} SNAKE and press Enter to play.`;
}

function restart() {
  showMenu(false);
  computer.boot(greeting());
}

// --- Size of the picture -------------------------------------------------------------------------------------

let shown = 1; // how much of the original size the window has room for
let laidOutFor = '';

function layOut() {
  const aspect = GLASS_SIZE.width / GLASS_SIZE.height;
  const original = GLASS_SIZE.width * pixelsPerMm();
  const room = Math.min(innerWidth, innerHeight * aspect);
  const width = settings.size === 'large' ? room : Math.min(room, original);
  shown = room / original;
  canvas.style.width = `${width}px`;
  canvas.style.height = `${width / aspect}px`;
  tube.resize(width, width / aspect);
  card.style.setProperty('--card', `${cardWidth()}px`);
}

/** Catches a move to another monitor, which is not always reported as a resize. */
function layOutAgainIfMoved() {
  const here = `${screen.width}x${screen.height}@${devicePixelRatio}`;
  if (here !== laidOutFor) layOut();
  laidOutFor = here;
}

const ruler = {
  open: false,
  show(open) {
    this.open = open;
    card.hidden = !open;
    if (!open) focusScreen();
  },
  resize(fraction) {
    adjust(fraction);
    layOut();
  },
  key(event) {
    const smaller = event.key === 'ArrowLeft' || event.key === 'ArrowDown';
    const larger = event.key === 'ArrowRight' || event.key === 'ArrowUp';
    const finished = event.key === 'Escape' || (event.key === 'Enter' && event.target.tagName !== 'BUTTON');
    if (!smaller && !larger && !finished) return;
    event.preventDefault();
    if (finished) this.show(false);
    else this.resize(smaller ? -RULER_STEP : RULER_STEP);
  },
};

// --- Settings ------------------------------------------------------------------------------------------------

function apply() {
  tube.look = {
    ghosting: settings.ghosting,
    interlace: settings.interlace === 'on',
    glow: settings.glow / 100,
    scanLines: settings.scanLines / 100,
    curve: settings.curve / 100,
    brightness: settings.brightness / 100,
  };
  computer.speed = settings.speed / 100;
  layOut();
}

const percent = (label, key, min, max, step = 5) => ({ label, key, min, max, step, unit: '%' });
const sizeText = () => (shown < 0.995 ? `9 inch, shown at ${Math.round(shown * 100)}% to fit` : 'Original, 9 inch');

const menu = new Menu(
  [
    {
      label: 'Screen size',
      key: 'size',
      options: [
        ['original', sizeText],
        ['large', 'As large as fits'],
      ],
    },
    { label: 'Measure the size', action: () => ruler.show(true) },
    {
      label: 'Text in the game',
      key: 'language',
      options: [
        ['en', 'English'],
        ['de', 'German'],
      ],
    },
    { label: 'Ghosting', key: 'ghosting', min: 0, max: 500, step: 10, unit: ' ms' },
    percent('Glow', 'glow', 0, 200),
    percent('Brightness', 'brightness', 50, 160),
    percent('Scan lines', 'scanLines', 0, 100),
    percent('Curve of the glass', 'curve', 0, 200, 10),
    {
      label: 'Interlace',
      key: 'interlace',
      options: [
        ['on', 'On'],
        ['off', 'Off'],
      ],
    },
    percent('Speed', 'speed', 40, 200),
    {
      label: 'Held keys',
      key: 'repeat',
      options: [
        [0, 'Press once'],
        [125, 'Repeat 8 a second'],
        [55, 'Repeat 18 a second'],
      ],
    },
    { label: 'Standard settings', action: () => (reset(), apply()) },
    { label: 'Clear my high scores', action: () => (computer.clearScores(), restart()) },
    { label: 'Quit to DOS', action: restart },
    { label: 'Back to the game', action: () => showMenu(false) },
  ],
  FONT,
  {
    get: (key) => settings[key],
    set(key, value) {
      change(key, value);
      if (key === 'language') {
        computer.speak(value);
        menu.refresh(computer.machine);
      }
      apply();
    },
    close: () => showMenu(false),
  },
);

function showMenu(open) {
  if (open !== menu.open) {
    if (open) {
      computer.pause(performance.now());
      menu.show(computer.machine);
    } else {
      menu.open = false;
      computer.resume();
    }
  }
  focusScreen();
}

// --- The versions for the consoles ---------------------------------------------------------------------------

const cartridges = element('cartridges');

element('consoles').addEventListener('click', () => {
  showMenu(false);
  computer.pause(performance.now());
  cartridges.showModal();
});
cartridges.addEventListener('close', () => {
  computer.resume();
  focusScreen();
});

// --- Input ---------------------------------------------------------------------------------------------------

listenToKeyboard({ computer, menu, showMenu, ruler, cartridges, settings });
listenToPointer({ computer, menu, tube, nameField: element('name') });
menuButton.addEventListener('click', () => showMenu(!menu.open));
element('smaller').addEventListener('click', () => ruler.resize(-RULER_STEP));
element('larger').addEventListener('click', () => ruler.resize(RULER_STEP));
element('done').addEventListener('click', () => ruler.show(false));
addEventListener('resize', layOut);
document.addEventListener('visibilitychange', () => (computer.time = 0));

let idle = 0;
addEventListener('pointermove', () => {
  document.body.classList.remove('quiet');
  clearTimeout(idle);
  idle = setTimeout(() => document.body.classList.add('quiet'), IDLE_MS);
});

// --- Every frame ---------------------------------------------------------------------------------------------

let drawn = 0;
let looked = 0;

function frame() {
  requestAnimationFrame(frame);
  const now = performance.now();
  const elapsed = drawn ? Math.min(now - drawn, LONGEST_FRAME) : 16;
  drawn = now;

  computer.advance(now);
  if (now - looked > LOOK_MS || computer.machine.done) {
    looked = now;
    layOutAgainIfMoved();
    if (!menu.open) computer.look();
  }
  if (computer.prompt) computer.prompt.cursor(!menu.open && now % CURSOR_MS < CURSOR_MS / 2);
  if (menu.open) menu.draw(now, MOVE_MS / computer.speed);
  tube.draw(menu.open ? menu.mem : computer.machine.mem, elapsed);
}

computer.boot(greeting());
apply();
focusScreen();
requestAnimationFrame(frame);
