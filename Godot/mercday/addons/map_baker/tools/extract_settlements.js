'use strict';
//node addons/map_baker/tools/extract_settlements.js <handoff dir>
//Writes settlement-sites.json, settlement_oracle.json and buildings.json (stage 4 contract C1).
const fs = require('fs'), path = require('path'), vm = require('vm'), zlib = require('zlib');
const HD = process.argv[2];
if (!HD) { console.error('usage: node extract_settlements.js <handoff dir>'); process.exit(1); }
const ROOT = path.resolve(__dirname, '..', '..', '..'), REF = path.join(HD, 'reference_html');
const SRC = f => path.join(ROOT, 'Art/Map/Source', f), BAKED = f => path.join(ROOT, 'Resources/Map/Baked', f);
const FIX = f => path.join(ROOT, 'Scripts/Tests/Map/Fixtures', f);
const fail = msg => { console.error('FAIL ' + msg); process.exit(1); };
const readRef = f => fs.readFileSync(path.join(REF, f), 'utf8').replace(/\r\n/g, '\n');
const json = f => JSON.parse(fs.readFileSync(f, 'utf8'));
const errors = [], note = (w, e) => errors.push(w + ': ' + String((e && e.message) || e));
const M = 4294967296, K = 1.4, RW = 2848, RH = 1480, N = RW * RH, IW = 5696, IH = 2960;

const once = (t, needle) => {
	const i = t.indexOf(needle);
	if (i < 0 || t.indexOf(needle, i + 1) >= 0) fail('patch needs exactly one match of ' + needle);
};
const patch = (t, from, to) => { once(t, from); return t.replace(from, () => to); };
const create = (w, h) => {
	const c = { width: w, height: h, pixels: null };
	c.getContext = () => ({
		createImageData: (W, H) => ({ width: W, height: H, data: new Uint8ClampedArray(W * H * 4) }),
		putImageData: img => { c.pixels = img.data; }, drawImage: () => {} });
	return c;
};
const TRAP = '(() => { const m = {}; for (const k of Object.getOwnPropertyNames(Math)) m[k] = Math[k];' +
	' m.random = () => { throw new Error("Math.random called"); }; globalThis.Math = m; })();';
const STUBS = 'globalThis.window = globalThis; globalThis.document = { createElement: () => __create(1, 1) };';
const context = () => {
	const c = vm.createContext({ __create: create, performance: { now: () => Date.now() } });
	vm.runInContext(TRAP, c); vm.runInContext(STUBS, c); return c;
};

//MS text patches: gen/dir tags per placement pass, plaza and core rects, kept roads, growth used
const G_DEF = "let __gen = 'lot', __dir = '', PLZ = [], CORER = []; const G = (g, d, f) => { __gen = g; __dir = d;" +
	" try { return f(); } finally { __gen = 'lot'; __dir = ''; } }; let cur = null; const roadCell";
