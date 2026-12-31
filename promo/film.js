import * as THREE from 'three';
import * as T from './timeline.js';
import { card, art, tex, addGrain, Pen, C, INK } from './paper.js';
const { at, BEAT, clamp, lerp, smooth, back, hash, L, OFF, LAST } = T, W = 1080, H = 1920, PI = Math.PI;
const Q = new URLSearchParams(location.search), MB = +(Q.get('mb') || 1);
const R = new THREE.WebGLRenderer({ antialias: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' }); R.setSize(W, H); document.body.append(R.domElement);
R.shadowMap.enabled = true; R.shadowMap.type = THREE.PCFShadowMap; R.toneMapping = THREE.NoToneMapping;
const S = new THREE.Scene(), cam = new THREE.PerspectiveCamera(60, W / H, .05, 90);

// ---- light: a warm desk lamp, a cool window, a dark room behind
const key = new THREE.DirectionalLight('#ffe3b8', 3.5); key.castShadow = true; key.shadow.mapSize.set(3072, 3072); key.shadow.bias = -.0006; key.shadow.normalBias = .02; key.shadow.radius = 4; Object.assign(key.shadow.camera, { left: -9, right: 9, top: 13, bottom: -9, near: 1, far: 40 }); S.add(key, key.target);
const hemi = new THREE.HemisphereLight('#dfe9ff', '#8a6a4c', 1.35), rim = new THREE.DirectionalLight('#e6e9ff', 1.25); rim.position.set(-6, 3, 4); S.add(hemi, rim, rim.target);
{ const c = document.createElement('canvas'); c.width = 1024; c.height = 1024; const x = c.getContext('2d'), g = x.createLinearGradient(0, 0, 0, 1024); g.addColorStop(0, '#1b1a22'); g.addColorStop(.55, '#3a2b27'); g.addColorStop(1, '#5a3b2a'); x.fillStyle = g; x.fillRect(0, 0, 1024, 1024);
  for (let i = 0; i < 90; i++) { const r = 10 + hash(i) * 30, a = hash(i + 50) * 1024, b = 180 + hash(i + 90) * 460; x.fillStyle = ['#ffc870', '#ff9b52', '#ffdca4', '#8fb7e8'][i % 4]; x.globalAlpha = .10 + hash(i + 7) * .30; const rg = x.createRadialGradient(0, 0, r * .75, 0, 0, r); rg.addColorStop(0, x.fillStyle); rg.addColorStop(1, 'rgba(0,0,0,0)'); x.save(); x.translate(a, b); x.scale(.56, 1); x.fillStyle = rg; x.beginPath(); x.arc(0, 0, r, 0, 7); x.fill(); x.restore(); }
  const room = new THREE.Mesh(new THREE.CylinderGeometry(60, 60, 70, 40, 1, true), new THREE.MeshBasicMaterial({ map: Object.assign(tex(c), { wrapS: THREE.RepeatWrapping, repeat: new THREE.Vector2(3, 1) }), side: THREE.BackSide })); room.name = 'room'; room.position.y = 14; S.add(room); }
{ const c = document.createElement('canvas'); c.width = 1024; c.height = 1024; const x = c.getContext('2d'); x.fillStyle = '#7b4c2f'; x.fillRect(0, 0, 1024, 1024); for (let i = 0; i < 700; i++) { x.strokeStyle = hash(i) > .5 ? '#5f3822' : '#956038'; x.globalAlpha = .10 + hash(i + 3) * .2; x.lineWidth = 1 + hash(i + 5) * 4; const y0 = hash(i + 9) * 1024; x.beginPath(); for (let k = 0; k <= 16; k++) x.lineTo(y0 + Math.sin(k * PI / 8 + i) * 5, k * 64); x.stroke(); }
  const t = tex(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(7, 26); const desk = new THREE.Mesh(new THREE.PlaneGeometry(90, 340), new THREE.MeshStandardMaterial({ map: t, roughness: .55 })); desk.rotation.x = -PI / 2; desk.position.set(0, -.16, -110); desk.receiveShadow = true; S.add(desk); }

// ---- panels of the accordion book
const PW = 9.4, PAL = { desk: ['#e9dfca', '#d8cbb0'], hall: ['#dfe1de', '#c9ccca'], park: ['#8cc665', '#79b655'], lab: ['#2f6ea3', '#285f8f'], yard: ['#6c5a5c', '#5e4d50'] };
function ground(sec, k) {
  const c = document.createElement('canvas'), s = 110; c.width = PW * s; c.height = L * s; const x = c.getContext('2d'); x.scale(s, s); const p = new Pen(x), [a, b] = PAL[sec]; p.rect(0, 0, PW, L, a, 0);
  const m = PW / 2;
  if (sec === 'hall') { for (let i = 0; i < 8; i++) for (let j = 0; j < 4; j++) if ((i + j) % 2) p.rect(i * PW / 8, j * L / 4, PW / 8, L / 4, b, 0); for (const q of [-1.9, 1.9]) p.rect(m + q - .07, 0, .14, L, C.red, 0); }
  if (sec === 'park') { for (let j = 0; j < 4; j++) if (j % 2) p.rect(0, j * L / 4, PW, L / 4, b, 0); for (let i = 0; i < 60; i++) { const u = hash(k * 91 + i) * PW, v = hash(k * 53 + i * 3) * L; p.line([[u - .05, v], [u, v - .14], [u + .05, v]], .025, '#4f8f3d'); } for (let i = 0; i < 9; i++) { const u = hash(k * 17 + i) * PW, v = hash(k * 29 + i) * L; p.circle(u, v, .05, i % 2 ? C.white : C.yellow, 0); } }
  if (sec === 'lab') { for (let i = 0; i <= PW * 2; i++) p.line([[i / 2, 0], [i / 2, L]], i % 4 ? .012 : .03, '#7fb3da'); for (let j = 0; j <= L * 2; j++) p.line([[0, j / 2], [PW, j / 2]], j % 4 ? .012 : .03, '#7fb3da'); p.circle(m, L / 2, 1.9, null, .05); }
  if (sec === 'yard') { for (let i = 0; i < 26; i++) p.circle(hash(k * 7 + i) * PW, hash(k * 3 + i * 5) * L, .1 + hash(i) * .4, b, 0, .1, i); for (let j = 0; j < 3; j++) p.rect(m - .09, j * 2 + .4, .18, 1.1, C.yellow, 0); for (const q of [-2.1, 2.1]) p.rect(m + q - .05, 0, .1, L, C.white, 0); }
  if (sec === 'desk') { p.circle(m, L / 2, 1.5, C.dark, .05).circle(m, L / 2, 1.32, C.red, 0).circle(m, L / 2, 1.16, C.dark, 0); p.circle(m, L / 2, .62, null, .05); x.strokeStyle = C.white; x.lineWidth = .05; x.stroke(); }
  x.strokeStyle = '#f6f0e2'; x.lineWidth = .3; x.strokeRect(0, 0, PW, L); x.fillStyle = 'rgba(60,40,25,.22)'; x.fillRect(0, 0, PW, .05); x.fillRect(0, L - .05, PW, .05); addGrain(x, c.width, c.height); return tex(c);
}
function backArt() { const c = document.createElement('canvas'), s = 90; c.width = PW * s; c.height = L * s; const x = c.getContext('2d'); x.scale(s, s); const p = new Pen(x); p.rect(0, 0, PW, L, '#f1e3c4', 0); for (let i = 0; i < 16; i++) for (let j = 0; j < 10; j++) p.circle(.3 + i * .6 + (j % 2) * .3, .3 + j * .6, .085, '#e0604f', 0); x.strokeStyle = '#d9483a'; x.lineWidth = .34; x.strokeRect(.17, .17, PW - .34, L - .34); addGrain(x, c.width, c.height); return tex(c); }
function coverArt() { const c = document.createElement('canvas'), s = 170; c.width = PW * s; c.height = L * s; const x = c.getContext('2d'); x.scale(s, s); const p = new Pen(x); p.rect(0, 0, PW, L, '#b92c24', 0); for (let i = 0; i < 5000; i++) { x.fillStyle = i % 2 ? 'rgba(255,255,255,.035)' : 'rgba(0,0,0,.06)'; x.fillRect(hash(i) * PW, hash(i + .5) * L, i % 3 ? .3 : .012, i % 3 ? .012 : .3); }
  x.strokeStyle = '#f0cf86'; x.lineWidth = .05; x.strokeRect(2.1, .38, PW - 4.2, L - .76); x.lineWidth = .02; x.strokeRect(2.24, .52, PW - 4.48, L - 1.04);
  x.save(); x.scale(1, -1); p.text('FPV', PW / 2, -1.28, 1.35, '#f7dc9c', .1, '#7c1812').text('ACADEMY', PW / 2, -4.42, .88, '#fff3d8', .08, '#7c1812').text('eğitim · yarış · atölye', PW / 2, -5.14, .3, '#f7dc9c'); x.restore();
  addGrain(x, c.width, c.height); return tex(c); }
const world = new THREE.Group(); S.add(world);
const PG = new THREE.BoxGeometry(PW, .07, L); PG.translate(0, -.035, -L / 2); // hinge on the near edge
const shared = {}, side = new THREE.MeshStandardMaterial({ color: '#efe6d2', roughness: .95 }), paperBack = new THREE.MeshStandardMaterial({ map: backArt(), roughness: .95 });
const panels = T.panels.map(p => { const cover = p.k === LAST; let top;
  if (cover) top = paperBack; else { const id = p.sec + (p.k % 3); top = shared[id] ||= new THREE.MeshStandardMaterial({ map: ground(p.sec, p.k), roughness: .93 }); }
  const m = new THREE.Mesh(PG, [side, side, top, cover ? new THREE.MeshStandardMaterial({ map: coverArt(), roughness: .7 }) : paperBack, side, side]); m.castShadow = m.receiveShadow = true; const g = new THREE.Group(); g.add(m); world.add(g); return { ...p, g, m }; });
// the underside of a box face is mirrored; turn the cover art so that it reads once flipped
{ const m = panels[LAST].m.material[3].map; m.wrapS = m.wrapT = THREE.RepeatWrapping; m.center.set(.5, .5); m.rotation = 0; }

// ---- scenery
const stripes = (p, a, b, w, h, n, c1 = C.red, c2 = C.white) => { const { x } = p; x.save(); x.beginPath(); x.rect(a, b, w, h); x.clip(); p.rect(a, b, w, h, c2, 0); for (let i = -2; i < n + 2; i++) { const s = Math.max(w, h) / n, u = i * s; w > h ? p.poly([[a + u, b], [a + u + s / 2, b], [a + u + s / 2 + h, b + h], [a + u + h, b + h]], c1, 0) : p.poly([[a, b + u], [a, b + u + s / 2], [a + w, b + u + s / 2 + w], [a + w, b + u + w]], c1, 0); } x.restore(); p.rect(a, b, w, h, null); };
const D = {
  square: p => { for (const s of [-1, 1]) { p.rect(s * 1.22 - .05, 0, .1, .4, C.dark); stripes(p, s > 0 ? 1.02 : -1.4, .3, .38, 2.7, 6); } stripes(p, -1.4, 2.64, 2.8, .38, 7); stripes(p, -1.02, .3, 2.04, .24, 6); },
  start: p => { for (const s of [-1, 1]) stripes(p, s > 0 ? 1.75 : -2.1, 0, .35, 3, 6, C.dark); p.rect(-2.1, 2.7, 4.2, .8, C.dark); for (let i = 0; i < 14; i++) for (let j = 0; j < 2; j++) if ((i + j) % 2) p.rect(-2.1 + i * .3, 2.7 + j * .16, .3, .16, C.white, 0); p.text('START', 0, 3.28, .36, C.yellow); },
  arch: p => { const n = 13; for (let i = 0; i < n; i++) { const f = a => [Math.cos(a), Math.sin(a)], a0 = PI * i / n, a1 = PI * (i + 1) / n, c = i % 2 ? C.white : C.red, o = ([x, y], r) => [x * r, y * r * 1.02 + 1.05]; p.poly([o(f(a0), 1.62), o(f((a0 + a1) / 2), 1.68), o(f(a1), 1.62), o(f(a1), 1.15), o(f((a0 + a1) / 2), 1.2), o(f(a0), 1.15)], c); } for (const s of [-1, 1]) for (let j = 0; j < 2; j++) p.rect(s > 0 ? 1.15 : -1.62, j * .525, .47, .525, j ? C.red : C.white); },
  hangar: p => { const a = []; for (let i = 0; i <= 30; i++) a.push([Math.cos(PI * i / 30) * 2.7, Math.sin(PI * i / 30) * 2.5 + .6]); const b = []; for (let i = 30; i >= 0; i--) b.push([Math.cos(PI * i / 30) * 1.95, Math.sin(PI * i / 30) * 1.9 + .5]); p.poly([[2.7, 0], ...a, [-2.7, 0], [-1.95, 0], ...b, [1.95, 0]], C.red); for (let i = 1; i < 12; i++) { const t = PI * i / 12; p.line([[Math.cos(t) * 2.05, Math.sin(t) * 2 + .5], [Math.cos(t) * 2.62, Math.sin(t) * 2.42 + .58]], .03, C.redD); } p.text('HANGAR', 0, 2.76, .3, C.white); },
  crane: p => { for (const s of [-1, 1]) { p.poly([[s * 2.9, 0], [s * 2.5, 0], [s * 2.15, 3.7], [s * 2.45, 3.7]], C.yellow); for (let i = 0; i < 6; i++) p.line([[s * (2.86 - i * .08), .3 + i * .55], [s * (2.48 - i * .06), .75 + i * .55]], .03); } p.rect(-3.1, 3.6, 6.2, .5, C.yellow); for (let i = 0; i < 12; i++) p.line([[-3.1 + i * .52, 3.6], [-2.84 + i * .52, 4.1], [-2.58 + i * .52, 3.6]], .03); p.rect(-.4, 4.1, .8, .35, C.red); },
  tree: p => { p.rect(-.13, 0, .26, 1, C.brown); p.shade((c, l) => p.circle(0, 1.75, .95, c, l, .045, 2), C.green, C.greenD); for (let i = 0; i < 7; i++) p.line([[-.5 + i * .16, 1.5 + (i % 3) * .3], [-.42 + i * .16, 1.42 + (i % 3) * .3], [-.34 + i * .16, 1.5 + (i % 3) * .3]], .028, C.greenD); },
  pine: p => { p.rect(-.11, 0, .22, .6, C.brown); for (let i = 0; i < 4; i++) { const y = .45 + i * .58, w = .95 - i * .19; p.poly([[-w, y], [-w * .5, y + .1], [0, y - .02], [w * .5, y + .1], [w, y], [0, y + 1.05]], i % 2 ? '#4a9a57' : '#3b8450'); } },
  bush: p => p.shade((c, l) => p.poly([[-.8, 0], [-.85, .3], [-.5, .62], [-.15, .55], [.1, .8], [.5, .6], [.82, .35], [.8, 0]], c, l), '#7dc05a', C.greenD),
  house: p => { p.rect(-1, 0, 2, 1.15, C.cream); p.poly([[-1.25, 1.1], [0, 2.05], [1.25, 1.1]], C.red); p.rect(-.24, 0, .48, .8, C.redD); for (const s of [-.68, .68]) p.rect(s - .19, .45, .38, .38, C.blue); p.rect(.55, 1.65, .24, .5, C.brown); },
  column: p => { p.rect(-.17, 0, .34, 4.4, C.dark); p.rect(-.28, 0, .56, 1.1, C.red); p.poly([[-.9, 4.4], [.9, 4.4], [.17, 3.7], [-.17, 3.7]], C.dark); },
  cone: p => { p.poly([[-.36, .1], [.36, .1], [.07, 1], [-.07, 1]], C.orange); p.poly([[-.25, .4], [.25, .4], [.17, .64], [-.17, .64]], C.white); p.rect(-.48, 0, .96, .13, C.orange); },
  stand: p => { for (let j = 0; j < 4; j++) { p.rect(-1.1, j * .42, 2.2, .42, j % 2 ? C.greyD : C.grey); for (let i = 0; i < 6; i++) p.circle(-.9 + i * .36, j * .42 + .5, .13, [C.red, C.yellow, C.blue, C.white][(i * 3 + j) % 4], .025); } },
  board: p => { for (const s of [-.6, .6]) p.rect(s - .06, 0, .12, .9, C.brown); p.rect(-1, .8, 2, 1.25, C.dark); p.circle(-.4, 1.42, .34, null, .05); p.x.strokeStyle = C.white; p.x.lineWidth = .05; p.x.stroke(); p.line([[.1, 1.2], [.4, 1.7], [.75, 1.35]], .06, C.yellow); },
  chimney: p => { for (let i = 0; i < 6; i++) p.poly([[-.42 + i * .03, i * .75], [.42 - i * .03, i * .75], [.39 - i * .03, i * .75 + .75], [-.39 + i * .03, i * .75 + .75]], i % 2 ? C.white : C.red); },
  silo: p => { for (const s of [-.62, .62]) { p.shade((c, l) => p.poly([[s - .55, 0], [s + .55, 0], [s + .55, 2.5], [s, 3.05], [s - .55, 2.5]], c, l), C.grey, C.greyD); for (let j = 1; j < 4; j++) p.line([[s - .55, j * .62], [s + .55, j * .62]], .025); } },
  containers: p => { [[-1, 0, C.blue], [.05, 0, C.orange], [-.5, .8, C.red]].forEach(([a, b, c]) => { p.rect(a, b, 1.02, .78, c); for (let i = 1; i < 7; i++) p.line([[a + i * .145, b + .08], [a + i * .145, b + .7]], .022); }); },
  factory: p => { p.poly([[-1.3, 0], [1.3, 0], [1.3, 1.6], [.65, 2.1], [.65, 1.6], [0, 2.1], [0, 1.6], [-.65, 2.1], [-.65, 1.6], [-1.3, 2.1]], C.orange); for (let i = 0; i < 4; i++) p.rect(-1.1 + i * .6, .75, .38, .42, C.yellow); p.rect(-.3, 0, .6, .6, C.dark); },
  gear: p => { const q = []; for (let i = 0; i < 48; i++) { const a = i / 48 * PI * 2, r = i % 6 < 3 ? .8 : .62; q.push([Math.cos(a) * r, Math.sin(a) * r + .82]); } p.poly(q, C.yellow); p.circle(0, .82, .28, C.cream); },
  tool: p => { p.poly([[-.12, 0], [.12, 0], [.12, 1.5], [.42, 1.8], [.42, 2.3], [.16, 2.05], [-.16, 2.05], [-.42, 2.3], [-.42, 1.8], [-.12, 1.5]], C.grey); },
  cloud: p => p.shade((c, l) => p.poly([[-1.1, .1], [-1.15, .4], [-.8, .68], [-.45, .62], [-.15, .95], [.35, .9], [.6, .6], [1, .55], [1.12, .2], [.9, 0], [-.9, 0]], c, l), '#ffffff', '#cfe0ec'),
};
const SIZE = { square: [2.8, 3.1], start: [4.2, 3.55], arch: [3.4, 2.8], hangar: [5.4, 3.15], crane: [6.2, 4.5], tree: [2.1, 2.8], pine: [2, 3.3], bush: [1.8, .9], house: [2.5, 2.2], column: [1.8, 4.45], cone: [1, 1.05], stand: [2.3, 1.95], board: [2.1, 2.1], chimney: [1, 4.55], silo: [2.5, 3.1], containers: [2.1, 1.65], factory: [2.7, 2.15], gear: [1.7, 1.7], tool: [1, 2.35], cloud: [2.4, 1] };
const mk = n => card(n, ...SIZE[n], D[n]);
const SETS = { hall: ['column', 'cone', 'stand', 'column', 'board', 'cone'], park: ['tree', 'pine', 'bush', 'house', 'pine', 'tree'], lab: ['gear', 'tool', 'gear', 'board', 'tool', 'cone'], yard: ['chimney', 'containers', 'silo', 'factory', 'containers', 'cone'] };
const pieces = [];
const flap = (mesh, d, x, pop, sway = 0, extra = {}) => { const h = new THREE.Group(); h.add(mesh); h.position.set(x, .0, -d); world.add(h); pieces.push({ h, d, pop, sway, k: Math.floor((d + OFF) / L), ...extra }); return h; };
for (const p of T.props) { const n = SETS[p.sec][Math.floor(p.r * 5.99)], m = mk(n), s = .85 + hash(p.d) * .35; m.scale.setScalar(s); flap(m, p.d, p.x, p.pop, .02 + .02 * p.r); if (p.i % 3 === 0) { const b = mk(SETS[p.sec][(p.i + p.k) % 6]); b.scale.setScalar(s * .8); flap(b, p.d + .8, p.x + Math.sign(p.x) * .9, p.pop + BEAT / 4, .02); } }
for (const g of T.GATES) { const wide = ['hangar', 'crane', 'start'].includes(g.type); for (const o of wide ? [0, .5] : [0, .22]) { const m = mk(g.type); flap(m, g.d + o, wide ? 0 : g.x, g.pop + o * .12, 0, { gate: g }); } }
const clouds = [...Array(26)].map((_, i) => { const m = mk('cloud'); const g = new THREE.Group(); g.add(m); m.position.y = -1; const st = new THREE.Mesh(new THREE.CylinderGeometry(.008, .008, 9, 4), new THREE.MeshBasicMaterial({ color: '#d9cfb8' })); st.position.y = 4.4; g.add(st); const d = T.dist(at(4)) + 8 + i * 6.3; g.position.set((i % 2 ? 1 : -1) * (1.9 + hash(i) * 1.6), 4.7 + hash(i + 4) * .9, -d); world.add(g); return { g, d, i }; });

// ---- the paper drone
function drone(main, dark, prop) {
  const g = new THREE.Group(), P = {}, flat = (key, w, h, f, o) => { const m = card(key + main, w, h, f, { origin: h / 2, border: .03, px: 330, ...o }); m.rotation.x = -PI / 2; const q = new THREE.Group(); q.add(m); return q; };
  P.arms = [0, 1, 2, 3].map(i => { const sx = i % 2 ? 1 : -1, sz = i < 2 ? -1 : 1, a = new THREE.Group(), arm = flat('arm', .9, .2, p => { p.poly([[-.02, -.085], [.36, -.06], [.36, .06], [-.02, .085]], main, .022); p.circle(.38, 0, .1, dark, .022); }); arm.rotation.y = Math.atan2(-sz, sx); a.add(arm);
    const mx = sx * .28, mz = sz * .28, mo = new THREE.Mesh(new THREE.CylinderGeometry(.065, .065, .085, 20), new THREE.MeshStandardMaterial({ color: dark, roughness: .9 })); mo.position.set(mx, .055, mz); mo.castShadow = true; a.add(mo);
    const pr = new THREE.Group(); pr.position.set(mx, .115, mz); const bl = flat('blade', .56, .14, p => p.poly([[-.26, .02], [-.2, .055], [0, .02], [.2, -.0], [.26, -.02], [.2, -.055], [0, -.02], [-.2, 0]], prop, .014), { border: .012 }); pr.add(bl); const bl2 = bl.clone(); bl2.rotation.y = PI / 2; pr.add(bl2);
    const disc = new THREE.Mesh(new THREE.CircleGeometry(.27, 40), new THREE.MeshStandardMaterial({ color: prop, transparent: true, opacity: 0, roughness: 1, side: THREE.DoubleSide, depthWrite: false })); disc.rotation.x = -PI / 2; pr.add(disc); a.add(pr); g.add(a); return { a, mo, pr, bl, bl2, disc, sx, sz }; });
  P.low = flat('low', .42, .74, p => p.poly([[-.1, -.33], [.1, -.33], [.17, -.18], [.13, 0], [.17, .18], [.1, .33], [-.1, .33], [-.17, .18], [-.13, 0], [-.17, -.18]], main, .024)); g.add(P.low);
  P.top = P.low.clone(); g.add(P.top); const bm = new THREE.MeshStandardMaterial({ color: '#2d3138', roughness: .85 }), st = new THREE.MeshStandardMaterial({ color: main, roughness: .9 });
  P.bat = new THREE.Group(); const b = new THREE.Mesh(new THREE.BoxGeometry(.21, .14, .4), bm), s = new THREE.Mesh(new THREE.BoxGeometry(.216, .146, .09), st); b.castShadow = true; P.bat.add(b, s); g.add(P.bat);
  P.eye = new THREE.Group(); const mkEye = (k, f) => { const m = card(k + main, .4, .4, f, { origin: .2, border: .022, px: 420 }); m.rotation.y = PI; return m; }; P.eye.add(mkEye('eye', p => { p.circle(0, 0, .16, C.white, .022); p.circle(0, 0, .098, '#2b3a55', .014); p.circle(-.032, .034, .034, '#fff', 0); })); P.lid = mkEye('lid', p => { const q = []; for (let i = 0; i <= 20; i++) q.push([Math.cos(PI * i / 20) * .165, Math.sin(PI * i / 20) * .165]); p.poly([...q, [-.165, -.1], [.165, -.1]], main, .022); }); P.lid.position.z = -.012; P.eye.add(P.lid); g.add(P.eye);
  P.tail = card('tail' + main, .3, .26, p => { p.poly([[-.1, 0], [.1, 0], [.07, .2], [-.07, .2]], main, .02); p.circle(0, .1, .045, '#ff5a3c', .012); }, { border: .02, px: 330 }); g.add(P.tail); const body = new THREE.Group(); body.add(g); body.P = P; body.inner = g; S.add(body); return body;
}
const hero = drone(C.red, C.redD, '#f7ecd2'), rival = drone('#f4f1e8', '#5a6470', '#5b9fd6'); rival.scale.setScalar(.95);
hero.scale.setScalar(1.25);
function pose(b, t, spin, ex, grow = [1, 1, 1, 1], blink = 0) { const { P } = b; P.low.position.y = .0; P.top.position.y = .11 + ex * .3; P.bat.position.y = .19 + ex * .52; P.eye.position.set(0, .085, -.36 - ex * .55); P.tail.position.set(0, .06, .33 + ex * .45); P.lid.scale.y = Math.max(blink, .001); P.lid.visible = blink > .02; P.lid.position.y = .0;
  P.arms.forEach((a, i) => { const k = grow[i]; a.a.scale.setScalar(Math.max(k, .001)); a.a.position.set(a.sx * ex * .42, 0, a.sz * ex * .42); a.mo.position.y = .055 + ex * .28; a.pr.position.y = .115 + ex * .55; a.pr.rotation.y = (i % 3 ? 1 : -1) * (t * (4 + 41 * spin) + i); a.disc.material.opacity = .42 * smooth(.35, .8, spin); const v = spin < .75; a.bl.visible = v; a.bl2.visible = true; }); }

// ---- signs on strings and big cut-out words, drawn above the picture
const O = new THREE.Scene(), oc = new THREE.OrthographicCamera(-W / 2, W / 2, H / 2, -H / 2, -100, 100), signs = [];
const flatTex = (a) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(a.w * a.k, a.h * a.k), new THREE.MeshBasicMaterial({ map: tex(a.canvas), transparent: true, depthTest: false })); const sh = new THREE.Mesh(m.geometry, new THREE.MeshBasicMaterial({ map: m.material.map, color: 0, transparent: true, opacity: .32, depthTest: false })); sh.position.set(14, -20, -1); sh.renderOrder = 0; m.renderOrder = 1; const g = new THREE.Group(); g.add(sh, m); g.visible = false; O.add(g); return g; };
for (const s of T.SIGNS) {
  if (s.s === 'word') s.text.forEach((w, i) => { const a = art(8.6, 2, p => p.text(w, 0, 1, w.length > 7 ? 1.55 : 1.8, i ? C.white : C.red, .2, INK), { border: .13, px: 150 }); a.k = 112; signs.push({ ...s, t0: s.a + i * BEAT, g: flatTex(a), y: 690 - i * 215, kind: 'word', i }); });
  else if (s.s === 'cta') s.text.forEach((w, i) => { const a = art(13, 2, p => p.text(w, 0, 1, 1.5, i ? C.white : '#f7dc9c', .2, INK), { border: .13, px: 150 }); a.k = 78; signs.push({ ...s, t0: s.a + i * BEAT, b: 999, g: flatTex(a), y: 800 - i * 150, kind: 'word', i }); });
  else { const a = art(6.8, 6.2, p => { for (const q of [-2.5, 2.5]) p.line([[q, 2.3], [q, 6.2]], .045, '#e8dcc0'); p.shade((c, l) => p.poly([[-3.25, .05], [3.2, 0], [3.28, 2.52], [-3.2, 2.58]], c, l), C.cream, '#dcc79a', -.08, .1, .06); for (const q of [-2.5, 2.5]) p.circle(q, 2.32, .1, C.dark, .03); p.text(s.text[0], 0, 1.58, s.text[0].length > 7 ? 1.12 : 1.3, C.red, .13, INK); p.text(s.text[1], 0, .56, .54, INK); }, { border: .08, px: 150 }); a.k = 118; signs.push({ ...s, t0: s.a, g: flatTex(a), y: 850, kind: 'sign', i: 0 }); }
}

// ---- cameras, relative to the drone. [time, offset xyz, look xyz (rel. to drone), fov, aperture]; "cut" starts a new shot
const K = [
  ['cut', 0, [1.3, 1.0, -3.5], [0, .32, 0], 46, .9], [at(1), [.75, .8, -3.1], [0, .34, 0], 44, .9], [at(1, 3.9), [-.7, .9, -2.9], [0, .34, 0], 44, .9],
  ['cut', at(2), [2.1, 3.9, 5.4], [0, .3, -4.5], 58, .4], [at(3, 2), [1.0, 2.2, 4.4], [0, .3, -4.5], 60, .4], [at(3, 3.9), [0, 1.15, 2.9], [0, .4, -3], 62, .5],
  ['cut', at(4), [0, 1.0, 2.2], [0, .35, -4], 74, .45], [at(5), [.3, 1.5, 3.1], [0, .3, -4], 66, .45], [at(5, 3.9), [-.5, 1.7, 3.2], [0, .3, -4], 64, .45],
  ['cut', at(6), [-3.8, .8, .9], [.1, .3, -.5], 62, .6], [at(6, 3.9), [-3.5, 1.0, -1.7], [.1, .3, -.2], 60, .6],
  ['cut', at(7), [0, .02, -.75], [0, .1, -5], 88, .25], [at(8), [0, .02, -.75], [0, .1, -5], 88, .25],
  ['cut', at(8), [0, 3.0, 4.3], [0, .1, -4.5], 62, .4], [at(9), [0, 1.5, 3.1], [0, .3, -4], 64, .45], [at(9, 3.9), [.7, 1.4, 3.0], [0, .3, -3], 62, .45],
  ['cut', at(10), [0, 1.1, 2.7], [0, .25, -3], 66, .45], [at(10, 3.9), [-.3, 1.5, 3.2], [0, .3, -3], 62, .45],
  ['cut', at(11), [.9, .45, -3.6], [0, .35, 0], 58, .7], [at(12), [-1.1, .5, -3.3], [0, .35, 0], 54, .8],
  ['cut', at(12), [-2.0, 1.1, -3.6], [0, .75, 0], 52, .55], [at(12, 2), [-4.1, 1.6, .4], [0, .95, 0], 52, .55], [at(13), [-.9, 2.2, 4.1], [0, .95, 0], 52, .55], [at(13, 1.6), [2.4, 2.0, 3.4], [0, .85, 0], 52, .55], [at(13, 3.9), [.1, 1.0, 2.6], [0, .3, -2], 58, .5],
  ['cut', at(14), [0, 1.0, 2.2], [0, .35, -4], 78, .4], [at(15), [.4, 1.6, 3.5], [.1, .35, -4], 66, .4],
  ['cut', at(15), [4.0, .9, .7], [-.2, .3, -.35], 64, .45], [at(15, 3.9), [3.8, .8, -2.2], [-.2, .3, -.3], 62, .45],
  ['cut', at(16), [0, .02, -.75], [0, .1, -5], 92, .2], [at(16, 1), [0, .02, -.75], [0, .1, -5], 92, .2],
  ['cut', at(16, 1), [0, 7.0, .9], [0, 0, -1.5], 54, .3], [at(17), [0, 5.4, 2.8], [0, 0, -1.9], 56, .35],
  ['cut', at(17), [-.3, .8, 2.7], [0, .3, -4], 74, .4], [at(18), [0, 2.2, 4.2], [0, .1, -3], 62, .35], [at(18, 2.6), [0, 12.5, 13.5], [0, -2.0, 5.6], 58, .12], [at(19, 1.2), [0, 12.6, 10.4], [0, -2.0, 3.2], 56, .12], [at(20), [0, 9.6, 6.6], [0, -2.4, .9], 56, .12], [at(20, 2.6), [0, 11.2, 4.2], [0, -.3, 0], 56, .1], [T.DUR + 1, [0, 10.2, 3.2], [0, -.3, 0], 56, .1]];
const shots = []; for (const k of K) { if (k[0] === 'cut') shots.push([k.slice(1)]); else shots[shots.length - 1].push(k); }
// `base` picks the shot, so motion-blur samples never straddle a cut
function shot(t, base) { let s = shots[0]; for (const q of shots) if (base >= q[0][0] - 1e-4) s = q; let i = 0; while (i < s.length - 2 && t > s[i + 1][0]) i++; const a = s[i], b = s[i + 1], p = s[i - 1] || a, n = s[i + 2] || b, k = clamp((t - a[0]) / (b[0] - a[0])), h = b[0] - a[0];
  const f = (u0, u, v, v1) => { const m0 = p === a ? (v - u) * .9 : (v - u0) / (b[0] - p[0]) * h, m1 = n === b ? (v - u) * .9 : (v1 - u) / (n[0] - a[0]) * h, k2 = k * k, k3 = k2 * k; return (2 * k3 - 3 * k2 + 1) * u + (k3 - 2 * k2 + k) * m0 + (3 * k2 - 2 * k3) * v + (k3 - k2) * m1; };
  return { o: [0, 1, 2].map(c => f(p[1][c], a[1][c], b[1][c], n[1][c])), l: [0, 1, 2].map(c => f(p[2][c], a[2][c], b[2][c], n[2][c])), fov: lerp(a[3], b[3], k), ap: lerp(a[4], b[4], k), fpv: a[1][2] === -.75 }; }

// ---- post: depth of field, bloom-ish glow, tone, vignette, motion blur by accumulation
const rt = new THREE.WebGLRenderTarget(W, H, { samples: 4, type: THREE.HalfFloatType, depthTexture: new THREE.DepthTexture(W, H, THREE.UnsignedIntType) }), acc = new THREE.WebGLRenderTarget(W, H, { type: THREE.FloatType });
const quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)), qs = new THREE.Scene(), qc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1); quad.frustumCulled = false; qs.add(quad);
const vs = 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }';
const dof = new THREE.ShaderMaterial({ vertexShader: vs, uniforms: { c: { value: rt.texture }, d: { value: rt.depthTexture }, n: { value: .05 }, f: { value: 90 }, focus: { value: 2 }, ap: { value: .5 }, w: { value: 1 } }, transparent: true, blending: THREE.AdditiveBlending, depthTest: false, depthWrite: false, fragmentShader: `varying vec2 v; uniform sampler2D c,d; uniform float n,f,focus,ap,w;
  float z(vec2 p){ float x=texture2D(d,p).r; return n*f/(f-x*(f-n)); }
  float coc(float q){ return clamp(ap*34.*(1./focus-1./q)*focus*.62,-26.,26.); }
  void main(){ float z0=z(v), c0=coc(z0); vec3 s=min(texture2D(c,v).rgb,vec3(6.)); float t=1.; float R0=max(abs(c0),0.); 
    for(int i=1;i<56;i++){ float r=sqrt(float(i)/56.)*26., a=float(i)*2.39996; vec2 p=v+vec2(cos(a),sin(a))*r/vec2(${W}.,${H}.); float zs=z(p), cs=coc(zs); float reach=zs>z0+.02?min(abs(cs),max(abs(c0),.0)):abs(cs); float k=smoothstep(r-1.5,r+1.,reach); s+=min(texture2D(c,p).rgb,vec3(6.))*k; t+=k; }
    gl_FragColor=vec4(s/t*w,1.); }` });
