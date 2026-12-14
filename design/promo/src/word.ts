import { vv } from './layout';

// Chữ "Roost" ghép bằng ô vuông (phần kết ý 2 và đoạn tổng kết dồn thành chữ). Phông chấm 7 hàng; chữ thường ở hàng 2 đến 6.
export const GLYPHS: string[][] = [
  ['####.', '#...#', '#...#', '####.', '#.#..', '#..#.', '#...#'],
  ['....', '....', '.##.', '#..#', '#..#', '#..#', '.##.'],
  ['....', '....', '.##.', '#..#', '#..#', '#..#', '.##.'],
  ['....', '....', '.###', '#...', '.##.', '...#', '###.'],
  ['.#.', '.#.', '###', '.#.', '.#.', '.#.', '..#'],
];
// logo Roost nằm trên chữ; bản dọc: chữ nhỏ hơn cho vừa khung hẹp
export const CELL = vv(58, 40), TILE = vv(51, 35), GTOP = vv(300, 880), TILE_R = TILE * 0.225;
export const LOGO = { top: vv(116, 640), size: vv(150, 200) };
export type WCell = { x: number; y: number; col: number; row: number };
// theo cột từ trái sang phải, trong cột từ trên xuống
export const WCELLS: WCell[] = (() => {
  const cols = GLYPHS.reduce((a, g) => a + g[0].length, 0) + GLYPHS.length - 1;
  const left = 960 - (cols * CELL) / 2;
  const out: WCell[] = [];
  let c0 = 0;
  GLYPHS.forEach((g) => {
    for (let c = 0; c < g[0].length; c++) for (let r = 0; r < 7; r++) if (g[r][c] === '#') out.push({ col: c0 + c, row: r, x: left + (c0 + c) * CELL + CELL / 2, y: GTOP + r * CELL + CELL / 2 });
    c0 += g[0].length + 1;
  });
  return out;
})();
export const TILE_SHADOW = '0 8px 16px rgba(20,14,40,.16)';