const CORE_M = 'mark(x0 + 2 * K, z0 + 2 * K, x0 + fw - 2 * K, z0 + fd - 2 * K, null, PLAZA)';
const PLZ_M = 'mark(x - pl, z - pl, x + pl + 2, z + pl + 2, 2, PLAZA)';
const SFIT = 'return { kit, x0, z0, fw, fd, door: hor ? [x0 + fw / 2, ';
const PATCHES = [
	['let cur = null; const roadCell', G_DEF],
	["add(k, 'walled_core', x0, z0)", "G('core', '', () => add(k, 'walled_core', x0, z0))"],
	[CORE_M, '(CORER.push(x0 + 2 * K, z0 + 2 * K, fw - 4 * K, fd - 4 * K), ' + CORE_M + ')'],
	[PLZ_M, '(PLZ.push([x - pl, z - pl, 2 * pl + 2, 2 * pl + 2]), ' + PLZ_M + ')'],
	["add(sp.kit, 'station', sp.x0, sp.z0)",
		"G('station', String(sp.side || '').toLowerCase(), () => add(sp.kit, 'station', sp.x0, sp.z0))"],
	[SFIT + "side === 'S'", 'return { side, kit, x0, z0, fw, fd, door: hor ? [x0 + fw / 2, side === \'S\''],
	[SFIT + 'SPx.side', 'return { side: SPx.side, kit, x0, z0, fw, fd, door: hor ? [x0 + fw / 2, SPx.side'],
	['add(kit, id, x0, z0); out[out.length - 1].dock = dir;',
		"G('dock', String(dir).toLowerCase(), () => add(kit, id, x0, z0)); out[out.length - 1].dock = dir;"],
	['add(bk, bid, bx, bz)', "G('back', '', () => add(bk, bid, bx, bz))"],
	['add(kit, kd.id, x0, z0)', "G('pack', '', () => add(kit, kd.id, x0, z0))"],
	['roads.filter(rd => rd.used >= 0).forEach(rd => lots(rd, true));',
		"G('infill', '', () => roads.filter(rd => rd.used >= 0).forEach(rd => lots(rd, true)));"],
	['for (let k = 0; k < 3; k++) roads.forEach(rd => lots(rd, false, true, k > 0));',
		"G('gap', '', () => { for (let k = 0; k < 3; k++) roads.forEach(rd => lots(rd, false, true, k > 0)); });"],
	['kit: st.gates, settlement: site.id,', "kit: st.gates, gen: 'gate', dir: ns ? 'x' : 'z', w: fw, d: fd, settlement: site.id,"],
	['plot: { px: fw / 2, pb: fd } }); };', "plot: { px: fw / 2, pb: fd }, gen: __gen, dir: __dir, w: fw, d: fd }); };"],
	["MK('gates'); out.cx = ox; out.cz = oz;",
		"MK('gates'); out.cx = ox; out.cz = oz; out.roads = roads; out.plz = PLZ; out.corer = CORER; out.grow = grow;"]];
let MS_T = readRef('map-settlements.js');
for (const [from, to] of PATCHES) MS_T = patch(MS_T, from, to);
const c = context();
vm.runInContext(readRef('map-elements.js'), c, { filename: 'map-elements.js' });
vm.runInContext(MS_T, c, { filename: 'map-settlements.js' });
const ME = c.MercElements.make(create), MS = c.MercSettlements;
const STN_SIDE = vm.runInContext('(' + /const STN_SIDE = (\{[^{}]*\{[^{}]*\}[^{}]*\})/.exec(MS_T)[1] + ')', context());

const hstr = s => {
	let h = 2166136261;
	for (const ch of String(s)) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
	return h >>> 0;
};
const mul = seed => {
	let a = seed;
	return () => {
		a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / M;
	};
};
const ev = v => (Math.round(v) >> 1) << 1, snake = s => s.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
const toJson = o => JSON.stringify(o, null, 1)
	.replace(/[^\x00-\x7f]/g, ch => '\\u' + ch.charCodeAt(0).toString(16).padStart(4, '0')) + '\n';
const sortKeys = v => Array.isArray(v) ? v.map(sortKeys) : v && typeof v === 'object' ?
	Object.fromEntries(Object.keys(v).sort().map(k => [k, sortKeys(v[k])])) : v;
const write = (f, o) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, toJson(o)); };

