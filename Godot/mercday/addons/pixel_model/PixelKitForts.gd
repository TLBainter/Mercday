@tool
class_name PixelKitForts extends RefCounted

#Town fortresses, the Makaliim citadel and its bridge. Fixed colours; style is ignored.
#Wall, card and lathe makers are PixelKitCores'.

const IDS: PackedStringArray = ["al_castle", "co_fort", "ml_bridge", "ml_citadel", "su_castle", "vb_citadel"]
const RING: Array = [[6.0, 0.8, 10.0, 1.2], [6.0, 11.2, 10.0, 1.2], [0.8, 6.0, 1.2, 10.0], [11.2, 6.0, 1.2, 10.0]]
const TOWERS: Array = [[1.2, 1.2], [10.8, 1.2], [1.2, 10.8], [10.8, 10.8]]


static func ids() -> PackedStringArray:
	return IDS.duplicate()


static func build(id: String, _style: StringName, _rng: MapRng, _v: int) -> PixelModel:
	var o: Array[PixelPart] = []
	match id:
		"vb_citadel":
			o = vb_citadel()
		"su_castle":
			o = su_castle()
		"co_fort":
			o = co_fort()
		"al_castle":
			return PixelKitCores.finish(id, 30.0, 24.0, al_castle())
		"ml_citadel":
			return PixelKitCores.finish(id, 20.0, 20.0, ml_citadel())
		"ml_bridge":
			return PixelKitCores.finish(id, 14.0, 4.0, ml_bridge())
		_:
			push_error("PixelKitForts: unknown id " + id)
			return null
	return PixelKitCores.finish(id, 12.0, 12.0, o)


static func tb(x: float, z: float, y: float, w: float, d: float, h: float, side: String, tint: String,
		top: String = "") -> PixelPart:
	return PixelKitHelpers.tb(x, z, y, w, d, h, side, tint, top)


static func vb_citadel() -> Array[PixelPart]:
	var wl: String = "#ead29c"
	var wd: String = "#d8bc84"
	var au: String = "#e8b440"
	var o: Array[PixelPart] = [tb(6.0, 6.0, 0.0, 12.0, 12.0, 0.6, "pise_wall", wd, "pise_wall")]
	for r: Array in RING:
		var x: float = r[0]
		var z: float = r[1]
		var w: float = r[2]
		var d: float = r[3]
		o.append(tb(x, z, 0.6, w, d, 4.2, "pise_wall", wl, "pise_wall"))
		var n: int = int(MapRng.jround(maxf(w, d) / 1.6))
		for k: int in n:
			var f: float = (float(k) + 0.5) / float(n) - 0.5
			o.append(tb(x + (f * w if w > d else 0.0), z + (0.0 if w > d else f * d), 4.8,
				0.8 if w > d else (1.3 if d == 1.2 else 0.8), 1.3 if w > d else 0.8, 0.8, "pise_wall", wl, "pise_wall"))
	for c: Array in TOWERS:
		o.append_array([tb(c[0], c[1], 0.6, 2.4, 2.4, 6.4, "pise_wall", wl, "pise_wall"),
			PixelKitHelpers.py(c[0], c[1], 7.0, 2.8, 2.8, 2.6, "roof_tile_s", "#2f8a5a"),
			PixelKitCores.lathe(c[0], c[1], 9.4, 1.0, 1.2, PixelKitBuildingHelpers.ONION, "dome_stripe", au)])
	o.append_array([tb(6.0, 6.5, 0.6, 5.0, 5.0, 7.4, "pise_wall", wl, "pise_wall"),
		tb(6.0, 6.5, 8.0, 5.4, 5.4, 0.4, "pise_wall", wd, "pise_wall"),
		PixelKitCores.lathe(6.0, 6.5, 8.4, 4.0, 3.4, PixelKitBuildingHelpers.DOME, "dome_rib", au),
		PixelKitCores.card(6.0, 0.15, 0.6, 2.6, 3.6, "gate_horseshoe")])
	return o


