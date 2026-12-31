// Beat and sound effects, synthesised from the same timeline. Writes out/mix.wav.
import { writeFileSync } from 'fs';
import * as T from './timeline.js';
const { at, BEAT, BAR, DUR, clamp, lerp, smooth } = T, SR = 48000, N = Math.ceil(DUR * SR);
const bus = () => [new Float32Array(N), new Float32Array(N)];
const drums = bus(), bass = bus(), mus = bus(), fx = bus(), send = bus();
let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647 * 2 - 1;
const midi = m => 440 * 2 ** ((m - 69) / 12);
// add a mono generator f(time, index) to a bus
function put(b, t, len, f, gain = 1, pan = 0, wet = 0) {
  const s0 = Math.round(t * SR), n = Math.floor(len * SR), gl = gain * Math.cos((pan + 1) * Math.PI / 4) * 1.414, gr = gain * Math.sin((pan + 1) * Math.PI / 4) * 1.414;
  for (let i = 0; i < n; i++) { const j = s0 + i; if (j < 0) continue; if (j >= N) break; const v = f(i / SR, i); b[0][j] += v * gl; b[1][j] += v * gr; if (wet) { send[0][j] += v * gl * wet; send[1][j] += v * gr * wet; } }
}
const env = (t, a, d) => Math.min(t / a, 1) * Math.exp(-Math.max(t - a, 0) / d);
const filt = (type, fc, q = .8) => { let l = 0, b = 0; return (x, f = fc) => { const g = 2 * Math.sin(Math.PI * Math.min(f, 11000) / SR); let h; for (let k = 0; k < 2; k++) { h = x - l - b / q; b += g * h * .5; l += g * b * .5; } return type === 'lp' ? l : type === 'hp' ? h : b; }; };

// --- drums
const kick = (t, g = 1) => put(drums, t, .42, x => Math.sin(2 * Math.PI * (46 * x + 150 * .028 * (1 - Math.exp(-x / .028)))) * env(x, .001, .15) + (x < .004 ? rnd() * .4 : 0), .95 * g);
const snare = (t, g = 1) => { const f = filt('bp', 1900, .9), h = filt('hp', 5200); put(drums, t, .3, x => { const n = rnd(); return f(n) * env(x, .001, .075) * 1.5 + h(n) * env(x, .001, .045) * .5 + Math.sin(2 * Math.PI * 195 * x) * env(x, .001, .05) * .6; }, .62 * g, 0, .16);
  for (const o of [.009, .019]) { const c = filt('bp', 1500, 1.5); put(drums, t + o, .05, x => c(rnd()) * env(x, .001, .012), .5 * g, o * 20 - .3); } };
const hat = (t, g = 1, open = 0, pan = .2) => { const f = filt('hp', 8200); put(drums, t, open ? .22 : .06, x => f(rnd()) * env(x, .0008, open ? .07 : .017), .23 * g, pan); };
// paper percussion: a crumpled click
const crinkle = (b, t, g, pan = 0, len = .16) => { const f = filt('bp', 3300, 1.3); let hold = 0; put(b, t, len, (x, i) => { if (i % 90 === 0) hold = hash1(i + t * 999) > .45 ? 1 : .12; return f(rnd()) * hold * env(x, .002, len * .3); }, g, pan, .1); };
const hash1 = T.hash;

const inDrop1 = b => b >= 4 && b < 12, inDrop2 = b => b >= 14 && b < 18;
for (let bar = 0; bar < 20; bar++) {
  if (bar < 2) { kick(at(bar, 0), .55); if (bar) kick(at(bar, 2.5), .4); for (let k = 0; k < 4; k++) crinkle(drums, at(bar, k), .5, k % 2 ? .4 : -.4, .1); }
  else if (bar < 4) { kick(at(bar, 0), .7); kick(at(bar, 2.5), .55); snare(at(bar, 2), .5); for (let k = 0; k < 8; k++) hat(at(bar, k / 2), .5 + .3 * (k % 2)); }
  else if (inDrop1(bar)) {
    const alt = bar % 2;
    for (const k of alt ? [0, 1.5, 2.75] : [0, .75, 2.5]) kick(at(bar, k)); snare(at(bar, 2));                    // half-time
    if (bar >= 8) { kick(at(bar, 1.5), .7); snare(at(bar, 3.75), .35); }
    for (let k = 0; k < 8; k++) hat(at(bar, k / 2), k % 2 ? 1 : .7); if (bar % 2) for (let k = 0; k < 6; k++) hat(at(bar, 3 + k / 6), .35 + k * .12, 0, -.4 + k * .16);
    if (bar === 7 || bar === 11) for (let k = 0; k < 4; k++) snare(at(bar, 3 + k / 4), .3 + k * .16);
  } else if (inDrop2(bar)) {                                                                                      // double-time break
    for (const k of [0, 1.25, 2.5]) kick(at(bar, k)); snare(at(bar, 1)); snare(at(bar, 3)); snare(at(bar, 1.75), .28); snare(at(bar, 2.25), .24);
    for (let k = 0; k < 16; k++) hat(at(bar, k / 4), k % 2 ? .5 : .9, 0, k % 4 / 5 - .2); hat(at(bar, .5), .8, 1); hat(at(bar, 2.5), .8, 1);
  } else if (bar >= 12 && bar < 14) { for (let k = 0; k < 4; k++) crinkle(drums, at(bar, k), .22, k % 2 ? .5 : -.5, .06); if (bar === 13) for (let k = 0; k < 8; k++) snare(at(13, 1 + k / 4), .06 + k * .035); }
}
kick(at(20), 1.15); snare(at(20), .7);

