// Sound track of the stunt film: drum and bass at 150 BPM blended with the sound
// of the flights. Motors, wind, near passes and echo are all driven by
// out/telemetry.json, the flight data recorded by tests/film.gd (see EKSTREM-KESMELER.md).
import { readFileSync } from 'fs';
import { SR, PI2, clamp, lerp, smooth, midi, env, rng, bus, svf, blep, reverb, lufs, master, wav } from './dsp.js';
const data = JSON.parse(readFileSync(new URL('./out/telemetry.json', import.meta.url))), rows = data.rows, RATE = data.rate;
const BEAT = .4, S16 = .1, starts = []; let beats = 0; for (const c of data.cuts) { starts.push(beats); beats += c.beats; }
const DUR = beats * BEAT, N = Math.round(DUR * SR), at = b => b * BEAT, rnd = rng(11), hash = n => { const x = Math.sin(n * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };
const drums = bus(N), bass = bus(N), mus = bus(N), hits = bus(N), game = bus(N), sendM = bus(N), sendG = bus(N);
function put(b, t, len, f, gain = 1, pan = 0, wet = 0, send = sendM) { const s0 = Math.round(t * SR), n = Math.floor(len * SR), gl = gain * Math.cos((pan + 1) * Math.PI / 4) * 1.414, gr = gain * Math.sin((pan + 1) * Math.PI / 4) * 1.414; for (let i = 0; i < n; i++) { const j = s0 + i; if (j < 0) continue; if (j >= N) break; const v = f(i / SR, i); b[0][j] += v * gl; b[1][j] += v * gr; if (wet) { send[0][j] += v * gl * wet; send[1][j] += v * gr * wet; } } }

// ---------- 1. the flights
// Row: 4 motor speeds (rev/s), air speed, playback rate, nearest surface (m), its side, surfaces around (0-8), fpv, camera distance, closing speed, camera side
const col = (t, k) => { const x = clamp(t * RATE, 0, rows.length - 1), i = Math.floor(x), a = rows[i], b = rows[Math.min(i + 1, rows.length - 1)]; return cutOf(i) === cutOf(Math.min(i + 1, rows.length - 1)) ? lerp(a[k], b[k], x - i) : a[k]; };
const cutOf = i => { const b = i / RATE / BEAT; let c = 0; while (c < starts.length - 1 && b >= starts[c + 1] - 1e-9) c++; return c; };
{
  const ph = [0, 0, 0, 0], sh = [0, 0, 0, 0], tone = [svf('lp', 5200, .9), svf('lp', 5200, .9)], air = [svf('bp', 2600, .9), svf('bp', 2600, .9)], wind = [svf('lp', 600, .7), svf('lp', 600, .7)], hiss = [svf('hp', 5200), svf('hp', 5200)], pass = [svf('bp', 900, 1), svf('bp', 900, 1)];
  let level = 0, blade = 0, gust = 0, whoosh = 0, toLevel = 0, toBlade = 0, toGust = 0, toWhoosh = 0, room = 0, pan = 0, last = -1, prevNear = 12, wp = 0;
  const M = [0, 0, 0, 0], T = [0, 0, 0, 0]; let sp = 0, rate = 1, near = 12, side = 0, closed = 0, fpv = 1, far = 1, closing = 0, cside = 0;
  for (let i = 0; i < N; i++) { const t = i / SR;
    if (i % 64 === 0) { for (let k = 0; k < 4; k++) T[k] = col(t, k); sp = col(t, 4); rate = col(t, 5); near = col(t, 6); side = col(t, 7); closed = col(t, 8); fpv = col(t, 9); far = col(t, 10); closing = col(t, 11); cside = col(t, 12);
      const c = cutOf(Math.min(Math.floor(t * RATE), rows.length - 1)); if (c !== last) { last = c; for (let k = 0; k < 4; k++) M[k] = T[k]; prevNear = near; }
      // brushing past something: loud when close, fast, and just getting closer
      const close = clamp(1 - near / 3.2) ** 1.6 * clamp(sp / 16, 0, 1.6), rush = clamp((prevNear - near) * 5, 0, 1); prevNear = lerp(prevNear, near, .25); toWhoosh = Math.max(toWhoosh * .985, close * (.35 + .65 * rush)); wp = lerp(wp, clamp(side, -.85, .85), .1); room = lerp(room, clamp((closed - 3) / 5), .02);
      const s = (T[0] + T[1] + T[2] + T[3]) / 4 / 517, dist = fpv > .5 ? 1 : clamp(1.7 / (far + .5), .05, 1.25); toLevel = (.16 + 1.0 * s) * dist; toBlade = s * s * 3.2 * dist; toGust = (fpv > .5 ? 1 : .45) * clamp(sp / 30) ** 1.6; pan = lerp(pan, fpv > .5 ? 0 : clamp(cside / Math.max(far, .5), -.7, .7), .1); }
    // data arrives in small steps; gliding between them keeps the sound free of clicks
    level += (toLevel - level) * .002; blade += (toBlade - blade) * .002; gust += (toGust - gust) * .002; whoosh += (toWhoosh - whoosh) * .004;
    const dop = clamp(343 / (343 - closing), .85, 1.2) * lerp(1, rate, .8); let l = 0, r = 0;
    for (let k = 0; k < 4; k++) { M[k] += (T[k] - M[k]) * .0008; const f = Math.max(M[k], 20) * 3 * dop * (1 + (k - 1.5) * .0035), d = f / SR; ph[k] += d; if (ph[k] >= 1) ph[k] -= 1; sh[k] += d / 3; if (sh[k] >= 1) sh[k] -= 1; const saw = 2 * ph[k] - 1 - blep(ph[k], d), v = saw * .62 + Math.sin(PI2 * sh[k] * 2 + k) * .3 + Math.sin(PI2 * ph[k] * 2) * .22; const p = k % 2 ? .28 : -.28; l += v * (1 - p); r += v * (1 + p); }
    const n1 = rnd(), n2 = rnd(), cut = 1500 + level * 3800 * lerp(.55, 1, rate); l = Math.tanh(tone[0](l * .25, cut) * 1.7); r = Math.tanh(tone[1](r * .25, cut) * 1.7);
    const nb = 900 + blade * 900, gate = .72 + .28 * Math.sin(PI2 * ph[0]); let a = l * level * .52 + air[0](n1, nb) * blade * .17 * gate, b = r * level * .52 + air[1](n2, nb) * blade * .17 * gate; a *= 1 - pan * .7; b *= 1 + pan * .7;
    const wf = 260 + sp * 26 * lerp(.6, 1, rate), wl = wind[0](n2, wf) * gust * .75 + hiss[0](n1) * gust * gust * .05, wr = wind[1](n1, wf) * gust * .75 + hiss[1](n2) * gust * gust * .05;
    const pf = (500 + whoosh * 2600) * lerp(.5, 1, rate), pa = pass[0](n1, pf) * whoosh * .95 * (1 - wp), pb = pass[1](n2, pf) * whoosh * .95 * (1 + wp);
    game[0][i] = a + wl + pa; game[1][i] = b + wr + pb; sendG[0][i] = (a * 1.1 + pa) * room * .9; sendG[1][i] = (b * 1.1 + pb) * room * .9; }
}

// ---------- 2. the beat
// Sections in beats. The slow-motion middle (container and tower) belongs to the motors.
const DROP = 16, CALM = 43, RISE = 56, DROP2 = 60, END = 102, full = b => (b >= DROP && b < CALM) || (b >= DROP2 && b < END), second = b => b >= DROP2;
const kick = (t, g = 1) => put(drums, t, .3, x => Math.sin(PI2 * (50 * x + 165 * .022 * (1 - Math.exp(-x / .022)))) * env(x, .001, .1) + (x < .003 ? rnd() * .5 : 0), .95 * g);
const snare = (t, g = 1) => { const f = svf('bp', 2100, .8), h = svf('hp', 4800); put(drums, t, .26, x => { const n = rnd(); return f(n) * env(x, .0008, .06) * 1.25 + h(n) * env(x, .0008, .07) * .42 + (Math.sin(PI2 * 208 * x) + .5 * Math.sin(PI2 * 334 * x)) * env(x, .001, .045) * .55; }, .6 * g, 0, .1 * g); };
const hat = (t, g = 1, open = 0, pan = .2) => { const f = svf('hp', 7800); put(drums, t, open ? .16 : .05, x => f(rnd()) * env(x, .0006, open ? .05 : .013), .2 * g, pan); };
const ride = (t, g) => put(drums, t, .25, x => (Math.sin(PI2 * 5123 * x + 2 * Math.sin(PI2 * 7919 * x)) * .5 + rnd() * .3) * env(x, .0006, .07), .05 * g, -.25);
const BREAK = [ // kick, snare, ghost per sixteenth
  ['x.........x.....', '....x.......x...', '.......x.x.....x'], ['x.........x..x..', '....x.......x...', '.......x..x..x..'], ['x.x.......x.....', '....x.......x...', '.......x.x....x.'], ['x.........x.x...', '....x..x....x.xx', '.........x......']];
for (let bar = 0; bar * 4 < beats; bar++) { const b0 = bar * 4, p = BREAK[bar % 4]; for (let s = 0; s < 16; s++) { const b = b0 + s / 4, t = at(b) + (s % 2 ? .006 : 0); if (!full(b)) continue; if (p[0][s] === 'x') kick(t); if (p[1][s] === 'x') snare(t); if (p[2][s] === 'x') snare(t, .2 + .1 * hash(b)); if (s % 2 === 0) hat(t, s % 4 === 2 ? 1 : .6); else if (hash(b * 7) > .45) hat(t, .35, 0, -.25); if (s % 8 === 6) hat(t, .7, 1, .3); if (second(b) && s % 4 === 0) ride(t, 1); } }
for (const b of [0, 5, 6, 7]) kick(at(b), b ? .75 : 1);                               // title, then one per name
for (let b = 8; b < 15; b++) { hat(at(b + .5), .7, 1); if (b >= 12) for (let k = 0; k < 4; k++) snare(at(b + k / 4), .08 + (b - 12 + k / 4) * .13); }
for (let b = CALM; b < RISE; b += 4) { kick(at(b), .75); snare(at(b + 2), .45); hat(at(b + 1.5), .5, 1); hat(at(b + 3.5), .5, 1); }
for (let k = 0; k < 14; k++) snare(at(RISE + k / 4), .08 + k * .045);
kick(at(DROP), 1.1); kick(at(DROP2), 1.1); kick(at(END), 1.2); snare(at(END), .9);

// Bass: moving detuned saws over a clean sub. F minor, two-bar phrases.
const ROOT = [29, 29, 32, 27], LINE = [[0, 1.4, 0], [1.75, .6, 0], [2.5, .9, 12], [3.5, .45, 7]], LINE2 = [[0, .7, 0], [.75, .7, 0], [1.75, .9, 12], [2.75, .45, 10], [3.25, .7, 7]];
const reese = (t, len, m, g, bright) => { const ph = [.1, .5, .8, .3], det = [-.13, -.04, .05, .14], fl = [svf('lp', 700, 1.3), svf('lp', 700, 1.3)]; const s0 = Math.round(t * SR), n = Math.floor(len * SR); let sp = 0; for (let i = 0; i < n && s0 + i < N; i++) { const x = i / SR, T = t + x, a = Math.min(x / .004, 1) * Math.min((len - x) / .012, 1); let l = 0, r = 0; for (let k = 0; k < 4; k++) { const d = midi(m + 12 + det[k]) / SR; ph[k] += d; if (ph[k] >= 1) ph[k] -= 1; const v = 2 * ph[k] - 1 - blep(ph[k], d); k % 2 ? r += v : l += v; }
  const fc = 180 + bright * (.55 + .45 * Math.sin(PI2 * T / (BEAT * 1.5))) * (.5 + .5 * Math.exp(-x / .2)); sp += midi(m) / SR; const sub = Math.sin(PI2 * sp) * .62; bass[0][s0 + i] += (Math.tanh(fl[0](l, fc) * 1.5) * .42 + sub) * a * g; bass[1][s0 + i] += (Math.tanh(fl[1](r, fc) * 1.5) * .42 + sub) * a * g; } };
for (let bar = 0; bar * 4 < beats; bar++) { const b0 = bar * 4, r = ROOT[bar % 4], line = second(b0) && bar % 2 ? LINE2 : LINE; for (const [k, l, o] of line) { const b = b0 + k; if (full(b)) reese(at(b), Math.min(l, (b < CALM ? CALM : END) - b) * BEAT, r + (o === 12 ? 12 : o), .5, second(b) ? 2100 : 1500); } }
for (let b = 8; b < 15.4; b += 4) reese(at(b), Math.min(4, 15.4 - b) * BEAT, b < 12 ? 29 : 27, .24, 260 + (b - 8) * 90);
reese(at(END), at(beats) - at(END), 29, .5, 700);
for (let b = CALM + 1; b < RISE; b += 4) { const m = [29, 25, 27][((b - CALM - 1) / 4) | 0] ?? 27; put(bass, at(b), 3.4 * BEAT, x => Math.sin(PI2 * midi(m) * x) * smooth(0, .1, x) * smooth(0, .3, 3.4 * BEAT - x), .3); }

// Harmony and top line
const CH = [[53, 60, 63, 67], [53, 60, 63, 68], [56, 60, 63, 67], [51, 58, 62, 65]];
const pad = (t, len, notes, g, fc0, fc1) => notes.forEach((m, i) => { const ph = [hash(m), hash(m + 1)], f = svf('lp', 900, .8); put(mus, t, len, x => { let v = 0; for (let k = 0; k < 2; k++) { const d = midi(m + (k ? .07 : -.07)) / SR; ph[k] += d; if (ph[k] >= 1) ph[k] -= 1; v += 2 * ph[k] - 1 - blep(ph[k], d); } return f(v, lerp(fc0, fc1, x / len)) * smooth(0, .35, x) * smooth(0, .3, len - x); }, g, (i - 1.5) * .4, .5); });
for (let b = 0; b < 16; b += 4) pad(at(b), Math.min(4, 15.5 - b) * BEAT, CH[b / 4], .05, 400 + b * 90, 700 + b * 150);
for (let b = CALM + 1; b < DROP2; b += 4) pad(at(b), Math.min(4, 59.4 - b) * BEAT, CH[((b - CALM - 1) / 4) % 4], .034, 600, 1000);
for (let b = DROP; b < END; b += 4) if (full(b)) pad(at(b), 4 * BEAT, CH[(b / 4) % 4], second(b) ? .034 : .034, 1300, 1900);
const pluck = (t, m, g, pan) => { const f = midi(m); put(mus, t, .5, x => (Math.sin(PI2 * f * x + 2.2 * Math.exp(-x / .04) * Math.sin(PI2 * f * 2 * x)) + .25 * Math.sin(PI2 * f * 3 * x) * Math.exp(-x / .05)) * env(x, .001, .1), g, pan, .55); };
const TUNE = [[0, 72], [.75, 75], [1.5, 79], [2.5, 77], [3.25, 75], [4, 72], [4.75, 70], [5.5, 72], [6.5, 75], [7.25, 67]];
for (let b = 0; b < beats; b += 8) for (const [k, m] of TUNE) { const q = b + k; if (q < 15 && q >= 0) pluck(at(q), m, .09, k % 1 ? .4 : -.4); if (second(q) && q < END) { pluck(at(q), m + 12, .085, k % 1 ? .5 : -.5); pluck(at(q), m, .075, 0); } if (q >= DROP + 8 && q < CALM) pluck(at(q), m, .1, k % 1 ? .5 : -.5); if (q >= CALM + 1 && q < RISE) pluck(at(q), m, .05, k % 1 ? .5 : -.5); }

// Transitions: risers into the drops, a hit and a down-sweep on them, a light tick on each cut
const riser = (a, b, g) => { const f = svf('bp', 500, 1.8), len = at(b) - at(a); put(hits, at(a), len, x => f(rnd(), 300 + 7000 * (x / len) ** 2) * (x / len) ** 2, g, 0, .25); };
riser(10, 15.5, .5); riser(RISE, 59.4, .5);
const boom = (t, g) => { const f = svf('lp', 900); put(hits, t, 1.6, x => Math.sin(PI2 * (38 * x + 60 * .09 * (1 - Math.exp(-x / .09)))) * env(x, .001, .42) + f(rnd(), 200 + 5000 * Math.exp(-x / .12)) * env(x, .001, .3) * .5, g, 0, .35); };
boom(at(0), .55); boom(at(DROP), .85); boom(at(DROP2), .85); boom(at(END), .9);
starts.forEach((b, i) => { if (i && b !== DROP && b !== DROP2) { const f = svf('hp', 3800); put(hits, at(b), .35, x => f(rnd()) * env(x, .002, .08), .16, i % 2 ? .4 : -.4, .3); } });
for (const b of [4, 5, 6, 7]) put(hits, at(b), .3, x => (Math.sin(PI2 * midi(b === 4 ? 72 : 79) * x) + .3 * Math.sin(PI2 * midi(91) * x)) * env(x, .001, .07), .11, 0, .6);

// ---------- 3. the blend
const G = { drums: .74, bass: .60, mus: 1.25, hits: .8, game: 1 }, wetM = reverb(sendM, 1.35), wetG = reverb(sendG, .75, .45);
const duck = new Float32Array(N).fill(1); for (let bar = 0; bar * 4 < beats; bar++) for (let s = 0; s < 16; s++) { const b = bar * 4 + s / 4; if (full(b) && BREAK[bar % 4][0][s] === 'x') { const j = Math.round(at(b) * SR); for (let i = 0; i < SR * .14 && j + i < N; i++) duck[j + i] = Math.min(duck[j + i], .4 + .6 * smooth(0, .13, i / SR)); } }
// How far the flight sits in front of the music: under it in the drops, well ahead in the slow-motion part.
const front = t => { const b = t / BEAT, calm = smooth(CALM - .5, CALM + .5, b) * (1 - smooth(RISE + 2.8, DROP2 - .05, b)), intro = 1 - smooth(15, 16, b); return 1 + calm * .55 - intro * .35; };
const out = bus(N), shelf = [svf('lp', 130, .7), svf('lp', 130, .7)], stems = { drums: bus(N), bass: bus(N), mus: bus(N), game: bus(N) };
for (let i = 0; i < N; i++) { const t = i / SR, b = t / BEAT, F = front(t); let gap = 1; for (const d of [DROP, DROP2]) if (b > d - .5 && b < d) gap = .08; const fade = smooth(0, 1.6, at(beats) - t);
  for (let c = 0; c < 2; c++) { const g = game[c][i] * G.game * F + wetG[c][i] * 1.3 * F, low = shelf[c](g), clean = g - low * .8;             // leave the low end to the bass
    const d = drums[c][i] * G.drums, s = bass[c][i] * G.bass * duck[i], m = (mus[c][i] * G.mus + wetM[c][i]) * lerp(.55, 1, duck[i]) * gap; stems.drums[c][i] = d; stems.bass[c][i] = s; stems.mus[c][i] = m; stems.game[c][i] = clean; out[c][i] = (d + s * gap + m + hits[c][i] * G.hits + clean * lerp(1, .85, duck[i] < .99 ? 1 : 0)) * fade; } }
const db = (x, a, z) => { let e = 0; const s = Math.round(at(a) * SR), n = Math.round((at(z) - at(a)) * SR); for (let i = 0; i < n; i++) e += x[0][s + i] ** 2; return (10 * Math.log10(e / n + 1e-9)).toFixed(1); };
for (const [n, a, z] of [['intro', 2, 15], ['drop 1', 17, 42], ['slow motion', 45, 55], ['drop 2', 61, 101]]) console.log(n.padEnd(12), 'drums/bass/music/flight dB', ...Object.values(stems).map(x => db(x, a, z)));
if (process.argv[2] === 'stems') for (const k in stems) wav(new URL(`./out/stem-${k}.wav`, import.meta.url), stems[k]);
wav(new URL('./out/ekstrem.wav', import.meta.url), master(out)); console.log('ekstrem.wav', DUR.toFixed(1), 's');