//minimal PNG decoder: 8 bit RGBA, no interlace
const png = f => {
	const b = fs.readFileSync(f), idat = []; let o = 8, W = 0, H = 0;
	while (o < b.length) {
		const n = b.readUInt32BE(o), t = b.toString('latin1', o + 4, o + 8);
		if (t === 'IHDR') {
			W = b.readUInt32BE(o + 8); H = b.readUInt32BE(o + 12);
			if (b[o + 16] !== 8 || b[o + 17] !== 6 || b[o + 20]) fail('png ' + f);
		}
		if (t === 'IDAT') idat.push(b.subarray(o + 8, o + 8 + n));
		o += 12 + n;
	}
	const raw = zlib.inflateSync(Buffer.concat(idat)), st = W * 4, out = Buffer.alloc(st * H);
	for (let y = 0; y < H; y++) {
		const ft = raw[y * (st + 1)], s = y * (st + 1) + 1, d = y * st;
		for (let i = 0; i < st; i++) {
			const x = raw[s + i], a = i >= 4 ? out[d + i - 4] : 0, up = y ? out[d - st + i] : 0;
			const cc = i >= 4 && y ? out[d - st + i - 4] : 0; let v = x;
			if (ft === 1) v = x + a; else if (ft === 2) v = x + up; else if (ft === 3) v = x + ((a + up) >> 1);
			else if (ft === 4) {
				const p = a + up - cc, pa = Math.abs(p - a), pb = Math.abs(p - up), pc = Math.abs(p - cc);
				v = x + (pa <= pb && pa <= pc ? a : pb <= pc ? up : cc);
			}
			out[d + i] = v & 255;
		}
	}
	return { W, H, data: out };
};
const decodeIds = (img, list) => {
	const map = new Map(list.map(e => [parseInt(e.color.slice(1), 16), e.id])), d = img.data, id = new Uint8Array(img.W * img.H);
	for (let i = 0, k = 0; i < id.length; i++, k += 4)
		if (d[k + 3] >= 128) id[i] = map.get((d[k] << 16) | (d[k + 1] << 8) | d[k + 2]) || 0;
	return id;
};

//labels: key index = region labels + nation labels + point index (MC:121-138)
const nj = json(SRC('map-nations.json')), gj = json(SRC('map-region.json')), lj = json(SRC('map-label-points.json'));
const nat = decodeIds(png(SRC('map-nations.png')), nj.nations), reg = decodeIds(png(SRC('map-region.png')), gj.regions);
const seen = a => { const s = new Set(); for (let i = 0; i < a.length; i++) s.add(a[i]); return s; };
const sReg = seen(reg), sNat = seen(nat);
const nL = gj.regions.filter(r => sReg.has(r.id)).length + nj.nations.filter(n => sNat.has(n.id)).length;
const natName = {}; nj.nations.forEach(n => { natName[n.id] = n.name; });
const nearNat = p => {
	for (let r = 1; r <= 48; r++) for (let dz = -r; dz <= r; dz++)
		for (let dx = -r; dx <= r; dx += (Math.abs(dz) === r ? 1 : 2 * r)) {
			const x = p.x + dx, z = p.y + dz;
			if (x >= 0 && z >= 0 && x < IW && z < IH && nat[z * IW + x]) return natName[nat[z * IW + x]];
		}
	return null;
};
const POI_NAME = { capital: 'Capital', city: 'City', poi: 'Point of Interest' }, cnt = {}, labs = [];
lj.points.forEach((p, k) => {
	cnt[p.type] = (cnt[p.type] || 0) + 1; if (p.type === 'water') return;
	let na = nat[p.y * IW + p.x] ? natName[nat[p.y * IW + p.x]] : nearNat(p);
	if (p.nation) { const f = nj.nations.find(n => n.name.includes(p.nation)); if (f) na = f.name; }
	labs.push({ key: 'p' + (nL + k), type: p.volcano ? 'volcano' : p.type, nation: na, ix: p.x, iz: p.y,
		name: p.name || (POI_NAME[p.type] || p.type) + ' ' + cnt[p.type] });
});

//sites in generation order (authored, auto in label order, isles); D8 ids beside the JS seed ids
const authored = json(SRC('map-elements.json')).elements.filter(e => e.type === 'settlement');
const sites = authored.map(e => ({ ...e, d8: e.id })), have = new Set(sites.map(s => s.name));
for (const l of labs) {
	if ((l.type !== 'city' && l.type !== 'capital') || !MS.NATION_STYLE[l.nation] || have.has(l.name)) continue;
	have.add(l.name);
	sites.push({ id: 'set_' + l.key, d8: 'set_' + snake(l.name), type: 'settlement', kind: l.type,
		style: MS.NATION_STYLE[l.nation], name: l.name, x: l.ix, y: l.iz, nation: l.nation });
}
for (const [nm, pp] of Object.entries(MS.ISLE_SITES)) {
	const par = sites.find(s => s.name === nm); if (!par) continue;
	pp.forEach((p, k) => sites.push({ id: par.id + '_isle' + k, d8: par.d8 + '_isle' + k, type: 'settlement', kind: 'city',
		style: par.style, name: nm, x: p[0], y: p[1], sub: true }));
}

