// Port of KuroCatEngine/KeyMap.swift (KuroCat by chanke17, MIT). Keys are strings named like the Swift enum.

const LABELS = {
  escape: 'ESC', grave: '~', k1: '1', k2: '2', k3: '3', k4: '4', k5: '5', k6: '6', k7: '7', k8: '8', k9: '9', k0: '0',
  minus: '-', equal: '=', backspace: '⌫', forwardDelete: '⌦', tab: '⇥', leftBracket: '[', rightBracket: ']',
  backslash: '\\', capsLock: '⇪', semicolon: ';', quote: "'", enter: '↵', leftShift: '⇧', rightShift: '⇧',
  comma: ',', period: '.', slash: '/', leftControl: '⌃', rightControl: '⌃', leftOption: '⌥', rightOption: '⌥',
  leftCommand: '⌘', rightCommand: '⌘', space: '␣', fn: 'Fn', arrowUp: '↑', arrowDown: '↓', arrowLeft: '←', arrowRight: '→',
};
export function badgeLabel(k) {
  if (LABELS[k]) return LABELS[k];
  if (/^f\d+$/.test(k)) return k.toUpperCase();
  return k.toUpperCase();
}

const VISUAL = { grave: 'escape', forwardDelete: 'backspace', rightControl: 'fn',
  f1: 'k1', f2: 'k2', f3: 'k3', f4: 'k4', f5: 'k5', f6: 'k6', f7: 'k7', f8: 'k8', f9: 'k9', f10: 'k0', f11: 'minus', f12: 'equal' };
export const visualKey = (k) => VISUAL[k] || k;

const RIGHT_PAW = new Set(['escape', 'k1', 'k2', 'k3', 'k4', 'k5', 'k6', 'tab', 'q', 'w', 'e', 'r', 't',
  'capsLock', 'a', 's', 'd', 'f', 'g', 'leftShift', 'z', 'x', 'c', 'v', 'b', 'leftControl', 'leftOption', 'leftCommand', 'space']);
/** Viewer-left paw (the cat's right hand), as in the app. */
export const prefersLeftPaw = (k) => !RIGHT_PAW.has(visualKey(k));

/** KeyboardEvent.code -> physical key. */
export function fromCode(code) {
  let m;
  if ((m = /^Key([A-Z])$/.exec(code))) return m[1].toLowerCase();
  if ((m = /^(?:Digit|Numpad)(\d)$/.exec(code))) return 'k' + m[1];
  if ((m = /^F(\d{1,2})$/.exec(code)) && +m[1] >= 1 && +m[1] <= 12) return 'f' + m[1];
  return ({
    Escape: 'escape', Backquote: 'grave', Minus: 'minus', Equal: 'equal', Backspace: 'backspace', Delete: 'forwardDelete',
    Tab: 'tab', BracketLeft: 'leftBracket', BracketRight: 'rightBracket', Backslash: 'backslash', IntlBackslash: 'grave',
    CapsLock: 'capsLock', Semicolon: 'semicolon', Quote: 'quote', Enter: 'enter', NumpadEnter: 'enter',
    ShiftLeft: 'leftShift', ShiftRight: 'rightShift', Comma: 'comma', Period: 'period', NumpadDecimal: 'period', Slash: 'slash',
    ControlLeft: 'leftControl', ControlRight: 'rightControl', AltLeft: 'leftOption', AltRight: 'rightOption',
    MetaLeft: 'leftCommand', MetaRight: 'rightCommand', OSLeft: 'leftCommand', OSRight: 'rightCommand', Fn: 'fn',
    Space: 'space', ArrowUp: 'arrowUp', ArrowDown: 'arrowDown', ArrowLeft: 'arrowLeft', ArrowRight: 'arrowRight',
  })[code] || null;
}

const ROWS = [
  [['escape', 1, 1], ['k1', 1], ['k2', 1], ['k3', 1], ['k4', 1], ['k5', 1], ['k6', 1], ['k7', 1], ['k8', 1], ['k9', 1], ['k0', 1], ['minus', 1], ['equal', 1], ['backspace', 2]],
  [['tab', 1.5], ['q', 1], ['w', 1], ['e', 1], ['r', 1], ['t', 1], ['y', 1], ['u', 1], ['i', 1], ['o', 1], ['p', 1], ['leftBracket', 1], ['rightBracket', 1], ['backslash', 1.5]],
  [['capsLock', 1.75], ['a', 1], ['s', 1], ['d', 1], ['f', 1], ['g', 1], ['h', 1], ['j', 1], ['k', 1], ['l', 1], ['semicolon', 1], ['quote', 1], ['enter', 2.25, 1]],
  [['leftShift', 2.25], ['z', 1], ['x', 1], ['c', 1], ['v', 1], ['b', 1], ['n', 1], ['m', 1], ['comma', 1], ['period', 1], ['slash', 1], ['rightShift', 1.75], ['arrowUp', 1]],
  [['leftControl', 1.25], ['leftOption', 1.25], ['leftCommand', 1.25], ['space', 6.25], ['rightCommand', 1], ['rightOption', 1], ['arrowLeft', 1], ['arrowDown', 1], ['arrowRight', 1]],
];
export const keycaps = [];
ROWS.forEach((row, r) => {
  let cur = 0;
  for (const [key, w, amber] of row) {
    keycaps.push({ key, row: r, xUnits: cur / 15, widthUnits: w / 15, isAmberAccent: !!amber });
    cur += w;
  }
});
export const lookup = Object.fromEntries(keycaps.map((c) => [c.key, c]));

/** Level keyboard (the app default). su 0..1 left to right, sv 0..1 top to bottom. */
export function screenQuadPoint(su, sv) {
  const tl = [109, 242], tr = [281, 242], bl = [103, 287], br = [287, 287];
  const tx = tl[0] + (tr[0] - tl[0]) * su, ty = tl[1] + (tr[1] - tl[1]) * su;
  const bx = bl[0] + (br[0] - bl[0]) * su, by = bl[1] + (br[1] - bl[1]) * su;
  return { x: tx + (bx - tx) * sv, y: ty + (by - ty) * sv };
}
export const canvasPointUV = (u, v) => screenQuadPoint(1 - u, 1 - v);
export function canvasPoint(key) {
  const cap = lookup[visualKey(key)];
  if (!cap) return canvasPointUV(0.5, 0.5);
  return canvasPointUV(cap.xUnits + cap.widthUnits * 0.5, (cap.row + 0.5) / 5);
}
