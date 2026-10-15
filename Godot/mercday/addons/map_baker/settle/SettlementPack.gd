@tool
class_name SettlementPack
extends RefCounted

const CORN: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
const DEF_RULE: Dictionary = {"inner": 1.0, "outer": 1.0, "front": "any"}

#MS:295-315 pack fill: free own-land lattice cells near a kept street, kits largest first, the cell as any corner.
static func pack(g: SettlementGrid, site: Dictionary, field: Dictionary, _streets: Array[Dictionary],
		counts: Dictionary, sr: Dictionary, ss: Dictionary, r: MapRng) -> Array[Dictionary]:
	var out: Array[Dictionary] = []; var pk: Variant = SettlementStation.overrides(site).get("pack", true)
	SettlementLots.ensure(g, site, field, sr, ss, r); var s: Dictionary = SettlementLots.state
	if (pk is bool and not bool(pk)) or int(s["nat"]) == 0: return out
	var cnt: Dictionary = s["counts"]
	for k: Variant in counts: cnt[k] = maxi(int(cnt.get(k, 0)), int(counts[k]))
	var kits: Dictionary = (s["st"] as Dictionary).get("kits", {}); var kd: Array[Dictionary] = []
	for k: Variant in kits.keys() + Array((s["st"] as Dictionary).get("small", [])):
		if float(kits.get(k, 0)) > 0.0 and not kd.any(func(e: Dictionary) -> bool: return e["id"] == String(k)):
			var wd: Vector2 = Vector2(SettlementLots.kit_wd(ss, String(k), s["style"])) * SettlementLots.K
			#MS:296 KD max is RU(kit object).max, always undefined, so pack never caps a kit.
			kd.append({"id": String(k), "wd": wd, "max": 0, "i": kd.size(), "v": SettlementGenerator.kit_variant(r, String(k))})
	if kd.is_empty(): return out
	kd.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aa: float = (a["wd"] as Vector2).x * (a["wd"] as Vector2).y
		var ba: float = (b["wd"] as Vector2).x * (b["wd"] as Vector2).y
		return aa > ba or (aa == ba and int(a["i"]) < int(b["i"])))
	var o: Vector2 = Vector2(s["ox"], s["oz"]); var rr: float = float((s["tier"] as Dictionary).get("radius", 46)) * 1.6
	var mn: Vector2 = Vector2(1e9, 1e9); var side: float = 0.0
	for e: Dictionary in kd:
		mn = Vector2(minf(mn.x, (e["wd"] as Vector2).x), minf(mn.y, (e["wd"] as Vector2).y))
		side = maxf(side, maxf((e["wd"] as Vector2).x, (e["wd"] as Vector2).y))
	var w0: Vector2i = Vector2i(maxi(0, (SettlementStation.ev(o.x - rr) >> 1) - 2),
		maxi(0, (SettlementStation.ev(o.y - rr) >> 1) - 2))
	var w1: Vector2i = Vector2i(mini(SettlementGrid.RW - 1, (int(o.x + rr) >> 1) + 2),
		mini(SettlementGrid.RH - 1, (int(o.y + rr) >> 1) + 2))
	var sdist: PackedByteArray = _street_dist(g, w0, w1); var ww: int = w1.x - w0.x + 1
	for pass_i: int in 3:
		var ns: int = 2 if pass_i < 2 else 5
		for z: int in range(SettlementStation.ev(o.y - rr), int(floor(o.y + rr)) + 1, 2):
			for x: int in range(SettlementStation.ev(o.x - rr), int(floor(o.x + rr)) + 1, 2):
				var c: Vector2i = Vector2i((x >> 1) - w0.x, (z >> 1) - w0.y)
				if c.x < 0 or c.y < 0 or c.x >= ww or c.y > w1.y - w0.y: continue
				if sdist[c.y * ww + c.x] > ns + ceili(side / 2.0) + 2: continue
				var j: int = g.idx(x, z)
				if Vector2(x, z).distance_to(o) <= SettlementLots.reach(x, z) * 1.1 and SettlementLots.land(g, j) \
						and g.occ[j] == 0:
					_cell(g, out, Vector2i(x, z), kd, mn, ns, int(s["lv"]) + 1, [cnt, counts], r)
	return out

static func rule(sr: Dictionary, k: String) -> Dictionary:
	return (sr.get("RULES", {}) as Dictionary).get(k, DEF_RULE)