// --- harmony: F minor. Roots per bar.
const ROOT = [29, 29, 25, 27], CH = [[53, 56, 60, 63], [53, 56, 60, 65], [49, 53, 56, 60], [51, 55, 58, 63]];
const pluck = (t, m, g, pan = 0, dec = .32) => { const f = midi(m); put(mus, t, dec * 4, x => { const mod = Math.sin(2 * Math.PI * f * 3.01 * x) * 1.6 * Math.exp(-x / .05); return (Math.sin(2 * Math.PI * f * x + mod) + .35 * Math.sin(2 * Math.PI * f * 2 * x) * Math.exp(-x / .1)) * env(x, .002, dec); }, g, pan, .4); };
const box = (t, m, g, pan) => { const f = midi(m); put(mus, t, 1.6, x => (Math.sin(2 * Math.PI * f * x) + .4 * Math.sin(2 * Math.PI * f * 4.02 * x) * Math.exp(-x / .08) + .15 * Math.sin(2 * Math.PI * f * 6.8 * x) * Math.exp(-x / .03)) * env(x, .001, .5), g, pan, .7); };
const sub = (t, len, m, g = 1, slide = 0) => { let ph = 0; put(bass, t, len, x => { ph += midi(m + slide * smooth(len * .55, len, x)) / SR; const s = Math.sin(2 * Math.PI * ph); return Math.tanh((s + .3 * Math.sin(4 * Math.PI * ph) + .12 * Math.sin(6 * Math.PI * ph)) * 1.5) * Math.min(x / .006, 1) * Math.min((len - x) / .03, 1) * Math.exp(-x / 1.4); }, .44 * g); };
const stab = (t, len, notes, g, bright) => notes.forEach((m, i) => { for (const d of [-.07, .06]) { let ph = hash1(m + d) , f = filt('lp', 900, .9); const inc = midi(m + d) / SR; put(mus, t, len, x => { ph += inc; ph -= Math.floor(ph); return f(2 * ph - 1, 350 + bright * Math.exp(-x / .16)) * Math.min(x / .004, 1) * Math.min((len - x) / .04, 1); }, g, (i - 1.5) * .35 + d * 4, .3); } });
const HOOK = [[0, 72], [.75, 75], [1.5, 72], [2, 80], [2.75, 79], [3.5, 75], [4, 72], [4.75, 70], [5.5, 72], [6, 68], [7, 70]];   // two bars
for (let bar = 0; bar < 20; bar++) {
  const c = CH[bar % 4], r = ROOT[bar % 4];
  if (bar < 4) { if (bar % 2 === 0) HOOK.forEach(([k, m], i) => { if (bar === 2 && k >= 7) return; box(at(bar, k), m, .13, i % 2 ? .35 : -.35); }); if (bar >= 2) sub(at(bar), bar === 3 ? BEAT * 2.7 : BAR * .95, r, .6); }
  if (inDrop1(bar)) {
    sub(at(bar), BEAT * 1.4, r); sub(at(bar, 1.5), BEAT * .9, r + 12, .7); sub(at(bar, 2.5), BEAT * 1.4, r, 1, bar % 4 === 3 ? 12 : 0);
    for (const k of [.5, 1.5, 3]) stab(at(bar, k), .19, c, .05, 2600);
    if (bar % 2 === 0) HOOK.forEach(([k, m], i) => pluck(at(bar, k), m, .17, i % 2 ? .4 : -.4));
    if (bar >= 8) for (let k = 0; k < 8; k++) pluck(at(bar, k / 2 + .25), c[(k * 3) % 4] + 24, .05, k % 2 ? .7 : -.7, .12);
  }
  if (bar === 12 || bar === 13) { const n = bar === 13 ? 2.6 : 4; c.forEach((m, i) => put(mus, at(bar), n * BEAT, x => (Math.sin(2 * Math.PI * midi(m) * x) + .3 * Math.sin(2 * Math.PI * midi(m + 12) * x + Math.sin(x * 5))) * smooth(0, .5, x) * smooth(0, .3, n * BEAT - x), .055, (i - 1.5) * .4, .6)); }
  if (bar === 12) HOOK.forEach(([k, m], i) => { if (k < 6.6) box(at(12, k), m, .15, i % 2 ? .4 : -.4); });
  if (inDrop2(bar)) {
    for (const [k, l, o] of [[0, .7, 0], [.75, .7, 12], [1.5, .9, 0], [2.5, .7, 0], [3.25, .7, 7]]) sub(at(bar, k), BEAT * l, r + o, .95);
    for (const k of [0, .75, 1.5, 2.5, 3.25]) stab(at(bar, k), .16, c.map(m => m + 12), .045, 4200);
    if (bar % 2 === 0) HOOK.forEach(([k, m], i) => { pluck(at(bar, k), m + 12, .15, i % 2 ? .45 : -.45, .22); pluck(at(bar, k), m, .13, 0, .3); });
  }
  if (bar >= 18) { if (bar === 18) stab(at(18), BAR * .9, CH[0], .03, 1200); }
}
stab(at(20), 2.4, [41, 53, 56, 60, 65], .045, 1500); sub(at(20), 2.2, 29, 1);
[[0, 72], [.75, 75], [1.5, 72], [2, 80], [3, 84]].forEach(([k, m], i) => box(at(20, k + 1), m, .15, i % 2 ? .3 : -.3));