const fin = new THREE.ShaderMaterial({ vertexShader: vs, uniforms: { c: { value: acc.texture }, flash: { value: 0 }, warm: { value: 0 } }, depthTest: false, fragmentShader: `varying vec2 v; uniform sampler2D c; uniform float flash,warm;
  vec3 neutral(vec3 x){ float s=.76,d=.15; float m=min(x.r,min(x.g,x.b)); float o=m<.08?m-6.25*m*m:.04; x-=o; float p=max(x.r,max(x.g,x.b)); if(p<s) return x; float e=1.-s; float q=1.-e*e/(p+e-s); x*=q/p; float g=1.-1./(d*(p-q)+1.); return mix(x,vec3(q),g); }
  void main(){ vec3 x=texture2D(c,v).rgb; vec3 b=vec3(0.); for(int i=0;i<20;i++){ float a=float(i)*2.39996,r=.01+.0045*float(i); b+=max(texture2D(c,v+vec2(cos(a),sin(a)*.5625)*r).rgb-.85,0.); } x+=b/20.*.35;
    x*=mix(vec3(1.),vec3(1.12,1.,.86),warm); vec2 q=v-.5; x*=1.-.62*smoothstep(.22,.85,length(q*vec2(.9,1.))); x=neutral(x*1.04)+flash; x=pow(max(x,0.),vec3(1./2.2)); x=mix(vec3(dot(x,vec3(.3,.59,.11))),x,1.10); gl_FragColor=vec4(x,1.); }` });