#STYLES[style] with SITE addKits, addSmall and noKits applied (MS:153); small defaults to SMALL.
static func style_of(sr: Dictionary, site: Dictionary) -> Dictionary:
	var all: Dictionary = sr.get("STYLES", {})
	var s0: Dictionary = (all.get(String(site.get("style", "")), all.get("buern", {})) as Dictionary).duplicate(true)
	var ov: Dictionary = SettlementStation.overrides(site)
	s0["small"] = s0.get("small", sr.get("SMALL", [])) + (ov.get("addSmall", []) if ov.has("addKits") else [])
	var add: Dictionary = ov.get("addKits", {})
	for k: Variant in ov.get("addKitsOrder", add.keys()):
		(s0.get("kits", {}) as Dictionary)[k] = add[k]
	for k: Variant in ov.get("noKits", []):
		(s0.get("kits", {}) as Dictionary).erase(k); (s0.get("landmarks", []) as Array).erase(k)
	return s0

static func _cell(g: SettlementGrid, out: Array[Dictionary], p: Vector2i, kd: Array[Dictionary], mn: Vector2, ns: int,
		lv: int, cnts: Array[Dictionary], r: MapRng) -> void:
	var ok: Array[bool] = []
	for c: Vector2i in CORN:
		var x0: float = SettlementStation.ev(p.x - c.x * (mn.x - 2.0))
		var z0: float = SettlementStation.ev(p.y - c.y * (mn.y - 2.0))
		ok.append(SettlementLots.rect(g, x0, z0, x0 + mn.x, z0 + mn.y, lv, 1))
	for e: Dictionary in (kd if ok.has(true) else []):
		var wd: Vector2 = e["wd"]
		for ci: int in (4 if int(e["max"]) <= 0 or int(cnts[0].get(e["id"], 0)) < int(e["max"]) else 0):
			var x0: float = SettlementStation.ev(p.x - CORN[ci].x * (wd.x - 2.0))
			var z0: float = SettlementStation.ev(p.y - CORN[ci].y * (wd.y - 2.0))
			if ok[ci] and SettlementLots.rect(g, x0, z0, x0 + wd.x, z0 + wd.y, lv, 1) \
					and _near(g, x0, z0, x0 + wd.x, z0 + wd.y, ns) \
					and SettlementLots.fair_rect(x0, z0, x0 + wd.x, z0 + wd.y, SettlementLots.GAP / 4.0):
				SettlementLots.add(g, out, e["id"], x0, z0, wd, "pack", "", false,
					SettlementGenerator.kit_variant(r, String(e["id"])))
				for c: Dictionary in ([cnts[0]] if is_same(cnts[0], cnts[1]) else cnts): c[e["id"]] = int(c.get(e["id"], 0)) + 1
				return

#True when a street cell lies in the ns-cell ring around the footprint cells.
static func _near(g: SettlementGrid, x0: float, z0: float, x1: float, z1: float, ns: int) -> bool:
	var a: Vector2i = Vector2i(floori(x0 / 2.0), floori(z0 / 2.0))
	var b: Vector2i = Vector2i(ceili(x1 / 2.0) - 1, ceili(z1 / 2.0) - 1)
	for cz: int in range(a.y - ns, b.y + ns + 1):
		for cx: int in range(a.x - ns, b.x + ns + 1):
			var j: int = g.idx(cx * 2, cz * 2)
			if j >= 0 and g.occ[j] == SettlementGrid.OCC_STREET and (cx < a.x or cx > b.x or cz < a.y or cz > b.y): return true
	return false

#Chebyshev cell distance (capped near 60) to the nearest street cell over the scan window.
static func _street_dist(g: SettlementGrid, w0: Vector2i, w1: Vector2i) -> PackedByteArray:
	var ww: int = w1.x - w0.x + 1; var wh: int = w1.y - w0.y + 1; var sd: PackedByteArray = PackedByteArray()
	sd.resize(maxi(0, ww * wh)); sd.fill(255); var q: PackedInt32Array = PackedInt32Array()
	for k: int in sd.size():
		if g.occ[(w0.y + k / ww) * SettlementGrid.RW + w0.x + k % ww] == SettlementGrid.OCC_STREET:
			sd[k] = 0; q.append(k)
	var h: int = 0
	while h < q.size():
		var k: int = q[h]; var d: int = sd[k] + 1; h += 1
		for n: Vector2i in ([] if d > 60 else [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
				Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]):
			var nx: int = k % ww + n.x; var nz: int = k / ww + n.y
			if nx >= 0 and nz >= 0 and nx < ww and nz < wh and sd[nz * ww + nx] > d:
				sd[nz * ww + nx] = d; q.append(nz * ww + nx)
	return sd

static func wpick(ks: Array[String], ws: PackedFloat64Array, r: MapRng) -> String:
	var tot: float = 0.0
	for v: float in ws: tot += v
	var q: float = r.next() * tot; var acc: float = 0.0
	for i: int in ks.size():
		acc += ws[i]
		if acc >= q: return ks[i]
	return ""