//grid from the baked images (MC:532-545); lvl = block_level code + 4 so lvlMin matches the JS value 8
const img = n => {
	const b = fs.readFileSync(BAKED(n + '.res')), k = Buffer.alloc(4); k.writeUInt32LE(N);
	const j = b.indexOf(k, b.indexOf('data\0'));
	if (j < 0 || b.length < j + 4 + N) fail('image ' + n);
	return b.subarray(j + 4, j + 4 + N);
};
const lev = img('block_level'), riv = img('river_mask'), rail = img('rail_mask');
const J = (x, z) => Math.min(RH - 1, Math.max(0, z >> 1)) * RW + Math.min(RW - 1, Math.max(0, x >> 1));
const grid = { RW, RH, lvlMin: 8, dry0: new Uint8Array(N), wet: new Uint8Array(N), dry: new Uint8Array(N),
	nat: new Uint8Array(N), lvl: new Int16Array(N), occ: new Uint8Array(N), paint: new Uint8Array(N), cols: [null],
	railHard: new Uint8Array(N), near13: new Uint8Array(N), trackPts: [], stations: [] };
const gap = new Uint8Array(N), railJ = json(BAKED('rail_aligned.json')), rs = json(SRC('map-paths-railroad.json'));
for (const l of railJ) {
	const P = l.pts, n = P.length / 2;
	for (let i = 0; i < n; i++) {
		const a = Math.max(0, i - 2), b = Math.min(n - 1, i + 2), dx = P[2 * b] - P[2 * a], dz = P[2 * b + 1] - P[2 * a + 1];
		const len = Math.hypot(dx, dz) || 1;
		grid.trackPts.push([P[2 * i], P[2 * i + 1], dx / len, dz / len]);
		for (let oz = -8; oz <= 8; oz += 2) for (let ox = -8; ox <= 8; ox += 2)
			gap[J(Math.round(P[2 * i] + ox), Math.round(P[2 * i + 1] + oz))] = 1;
	}
}
grid.stations = rs.stations.map(s => ({ name: s.name, x: s.x, z: s.y }));
for (let j = 0; j < N; j++) {
	const code = lev[j], r = riv[j] > 0, x = j % RW, z = (j / RW) | 0;
	grid.dry0[j] = code >= 3 && !r ? 1 : 0; grid.wet[j] = code <= 1 && !r ? 1 : 0;
	grid.dry[j] = grid.dry0[j] && !gap[j] ? 1 : 0; grid.lvl[j] = code + 4;
	grid.nat[j] = nat[Math.min(IH - 1, 2 * z + 1) * IW + Math.min(IW - 1, 2 * x + 1)];
	grid.railHard[j] = rail[j] === 2 ? 1 : 0; grid.near13[j] = rail[j] >= 1 ? 1 : 0;
}
const rgb = h => { const v = parseInt(h.slice(1), 16); return [(v >> 16) & 255, (v >> 8) & 255, v & 255]; }, codes = {};
grid.code = (style, k) => {
	const key = style + '|' + k;
	if (!codes[key]) { codes[key] = grid.cols.length; grid.cols.push((ME.PALS[style] || ME.PALS.buern)[k].map(rgb)); }
	return codes[key];
};
for (const Mo of ME.MOUNDS) {
	const [mx, mz] = Mo.c, Rr = Mo.r, ring = Mo.raise * Mo.step, lv0 = [];
	for (let z = (mz - Rr) >> 1; z <= (mz + Rr) >> 1; z++) for (let x = (mx - Rr) >> 1; x <= (mx + Rr) >> 1; x++) {
		const j = z * RW + x;
		if (lev[j] >= 3 && Math.hypot(x * 2 + 1 - mx, z * 2 + 1 - mz) <= Rr) lv0.push(grid.lvl[j]);
	}
	if (!lv0.length) continue;
	lv0.sort((p, q) => p - q);
	const base = lv0[lv0.length >> 1], top = base + Mo.raise, cut = Mo.cutDeg * Math.PI / 180;
	for (let z = (mz - Rr - ring) >> 1; z <= (mz + Rr + ring) >> 1; z++)
		for (let x = (mx - Rr - ring) >> 1; x <= (mx + Rr + ring + Mo.cw) >> 1; x++) {
			if (x < 0 || z < 0 || x >= RW || z >= RH) continue;
			const j = z * RW + x; if (!grid.dry0[j]) continue;
			const dx = x * 2 + 1 - mx, dz = z * 2 + 1 - mz, r = Math.hypot(dx, dz), a = Math.abs(Math.atan2(dz, dx)); let L = null;
			if (r <= Rr) L = top; else if (a <= cut && r <= Rr + Mo.cw) L = base - 1;
			else if (r <= Rr + ring) L = Math.max(grid.lvl[j], top - Math.ceil((r - Rr) / Mo.step));
			if (L != null) grid.lvl[j] = Math.max(8, L);
		}
}