static func su_castle() -> Array[PixelPart]:
	var sl: String = "#4a4e58"
	var o: Array[PixelPart] = [tb(6.0, 6.0, 0.0, 12.0, 12.0, 0.6, "stone_tile", "#8a7e70", "stone_tile")]
	for r: Array in RING:
		o.append_array([tb(r[0], r[1], 0.6, r[2], r[3], 4.6, "brick_red", "", "brick_red"),
			tb(r[0], r[1], 5.2, r[2] + 0.2, r[3] + 0.2, 0.4, "stone_tile", "#9a9488", "stone_tile")])
	for c: Array in TOWERS:
		o.append_array([PixelKitCores.cyl(c[0], c[1], 0.6, 2.8, 6.4, "brick_red"),
			PixelKitCores.cone(c[0], c[1], 7.0, 3.2, 2.8, "roof_tile_s", sl)])
	o.append_array([tb(6.0, 6.8, 0.6, 5.0, 4.6, 9.0, "brick_red", "", "brick_red"),
		PixelKitCores.roof(6.0, 6.8, 9.6, 5.6, 5.2, 3.4, sl), tb(6.0, 1.0, 0.6, 3.2, 1.8, 6.0, "brick_red", "", "brick_red"),
		PixelKitCores.roof(6.0, 1.0, 6.6, 3.6, 2.2, 1.4, sl), PixelKitCores.card(6.0, 0.05, 0.6, 1.8, 2.8, "gate_horseshoe"),
		PixelKitCores.fin(6.0, 6.8, 13.0)])
	return o


static func co_fort() -> Array[PixelPart]:
	var st: String = "#9a9488"
	var sd: String = "#7e786e"
	var o: Array[PixelPart] = [tb(6.0, 6.0, 0.0, 12.0, 12.0, 0.8, "stone_tile", sd, "stone_tile")]
	for r: Array in [[6.0, 1.0, 9.0, 1.2], [6.0, 11.0, 9.0, 1.2], [1.0, 6.0, 1.2, 9.0], [11.0, 6.0, 1.2, 9.0]]:
		o.append_array([tb(r[0], r[1], 0.8, r[2], r[3], 3.8, "stone_tile", st, "stone_tile"),
			tb(r[0], r[1], 4.6, r[2], r[3], 0.3, "plain_white", "#6a665e")])
	for c: Array in [[1.0, 1.0], [11.0, 1.0], [1.0, 11.0], [11.0, 11.0]]:
		o.append_array([tb(c[0], c[1], 0.8, 2.8, 2.8, 4.6, "stone_tile", st, "stone_tile"),
			tb(c[0], c[1], 5.4, 3.0, 3.0, 0.4, "stone_tile", sd, "stone_tile")])
	o.append_array([tb(4.0, 7.5, 0.8, 4.4, 3.4, 3.0, "wall_window", "#b8b0a2"),
		PixelKitHelpers.gb(4.0, 7.5, 3.8, 4.8, 3.8, 1.4, "corrugated", "#8a4a2e"),
		tb(8.0, 7.8, 0.8, 3.0, 3.0, 10.0, "stone_tile", st, "stone_tile"),
		tb(8.0, 7.8, 10.8, 3.4, 3.4, 0.6, "stone_tile", sd, "stone_tile"),
		tb(8.0, 7.8, 11.4, 0.2, 0.2, 3.0, "plain_white", "#2a2a2a"),
		PixelKitCores.card(8.9, 7.8, 13.0, 1.6, 1.0, "flag_cloth", "#c84a2a"),
		PixelKitCores.card(6.0, 0.35, 0.8, 2.0, 2.8, "gate_horseshoe")])
	return o