// --- sound effects, one per visible action
const whoosh = (t, len, g, lo, hi, pan0 = 0) => { const f = filt('bp', 800, 1.1); put(fx, t - len * .55, len, x => { const k = x / len; return f(rnd(), lerp(lo, hi, Math.sin(k * Math.PI))) * Math.sin(k * Math.PI) ** 2; }, g, pan0, .15); };
const pop = (t, g, pan, hi = 1) => { put(fx, t, .09, x => Math.sin(2 * Math.PI * (260 * hi * x + 1900 * hi * x * x)) * env(x, .001, .022), .5 * g, pan, .15); crinkle(fx, t, .5 * g, pan, .12); };
const thump = (t, g) => { const f = filt('lp', 420); put(fx, t, .4, x => Math.sin(2 * Math.PI * (62 * x + 3 * (1 - Math.exp(-x / .02)))) * env(x, .001, .09) + f(rnd()) * env(x, .001, .05) * 1.2, g, 0, .2); };
const click = (t, f, g, pan = 0) => put(fx, t, .05, x => Math.sin(2 * Math.PI * f * x) * env(x, .0006, .009), g, pan, .3);
T.ARMS.forEach((t, i) => { pop(t, 1.1, i % 2 ? .5 : -.5, 1 + i * .12); click(t + .02, 1400 + i * 260, .3); });
T.BLINKS.forEach(t => { click(t, 2300, .22); click(t + .06, 1800, .15); });
T.panels.forEach(p => { if (p.k > 0 && p.open > 0) { whoosh(p.open + BEAT * .4, .5, .34, 300, 2600); thump(p.open + BEAT * .8, p.open < at(4) ? .5 : .2); } });
const taken = {}; [...T.GATES.map(g => ({ pop: g.pop, x: g.x, w: 1 })), ...T.props.map(p => ({ pop: p.pop, x: p.x / 3, w: .45 }))].forEach(o => { const k = Math.round(o.pop * 20); taken[k] = (taken[k] || 0) + 1; if (taken[k] <= 2) pop(o.pop + .05, .42 * o.w + .08, clamp(o.x, -.8, .8), .8 + hash1(o.pop * 7) * .5); });
T.GATES.forEach((g, i) => { whoosh(g.t, .34, .62, 500, 5200, clamp(-g.x * .5, -.6, .6)); [0, .05].forEach((o, k) => put(fx, g.t + o, .4, x => Math.sin(2 * Math.PI * midi([84, 87, 89, 91][i % 4] + k * 5) * x) * env(x, .001, .09), .085, k ? .3 : -.3, .5)); });
T.ROLLS.forEach(([a, b]) => { whoosh((a + b) / 2, (b - a) * 1.2, .7, 250, 3600); });
T.SIGNS.forEach(s => { if (s.s !== 'sign') s.text.forEach((_, i) => { pop(s.a + i * BEAT, 1, 0, .8); thump(s.a + i * BEAT, .35); }); else { whoosh(s.a, .3, .3, 900, 200); click(s.a + .12, 950, .25); click(s.a + .3, 1250, .12); } });
{ // exploded view: parts leave one by one, then snap home on the pick-up
  for (let i = 0; i < 5; i++) { click(at(12, 2 + i * .5), 900 + i * 210, .28, i % 2 ? .4 : -.4); crinkle(fx, at(12, 2 + i * .5), .25, 0, .1); } for (let i = 0; i < 4; i++) pop(at(13, 2 + i * .25), .7, i % 2 ? .5 : -.5, 1.2 + i * .15); }
{ // risers into both drops; both end just before the beat so the drop lands on silence
  for (const [a, b] of [[at(2, 2), at(3, 2.8)], [at(13), at(13, 3.1)]]) { const f = filt('bp', 500, 2.2); put(fx, a, b - a, x => f(rnd(), 300 + 6500 * (x / (b - a)) ** 2) * (x / (b - a)) ** 2, .55, 0, .3); } }