//pre-placement in MC order: temples, landmarks, mound bridges, castles; neighbour points are the pre-move label points
const pts = sites.map(s => [s.x, s.y, s.name, 1])
	.concat(labs.filter(l => l.type !== 'city' && l.type !== 'capital').map(l => [l.ix, l.iz, l.name, 0]));
const temples = [], landmarks = [];
const tpl = (id, kit, name, x, z, w, d, nf, sx, sz) => ({ id, kit, name, x: Math.round(x), z: Math.round(z), w: ev(w), d: ev(d),
	nf, sx, sz, fw: w, fd: d });
const occRect = (x0, z0, x1, z1, pad) => {
	for (let zz = Math.floor(z0 / 2) - pad; zz <= Math.ceil(z1 / 2) - 1 + pad; zz++)
		for (let xx = Math.floor(x0 / 2) - pad; xx <= Math.ceil(x1 / 2) - 1 + pad; xx++)
			if (xx >= 0 && zz >= 0 && xx < RW && zz < RH) grid.occ[zz * RW + xx] = grid.occ[zz * RW + xx] || 1;
};
for (const l of labs) {
	const kid = ME.TEMPLES[l.name]; if (!kid) continue;
	const e = MS.landmark({ x: l.ix, y: l.iz, name: l.name }, grid, ME, K, kid, 'tpl_' + l.key);
	if (!e) continue;
	temples.push(tpl(e.id, kid, l.name, e.x, e.y, e.plot.px * 2, e.plot.pb, false, l.ix, l.iz));
	l.ix = Math.round(e.x); l.iz = Math.round(e.y - e.plot.pb * 0.4);
}
ME.LANDMARKS.forEach(([kid, x, z, nm, exact], i) => {
	let e = null;
	if (exact) {
		const k0 = ME.kit(kid, 'buern', () => 0.4), fw = k0.W * 2 * K, fd = k0.D * 2 * K, x0 = x - fw / 2, z0 = z - fd / 2;
		occRect(x0, z0, x0 + fw, z0 + fd, 0);
		for (let dz = -3; dz <= 3; dz++) for (let dx = -3; dx <= 3; dx++) {
			const j = J(x + dx * 2, z + 7 + dz * 2); if (!grid.occ[j]) grid.occ[j] = 3;
		}
		e = { id: 'lm_' + i, x, y: z0 + fd, plot: { px: fw / 2, pb: fd } };
	} else e = MS.landmark({ x, y: z, name: nm }, grid, ME, K, kid, 'lm_' + i);
	if (e) landmarks.push(tpl(e.id, kid, nm, e.x, e.y, e.plot.px * 2, e.plot.pb, !!exact, x, z));
});
for (const Mo of ME.MOUNDS) {
	const len = (Mo.cw + 6) / K, k = ME.kit(Mo.bridge, 'buern', () => 0.5, { len, h: 6 * 10.5 / 255 * 160 / 1.6 });
	const fw = k.W * K, fd = k.D * K, x0 = Mo.c[0] + Mo.r - 3, z0 = Mo.c[1] - fd / 2;
	occRect(x0, z0, x0 + fw, z0 + fd, 1);
}
ME.CASTLES.forEach(([kid, x, z, nm], i) => { MS.landmark({ x, y: z, name: nm }, grid, ME, K, kid, 'cst_' + i); });

