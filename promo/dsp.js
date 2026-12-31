// Small synthesis and mastering kit shared by the sound tracks.
import { writeFileSync } from 'fs';
export const SR = 48000, PI2 = Math.PI * 2;
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), lerp = (a, b, k) => a + (b - a) * k;
export const smooth = (a, b, x) => { const k = clamp((x - a) / (b - a)); return k * k * (3 - 2 * k); };
export const midi = m => 440 * 2 ** ((m - 69) / 12), env = (t, a, d) => Math.min(t / a, 1) * Math.exp(-Math.max(t - a, 0) / d);
export const rng = s => () => (s = (s * 16807) % 2147483647) / 2147483647 * 2 - 1;
export const bus = n => [new Float32Array(n), new Float32Array(n)];
// State-variable filter, two passes per sample so it stays stable up to 11 kHz.
export const svf = (type, fc = 1000, q = .8) => { let l = 0, b = 0; return (x, f = fc) => { const g = 2 * Math.sin(Math.PI * Math.min(f, 11000) / (SR * 2)); let h = 0; for (let k = 0; k < 2; k++) { h = x - l - b / q; b += g * h; l += g * b; } return type === 'lp' ? l : type === 'hp' ? h : b; }; };
// Band-limited saw step correction
export const blep = (p, d) => p < d ? (p /= d, p + p - p * p - 1) : p > 1 - d ? (p = (p - 1) / d, p * p + p + p + 1) : 0;
export function reverb(send, seconds = 1.35, tone = .3) { const n = send[0].length, wet = bus(n); [0, 1].forEach(c => { const combs = [1557, 1617, 1491, 1422].map((d, i) => ({ b: new Float32Array(Math.round((d + c * 23) * seconds)), i: 0, l: 0, g: .8 - i * .012 })), aps = [225, 556].map(d => ({ b: new Float32Array(d + c * 11), i: 0 }));
  for (let i = 0; i < n; i++) { let o = 0; const x = send[c][i]; for (const k of combs) { const y = k.b[k.i]; k.l = y * (1 - tone) + k.l * tone; k.b[k.i] = x + k.l * k.g; k.i = (k.i + 1) % k.b.length; o += y; } for (const a of aps) { const y = a.b[a.i], v = o * .5 + y * .5; a.b[a.i] = v; a.i = (a.i + 1) % a.b.length; o = y - v * .5; } wet[c][i] = o * .13; } }); return wet; }
// ITU-R BS.1770 loudness, gated
export function lufs(x) { const N = x[0].length, P = []; for (const ch of x) { const y = new Float64Array(N); let a = [0, 0, 0, 0], b = [0, 0, 0, 0]; for (let i = 0; i < N; i++) { const v = ch[i], u = 1.53512485958697 * v - 2.69169618940638 * a[0] + 1.19839281085285 * a[1] + 1.69065929318241 * a[2] - .73248077421585 * a[3]; a = [v, a[0], u, a[2]]; const w = u - 2 * b[0] + b[1] + 1.99004745483398 * b[2] - .99007225036621 * b[3]; b = [u, b[0], w, b[2]]; y[i] = w; } P.push(y); }
  const W = SR * .4, bl = []; for (let s = 0; s + W <= N; s += W / 4) { let e = 0; for (const y of P) for (let i = 0; i < W; i++) e += y[s + i] ** 2; bl.push(e / W); } const L = e => -.691 + 10 * Math.log10(e + 1e-12), m = a => a.reduce((p, q) => p + q, 0) / a.length, g = bl.filter(e => L(e) > -70), r = L(m(g)) - 10; return L(m(g.filter(e => L(e) > r))); }
// Look-ahead limiter plus level correction to the target loudness
export function master(out, target = -14, ceiling = -1.2) { const N = out[0].length, C = 10 ** (ceiling / 20), look = 240; let gain = 10 ** ((target + 1 - lufs(out)) / 20), res, l;
  for (let pass = 0; pass < 5; pass++) { const need = new Float32Array(N).fill(1); for (let i = 0; i < N; i++) { const p = Math.max(Math.abs(out[0][i]), Math.abs(out[1][i])) * gain; if (p > C) need[i] = C / p; }
    const g = new Float32Array(N), q = []; let cur = 1, head = 0; for (let i = 0; i < N; i++) { const j = i + look; if (j < N) { while (q.length > head && need[q[q.length - 1]] >= need[j]) q.pop(); q.push(j); } while (head < q.length && q[head] < i) head++; const t = head < q.length ? need[q[head]] : 1; cur = t < cur ? cur + (t - cur) * .02 : cur + (t - cur) * .00025; g[i] = cur; }
    res = [0, 1].map(c => out[c].map((v, i) => clamp(v * gain * g[i], -C, C))); l = lufs(res); if (Math.abs(l - target) < .12) break; gain *= 10 ** ((target - l) / 20); } console.log('loudness', l.toFixed(2), 'LUFS'); return res; }
export function wav(path, x) { const N = x[0].length, b = Buffer.alloc(44 + N * 4); b.write('RIFF', 0); b.writeUInt32LE(36 + N * 4, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(2, 22); b.writeUInt32LE(SR, 24); b.writeUInt32LE(SR * 4, 28); b.writeUInt16LE(4, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(N * 4, 40); for (let i = 0; i < N; i++) for (let c = 0; c < 2; c++) b.writeInt16LE(Math.round(clamp(x[c][i], -1, 1) * 32767), 44 + i * 4 + c * 2); writeFileSync(path, b); }