const V3 = (x, y, z) => new THREE.Vector3(x, y, z);
function scene(t, base) {
  const d = T.dist(t), [x, y] = T.path(t), e = .04, d1 = (f, h = e) => (f(t + h) - f(t - h)) / (2 * h), sp = T.speedAt(t);
  const vx = d1(q => T.path(q)[0]), ax = (T.path(t + .09)[0] - 2 * x + T.path(t - .09)[0]) / .0081, vy = d1(q => T.path(q)[1]);
  // panels
  const closing = t > at(18, 1.9);
  for (const p of panels) { const o = clamp((t - p.open) / (BEAT * .9)), k = o * o * (3 - 2 * o), b = o >= 1 ? Math.exp(-(t - p.open - BEAT * .9) * 14) * Math.sin((t - p.open - BEAT * .9) * 40) * .02 : 0; p.g.position.set(0, 0, -p.d0); let r = PI * (1 - k) * .999 + Math.abs(b); p.g.visible = p.k === 0 || t > p.open; p.g.position.y = p.k % 2 ? 0 : .004;
    if (closing && p.k < LAST - 6) p.g.visible = false;
    if (closing && p.k >= LAST - 6 && p.k < LAST) { const ft = T.foldTime(p.k), f = smooth(ft, ft + BEAT * .5, t); p.g.position.z = -(p.d0 + L); p.m.position.z = L; r = -PI * f; p.g.position.y = .07 * f; if (f >= 1 && t > T.foldTime(p.k + 1)) p.g.visible = p.k === LAST - 1; if (t > T.COVER) p.g.visible = false; } else p.m.position.z = 0;
    if (p.k === LAST) { const f = smooth(T.COVER, at(20), t) ** 1.4; r = PI * f; p.g.position.y = .24 * f; }
    p.g.rotation.x = r; }
  // scenery rises from the page, folds away when the book closes
  const foldK = LAST - 6;
  for (const q of pieces) { const near = q.d - d; q.h.visible = t > q.pop && near > -9 && near < 26 && q.k < LAST; if (!q.h.visible) continue; const u = back(clamp((t - q.pop) / (BEAT * .8)), 1.7); let a = -(PI / 2) * (1 - u) * .985 + Math.sin(t * 1.7 + q.d * 3) * q.sway; if (closing || t > at(18)) { const f = smooth(at(18, .2) + clamp((q.d - d + 9) / 24) * BEAT * 1.2, at(18, .9) + clamp((q.d - d + 9) / 24) * BEAT * 1.2, t); a = lerp(a, -PI / 2 * .985, f); if (f >= 1) q.h.visible = false; } q.h.rotation.x = a; q.h.position.y = .012; }
  for (const c of clouds) { c.g.visible = c.d - d > -4 && c.d - d < 24 && t < at(18, 1); c.g.rotation.z = Math.sin(t * 1.3 + c.i) * .05; c.g.position.y = 4.7 + hash(c.i + 4) * .9 + 7 * (1 - back(clamp((t - Math.max(at(4), T.timeAt(c.d - 16))) / .5), 1.2)); }
  // hero
  let ro = clamp(-ax * .028, -.75, .75), pi = -clamp(sp * .042, 0, .42) + clamp(vy * .06, -.2, .2); const parked = 1 - smooth(at(3), at(3, 1.5), t), landed = smooth(at(20, 2), at(20, 2.6), t);
  for (const [a, b, s] of T.ROLLS) if (t < b) ro += -s * 2 * PI * smooth(a, b, t); ro *= (1 - landed); const hov = (1 - parked) * (1 - landed);
  hero.position.set(x, y + Math.sin(t * 5) * .025 * hov + (landed ? -.0 : 0), -d); hero.rotation.set(pi * hov, -clamp(vx * .05, -.35, .35) * hov, ro, 'YXZ');
  const grow = T.ARMS.map(a => back(clamp((t - a) / .26), 2.6)); let bl = 0; for (const b of T.BLINKS) bl = Math.max(bl, 1 - clamp(Math.abs(t - b - .05) / .075));
  const ex = smooth(at(12, 1.8), at(13), t) * (1 - back(clamp((t - at(13, 2)) / (BEAT * 1.2)), 1.2)), spin = smooth(at(1, 2), at(3, 1), t) * (1 - smooth(at(20, 2.6), at(20, 4), t)) * (1 - .75 * smooth(at(12, 1), at(12, 2), t) * (1 - smooth(at(13, 2.4), at(13, 3.6), t)));
  pose(hero, t, spin, ex, grow, bl); if (t < at(12, 3.5) && t > at(12)) hero.rotation.z *= .3;
  // rival races alongside, leads, then falls behind
  const rv = t > at(13, 3.9) && t < at(18, 1.4); rival.visible = rv; if (rv) { const l = lerp(1.6, -3.4, smooth(at(14, 1), at(17, 2), t)) + Math.sin(t * 2.1) * .35, p = T.path(t - .12 + l * .02); rival.position.set(clamp(-p[0] * .7 + 1.0 * (p[0] < 0 ? 1 : -1), -1.9, 1.9), p[1] + .2 + Math.sin(t * 4.3) * .06, -d - l); rival.rotation.set(pi, 0, -ro * .5 * (T.ROLLS.some(r => t > r[0] && t < r[1] + .1) ? 0 : 1), 'YXZ'); pose(rival, t + 3, 1, 0); }
  // camera
  const c = shot(t, base), hy = c.fpv ? y : lerp(y, 1.35, t > at(4) && t < at(18) ? .35 : 0), hx = c.fpv ? x : x * lerp(.72, 1, smooth(1.2, 2.6, Math.abs(c.o[0]))), B = V3(hx, hy, -d); if (t > at(18, 1)) { B.x = x * (1 - smooth(at(18, 1), at(19), t)); }
  if (t > at(20) - .001) B.y = lerp(2.9, .62, smooth(at(20), at(20, 2.6), t)) ; const shake = (t > at(20) ? Math.exp(-(t - at(20)) * 9) * .09 : 0) + (t > at(4) && t < at(4, 2) ? Math.exp(-(t - at(4)) * 5) * .05 : 0) + (t > at(14) ? Math.exp(-Math.max(t - at(14), 0) * 5) * .05 : 0);
  cam.position.copy(B).add(V3(...c.o)).add(V3(Math.sin(t * 71) * shake, Math.cos(t * 83) * shake, 0)); cam.position.y = Math.max(cam.position.y, .14); cam.up.set(0, 1, 0); const look = B.clone().add(V3(...c.l)); cam.lookAt(look); cam.fov = c.fov; if (c.fpv) cam.rotateZ(ro * .8); else if (t > at(4) && t < at(18)) cam.rotateZ(clamp(ro, -.5, .5) * .12); cam.updateProjectionMatrix(); hero.visible = !c.fpv;
  // a gate whose frame would swallow the lens is dropped just before it gets there
  for (const q of pieces) if (q.gate && q.h.visible && Math.abs(cam.position.z + q.d) < 1.0) { const g = q.gate, wide = ['hangar', 'crane', 'start'].includes(g.type), dx = Math.abs(cam.position.x - (wide ? 0 : g.x)), cy = cam.position.y; if (dx > (wide ? 1.6 : .88) || cy < .6 || cy > (g.type === 'arch' ? 1.05 + Math.sqrt(Math.max(1.1 - dx * dx, 0)) - .1 : 2.5)) q.h.visible = false; }
  const F = c.fpv ? 4 : cam.position.distanceTo(hero.position); dof.uniforms.focus.value = t > at(18, 1) ? lerp(F, 8, smooth(at(18, 1), at(19), t)) : F; dof.uniforms.ap.value = c.ap;
  // light follows the drone; each world has its own mood
  const dusk = smooth(at(13, 3), at(14), t) * (1 - smooth(at(18), at(19), t)), cool = smooth(at(11, 3.5), at(12, 1), t) * (1 - smooth(at(13, 2), at(14), t)); key.position.set(5.5 + dusk * 1.8, 9.5 - dusk * 3.6, -d + 5.5 - dusk * 3.2); key.target.position.set(0, 0, -d - 3.5); key.color.set('#ffe3b8').lerp(new THREE.Color('#ff9a55'), dusk * .8).lerp(new THREE.Color('#dfeaff'), cool * .6); key.intensity = 3.5 + dusk * .9 - cool * .9; hemi.intensity = 1.35 - dusk * .45; rim.position.copy(cam.position).add(V3(-1.2, 1.6, 0)); rim.target.position.set(0, .5, -d); S.getObjectByName('room').position.z = -d; fin.uniforms.warm.value = .25 + dusk * .7 - cool * .25; fin.uniforms.flash.value = 0;
}
function overlay(t) { for (const s of signs) { const u = t - s.t0; s.g.visible = u > 0 && t < s.b; if (!s.g.visible) continue; const o = smooth(s.b - .26, s.b, t); if (s.kind === 'word') { const k = back(clamp(u / .22), 2.4); s.g.position.set(0, s.y + o * 760, 0); s.g.scale.set(k, k, 1); s.g.rotation.z = (s.i ? .035 : -.045) + Math.exp(-u * 7) * Math.sin(u * 32) * .12; } else { const f = u < .02 ? 0 : 1 - Math.exp(-u * 6.5) * Math.cos(u * 11); s.g.position.set(0, s.y + 900 * (1 - f) + o * 900 - 250, 0); s.g.rotation.z = Math.exp(-u * 1.5) * Math.sin(u * 6.2) * .09 + Math.sin(u * 2.4) * .012; s.g.scale.set(1, 1, 1); } } }
window.DUR = T.DUR;
window.render = t => {
  R.setRenderTarget(acc); R.setClearColor(0, 1); R.clear(); R.autoClear = false;
  for (let i = 0; i < MB; i++) { scene(t + i / MB * .55 / T.FPS, t); R.setRenderTarget(rt); R.setClearColor('#1b1a22', 1); R.clear(); R.render(S, cam); dof.uniforms.w.value = 1 / MB; quad.material = dof; R.setRenderTarget(acc); R.render(qs, qc); }
  R.setRenderTarget(null); quad.material = fin; R.clear(); R.render(qs, qc); overlay(t); R.outputColorSpace = THREE.SRGBColorSpace; R.render(O, oc);
};
const shoot = async (t, name) => { window.render(t); const b = await new Promise(r => R.domElement.toBlob(r, 'image/jpeg', .95)); await fetch('/save?n=' + name, { method: 'POST', body: b }); };
if (Q.has('stills')) { for (const s of Q.get('stills').split(',')) await shoot(+s, 's' + (+s).toFixed(2).padStart(5, '0')); await fetch('/done', { method: 'POST' }); }
else if (Q.has('from')) { const t0 = performance.now(); for (let i = +Q.get('from'); i < +Q.get('to'); i += +(Q.get('step') || 1)) await shoot(i / T.FPS, 'f' + String(i).padStart(5, '0')); await fetch('/done?ms=' + Math.round(performance.now() - t0), { method: 'POST' }); }
else { const t0 = performance.now(); const loop = () => { window.render(((performance.now() - t0) / 1000) % T.DUR); requestAnimationFrame(loop); }; loop(); }