//generate every site on the shared grid
const results = [], t0 = Date.now(); let isles = 0, total = 0;
for (const s of sites) {
	s.nbrs = pts.filter(p => p[2] !== s.name && Math.hypot(p[0] - s.x, p[1] - s.y) > 4);
	let out = null;
	try { out = MS.generate(s, grid, ME, K); } catch (e) { note('generate ' + s.id, e); }
	if (s.sub) isles++;
	if (!out) continue;
	total += out.length;
	const ovg = ((MS.SITE[s.name] || {}).grow || 1);
	const dg = a => Math.abs(MS.GROW[a] * ovg - out.grow);
	const attempt = [0, 1, 2].reduce((b, a) => dg(a) < dg(b) ? a : b, 0);
	results.push({ s, out, attempt });
}
console.error('info generated ' + results.length + ' sites, ' + total + ' buildings, ' + (Date.now() - t0) + ' ms');

//kit oracle
const R4 = () => 0.4, DECK = 10.5 / 255 * 160 / 1.6;
const partOut = p => {
	const q = {};
	for (const [k, v] of Object.entries(p)) q[k] = k === 'tex' && v ?
		(typeof v.id === 'string' ? v.id : Object.fromEntries(Object.entries(v).map(([f, t]) => [f, t ? t.id : null]))) : v;
	return q;
};
const PRE = { kt_: 'kathaya', al_: 'aldurstein', zk_: 'zukei', su_: 'suorr', ml_: 'miliim', ae_: 'aerdis', co_: 'copari' };
const mk = (id, style) => {
	style = style || PRE[id.slice(0, 3)] || 'buern'; let m;
	if ((m = /^(.*)@(\w+)$/.exec(id))) return mk(m[1], m[2]);
	if (/^walled_core_/.test(id)) return ME.core(id.slice(12), R4);
	if ((m = /^zk_torii_([xz])$/.exec(id))) return ME.kit('zk_torii', style, R4, { along: m[1] });
	if (id === 'zk_torii') return ME.kit('zk_torii', style, R4, { along: 'x' });
	if ((m = /^station_([snew])$/.exec(id))) return ME.kit('station', style, null, { side: m[1].toUpperCase() });
	if ((m = /^(dock|harbor|shipyard)_([snew])(?:_h(\d))?$/.exec(id))) {
		const k = ME.kit(m[1], style, R4, { dir: m[2].toUpperCase(), style }), n = +m[3];
		return m[3] ? { ...k, deck: n, parts: k.parts.map(p => p.toDeck ? { ...p, h: (p.h || 0) + n * DECK } : p) } : k;
	}
	return ME.kit(id, style, R4);
};
const L = s => s.split(' ');
const BUERN = L('hut stall dar riad tower_house domed hammam merchant caravanserai minaret kremlin_tower stepped_kasbah ' +
	'l_house round_tower cathedral shatyor windcatcher');
const A = L('kt_shack kt_adobe kt_falsefront kt_saloon kt_mission kt_watertower kt_hacienda al_stuga al_longhouse al_stave ' +
	'al_ottoman al_mosque al_block al_warehouse zk_minka zk_machiya zk_shop zk_temple zk_pagoda zk_castle zk_yagura zk_torii_x ' +
	'zk_torii_z su_cottage su_terrace su_casa su_factory su_gasholder su_cathedral su_clocktower su_bastion');
