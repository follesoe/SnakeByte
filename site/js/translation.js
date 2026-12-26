/**
 * English text for the original program.
 *
 * Every German string is replaced in memory by an English one of exactly the same length, so the program itself
 * runs unchanged. The game's own picture characters keep their codes.
 */

import { COLUMNS, ROWS, SCREEN } from './machine.js';

const SNAKE = '\xca\xcb\xda\xdb\xda\xdb\xda\xdb\xc2\xc3',
  APPLE = '\xa2\xa3';
const PAIRS = [
  // instructions
  ['S P I E L A N L E I T U N G   S N A K E - B Y T E', '   H O W   T O   P L A Y   S N A K E - B Y T E'],
  [
    `    Sie stehen in diesem Spiel als Schlange ${SNAKE} vor der Aufgabe,`,
    `    You are a snake ${SNAKE}, and your task is to eat`,
  ],
  [
    `    Aepfel ${APPLE} zu fressen, die in einem Irrgarten herumliegen. Es ist`,
    `    the apples ${APPLE} that are lying around in a maze. There is only`,
  ],
  [
    '    immer nur einer zur Zeit, es sei denn Sie lassen sich zuviel Zeit, denn',
    '    ever one at a time, unless you take too long. In that case you get',
  ],
  [
    `    dann erhalten Sie weitere 3 Aepfel ${APPLE + APPLE + APPLE}, die zusaetzlich auch noch`,
    `    3 more apples ${APPLE + APPLE + APPLE}, which have to be eaten as well`,
  ],
  ['    gefressen werden muessen (siehe Zeitachse rechts !).', '    (see the time bar on the right !).'],
  [
    `    Mit jedem Apfel ${APPLE} den die Schlange frisst, wird sie laenger und`,
    `    With every apple ${APPLE} it eats, the snake gets longer and gets in`,
  ],
  [
    '    behindert sich somit selber. denn sie darf weder in sich selbst beissen,',
    '    its own way, because it must neither bite itself nor run its head',
  ],
  ['    noch mit dem Kopf gegen ein Hindernis laufen.', '    into an obstacle.'],
  [
    `    Haben Sie alle Aepfel ${APPLE} gefressen, so erscheint oben ein Ausgang, in`,
    `    Once you have eaten all the apples ${APPLE}, an exit appears at the top.`,
  ],
  [
    '    den die Schlange hineinkriechen muss, um das naechste Bild zu erreichen.',
    '    The snake has to crawl into it to reach the next maze.',
  ],
  [
    '    Fuer jedes geschaffte Bild erhalten Sie ein weiteres Leben und fuer',
    '    For every maze you finish you get another life, and for every',
  ],
  [
    `    jeden gefressenen ${APPLE} entsprechend der Schwierigkeitsstufe Punkte.`,
    `    ${APPLE} you eat you get points, according to the difficulty.`,
  ],
  ["         So, das waer's. Und nun viel Spass!", "         So, that's it. And now, have fun!"],
  ['Druecken Sie eine Taste zum Start!', 'Press any key to start!'],
  ['gez.:', 'sgd.:'],
  // keys
  ['T A S T E N D E F I N I T I O N', 'C H O O S E   Y O U R   K E Y S'],
  ['spezielle Funktionen :', 'special keys :'],
  ['^E = Spielende', '^E = end game'],
  ['^Q = naechstes Bild', '^Q = next maze'],
  ['^I = naechste Stufe', '^I = next stage'],
  // during the game
  ['PUNKTE :', ' SCORE :'],
  ['BILDNR.', 'MAZE   '],
  ['STUFE : ', 'STAGE : '],
  // afterwards
  ['Sie haben ', 'You lasted'],
  [' lang gespielt und dabei', ' and in that time scored'],
  [' Punkte erreicht !', ' points !'],
  ['Und damit den HIGHSCORE !', 'And that is a HIGHSCORE !'],
  ['Und damit den ', 'This ranks no '],
  ['ten Platz', ' overall!'],
  ['Und haben sich damit leider nicht plaziert !', ' Sadly, that is not enough for the list !'],
  ['D I E  B E S T E N  A P F E L F R E S S E R :', '    T H E  B E S T  A P P L E  E A T E R S :'],
  ['   Zeit : ', '   Time : '],
  ['Noch ein Spielchen <J> <N>', '  Another game ?   <Y> <N>'],
  ['<J>', '<Y>'], // the suggested answer
  ['  Tastendefinition     <T>', '  Choose your keys     <T>'],
  ['    Spielanleitung     <S>', '      Instructions     <S>'],
  ['Dann eben nicht, Sie Arschloch !', 'Suit yourself, you a**hole !'],
  ['Sie beschaeftige ich nie wieder', "I won't keep you busy again for"],
  [' lang !', ' !'],
];

const TEXTS = PAIRS.map(([de, en]) => {
  if (en.length > de.length) throw new Error(`Too long: ${en}`);
  return { de, en: en.padEnd(de.length) };
});

const INDENT = '    ';
const PROGRAM_START = 0x10100;
const PROGRAM_END = 0x40000;

/** Swaps the language ('de' or 'en') in the program's memory and in whatever is on the screen now. */
export function translate(machine, language) {
  const { mem } = machine;
  const other = language === 'en' ? 'de' : 'en';

  for (const text of TEXTS) {
    const from = text[other];
    const to = text[language];
    const { length } = from;
    const first = from.charCodeAt(0);

    nextInMemory: for (
      let at = mem.indexOf(first, PROGRAM_START);
      at >= 0 && at < PROGRAM_END;
      at = mem.indexOf(first, at + 1)
    ) {
      for (let i = 1; i < length; i++) if (mem[at + i] !== from.charCodeAt(i)) continue nextInMemory;
      for (let i = 0; i < length; i++) mem[at + i] = to.charCodeAt(i);
    }

    replaceOnScreen(machine, from, to);
  }
}

/** Replaces a text on the screen by one of the same length, and keeps the attributes of each character. */
export function replaceOnScreen(machine, from, to) {
  const { fontBase } = machine;
  const { length } = from;
  const screenCode = (cell) => (machine.readWord(SCREEN + cell * 2) & 0x7ff) - fontBase;

  // the frame around the instructions covers the spaces that a line starts with
  const indent = from.startsWith(INDENT) && to.startsWith(INDENT) ? INDENT.length : 0;
  nextOnScreen: for (let cell = 0; cell + length <= COLUMNS * ROWS; cell++) {
    for (let i = indent; i < length; i++) {
      if (screenCode(cell + i) !== from.charCodeAt(i)) continue nextOnScreen;
    }
    for (let i = indent; i < length; i++) {
      const address = SCREEN + (cell + i) * 2;
      const attributes = machine.readWord(address) & 0xf800;
      machine.writeWord(address, attributes | (fontBase + to.charCodeAt(i)));
    }
  }
}
