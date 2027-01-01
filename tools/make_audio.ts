/** Synthesises every sound in the game. Run from the repo root: bun tools/make_audio.ts */
import { mkdirSync, writeFileSync } from 'node:fs';
const SR = 32000, OUT = 'game/audio';
mkdirSync(`${OUT}/sfx`, { recursive: true }); mkdirSync(`${OUT}/music`, { recursive: true });
let seed = 7; const rnd = () => ((seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x3fffffff) - 1;
type Wave = 'sin' | 'sqr' | 'tri' | 'saw' | 'noise';
const osc = (w: Wave, p: number) => { const f = p - Math.floor(p); return w === 'sin' ? Math.sin(f * 6.28318) : w === 'sqr' ? (f < 0.5 ? 0.7 : -0.7) : w === 'tri' ? 4 * Math.abs(f - 0.5) - 1 : w === 'saw' ? 2 * f - 1 : rnd(); };
interface V { w: Wave; f?: number; to?: number; d: number; at?: number; v?: number; a?: number; lp?: number; lpTo?: number; vib?: number; pow?: number }
/** One voice: exponential pitch slide, one-pole low-pass sweep, quick attack, curved decay. */
function add(b: Float32Array, o: V, wrap = false) {
  const s0 = Math.floor((o.at ?? 0) * SR), n = Math.floor(o.d * SR), f0 = o.f ?? 440, f1 = o.to ?? f0; let p = 0, y = 0;
  for (let i = 0; i < n; i++) {
    const u = i / n, f = f0 * Math.pow(f1 / f0, u) * (1 + (o.vib ?? 0) * Math.sin(i / SR * 38));
    p += f / SR; let x = osc(o.w, p);
    if (o.lp) { const c = o.lp * Math.pow((o.lpTo ?? o.lp) / o.lp, u), k = 1 - Math.exp(-6.28 * c / SR); y += k * (x - y); x = y; }
    const env = Math.min(1, i / ((o.a ?? 0.003) * SR)) * Math.pow(1 - u, o.pow ?? 1.6);
    const at = wrap ? (s0 + i) % b.length : s0 + i; if (at < b.length) b[at] += x * env * (o.v ?? 0.5);
  }
}
function save(path: string, b: Float32Array, peak = 0.85) {
  let m = 0; for (const x of b) m = Math.max(m, Math.abs(x)); const g = m ? peak / m : 1;
  const d = Buffer.alloc(44 + b.length * 2); d.write('RIFF', 0); d.writeUInt32LE(36 + b.length * 2, 4); d.write('WAVEfmt ', 8); d.writeUInt32LE(16, 16); d.writeUInt16LE(1, 20); d.writeUInt16LE(1, 22);
  d.writeUInt32LE(SR, 24); d.writeUInt32LE(SR * 2, 28); d.writeUInt16LE(2, 32); d.writeUInt16LE(16, 34); d.write('data', 36); d.writeUInt32LE(b.length * 2, 40);
  for (let i = 0; i < b.length; i++) d.writeInt16LE(Math.round(Math.max(-1, Math.min(1, b[i] * g)) * 32767), 44 + i * 2);
  writeFileSync(path, d);
}
const fx = (name: string, vs: V[], peak = 0.7) => { const b = new Float32Array(Math.ceil(Math.max(...vs.map((v) => (v.at ?? 0) + v.d)) * SR)); vs.forEach((v) => add(b, v)); save(`${OUT}/sfx/${name}.wav`, b, peak); };
const mel = (w: Wave, notes: number[], step: number, d: number, v = 0.4): V[] => notes.map((m, i) => ({ w, f: 440 * 2 ** ((m - 69) / 12), d, at: i * step, v }));

fx('swing', [{ w: 'noise', d: 0.14, lp: 1200, lpTo: 5200, a: 0.03 }], 0.32);
fx('bow', [{ w: 'tri', f: 520, to: 170, d: 0.12 }, { w: 'noise', d: 0.09, lp: 5000, v: 0.3 }], 0.38);
fx('zapshot', [{ w: 'sqr', f: 700, to: 1500, d: 0.11, v: 0.3 }, { w: 'sin', f: 1400, to: 500, d: 0.13 }], 0.3);
fx('volley', [0, 0.03, 0.06].map((at) => ({ w: 'tri' as Wave, f: 800, to: 200, d: 0.2, at })), 0.6);
fx('hit', [{ w: 'sqr', f: 260, to: 90, d: 0.09, v: 0.5 }, { w: 'noise', d: 0.07, lp: 3500 }], 0.5);
fx('thud', [{ w: 'sin', f: 190, to: 45, d: 0.22, v: 1 }, { w: 'noise', d: 0.12, lp: 2600, v: 0.7 }], 0.8);
fx('clank', [{ w: 'sqr', f: 1850, d: 0.12, v: 0.3 }, { w: 'sqr', f: 2730, d: 0.16, v: 0.25 }], 0.35);
fx('slam', [{ w: 'sin', f: 130, to: 32, d: 0.45, v: 1 }, { w: 'noise', d: 0.35, lp: 1500, lpTo: 200, v: 0.9 }], 0.9);
fx('boom', [{ w: 'sin', f: 150, to: 26, d: 0.7, v: 1.1 }, { w: 'noise', d: 0.6, lp: 4000, lpTo: 150, v: 1.2 }], 0.98);
fx('frost', [{ w: 'noise', d: 0.35, lp: 9000, lpTo: 2500, v: 0.3 }, ...mel('sin', [88, 93, 96, 100], 0.045, 0.4, 0.35)], 0.6);
fx('shatter', [{ w: 'noise', d: 0.25, lp: 10000, v: 0.6 }, ...mel('tri', [100, 96, 103, 91, 98], 0.03, 0.25, 0.4)], 0.8);
fx('hook', [{ w: 'saw', f: 160, to: 620, d: 0.28, lp: 2400, v: 0.5 }, { w: 'noise', d: 0.3, lp: 900, lpTo: 6000, a: 0.1 }], 0.6);
fx('poof', [{ w: 'noise', d: 0.2, lp: 2600, lpTo: 500 }, { w: 'sin', f: 480, to: 130, d: 0.16, v: 0.6 }], 0.5);
fx('bossdead', [0, 0.18, 0.36, 0.6].flatMap((at, i): V[] => [{ w: 'noise', d: 0.6, at, lp: 3500, lpTo: 150 }, { w: 'sin', f: 170 - i * 25, to: 25, d: 0.8, at, v: 1 }]), 0.98);
fx('ouch', [{ w: 'sqr', f: 520, to: 160, d: 0.2, v: 0.5 }, { w: 'noise', d: 0.1, lp: 2000 }], 0.6);
fx('down', mel('sqr', [67, 63, 60, 55], 0.12, 0.26), 0.65);
fx('revive', mel('tri', [60, 64, 67, 72, 76, 79], 0.06, 0.4), 0.75);
fx('heal', mel('sin', [76, 83], 0.07, 0.25), 0.45);
fx('gem', [{ w: 'tri', f: 988, d: 0.07, v: 0.4 }, { w: 'tri', f: 1319, d: 0.16, at: 0.04, v: 0.4 }], 0.3);
fx('key', mel('sqr', [72, 76, 79, 84, 88], 0.08, 0.35, 0.3), 0.6);
fx('pot', [{ w: 'noise', d: 0.16, lp: 5200, lpTo: 1500 }, { w: 'tri', f: 700, to: 300, d: 0.07 }, { w: 'tri', f: 1100, to: 600, d: 0.06, at: 0.04 }], 0.5);
fx('lift', [{ w: 'tri', f: 260, to: 520, d: 0.1 }], 0.45);
fx('throw', [{ w: 'noise', d: 0.2, lp: 1000, lpTo: 4000, a: 0.04 }, { w: 'tri', f: 380, to: 640, d: 0.14, v: 0.3 }], 0.5);
fx('throwfriend', [{ w: 'sin', f: 420, to: 1250, d: 0.42, vib: 0.05, v: 0.6 }, { w: 'noise', d: 0.2, lp: 1000, lpTo: 4000, v: 0.4 }], 0.6);
fx('land', [{ w: 'sin', f: 160, to: 50, d: 0.2, v: 1 }, { w: 'noise', d: 0.1, lp: 1200 }], 0.65);
fx('dodge', [{ w: 'noise', d: 0.17, lp: 700, lpTo: 3200, a: 0.04 }], 0.32);
fx('fall', [{ w: 'sin', f: 900, to: 130, d: 0.55, vib: 0.03 }], 0.5);
fx('fuse', [{ w: 'noise', d: 0.5, lp: 9000, a: 0.05, v: 0.4 }], 0.25);
fx('ignite', [{ w: 'noise', d: 0.3, lp: 600, lpTo: 3500, a: 0.05 }], 0.45);
fx('zap', [{ w: 'saw', f: 1700, to: 200, d: 0.14 }, { w: 'noise', d: 0.1, lp: 9000 }], 0.45);
fx('splat', [{ w: 'noise', d: 0.18, lp: 1500, lpTo: 300 }, { w: 'sin', f: 240, to: 70, d: 0.15 }], 0.5);
fx('leap', [{ w: 'sin', f: 130, to: 560, d: 0.4 }, { w: 'noise', d: 0.3, lp: 600, lpTo: 2200, v: 0.4 }], 0.6);
fx('roar', [{ w: 'saw', f: 100, to: 52, d: 0.9, vib: 0.12, lp: 900, v: 1 }, { w: 'noise', d: 0.8, lp: 700, v: 0.8, a: 0.08 }], 0.85);
fx('growl', [{ w: 'saw', f: 85, to: 125, d: 0.35, vib: 0.1, lp: 700, a: 0.05 }], 0.5);
fx('gulp', [{ w: 'sin', f: 320, to: 75, d: 0.2, v: 1 }, { w: 'sin', f: 130, to: 420, d: 0.16, at: 0.2, v: 0.8 }, { w: 'saw', f: 75, to: 40, d: 0.6, at: 0.36, vib: 0.2, lp: 700 }], 0.85);
fx('spores', [0, 0.05, 0.1].map((at) => ({ w: 'sin' as Wave, f: 620, to: 260, d: 0.16, at })), 0.5);
fx('spit', [{ w: 'sin', f: 200, to: 700, d: 0.14 }, { w: 'noise', d: 0.1, lp: 1500 }], 0.45);
fx('breath', [{ w: 'noise', d: 1.9, lp: 1000, lpTo: 2400, a: 0.2, pow: 0.7 }, { w: 'saw', f: 58, d: 1.9, lp: 400, pow: 0.7 }], 0.75);
fx('latch', mel('tri', [79, 86], 0.06, 0.3), 0.5);
fx('unlatch', mel('sqr', [62, 57], 0.07, 0.12, 0.3), 0.35);
fx('solved', mel('tri', [67, 71, 74, 79, 83, 86], 0.09, 0.45), 0.75);
fx('clear', mel('tri', [72, 76, 79, 84], 0.09, 0.4), 0.6);
fx('unlock', [{ w: 'noise', d: 0.08, lp: 3000 }, { w: 'noise', d: 0.1, lp: 1800, at: 0.13 }, ...mel('tri', [67, 74], 0.1, 0.35)], 0.65);
fx('chest', [{ w: 'saw', f: 95, to: 190, d: 0.3, lp: 900 }, ...mel('tri', [72, 77, 81, 84], 0.08, 0.4).map((v) => ({ ...v, at: v.at! + 0.22 }))], 0.7);
fx('relic', mel('tri', [69, 73, 76, 81, 85, 88, 93], 0.07, 0.55), 0.75);
fx('join', mel('sqr', [72, 79, 84], 0.07, 0.2, 0.3), 0.5);
fx('built', [{ w: 'noise', d: 0.1, lp: 2000 }, { w: 'noise', d: 0.1, lp: 2000, at: 0.15 }, ...mel('sqr', [67, 72, 76, 79, 84, 88], 0.09, 0.4, 0.3).map((v) => ({ ...v, at: v.at! + 0.28 }))], 0.75);
fx('boo', [{ w: 'sin', f: 330, to: 210, d: 0.55, vib: 0.08 }, { w: 'sin', f: 495, to: 315, d: 0.55, vib: 0.08, v: 0.3 }], 0.55);
fx('cluck', [{ w: 'sqr', f: 700, to: 1150, d: 0.06 }, { w: 'sqr', f: 950, to: 500, d: 0.12, at: 0.08 }], 0.4);
fx('deny', mel('sqr', [55, 51], 0.09, 0.14, 0.3), 0.4);
fx('over', mel('tri', [64, 62, 59, 55, 52], 0.22, 0.7), 0.7);
fx('win', mel('sqr', [67, 67, 67, 72, 76, 74, 76, 79, 84], 0.13, 0.45, 0.3), 0.7);
fx('door', [{ w: 'noise', d: 0.25, lp: 500, lpTo: 2200, a: 0.08 }], 0.35);

/** Songs are loops of 8 or 16 bars; every tail wraps round, so they loop seamlessly. */
interface Song { bpm: number; chords: number[][]; lead: string; bass: string; arp: Wave; leadW: Wave; drums: string[]; swing?: number; arpOct?: number }
const N = (m: number) => 440 * 2 ** ((m - 69) / 12);
function song(name: string, s: Song) {
  const st = 60 / s.bpm / 4, bars = s.chords.length, b = new Float32Array(Math.floor(bars * 16 * st * SR));
  const at = (i: number) => (i + (i % 2 ? s.swing ?? 0 : 0)) * st;
  s.chords.forEach((c, bar) => {
    c.forEach((m) => add(b, { w: 'tri', f: N(m), d: 16 * st, at: at(bar * 16), v: 0.055, a: 0.15, pow: 0.7 }, true));
    for (let i = 0; i < 16; i++) {
      const k = bar * 16 + i;
      if (s.bass[(i + 16 * (bar % 2)) % s.bass.length] === 'x') add(b, { w: 'tri', f: N(c[0] - 24 + (i % 8 === 6 ? 7 : 0)), d: st * 2.2, at: at(k), v: 0.34 }, true);
      if (i % 2 === 0) add(b, { w: s.arp, f: N(c[[0, 1, 2, 1, 2, 1, 0, 2][i / 2] % c.length] + (s.arpOct ?? 12)), d: st * 1.8, at: at(k), v: 0.055, lp: 3000 }, true);
      s.drums.forEach((d) => { const ch = d[k % d.length]; if (ch === 'k') add(b, { w: 'sin', f: 135, to: 42, d: 0.16, at: at(k), v: 0.5 }, true); if (ch === 's') add(b, { w: 'noise', d: 0.13, at: at(k), lp: 4500, v: 0.17 }, true); if (ch === 'h') add(b, { w: 'noise', d: 0.035, at: at(k), lp: 12000, v: 0.09 }, true); });
    }
  });
  // Lead: space separated "note:length" in sixteenths, "-" is a rest.
  let t = 0; for (const tok of s.lead.trim().split(/\s+/)) { const [n, l] = tok.split(':'); const len = Number(l); if (n !== '-') { add(b, { w: s.leadW, f: N(Number(n)), d: len * st * 1.15, at: at(t), v: 0.13, a: 0.012, lp: 3800, vib: 0.004, pow: 0.9 }, true); add(b, { w: s.leadW, f: N(Number(n)), d: len * st, at: at(t) + st * 3, v: 0.035, a: 0.02, lp: 2000 }, true); } t += len; }
  if (t !== bars * 16) console.warn(name, 'lead is', t, 'of', bars * 16);
  save(`${OUT}/music/${name}.wav`, b, 0.7);
}
const C = [60, 64, 67], F = [57, 60, 65], G = [59, 62, 67], Am = [57, 60, 64], Dm = [57, 62, 65], Em = [59, 64, 67], Bb = [58, 62, 65], Eb = [58, 63, 67], Gm = [58, 62, 67], Cm = [60, 63, 67], Ab = [56, 60, 63], D = [57, 62, 66], Fm = [56, 60, 65], G7 = [59, 65, 67], Bm = [59, 62, 66], E = [56, 59, 64];
song('town', { bpm: 104, swing: 0.25, chords: [C, F, C, G, Am, F, Dm, G, C, F, Em, Am, F, G, C, G], bass: 'x.....x.x...x...', arp: 'sin', leadW: 'tri', drums: ['k.......k.......', '....h.......h...', '..h...h...h...h.'],
  lead: '76:4 79:4 72:6 -:2 77:4 76:2 74:2 72:6 -:2 76:4 79:4 84:6 -:2 83:4 81:4 79:8 81:4 84:4 88:6 86:2 84:4 81:4 77:8 74:4 77:4 81:4 79:4 74:8 -:8 76:4 79:4 72:6 -:2 77:4 81:4 84:6 -:2 83:4 79:4 76:8 81:4 79:4 76:8 77:4 79:4 81:4 84:4 83:4 79:4 74:8 72:12 -:4 74:4 79:4 -:8' });
song('floor0', { bpm: 118, chords: [Am, Am, F, G, Am, Am, Dm, E, F, G, Am, Am, Dm, F, E, E], bass: 'x..x..x.x..x..x.', arp: 'sqr', leadW: 'sqr', drums: ['k...s..kk...s...', 'h.h.h.h.h.h.h.hh'],
  lead: '69:3 72:3 76:2 74:4 72:4 71:3 69:3 71:2 72:8 77:3 76:3 72:2 69:8 74:3 71:3 67:2 71:8 69:3 72:3 76:2 81:4 79:4 76:12 -:4 77:3 76:3 74:2 72:4 74:4 76:8 71:8 81:3 79:3 77:2 76:4 77:4 79:3 77:3 74:2 71:8 72:3 74:3 76:2 81:8 -:16 74:3 76:3 77:2 81:8 77:3 76:3 74:2 72:8 71:8 74:4 76:4 80:8 -:8' });
song('floor1', { bpm: 108, swing: 0.2, chords: [Dm, Gm, Dm, Bb, Dm, Gm, Eb, [57, 61, 64], Dm, Gm, Bb, C, Dm, Bb, Gm, [57, 61, 64]], bass: 'x...x.x...x.x...', arp: 'tri', leadW: 'tri', drums: ['k..k..s.k.....s.', 'h..hh..hh..hh.h.'],
  lead: '74:6 77:2 76:4 74:4 70:6 74:2 67:8 74:6 77:2 81:4 77:4 82:8 77:8 86:4 84:2 82:2 81:8 82:4 81:2 79:2 74:8 75:4 79:4 82:8 81:12 -:4 74:2 -:2 74:2 77:2 81:8 82:2 -:2 79:2 74:2 70:8 77:4 82:4 86:4 82:4 84:4 79:4 76:8 77:6 76:2 74:8 82:4 81:4 77:8 79:4 77:4 74:4 70:4 73:8 69:8' });
song('floor2', { bpm: 128, chords: [Cm, Cm, Ab, G, Cm, Cm, Fm, G, Ab, Bb, Cm, Cm, Fm, Ab, G, G7], bass: 'x.xx..x.x.xx..x.', arp: 'saw', leadW: 'sqr', arpOct: 0, drums: ['k..kk...k..kk.k.', '....s.......s..s', 'h.hhh.hhh.hhh.hh'],
  lead: '72:4 -:2 72:2 75:4 74:4 72:4 67:4 -:8 80:4 -:2 79:2 75:4 72:4 74:8 71:8 72:4 -:2 72:2 79:4 77:4 75:4 72:4 -:8 77:4 80:4 84:4 80:4 79:12 -:4 84:4 82:4 80:4 75:4 82:4 80:4 77:4 74:4 75:8 79:8 72:8 -:8 77:3 79:3 80:2 84:8 80:3 79:3 75:2 72:8 74:4 79:4 83:8 86:8 83:4 79:4' });
song('boss', { bpm: 148, chords: [Em, Em, C, D, Em, Em, Am, Bm, C, D, Em, G, Am, C, [59, 63, 66], [59, 63, 66]], bass: 'x.x.xx.xx.x.xxx.', arp: 'saw', leadW: 'saw', arpOct: 0, drums: ['k...k.k.k...k.kk', '....s.......s...', 'hhhhhhhhhhhhhhhh'],
  lead: '76:2 76:2 79:2 76:2 83:4 81:4 79:2 79:2 78:2 76:2 74:4 71:4 72:2 76:2 79:4 84:8 81:4 78:4 74:8 76:2 76:2 79:2 76:2 83:4 86:4 88:12 -:4 84:3 81:3 76:2 72:8 74:3 78:3 83:2 78:8 88:4 86:4 84:4 79:4 86:4 84:4 81:4 78:4 79:4 83:4 88:8 86:4 83:4 79:8 84:4 81:4 76:4 72:4 79:4 76:4 72:4 67:4 71:4 75:4 78:8 83:12 -:4' });
const B = [59, 63, 66], A = [57, 61, 64];
song('larder', { bpm: 112, swing: 0.15, chords: [Em, C, G, D, Em, C, Am, B, G, D, Em, C, Am, Em, C, D], bass: 'x.....x.x.....x.', arp: 'sin', leadW: 'tri', drums: ['k.....k.k.......', '....h.......h..h', 'h..h..h.h..h..h.'],
  lead: '76:2 -:2 79:2 -:2 83:4 79:4 84:6 83:2 79:8 74:2 -:2 79:2 -:2 83:4 86:4 81:12 -:4 76:2 -:2 79:2 -:2 83:4 88:4 86:4 84:4 79:8 81:4 84:4 88:4 84:4 83:8 78:8 83:3 86:3 91:2 86:8 81:3 86:3 90:2 86:8 79:3 83:3 88:2 83:8 84:3 83:3 79:2 76:8 76:4 81:4 84:4 83:4 79:8 76:8 79:4 84:4 88:4 84:4 86:8 81:4 78:4' });
song('clockwork', { bpm: 132, chords: [Dm, Dm, Bb, A, Dm, Dm, Gm, A, Bb, C, Dm, F, Gm, Dm, A, A], bass: 'x.x...x.x.x..x..', arp: 'sqr', leadW: 'sqr', drums: ['k.......k.....k.', '....s.......s...', 'h...h...h...h...', '..h...h...h...hh'],
  lead: '74:2 77:2 81:2 77:2 74:2 77:2 81:4 82:2 81:2 77:2 74:2 77:8 74:2 77:2 82:2 77:2 86:4 82:4 81:4 79:2 77:2 76:8 74:2 77:2 81:2 77:2 86:4 84:4 82:2 81:2 77:2 74:2 81:8 79:2 82:2 86:2 82:2 91:4 86:4 85:8 81:8 89:4 86:2 82:2 86:8 88:4 84:2 79:2 84:8 86:4 81:2 77:2 81:8 84:4 81:2 77:2 84:8 82:3 79:3 74:2 79:8 81:3 77:3 74:2 77:8 76:2 79:2 81:2 85:2 88:4 85:4 81:12 -:4' });
fx('boing', [{ w: 'sin', f: 180, to: 760, d: 0.3, vib: 0.18 }, { w: 'tri', f: 360, to: 1200, d: 0.18, v: 0.2 }], 0.6);
fx('bonk', [{ w: 'tri', f: 420, to: 180, d: 0.1 }, { w: 'noise', d: 0.05, lp: 2400, v: 0.4 }], 0.45);
fx('steam', [{ w: 'noise', d: 0.75, lp: 7000, lpTo: 2600, a: 0.03, pow: 0.8 }], 0.4);
fx('stopped', [{ w: 'saw', f: 420, to: 40, d: 0.9, lp: 1800, vib: 0.1 }, ...mel('sqr', [79, 74, 67, 62], 0.16, 0.14, 0.3)], 0.7);
fx('winding', Array.from({ length: 9 }, (_, i): V => ({ w: 'sqr', f: 900 + i * 70, d: 0.035, at: i * 0.16, v: 0.4 })), 0.4);
const Bdim = [62, 65, 68];
song('grotto', { bpm: 116, swing: 0.3, chords: [Em, G, D, Em, Em, G, D, Em, G, D, C, G, Am, Em, D, Em], bass: 'x...x.x.x...x...', arp: 'tri', leadW: 'tri', drums: ['k.......k..k....', '....s.......s..s', 'h..hh..hh..hh..h'],
  lead: '76:4 76:2 76:2 76:4 79:2 83:2 83:4 81:2 79:2 74:8 74:4 74:2 74:2 78:4 81:4 79:4 78:4 76:8 76:4 76:2 76:2 83:4 88:4 86:4 83:2 79:2 83:8 81:2 83:2 81:2 78:2 74:4 78:4 76:12 -:4 83:6 86:2 83:4 79:4 81:6 83:2 81:8 79:6 84:2 79:4 76:4 74:12 -:4 76:2 81:2 84:4 83:4 81:4 83:4 79:4 76:8 78:2 81:2 86:4 81:4 78:4 76:12 -:4' });
song('manor', { bpm: 100, swing: 0.2, chords: [Cm, Ab, Fm, G, Cm, Ab, Bdim, G, Eb, Bb, Ab, Eb, Fm, Cm, G, Cm], bass: 'x.......x...x...', arp: 'sin', leadW: 'tri', arpOct: 24, drums: ['k.........k.....', '........s.......', '..h...h...h..hh.'],
  lead: '72:4 75:4 79:6 -:2 80:4 79:4 75:8 77:4 80:4 84:6 -:2 83:4 79:4 74:8 84:2 -:2 83:2 -:2 84:4 79:4 80:2 -:2 79:2 -:2 80:4 75:4 77:4 74:4 80:4 77:4 79:12 -:4 82:6 79:2 75:8 77:6 74:2 70:8 75:4 72:4 80:4 79:4 79:12 -:4 80:4 77:4 72:4 77:4 79:4 75:4 72:8 71:4 74:4 79:4 83:4 84:12 -:4' });
fx('bell', [0, 0.28].flatMap((at): V[] => [{ w: 'sin', f: 1180, d: 0.9, at, v: 0.5 }, { w: 'sin', f: 1180 * 2.76, d: 0.35, at, v: 0.25 }, { w: 'tri', f: 590, d: 0.7, at, v: 0.2 }]), 0.55);
fx('tide', [{ w: 'noise', d: 1.7, lp: 400, lpTo: 2600, a: 0.35, pow: 1.1 }, { w: 'sin', f: 70, to: 45, d: 1.2, v: 0.5, a: 0.2 }], 0.7);
fx('splash', [{ w: 'noise', d: 0.3, lp: 4200, lpTo: 700, a: 0.01 }, { w: 'sin', f: 300, to: 110, d: 0.14, v: 0.5 }], 0.45);
fx('warp', [{ w: 'sin', f: 500, to: 1700, d: 0.24, vib: 0.05 }, { w: 'tri', f: 1700, to: 800, d: 0.22, at: 0.08, v: 0.3 }], 0.4);
fx('strum', [{ w: 'saw', f: 392, d: 0.2, lp: 2600, v: 0.5 }, { w: 'tri', f: 587, d: 0.24, at: 0.012, v: 0.4 }], 0.35);
fx('chord', [52, 59, 64, 68, 71, 76].flatMap((m, i): V[] => [{ w: 'saw', f: N(m), d: 0.9, at: i * 0.014, lp: 3200, lpTo: 900, v: 0.3 }]), 0.7);
fx('pinch', [{ w: 'tri', f: 1500, to: 500, d: 0.06 }, { w: 'noise', d: 0.05, lp: 5000 }, { w: 'tri', f: 1700, to: 600, d: 0.08, at: 0.08 }], 0.55);
fx('glass', mel('sin', [96, 99, 103], 0.03, 0.22, 0.35), 0.35);
console.log('audio written');