const B = L('ml_rondavel ml_granary ml_compound ml_mudhouse ml_market ml_mosque ml_palace ml_tower ae_cottage ae_longcottage ' +
	'ae_pub ae_terrace ae_chapel ae_roundtower ae_wizard ae_keep co_shack co_tenement co_mansard co_victorian co_warehouse ' +
	'co_bauhaus co_colonial');
const STYLES = Object.keys(ME.PALS), CORE = STYLES.map(s => 'walled_core_' + s);
const FORT = L('al_castle vb_citadel su_castle co_fort ml_citadel ml_bridge'), DIRS = ['s', 'n', 'e', 'w'];
const CIV = ['dock', 'harbor', 'shipyard']
	.flatMap(k => DIRS.flatMap(d => [0, 1, 2, 3].map(n => k + '_' + d + (n ? '_h' + n : ''))));
const ids = new Set([...BUERN, ...A, ...B, ...CORE, ...FORT, ...DIRS.map(d => 'station_' + d), ...CIV]);
const SR = json(SRC('settlement-rules.json')), extra = [];
const styleIds = S => [...Object.keys(S.kits || {}), ...(S.small || []), ...(S.landmarks || []), ...(S.gates ? [S.gates] : [])];
for (const st of Object.values(SR.STYLES))
	for (const id of styleIds(st)) if (!ids.has(id) && !extra.includes(id)) extra.push(id);
const row = (id, style) => {
	const k = mk(id, style), P = k.parts.map(partOut), o = { W: k.W, D: k.D, parts: P.length, first3: P.slice(0, 3) };
	if (k.deck) { o.deck = k.deck; o.deck_h = (P.find(p => p.toDeck) || {}).h; }
	return [o, JSON.stringify(P)];
};
const kitsOut = {}, base = {};
const put = (id, style, force) => {
	try {
		const [o, sig] = row(id, style);
		if (!style) base[id] = sig;
		if (style && !force && base[id] === sig) return;
		kitsOut[id + (style ? '@' + style : '')] = o;
	} catch (e) { note('kit ' + id + '@' + style, e); }
};
for (const id of [...ids, ...extra]) if (id !== 'zk_torii') put(id); //code ids are zk_torii_x / zk_torii_z
for (const id of BUERN) for (const st of ['vaernebo', 'rossade']) put(id, st, true);
for (const id of [...CIV, ...DIRS.map(d => 'station_' + d)]) for (const st of STYLES) if (st !== 'buern') put(id, st, false);
const sortObj = o => Object.fromEntries(Object.keys(o).sort().map(k => [k, o[k]]));
write(FIX('buildings.json'), { version: 1, call: { r: 0.4 }, kits: sortObj(kitsOut) });

//settlement-sites.json
const kitsW = {}, kitsStyle = {}, core = {}, pals = {};
const siteIds = Object.values(MS.SITE).flatMap(o => [...Object.keys(o.addKits || {}), ...(o.addSmall || [])]);
for (const id of new Set([...ids, ...extra, ...siteIds])) {
	try { const k = mk(id); kitsW[id] = { W: k.W, D: k.D }; } catch (e) { note('W/D ' + id, e); }
}
for (const st of STYLES) {
	kitsStyle[st] = {};
	for (const id of new Set(styleIds(SR.STYLES[st] || {}))) {
		try { const k = mk(id, st); kitsStyle[st][id] = { W: k.W, D: k.D }; } catch (e) { note('style kit ' + id, e); }
	}
	const k = ME.core(st, R4);
	core[st] = { W: k.W, D: k.D, gate_x: k.gate }; pals[st] = { street: ME.PALS[st].street[0], plaza: ME.PALS[st].plaza[0] };
}
//addKits order survives sortKeys as addKitsOrder (weighted picks walk the kits in insertion order)
const siteOut = Object.fromEntries(Object.entries(MS.SITE).map(([k, v]) =>
	[k, v && v.addKits ? { ...v, addKitsOrder: Object.keys(v.addKits) } : v]));