for (let k = T.LAST - 6; k < T.LAST; k++) { whoosh(T.foldTime(k) + .1, .28, .5, 500, 3000, k % 2 ? .3 : -.3); thump(T.foldTime(k) + BEAT * .45, .5); }
whoosh(at(19, 3.5), .7, .7, 200, 2200); thump(at(20), 1.3); crinkle(fx, at(20), .8, 0, .3); thump(at(20, 2.6), .45); click(at(20, 2.6), 700, .25);
{ // the drone's own voice: four slightly detuned rotors, pitch follows speed and climb
  const ph = [0, 0, 0, 0], f = filt('lp', 2600), f2 = filt('bp', 5200, 1);
  for (let i = 0; i < N; i++) { const t = i / SR; if (t < at(1, 2)) continue; let v = 0; const up = (T.path(t + .05)[1] - T.path(t - .05)[1]) * 10; const sp = T.speedAt(t), base = 118 + sp * 13 + clamp(up, -2, 4) * 9;
    for (let k = 0; k < 4; k++) { ph[k] += base * (1 + [-.011, .004, .013, -.004][k]) / SR; ph[k] -= Math.floor(ph[k]); v += 2 * ph[k] - 1; }
    let g = smooth(at(1, 2), at(3), t) * .034 + smooth(0, 8, sp) * .022; g *= 1 - smooth(at(20, 2.6), at(20, 3.2), t); if (t > at(12) && t < at(14)) g *= .7;
    const s = (f(v) + f2(rnd()) * 1.1) * g, pan = clamp(T.path(t)[0] * .25, -.4, .4); fx[0][i] += s * (1 - pan); fx[1][i] += s * (1 + pan); } }

// --- reverb (four combs and two all-passes per side)
const wet = bus(); [0, 1].forEach(c => { const combs = [1557, 1617, 1491, 1422].map((d, i) => ({ b: new Float32Array(Math.round((d + c * 23) * 1.35)), i: 0, l: 0, g: .8 - i * .012 })), aps = [225, 556].map(d => ({ b: new Float32Array(d + c * 11), i: 0 }));
  for (let n = 0; n < N; n++) { let o = 0; const x = send[c][n]; for (const k of combs) { const y = k.b[k.i]; k.l = y * .7 + k.l * .3; k.b[k.i] = x + k.l * k.g; k.i = (k.i + 1) % k.b.length; o += y; } for (const a of aps) { const y = a.b[a.i]; const v = o * .5 + y * .5; a.b[a.i] = v; a.i = (a.i + 1) % a.b.length; o = y - v * .5; } wet[c][n] = o * .13; } });

