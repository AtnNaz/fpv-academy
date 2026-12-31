// Single source of truth for picture and sound. Times in seconds.
export const BPM = 140, BEAT = 60 / BPM, BAR = BEAT * 4, FPS = 60;
export const at = (bar, beat = 0) => bar * BAR + beat * BEAT;
export const DUR = at(20) + 4.4;
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const lerp = (a, b, k) => a + (b - a) * k;
export const smooth = (a, b, x) => { const k = clamp((x - a) / (b - a)); return k * k * (3 - 2 * k); };
export const back = (k, s = 1.9) => k <= 0 ? 0 : k >= 1 ? 1 : 1 + (s + 1) * (k - 1) ** 3 + s * (k - 1) ** 2;
export const hash = n => { const x = Math.sin(n * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };

// Forward speed of the drone (units/s), linear between keys.
const V = [[0, 0], [at(3, 1), 0], [at(3, 3), 1.2], [at(4), 3], [at(4, .7), 7.2], [at(8), 7.2], [at(8, .5), 7.8], [at(11, 3), 7.8], [at(12, 1.6), .25],
  [at(13, 3), .25], [at(14), 4], [at(14, .7), 10.5], [at(17, 3), 10.5], [at(18, 2), 0], [DUR + 1, 0]];
const speedAt = t => { let i = 1; while (i < V.length - 1 && t > V[i][0]) i++; const [a, u] = V[i - 1], [b, v] = V[i]; return lerp(u, v, clamp((t - a) / (b - a))); };
const N = Math.ceil((DUR + 1) * 240), D = new Float64Array(N + 1);
for (let i = 1; i <= N; i++) D[i] = D[i - 1] + speedAt((i - .5) / 240) / 240;
export const dist = t => { const x = clamp(t * 240, 0, N - 1), i = Math.floor(x); return lerp(D[i], D[i + 1], x - i); };
export const timeAt = d => { let a = 0, b = N; while (b - a > 1) { const m = (a + b) >> 1; D[m] < d ? a = m : b = m; } return b / 240; };
export { speedAt };

// Gates: the drone passes each one exactly on its beat.
const G = [[4, 2, 'square', -.7, 1.5], [5, 0, 'square', .8, 1.7], [5, 2, 'arch', -.5, 1.3], [6, 0, 'square', .9, 1.6], [6, 2, 'arch', -.9, 1.4], [7, 0, 'square', .3, 1.9], [7, 2, 'square', -.6, 1.5],
  [8, 2, 'arch', .7, 1.4], [9, 0, 'hangar', 0, 1.35], [9, 2, 'square', -.9, 1.7], [10, 2, 'arch', .6, 2.0], [11, 0, 'square', -.6, 1.5], [11, 2, 'arch', .2, 1.5],
  [14, 2, 'start', 0, 1.6], [15, 0, 'square', -1.0, 1.5], [15, 2, 'arch', .9, 1.4], [16, 0, 'crane', 0, 1.7], [16, 2, 'square', 1.0, 1.7], [17, 0, 'arch', -.8, 1.4], [17, 2, 'start', 0, 1.7]];
export const GATES = G.map(([bar, beat, type, x, y]) => ({ t: at(bar, beat), type, x, y, d: dist(at(bar, beat)) }));

// Lateral and vertical path through the gates.
const PATH = [[0, 0, .34], [at(3, 0), 0, .34], [at(3, 2), 0, .95], [at(4), 0, .8], ...GATES.map(g => [g.t, g.x, g.y]),
  [at(12, 2), 0, 1.75], [at(13, 3), 0, 1.7], [at(18, 1), 0, 2.0], [at(19, 2), 0, 2.6], [at(20), 0, 2.9], [at(20, 2.6), 0, .62], [DUR + 2, 0, .62]].sort((a, b) => a[0] - b[0]);
export const path = t => {
  let i = 0; while (i < PATH.length - 2 && t >= PATH[i + 1][0]) i++;
  const p = PATH[Math.max(i - 1, 0)], q = PATH[i], r = PATH[i + 1], s = PATH[Math.min(i + 2, PATH.length - 1)];
  const h = r[0] - q[0], k = clamp((t - q[0]) / h), out = [];
  for (const c of [1, 2]) {
    const m0 = p === q ? 0 : (r[c] - p[c]) / (r[0] - p[0]) * h * .8, m1 = s === r ? 0 : (s[c] - q[c]) / (s[0] - q[0]) * h * .8;
    const k2 = k * k, k3 = k2 * k; out.push((2 * k3 - 3 * k2 + 1) * q[c] + (k3 - 2 * k2 + k) * m0 + (3 * k2 - 2 * k3) * r[c] + (k3 - k2) * m1);
  }
  return out;
};

// Accordion panels. Panel k covers distance [k*L - 3, (k+1)*L - 3].
export const L = 6, OFF = 3;
export const PANELS = Math.ceil((dist(DUR) + OFF + 1) / L) + 1;     // the last one is the cover
export const LAST = PANELS - 1;
const half = BEAT / 2, snapDown = (t, g) => Math.floor(t / g + 1e-6) * g;
export const panels = Array.from({ length: PANELS }, (_, k) => {
  const d0 = k * L - OFF, mid = d0 + L / 2;
  let open = k === 0 ? -9 : k <= 3 ? at(2, (k - 1) * 1 + 1) : snapDown(timeAt(d0 - 14), half);
  const tm = timeAt(mid);
  const sec = k === 0 ? 'desk' : tm < at(8) ? 'hall' : mid < dist(at(12)) - 5 ? 'park' : mid < dist(at(14)) + 7 ? 'lab' : 'yard';
  return { k, d0, open, sec };
});
export const foldTime = k => at(18, 2.75) + (k - (LAST - 6)) * half * 1.0;  // closing order
export const COVER = at(19, 3);                                         // cover flips, lands on bar 20

// Text signs: [in, out, lines, style]
export const SIGNS = [
  { a: 0, b: at(1, 3.6), text: ["DRONE'U", 'KIRMADAN'], s: 'word' },
  { a: at(2, 0), b: at(3, 3.4), text: ['UÇMAYI', 'ÖĞREN'], s: 'word' },
  { a: at(4, 1), b: at(7, 3), text: ['9 DERS', 'adım adım eğitim'], s: 'sign' },
  { a: at(8, 1), b: at(11, 2.5), text: ['3 HARİTA', 'salon · park · sanayi'], s: 'sign' },
  { a: at(12, 1), b: at(13, 3.4), text: ['ATÖLYE', "drone'unu kendin kur"], s: 'sign' },
  { a: at(14, 1), b: at(17, 3), text: ['YARIŞ', 'rakibini geride bırak'], s: 'sign' },
  { a: at(20, 4), b: DUR, text: ['UÇUŞA', 'HAZIR MISIN?'], s: 'cta' },
];
export const ROLLS = [[at(10, 0), at(10, 1.6), 1], [at(16, 1), at(16, 3), -1]];
export const ARMS = [at(0, 0), at(0, 1), at(0, 2), at(0, 3)];
export const BLINKS = [at(1, 1), at(1, 1.5), at(20, 3.4)];
// Spots where scenery stands; filled by the page and by the mixer alike.
export const props = (() => {
  const out = [];
  for (const p of panels) {
    if (p.k === 0 || p.k === LAST) continue;
    for (let i = 0; i < 6; i++) {
      const side = i % 2 ? 1 : -1, r = hash(p.k * 13 + i), d = p.d0 + .5 + (i >> 1) * 1.95 + r * .7;
      if (GATES.some(g => Math.abs(g.d - d) < .35 && Math.abs(g.x - side * 2.6) < 1.6)) continue;
      const x = side * (2.75 + hash(p.k * 7 + i * 3) * 1.0), pop = Math.max(snapDown(timeAt(d - 11.5), half), p.open + BEAT * .8);
      out.push({ k: p.k, sec: p.sec, i, d, x, pop, r: hash(p.k * 31 + i * 5) });
    }
  }
  return out;
})();
for (const g of GATES) g.pop = Math.max(snapDown(timeAt(g.d - 12), half), panels[Math.min(LAST, Math.floor((g.d + OFF) / L))].open + BEAT * .8);