write(SRC('settlement-sites.json'), sortKeys({ version: 1, site: siteOut, isle_sites: MS.ISLE_SITES, stn_side: STN_SIDE,
	castles: ME.CASTLES.map(([kit, x, z, name]) => ({ id: kit, name, x, z })),
	mounds: ME.MOUNDS.map(m => ({ name: m.name, x: m.c[0], z: m.c[1], r: m.r, raise: m.raise, step: m.step,
		cut_deg: m.cutDeg, cw: m.cw, bridge: m.bridge })),
	temples, landmarks, kits: kitsW, kits_style: kitsStyle, core, pals }));

//settlement_oracle.json
const bld = e => ({ kit: e.kit, x: Math.round(e.x), z: Math.round(e.y), w: ev(e.w), d: ev(e.d), px: Math.round(e.plot.px),
	pb: Math.round(e.plot.pb), low: !!e.low, nf: false, dir: e.dir || '', gen: e.gen || 'lot', variant: 0 });
const capHits = out => {
	const n = {};
	for (const e of out) n[e.kit] = (n[e.kit] || 0) + 1;
	const hit = ([k, v]) => k !== 'walled_core' && MS.RULES[k] && MS.RULES[k].max && v >= MS.RULES[k].max;
	return Object.entries(n).filter(hit).length;
};
const best = f => results.filter(r => !r.s.sub && r.out.length >= 3 && f(r))
	.sort((p, q) => capHits(p.out) - capHits(q.out) || q.out.length - p.out.length)[0];
const picks = [], seenP = new Set();
const cap = best(r => r.s.kind === 'capital');
const dk = best(r => r.s.kind === 'city' && r.out.some(e => e.dock));
const st = best(r => r !== cap && r !== dk && r.out.some(e => e.gen === 'station'));
for (const r of [cap, dk, st]) {
	if (r && !seenP.has(r)) { seenP.add(r); picks.push(r); } else note('pick', 'missing layout kind');
}
const pin = r => {
	const f = hstr(r.s.id), seed = (f + Math.round(r.out.grow * 7919)) >>> 0, g = mul(seed);
	const first8 = Array.from({ length: 8 }, () => Math.round(g() * M));
	return { id: r.s.d8, seed_id: r.s.id, grow: r.out.grow, fnv1a: f, seed, first8 };
};
const pinned = [...picks, ...results.filter(r => !picks.includes(r))].slice(0, 6);
write(FIX('settlement_oracle.json'), { version: 1, rng: pinned.map(pin), order: sites.slice(0, 10).map(s => s.d8),
	count: sites.filter(s => !s.sub).length,
	layouts: picks.map(r => ({ id: r.s.d8, attempt: r.attempt, buildings: r.out.length, kits: r.out.slice(0, 12).map(e => e.kit),
		streets: r.out.roads.filter(q => q.keep >= 0).length, first_bld: bld(r.out[0]) })) });

const nMain = sites.filter(s => !s.sub).length, cy = sites.filter(s => /Cyfrolaef/.test(s.nation || '')).length;
console.error('info caps ' + picks.map(r => r.s.d8 + ':' + capHits(r.out) + ':' + r.out.length).join(' '));
console.error('info picks ' + picks.map(r => r.s.d8).join(',') + ' extra_ids ' + extra.join(',') + ' cyfrolaef ' + cy);
for (const e of errors) console.error('error ' + e);
console.log('sites ' + nMain + ' isles ' + isles + ' castles ' + ME.CASTLES.length + ' mounds ' + ME.MOUNDS.length +
	' temples ' + temples.length + ' landmarks ' + landmarks.length + ' kits ' + Object.keys(kitsOut).length +
	' errors ' + errors.length);
process.exit(errors.length ? 1 : 0);