// --- mix: duck music and bass under the kick, near-silence before each drop, master
const duck = new Float32Array(N).fill(1), kicks = []; for (let bar = 4; bar < 18; bar++) { if (inDrop1(bar)) kicks.push(...(bar % 2 ? [0, 1.5, 2.75] : [0, .75, 2.5]).map(k => at(bar, k))); if (inDrop2(bar)) kicks.push(...[0, 1.25, 2.5].map(k => at(bar, k))); }
for (const k of kicks) for (let i = 0; i < SR * .2; i++) { const j = Math.round(k * SR) + i; if (j < N) duck[j] = Math.min(duck[j], .35 + .65 * smooth(0, .18, i / SR)); }
const out = bus(); for (let c = 0; c < 2; c++) { let lp = 0; for (let i = 0; i < N; i++) { const t = i / SR; let gate = 1; for (const d of [at(4), at(14), at(20)]) if (t > d - BEAT * .8 && t < d) gate = .12;
  let v = drums[c][i] * .8 + (bass[c][i] * .62 * duck[i] + mus[c][i] * 2.0 * lerp(.5, 1, duck[i])) * gate + fx[c][i] * .88 * lerp(.6, 1, gate) + wet[c][i] * lerp(.5, 1, gate); lp += (v - lp) * .0032; out[c][i] = v - lp * .4; } }
// K-weighted loudness (ITU-R BS.1770, gated)
function lufs(x) { const P = []; for (const ch of x) { const y = new Float64Array(N); let a = [0, 0, 0, 0], b = [0, 0, 0, 0]; for (let i = 0; i < N; i++) { const v = ch[i], u = 1.53512485958697 * v - 2.69169618940638 * a[0] + 1.19839281085285 * a[1] + 1.69065929318241 * a[2] - .73248077421585 * a[3]; a = [v, a[0], u, a[2]]; const w = u - 2 * b[0] + b[1] + 1.99004745483398 * b[2] - .99007225036621 * b[3]; b = [u, b[0], w, b[2]]; y[i] = w; } P.push(y); }
  const W = SR * .4, bl = []; for (let s = 0; s + W <= N; s += W / 4) { let e = 0; for (const y of P) for (let i = 0; i < W; i++) e += y[s + i] ** 2; bl.push(e / W); } const L = e => -.691 + 10 * Math.log10(e + 1e-12), m = a => a.reduce((p, q) => p + q, 0) / a.length; let g = bl.filter(e => L(e) > -70); const r = L(m(g)) - 10; return L(m(g.filter(e => L(e) > r))); }
let gain = 10 ** ((-13 - lufs(out)) / 20);
for (let pass = 0; pass < 3; pass++) { // look-ahead limiter at -1.2 dB, then correct the level
  const C = 10 ** (-1.2 / 20), look = 240, need = new Float32Array(N).fill(1); for (let i = 0; i < N; i++) { const p = Math.max(Math.abs(out[0][i]), Math.abs(out[1][i])) * gain; if (p > C) need[i] = C / p; }
  const g = new Float32Array(N); let cur = 1; const q = []; for (let i = 0; i < N; i++) { const j = i + look; if (j < N) { while (q.length && need[q[q.length - 1]] >= need[j]) q.pop(); q.push(j); } while (q.length && q[0] < i) q.shift(); const target = q.length ? need[q[0]] : 1; cur = target < cur ? cur + (target - cur) * .02 : cur + (target - cur) * .00025; g[i] = cur; }
  const res = [0, 1].map(c => out[c].map((v, i) => clamp(v * gain * g[i], -C, C))); const l = lufs(res); console.log('pass', pass, 'LUFS', l.toFixed(2)); if (pass === 2 || Math.abs(l + 14) < .15) { save(res); break; } gain *= 10 ** ((-14 - l) / 20); }
function save(x) { const b = Buffer.alloc(44 + N * 4); b.write('RIFF', 0); b.writeUInt32LE(36 + N * 4, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(2, 22); b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 4, 28); b.writeUInt16LE(4, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(N * 4, 40);
  let peak = 0; for (let i = 0; i < N; i++) for (let c = 0; c < 2; c++) { const f = smooth(0, .5, DUR - i / SR), v = x[c][i] * f; peak = Math.max(peak, Math.abs(v)); b.writeInt16LE(Math.round(clamp(v, -1, 1) * 32767), 44 + i * 4 + c * 2); } writeFileSync(new URL('./out/mix.wav', import.meta.url), b); console.log('mix.wav', DUR.toFixed(2), 's, peak', peak.toFixed(3)); }
const rms = (b, a, z) => { let e = 0; const s = Math.round(a * SR), n = Math.round((z - a) * SR); for (let i = 0; i < n; i++) e += b[0][s + i] ** 2; return (10 * Math.log10(e / n + 1e-9)).toFixed(1); };
console.log('dB  drop1 drums/bass/mus/fx', ...[drums, bass, mus, fx].map(b => rms(b, at(5), at(8))), '| drop2', ...[drums, bass, mus, fx].map(b => rms(b, at(14), at(17))), '| break', ...[mus, fx].map(b => rms(b, at(12), at(13, 2))));