static func al_castle() -> Array[PixelPart]:
	var s: String = "#cfc8bc"
	var rf: String = "#3e5f86"
	var stn: String = "stone_tile"
	var pw: String = "plain_white"
	var o: Array[PixelPart] = [tb(15.0, 12.0, 0.0, 30.0, 24.0, 1.0, stn, "#a8a090", stn),
		tb(15.0, 22.5, 1.0, 26.0, 1.6, 7.0, stn, s, stn), tb(15.0, 1.5, 1.0, 26.0, 1.6, 6.0, stn, s, stn),
		tb(1.5, 12.0, 1.0, 1.6, 20.0, 6.5, stn, s, stn), tb(28.5, 12.0, 1.0, 1.6, 20.0, 6.5, stn, s, stn)]
	for k: int in 12:
		var x: float = 4.0 + float(k) * 2.0
		o.append_array([tb(x, 1.5, 7.0, 0.9, 1.7, 0.9, stn, s, stn), tb(x, 22.5, 8.0, 0.9, 1.7, 0.9, stn, s, stn)])
	for c: Array in [[2.0, 2.0], [28.0, 2.0], [2.0, 22.0], [28.0, 22.0]]:
		o.append_array([PixelKitCores.cyl(c[0], c[1], 1.0, 4.4, 11.0, stn, s),
			PixelKitCores.cone(c[0], c[1], 12.0, 5.0, 5.0, stn, rf)])
	o.append_array([tb(15.0, 14.0, 1.0, 11.0, 9.0, 16.0, stn, s, stn), tb(15.0, 14.0, 17.0, 8.0, 6.0, 4.0, stn, "#d8d2c6", stn),
		PixelKitHelpers.py(15.0, 14.0, 21.0, 8.4, 6.4, 7.0, stn, rf)])
	for c: Array in [[10.0, 10.0], [20.0, 10.0], [10.0, 18.0], [20.0, 18.0]]:
		o.append_array([PixelKitCores.cyl(c[0], c[1], 1.0, 2.4, 20.0, stn, s),
			PixelKitCores.cone(c[0], c[1], 21.0, 2.8, 3.4, stn, rf)])
	o.append_array([tb(15.0, 1.5, 1.0, 6.0, 3.0, 9.0, stn, s, stn), PixelKitCores.cyl(11.5, 1.5, 1.0, 3.0, 11.0, stn, s),
		PixelKitCores.cyl(18.5, 1.5, 1.0, 3.0, 11.0, stn, s), PixelKitCores.cone(11.5, 1.5, 12.0, 3.4, 3.6, stn, rf),
		PixelKitCores.cone(18.5, 1.5, 12.0, 3.4, 3.6, stn, rf), tb(15.0, 0.1, 1.0, 2.6, 0.3, 4.0, pw, "#2a2420", pw)])
	o.append_array([tb(15.0, 14.0, 28.0, 0.25, 0.25, 4.0, pw, "#5a4a3a", pw),
		tb(16.0, 14.0, 30.4, 1.8, 0.12, 1.3, pw, "#2f6a9a", pw), tb(2.0, 2.0, 17.0, 0.2, 0.2, 2.6, pw, "#5a4a3a", pw),
		tb(2.7, 2.0, 18.6, 1.2, 0.1, 0.9, pw, "#2f6a9a", pw)])
	return o


