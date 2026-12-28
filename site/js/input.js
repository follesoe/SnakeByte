/** Keyboard, mouse and touch. */

const ARROWS = { ArrowUp: 'i', ArrowLeft: 'j', ArrowDown: 'm', ArrowRight: 'k' };
const NAMED = { Enter: 13, Backspace: 8, ' ': 32 };
const CONTROL = { q: 17, e: 5, i: 9 };
const REPEAT_DELAY = 500;
const SWIPE = 18; // pixels a finger moves before it counts as a turn

const isButton = (element) => element.tagName === 'BUTTON';

/** The character code a key sends to the computer, or 0. */
function characterCode({ key, ctrlKey }) {
  if (ctrlKey) return CONTROL[key.toLowerCase()] || 0;
  if (ARROWS[key]) return ARROWS[key].charCodeAt(0);
  if (NAMED[key]) return NAMED[key];
  return key.length === 1 && key.charCodeAt(0) < 127 ? key.charCodeAt(0) : 0;
}

/**
 * @param {object} page
 * @param {Computer} page.computer
 * @param {Menu} page.menu
 * @param {(open: boolean) => void} page.showMenu
 * @param {{open: boolean, key: (event) => void}} page.ruler the size measuring card
 * @param {HTMLDialogElement} page.cartridges handles its own keys
 * @param {{repeat: number}} page.settings
 */
export function listenToKeyboard({ computer, menu, showMenu, ruler, cartridges, settings }) {
  let held = '';
  let timer = 0;

  const release = () => {
    clearTimeout(timer);
    held = '';
  };

  addEventListener('keydown', (event) => {
    const { key, code, target, timeStamp } = event;
    if (event.metaKey || event.altKey || key === 'Tab' || cartridges.open) return;
    if (ruler.open) {
      ruler.key(event);
      return;
    }
    if (isButton(target) && (key === 'Enter' || key === ' ')) return;
    if (menu.open) {
      if (event.ctrlKey) return;
      event.preventDefault();
      menu.key(key);
      return;
    }
    if (key === 'Escape') {
      event.preventDefault();
      release();
      showMenu(true);
      return;
    }

    const character = characterCode(event);
    if (!character || (computer.prompt && ARROWS[key])) return;
    event.preventDefault();
    if (event.repeat) return; // the system's own repeat is not the Apricot's
    computer.press(character, timeStamp);
    release();
    if (settings.repeat) {
      held = code;
      const again = () => {
        computer.press(character, performance.now());
        timer = setTimeout(again, settings.repeat);
      };
      timer = setTimeout(again, REPEAT_DELAY);
    }
  });

  addEventListener('keyup', ({ code }) => {
    if (code === held) release();
  });
  addEventListener('blur', release);
}

/**
 * The menu takes mouse and finger. In the game, a swipe turns the snake and a tap moves things along.
 *
 * @param {object} page
 * @param {Computer} page.computer
 * @param {Menu} page.menu
 * @param {Tube} page.tube
 * @param {HTMLInputElement} page.nameField calls up a phone's keyboard, to enter a name in the high score list
 */
export function listenToPointer({ computer, menu, tube, nameField }) {
  let start = null;
  let direction = '';

  const send = (character) => computer.press(character.charCodeAt(0), performance.now());
  const taps = {
    dos: () => computer.type('SNAKE\r'),
    instructions: () => send(' '),
    keys: () => send('\r'),
    scores: () => nameField.focus(),
    again: () => send('j'),
  };
  const cell = ({ clientX, clientY }) => {
    const box = tube.canvas.getBoundingClientRect();
    return tube.cellAt((clientX - box.left) / box.width, (clientY - box.top) / box.height);
  };

  addEventListener('pointerdown', (event) => {
    if (event.target.closest('button, #ruler, #cartridges')) return;
    if (menu.open) menu.press(...cell(event));
    else if (event.pointerType !== 'mouse') {
      start = [event.clientX, event.clientY];
      direction = '';
    }
  });

  addEventListener('pointermove', (event) => {
    if (menu.open) menu.hover(...cell(event));
    if (menu.open || !start) return;
    const x = event.clientX - start[0];
    const y = event.clientY - start[1];
    if (Math.max(Math.abs(x), Math.abs(y)) < SWIPE) return;
    let arrow = x > 0 ? 'ArrowRight' : 'ArrowLeft';
    if (Math.abs(y) >= Math.abs(x)) arrow = y > 0 ? 'ArrowDown' : 'ArrowUp';
    start = [event.clientX, event.clientY];
    if (arrow === direction) return;
    direction = arrow;
    if (!computer.prompt) send(ARROWS[arrow]);
  });

  addEventListener('pointerup', () => {
    menu.release();
    if (start && !direction && !menu.open && taps[computer.mode]) taps[computer.mode]();
    start = null;
  });
  addEventListener('pointercancel', () => {
    menu.release();
    start = null;
  });

  nameField.addEventListener('beforeinput', (event) => {
    event.preventDefault();
    if (event.inputType === 'deleteContentBackward') send('\b');
    else if (event.inputType === 'insertLineBreak') {
      send('\r');
      nameField.blur();
    } else {
      for (const character of event.data || '') if (character.charCodeAt(0) < 127) send(character);
    }
  });
}
