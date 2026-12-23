// Writes the weapon models in DCTWar/models as OBJ + MTL. Run: node tools/make_models.mjs
// Shapes are given in the game's axes: X forward, Y right, Z up, in cm. The origin is where the hand holds the weapon.
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';

const out = join(dirname(fileURLToPath(import.meta.url)), '..', 'DCTWar', 'models');
const colors = {
  steel: [0.32, 0.34, 0.38], dark: [0.05, 0.055, 0.065], grip: [0.09, 0.07, 0.06], brass: [0.55, 0.36, 0.1],
  orange: [0.8, 0.22, 0.02], blue: [0.02, 0.25, 0.9], cyan: [0.05, 0.8, 0.95], olive: [0.14, 0.17, 0.08], red: [0.7, 0.04, 0.03],
};
const sub = (a, b) => a.map((v, i) => v - b[i]);
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a, b) => a.reduce((s, v, i) => s + v * b[i], 0);
const mean = pts => [0, 1, 2].map(i => pts.reduce((s, p) => s + p[i], 0) / pts.length);

// A convex solid from points and faces: every face is turned so that it looks outward.
function solid(material, points, faces) {
  const file = points.map(([x, y, z]) => [x, -y, z]);          // the file is right-handed, the game left-handed
  const middle = mean(file);
  return { material, points: file, faces: faces.map(f => {
    const p = f.map(i => file[i]);
    const n = cross(sub(p[1], p[0]), sub(p[2], p[0]));
    return dot(n, sub(mean(p), middle)) < 0 ? [...f].reverse() : f;
  }) };
}
// A box around (x, y, z). `pitch` leans it in degrees around the Y axis (positive: top goes back).
function box(material, [x, y, z], [sx, sy, sz], pitch = 0) {
  const a = pitch * Math.PI / 180, pts = [];
  for (const i of [-1, 1]) for (const j of [-1, 1]) for (const k of [-1, 1]) {
    const px = i * sx / 2, pz = k * sz / 2;
    pts.push([x + px * Math.cos(a) - pz * Math.sin(a), y + j * sy / 2, z + px * Math.sin(a) + pz * Math.cos(a)]);
  }
  return solid(material, pts, [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]);
}
// A round bar along X from x1 (radius r1) to x2 (radius r2).
function bar(material, x1, x2, y, z, r1, r2 = r1, sides = 12) {
  const pts = [], faces = [[], []];
  for (let i = 0; i < sides; i++) {
    const a = 2 * Math.PI * i / sides;
    pts.push([x1, y + r1 * Math.cos(a), z + r1 * Math.sin(a)], [x2, y + r2 * Math.cos(a), z + r2 * Math.sin(a)]);
    const n = (i + 1) % sides;
    faces.push([2 * i, 2 * n, 2 * n + 1, 2 * i + 1]);
    faces[0].push(2 * i); faces[1].push(2 * i + 1);
  }
  return solid(material, pts, faces);
}

const models = {
  wrench: [
    box('steel', [0, 0, 8], [3, 1.4, 26]), box('orange', [0, 0, -2], [3.6, 2, 12]),
    box('steel', [0, 0, 22], [8, 1.8, 4]), box('steel', [-3, 0, 26.5], [2.4, 1.8, 6]), box('steel', [3, 0, 26], [2.4, 1.8, 5]),
  ],
  pistol: [
    box('steel', [5, 0, 5], [20, 2.8, 3.6]), box('dark', [4.5, 0, 2.4], [18, 2.5, 2]), box('grip', [-2.6, 0, -3], [4.2, 2.6, 10], 14),
    bar('dark', 15, 16.6, 0, 5, 0.9), box('dark', [2.6, 0, -0.6], [5, 0.7, 0.7]), box('dark', [4.8, 0, 0.6], [0.7, 0.7, 2.6]),
    box('orange', [13.6, 0, 7.2], [0.8, 0.5, 0.8]), box('dark', [-3.6, 0, 7.2], [1, 1.8, 0.8]),
  ],
  rifle: [
    box('dark', [6, 0, 4], [30, 3.6, 5.6]), box('steel', [25, 0, 4.4], [16, 3.2, 3.8]), bar('dark', 33, 46, 0, 4.6, 0.9),
    bar('steel', 43, 46.5, 0, 4.6, 1.4), box('grip', [-4, 0, -3], [4, 2.8, 10], 16), box('dark', [8, 0, -5], [5, 2.2, 13], -10),
    box('dark', [-16, 0, 3], [16, 2.8, 3.4]), box('grip', [-24, 0, 1], [2.4, 3.2, 9]),
    box('dark', [4, 0, 8], [12, 1.6, 1.6]), bar('steel', -1, 9, 0, 10, 1.7), box('orange', [22, 0, 6.8], [4, 1, 0.8]),
  ],
  zapper: [
    box('dark', [3, 0, 4], [18, 4, 5]), box('grip', [-3, 0, -3], [4, 2.8, 10], 14), bar('blue', -4, 10, 0, 8.2, 1.8),
    bar('cyan', 12.4, 14, 0, 4, 3.6), bar('cyan', 16.4, 18, 0, 4, 3.1), bar('cyan', 20.4, 22, 0, 4, 2.6),
    bar('steel', 11, 25, 0, 4, 1), bar('cyan', 25, 27, 0, 4, 1.5, 0.4), box('orange', [2, 2.2, 4], [8, 0.5, 1.4]),
  ],
  rocket: [
    bar('olive', -40, 38, 0, 4, 5.4, 5.4, 16), bar('dark', 38, 41, 0, 4, 6.4, 6.4, 16), bar('dark', -48, -40, 0, 4, 7.6, 5.4, 16),
    bar('red', 41, 48, 0, 4, 4, 0.6), box('grip', [2, 0, -6], [4, 3, 10], 14), box('grip', [18, 0, -5], [3.4, 3, 8]),
    box('dark', [4, -6.8, 8], [10, 2.4, 4]), bar('cyan', 9, 9.6, -6.8, 8, 1),
  ],
};

mkdirSync(out, { recursive: true });
writeFileSync(join(out, 'weapons.mtl'), Object.entries(colors).map(([n, c]) => `newmtl ${n}\nKd ${c.join(' ')}\n`).join('\n'));
for (const [name, parts] of Object.entries(models)) {
  let text = `mtllib weapons.mtl\no ${name}\n`, base = 1, faces = 0;
  for (const p of parts) {
    text += p.points.map(v => `v ${v.map(n => +n.toFixed(3)).join(' ')}\n`).join('') + `usemtl ${p.material}\n`;
    text += p.faces.map(f => `f ${f.map(i => i + base).join(' ')}\n`).join('');
    base += p.points.length; faces += p.faces.length;
  }
  writeFileSync(join(out, `${name}.obj`), text);
  console.log(`${name}: ${parts.length} parts, ${faces} faces`);
}
