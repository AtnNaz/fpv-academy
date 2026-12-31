// Cut-paper cards: Canvas2D art -> white border, cardboard edge, grain -> mesh with a paper back.
import * as THREE from 'three';
import { hash } from './timeline.js';
export const INK = '#33221b', BORDER = '#f6f0e2', PX = 190;
export const C = { red: '#e23a2e', redD: '#b3271f', white: '#fbf6ea', grey: '#cfd2d0', greyD: '#a9adac', dark: '#33373d', yellow: '#f4b52e', orange: '#ef7a34', green: '#5fae4b', greenD: '#3f8440', blue: '#4a90c9', navy: '#24476b', brown: '#8a5a3b', cream: '#f3e6c8' };
const cv = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
let grainTile; function grain() { if (grainTile) return grainTile; const c = cv(256, 256), x = c.getContext('2d'), d = x.createImageData(256, 256); for (let i = 0; i < 65536; i++) { const v = 128 + (hash(i) - .5) * 70 + (hash((i >> 3) * 3.7) - .5) * 26; d.data.set([v, v, v, 26], i * 4); } x.putImageData(d, 0, 0); return grainTile = c; }
export function addGrain(x, w, h, op = 'source-atop') { x.save(); x.setTransform(1, 0, 0, 1, 0, 0); x.globalCompositeOperation = op; x.fillStyle = x.createPattern(grain(), 'repeat'); x.fillRect(0, 0, w, h); x.restore(); }
// Drawing helper in units, y up, origin bottom centre of the card.
export class Pen {
  constructor(x) { this.x = x; x.lineJoin = x.lineCap = 'round'; }
  poly(p, fill, line = .035, close = true) { const { x } = this; x.beginPath(); p.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); if (close) x.closePath(); if (fill) { x.fillStyle = fill; x.fill(); } if (line) { x.strokeStyle = INK; x.lineWidth = line; x.stroke(); } return this; }
  rect(a, b, w, h, fill, line) { return this.poly([[a, b], [a + w, b], [a + w, b + h], [a, b + h]], fill, line); }
  circle(a, b, r, fill, line = .035, wob = 0, seed = 1) { const p = []; for (let i = 0; i < 44; i++) { const t = i / 44 * Math.PI * 2, q = r * (1 + wob * (Math.sin(t * 3 + seed) + .7 * Math.sin(t * 5 + seed * 2.3))); p.push([a + Math.cos(t) * q, b + Math.sin(t) * q]); } return this.poly(p, fill, line); }
  // fill a shape, then a shade crescent on its lower right
  shade(fn, base, dark, dx = -.1, dy = .08, line = .035) { const { x } = this; fn(dark, 0); x.save(); x.beginPath(); this._clip = true; const s = x.stroke; x.stroke = () => {}; const f = x.fill; x.fill = () => x.clip(); fn(dark, 0); x.fill = f; x.translate(dx, dy); fn(base, 0); x.stroke = s; x.restore(); fn(null, line); return this; }
  line(p, w = .03, col = INK) { const { x } = this; x.beginPath(); p.forEach(([a, b], i) => i ? x.lineTo(a, b) : x.moveTo(a, b)); x.strokeStyle = col; x.lineWidth = w; x.stroke(); return this; }
  text(s, a, b, size, fill, stroke = 0, strokeCol = INK, font = 'Arial Rounded MT Bold') { const { x } = this; x.save(); x.translate(a, b); x.scale(.01, -.01); x.font = `${size * 100}px "${font}", "Avenir Next", sans-serif`; x.textAlign = 'center'; x.textBaseline = 'middle'; // the face lacks ğ, ş and İ, so the plain letters are set and the marks are drawn on them
    const plain = s.replace(/ğ/g, 'g').replace(/Ğ/g, 'G').replace(/ş/g, 's').replace(/Ş/g, 'S').replace(/İ/g, 'I'), tot = x.measureText(plain).width, em = size * 100, br = (w, c) => { x.strokeStyle = c; x.lineWidth = w; [...s].forEach((ch, i) => { if (!'ğĞşŞİ'.includes(ch)) return; const a0 = x.measureText(plain.slice(0, i)).width, cw = x.measureText(plain[i]).width, up = ch === 'Ğ'; const cx = -tot / 2 + a0 + cw / 2; x.beginPath(); if (ch === 'İ') { const dy = -em * .53; x.moveTo(cx - .1, dy); x.lineTo(cx + .1, dy); x.lineWidth = w + em * .05; } else if ('şŞ'.includes(ch)) { const by = em * .375; x.moveTo(cx, by); x.lineTo(cx, by + em * .045); x.arc(cx - em * .005, by + em * .1, em * .055, -Math.PI / 2, Math.PI * .75); } else x.arc(cx, up ? -em * .52 : -em * .385, em * .125, .25, Math.PI - .25); x.stroke(); }); };
    if (stroke) { x.lineWidth = stroke * 100; x.strokeStyle = strokeCol; x.strokeText(plain, 0, 0); br(em * .085 + stroke * 100, strokeCol); } x.fillStyle = fill; x.fillText(plain, 0, 0); br(em * .085, fill); x.restore(); return this; }
}
export function art(w, h, draw, { border = .055, px = PX, origin = 0 } = {}) {
  const m = border + .06, W = Math.ceil((w + 2 * m) * px), H = Math.ceil((h + 2 * m) * px), a = cv(W, H), x = a.getContext('2d');
  x.translate(W / 2, H - m * px - origin * px); x.scale(px, -px); draw(new Pen(x)); addGrain(x, W, H);
  const mask = (col) => { const c = cv(W, H), y = c.getContext('2d'); y.drawImage(a, 0, 0); y.globalCompositeOperation = 'source-in'; y.fillStyle = col; y.fillRect(0, 0, W, H); return c; };
  const o = cv(W, H), y = o.getContext('2d'), ring = (src, r, dy) => { for (let i = 0; i < 26; i++) { const t = i / 26 * Math.PI * 2; y.drawImage(src, Math.cos(t) * r * px, Math.sin(t) * r * px + dy); } };
  if (border) { ring(mask('#8f8676'), border, .022 * px); ring(mask(BORDER), border, 0); ring(mask(BORDER), border * .5, 0); addGrain(y, W, H); }
  y.drawImage(a, 0, 0); return { canvas: o, w: W / px, h: H / px, m };
}
export function tex(canvas) { const t = new THREE.CanvasTexture(canvas); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t; }
const BACK = s => { s.fragmentShader = s.fragmentShader.replace('#include <map_fragment>', '#include <map_fragment>\n if(!gl_FrontFacing) diffuseColor.rgb = mix(vec3(.80,.73,.60), diffuseColor.rgb, .72);'); };
const cache = new Map();
// A card standing on its bottom edge. key: identical art shares one texture and material.
export function card(key, w, h, draw, opt = {}) {
  let c = cache.get(key);
  if (!c) { const a = art(w, h, draw, opt), map = tex(a.canvas), mat = new THREE.MeshStandardMaterial({ map, alphaTest: .5, roughness: .92, side: THREE.DoubleSide, alphaToCoverage: true }); mat.onBeforeCompile = BACK;
    const geo = new THREE.PlaneGeometry(a.w, a.h); geo.translate(0, a.h / 2 - a.m - (opt.origin || 0), 0); c = { geo, mat, depth: new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, map, alphaTest: .5, side: THREE.DoubleSide }) }; cache.set(key, c); }
  const m = new THREE.Mesh(c.geo, c.mat); m.customDepthMaterial = c.depth; m.castShadow = m.receiveShadow = true; return m;
}