#Citadel; the inner palace is ml_palace in the citadel's fixed wall colour, scaled 1.15.
static func ml_citadel() -> Array[PixelPart]:
	var m: String = "#c48a5a"
	var md: String = "#a8703f"
	var o: Array[PixelPart] = [tb(10.0, 10.0, 0.0, 20.0, 20.0, 0.5, "", "#b88a5e")]
	for r: Array in [[10.0, 0.9, 17.0, 1.4], [10.0, 19.1, 17.0, 1.4], [0.9, 10.0, 1.4, 17.0], [19.1, 10.0, 1.4, 17.0]]:
		var x: float = r[0]
		var z: float = r[1]
		var w: float = r[2]
		var d: float = r[3]
		o.append(tb(x, z, 0.5, w, d, 5.0, "", m))
		var n: int = int(MapRng.jround(maxf(w, d) / 2.4))
		for k: int in n:
			var f: float = (float(k) + 0.5) / float(n) - 0.5
			var px: float = x + (f * w if w > d else 0.0)
			var pz: float = z + (0.0 if w > d else f * d)
			o.append_array([tb(px, pz, 5.5, 0.9, 0.9, 1.0, "", md),
				tb(px + (0.0 if w > d else 0.8), pz + (0.8 if w > d else 0.0), 3.2, 0.25, 0.25, 0.25, "", "#6a4a2e")])
	var prof: PackedVector2Array = PackedVector2Array([Vector2(0.0, 1.0), Vector2(1.0, 0.62)])
	for c: Array in [[1.4, 1.4], [18.6, 1.4], [1.4, 18.6], [18.6, 18.6]]:
		o.append_array([PixelKitCores.lathe(c[0], c[1], 0.5, 3.6, 8.0, prof, "", m),
			PixelKitCores.cone(c[0], c[1], 8.5, 2.4, 1.6, "", md)])
	o.append_array([tb(10.0, 0.9, 0.5, 4.0, 2.2, 7.0, "", md),
		PixelKitCores.card(10.0, -0.25, 0.5, 2.4, 3.6, "gate_horseshoe")])
	var pal: Array[PixelPart] = [PixelKitCores.pbox(4.5, 4.0, 0.0, 9.0, 8.0, 4.0, m)]
	pal.append_array(PixelKitCores.par(4.5, 4.0, 4.0, 9.0, 8.0, m))
	pal.append(PixelKitCores.pbox(4.5, 4.5, 4.0, 6.0, 5.0, 3.0, m))
	pal.append_array(PixelKitCores.par(4.5, 4.5, 7.0, 6.0, 5.0, m))
	for c: Array in [[0.5, 0.5], [8.5, 0.5], [0.5, 7.5], [8.5, 7.5]]:
		pal.append(PixelKitCores.cone(c[0], c[1], 4.0, 1.2, 2.4, "", m))
	pal.append(PixelKitCores.card(4.5, 0.0, 0.0, 3.0, 4.0, "door_horseshoe"))
	for p: PixelPart in pal:
		p.x = (p.x - 4.5) * 1.15 + 10.0
		p.z = (p.z - 4.0) * 1.15 + 11.0
		p.y = p.y * 1.15 + 0.5
		p.w *= 1.15
		p.d *= 1.15
		p.h *= 1.15
	o.append_array(pal)
	return o


#Citadel bridge with the defaults len 14 and h 12; runs along x so the arches face south.
static func ml_bridge() -> Array[PixelPart]:
	var ln: float = 14.0
	var ht: float = 12.0
	var m: String = "#b8794a"
	var md: String = "#9a6038"
	var o: Array[PixelPart] = [tb(ln / 2.0, 2.0, ht - 1.4, ln, 4.0, 1.4, "", m), tb(ln / 2.0, 0.25, ht, ln, 0.5, 1.1, "", md),
		tb(ln / 2.0, 3.75, ht, ln, 0.5, 1.1, "", md)]
	var n: int = 3
	for k: int in n + 1:
		var x: float = float(k) * ln / float(n)
		o.append(tb(minf(ln - 0.6, maxf(0.6, x)), 2.0, 0.0, 1.2, 3.6, ht - 1.4, "", md))
	for k: int in n:
		var x0: float = float(k) * ln / float(n) + 0.6
		var x1: float = float(k + 1) * ln / float(n) - 0.6
		var mid: float = (x0 + x1) / 2.0
		var s: float = (x1 - x0) / 2.0
		for q: int in range(-2, 3):
			var hh: float = (ht - 1.4) * (0.55 + 0.45 * pow(absf(float(q)) / 2.0, 2.0))
			o.append(tb(mid + float(q) * s / 2.5, 2.0, hh, s / 2.5 + 0.05, 4.0, ht - 1.4 - hh, "", m))
	var xr: float = 1.0
	while xr < ln:
		o.append_array([tb(xr, 0.25, ht + 1.1, 0.5, 0.5, 0.5, "", md), tb(xr, 3.75, ht + 1.1, 0.5, 0.5, 0.5, "", md)])
		xr += 2.2
	return o
