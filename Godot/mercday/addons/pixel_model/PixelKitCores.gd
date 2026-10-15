@tool
class_name PixelKitCores extends RefCounted

#Capital walled cores 40 x 32 (ME:350-380) and the ten capital palaces (ME:839-861). Buern family styles use core(),
#the other seven coreGen() with the CORES rows. Also holds the shared wall, parapet, card and lathe makers.

const PREFIX: String = "walled_core_"
const STYLES: PackedStringArray = [
	"aerdis", "aldurstein", "buern", "copari", "kathaya", "miliim", "rossade", "suorr", "vaernebo", "zukei"]
const CYL: PackedFloat32Array = [0.0, 1.0, 1.0, 1.0]
const CONE: PackedFloat32Array = [0.0, 1.0, 1.0, 0.04]
const DOME: PackedFloat32Array = [0.0, 1.0, 0.35, 0.94, 0.65, 0.75, 0.85, 0.48, 1.0, 0.0]
const ONION: PackedFloat32Array = [0.0, 0.78, 0.2, 0.98, 0.42, 0.92, 0.62, 0.62, 0.8, 0.28, 1.0, 0.0]
const SW1_SUB: Rect2i = Rect2i(1, 0, 1, 1)
#CORES (ME:350-357): wall texture, palette key of the wall tint ("" none), wall height, tower, side, fill ids.
#Side kits wider than 8 (ME hacienda, temple, mosque, bauhaus) are swapped so they clear the walls and palace.
const CORES: Dictionary = {
	"kathaya": ["clapboard", "wood", 4.0, "kt_watertower", "kt_mission", ["kt_adobe", "kt_shack", "kt_adobe"]],
	"aldurstein": ["wall_window", "stone", 4.0, "al_stave", "al_ottoman", ["al_stuga", "al_ottoman", "al_stuga"]],
	"zukei": ["stone_tile", "stone", 3.0, "zk_yagura", "zk_pagoda", ["zk_machiya", "zk_minka"]],
	"suorr": ["brick_red", "", 4.0, "su_bastion", "su_clocktower", ["su_cottage", "su_casa", "su_terrace"]],
	"miliim": ["pise_wall", "mud", 4.0, "ml_tower", "ml_compound", ["ml_rondavel", "ml_mudhouse", "ml_rondavel"]],
	"aerdis": ["stone_tile", "stone", 4.0, "ae_roundtower", "ae_chapel", ["ae_cottage", "ae_pub"]],
	"copari": ["brick_red", "", 4.0, "su_bastion", "co_colonial", ["co_mansard", "co_victorian", "co_shack"]],
}
const FILL_BUERN: Array = ["dar", "dar", "domed", "riad"]
const CORNERS: Array = [[2.0, 2.0], [38.0, 2.0], [2.0, 30.0], [38.0, 30.0]]


static func ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for s: String in STYLES:
		out.append(PREFIX + s)
	return out


static func build(id: String, _style: StringName, rng: MapRng, v: int) -> PixelModel:
	var st: String = id.substr(PREFIX.length())
	if not STYLES.has(st):
		push_error("PixelKitCores: unknown id " + id)
		return null
	var o: Array[PixelPart] = core_gen(StringName(st), rng, v) if CORES.has(st) else core(StringName(st), rng, v)
	return finish(id, 40.0, 32.0, o)


static func finish(id: String, w: float, d: float, parts: Array[PixelPart]) -> PixelModel:
	var m: PixelModelStatic = PixelModelStatic.new()
	m.id = StringName(id)
	m.W = w
	m.D = d
	m.set_parts(parts)
	return m


static func t(st: StringName, key: String) -> String:
	return PixelKitBuildingHelpers.pal(st, key)


static func kit(id: String, st: StringName, rng: MapRng, v: int) -> PixelModel:
	if id.begins_with("ml_") or id.begins_with("ae_") or id.begins_with("co_"):
		return PixelKitStylesB.build(id, st, rng, v)
	if id.begins_with("kt_") or id.begins_with("al_") or id.begins_with("zk_") or id.begins_with("su_"):
		return PixelKitStylesA.build(id, st, rng, v)
	return PixelKitBuern.build(id, st, rng, v)


#ME shift: moves x and z only.
static func shift(parts: Array[PixelPart], dx: float, dz: float) -> Array[PixelPart]:
	for p: PixelPart in parts:
		p.x += dx
		p.z += dz
	return parts


#ME:861 putK: centre kit m on (cx, cz).
static func put(o: Array[PixelPart], m: PixelModel, cx: float, cz: float) -> void:
	o.append_array(shift(m.parts, cx - m.W / 2.0, cz - m.D / 2.0))


static func tb(x: float, z: float, y: float, w: float, d: float, h: float, side: String, tint: String,
		top: String = "") -> PixelPart:
	return PixelKitHelpers.tb(x, z, y, w, d, h, side, tint, top)


#ME:122 pbox with the wall tint.
static func pbox(x: float, z: float, y: float, w: float, d: float, h: float, wall: String) -> PixelPart:
	return tb(x, z, y, w, d, h, "pise_wall", wall)


#ME:123 bbox: brick sides, swatch top, no tint.
static func bbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	var p: PixelPart = tb(x, z, y, w, d, h, "brick_red", "")
	p.tex["top"] = {"id": &"swatches", "sub": &"swatch_chimney_cap", "r": SW1_SUB}
	return p


#ME:125 par: four merlon strips; bk is the brick look with no tint.
static func par(x: float, z: float, y: float, w: float, d: float, wall: String, bk: bool = false) -> Array[PixelPart]:
	var out: Array[PixelPart] = []
	for r: Array in [[x, z - d / 2.0 + 0.5, w, 1.0], [x, z + d / 2.0 - 0.5, w, 1.0], [x - w / 2.0 + 0.5, z, 1.0, d - 2.0],
			[x + w / 2.0 - 0.5, z, 1.0, d - 2.0]]:
		var p: PixelPart = tb(r[0], r[1], y, r[2], r[3], 2.0, "merlon_swallowtail" if bk else "merlon_step",
			"" if bk else wall)
		if bk:
			p.tex["top"] = {"id": &"swatches", "sub": &"swatch_chimney_cap", "r": SW1_SUB}
		p.extra["no_top"] = true
		out.append(p)
	return out


#ME:126 card: zf is the front, the card sits 0.12 in front of it.
static func card(x: float, zf: float, y: float, w: float, h: float, tex_id: String, tint: String = "") -> PixelPart:
	var p: PixelPart = PixelKitBuildingHelpers.card(x, zf, y, w, h, tint, tex_id)
	p.z = zf - 0.12
	return p


#ME:128 fin: a finial card at z with no offset.
static func fin(x: float, z: float, y: float) -> PixelPart:
	var p: PixelPart = PixelKitBuildingHelpers.card(x, z, y, 1.0, 3.0, "", "finial_gold")
	p.z = z
	return p


#ME:120 lathe with the ME:158 lt rule: pise_plain (a sub rect) becomes plain_white.
static func lathe(x: float, z: float, y: float, w: float, h: float, prof: PackedFloat32Array, tex_id: String,
		tint: String = "") -> PixelPart:
	var p: PixelPart = PixelKitBuildingHelpers.lathe(x, z, y, PixelKitBuildingHelpers.cyl(w / 2.0, h), tint)
	p.w = w
	p.d = w
	p.h = h
	p.prof = prof
	p.tex = {"side": PixelKitHelpers.tex("plain_white" if tex_id.is_empty() else tex_id)}
	p.tint_color = tint
	return p


static func cyl(x: float, z: float, y: float, w: float, h: float, tex_id: String, tint: String = "") -> PixelPart:
	return lathe(x, z, y, w, h, CYL, tex_id, tint)


static func cone(x: float, z: float, y: float, w: float, h: float, tex_id: String, tint: String = "") -> PixelPart:
	return lathe(x, z, y, w, h, CONE, tex_id, tint)


static func roof(x: float, z: float, y: float, w: float, d: float, h: float, tint: String) -> PixelPart:
	return PixelKitHelpers.py(x, z, y, w, d, h, "roof_tile_s", tint)


static func band(x: float, zf: float, y: float, w: float) -> PixelPart:
	return card(x, zf, y, w, 1.0, "zellige_band")


static func dp(x: float, zf: float) -> PixelPart:
	return card(x, zf, 0.0, 2.0, 3.0, "door_plain")


#ME:368-380 buern family core.
static func core(st: StringName, rng: MapRng, v: int) -> Array[PixelPart]:
	var wall: String = t(st, "wall")
	var o: Array[PixelPart] = []
	for r: Array in [[20.0, 29.0, 36.0, 2.0, 20.0, 29.5, 36.0, 1.0], [3.0, 16.0, 2.0, 24.0, 2.5, 16.0, 1.0, 24.0],
			[37.0, 16.0, 2.0, 24.0, 37.5, 16.0, 1.0, 24.0], [8.5, 3.0, 13.0, 2.0, 8.5, 2.5, 13.0, 1.0],
			[31.5, 3.0, 13.0, 2.0, 31.5, 2.5, 13.0, 1.0]]:
		o.append(pbox(r[0], r[1], 0.0, r[2], r[3], 5.0, wall))
		o.append(tb(r[4], r[5], 5.0, r[6], r[7], 2.0, "merlon_step", wall))
		o[-1].extra["no_top"] = true
	o.append_array([band(8.5, 2.0, 3.0, 13.0), band(31.5, 2.0, 3.0, 13.0)])
	o.append_array([pbox(20.0, 3.0, 0.0, 10.0, 4.0, 8.0, wall), card(20.0, 1.0, 0.0, 5.0, 6.0, "gate_horseshoe"),
		band(20.0, 1.0, 6.0, 10.0)])
	o.append_array(par(20.0, 3.0, 8.0, 10.0, 4.0, wall))
	for x: float in [16.5, 23.5]:
		o.append_array([lathe(x, 2.5, 10.0, 2.0, 2.0, ONION, "dome_stripe", t(st, "stripe")), fin(x, 2.5, 11.8)])
	for c: Array in CORNERS:
		o.append_array(shift(kit("kremlin_tower", st, rng, v).parts, c[0] - 2.0, c[1] - 2.0))
	put(o, palace(st, st, rng, v), 20.0, 22.5)
	o.append_array(shift(kit("minaret", st, rng, v).parts, 5.5, 22.5))
	o.append_array(shift(kit("minaret", st, rng, v).parts, 31.5, 22.5))
	_fill(o, st, rng, v, FILL_BUERN, 18.0)
	return o


#ME:358-366 coreGen for the seven non buern styles.
static func core_gen(st: StringName, rng: MapRng, v: int) -> Array[PixelPart]:
	var s: Array = CORES[String(st)]
	var wt: String = s[0]
	var wh: float = s[2]
	var tint: String = t(st, s[1]) if not String(s[1]).is_empty() else ""
	var o: Array[PixelPart] = []
	for r: Array in [[20.0, 29.0, 36.0, 2.0, wh], [3.0, 16.0, 2.0, 24.0, wh], [37.0, 16.0, 2.0, 24.0, wh],
			[8.5, 3.0, 13.0, 2.0, wh], [31.5, 3.0, 13.0, 2.0, wh], [20.0, 3.0, 10.0, 4.0, wh + 2.0]]:
		o.append(tb(r[0], r[1], 0.0, r[2], r[3], r[4], wt, tint, wt))
	o.append(card(20.0, 1.0, 0.0, 4.0, 4.0, "door_horseshoe"))
	for c: Array in CORNERS:
		put(o, kit(s[3], st, rng, v), c[0], c[1])
	put(o, palace(st, st, rng, v), 20.0, 22.5)
	#side kits clear the side walls (x 4, 36) and the palace (x 13, 27) by 0.5; a kit over 8 wide keeps the palace gap
	for side: int in 2:
		var sk: PixelModel = kit(s[4], st, rng, v)
		var cx: float = minf(maxf(7.0, 4.5 + sk.W / 2.0), 12.5 - sk.W / 2.0)
		put(o, sk, cx if side == 0 else 40.0 - cx, 22.0)
	_fill(o, st, rng, v, s[5], 16.0)
	return o


#Front court packing (ME:365, ME:377): the kit is picked and built before the depth check, as in the JS.
static func _fill(o: Array[PixelPart], st: StringName, rng: MapRng, v: int, pool: Array, z_max: float) -> void:
	for zone: Array in [[5.0, 14.0], [26.0, 35.0]]:
		var x: float = zone[0]
		var z: float = 6.0
		var row_d: float = 0.0
		for _k: int in 8:
			var kt: PixelModel = kit(PixelKitBuildingHelpers.pick(pool, rng), st, rng, v)
			if x + kt.W > zone[1]:
				x = zone[0]
				z += row_d + 1.0
				row_d = 0.0
			if z + kt.D > z_max:
				break
			o.append_array(shift(kt.parts, x, z))
			x += kt.W + 1.0
			row_d = maxf(row_d, kt.D)


#ME:839-860 PALACE[which] with the palette of st.
static func palace(which: StringName, st: StringName, rng: MapRng, v: int) -> PixelModel:
	var wall: String = t(st, "wall")
	var o: Array[PixelPart] = []
	var dd: float = 11.0
	match which:
		&"buern":
			o.append(pbox(7.0, 6.0, 0.0, 14.0, 10.0, 8.0, wall))
			o.append_array(par(7.0, 6.0, 8.0, 14.0, 10.0, wall))
			o.append_array([card(7.0, 1.0, 0.0, 5.0, 6.0, "gate_horseshoe"), band(7.0, 1.0, 6.0, 14.0),
				cyl(7.0, 6.0, 8.0, 7.0, 2.0, "pise_wall", wall),
				lathe(7.0, 6.0, 10.0, 10.0, 9.0, ONION, "dome_rib", t(st, "dome")), fin(7.0, 6.0, 18.6)])
			for x: float in [1.5, 12.5]:
				o.append_array(shift(kit("minaret", st, rng, v).parts, x - 1.5, 7.5))
			for x: float in [3.5, 10.5]:
				o.append_array([cyl(x, 3.0, 8.0, 2.6, 1.0, "pise_wall", wall),
					lathe(x, 3.0, 9.0, 3.4, 3.4, ONION, "dome_stripe", t(st, "stripe")), fin(x, 3.0, 12.2)])
		&"vaernebo":
			o.append_array([pbox(7.0, 5.5, 0.0, 12.0, 9.0, 7.0, wall), card(7.0, 1.0, 0.0, 4.0, 5.0, "gate_horseshoe"),
				cyl(7.0, 5.5, 7.0, 7.0, 2.0, "pise_wall", wall),
				lathe(7.0, 5.5, 9.0, 9.0, 4.5, DOME, "dome_rib", t(st, "dome")), fin(7.0, 5.5, 13.3),
				lathe(7.0, 1.5, 5.0, 5.0, 2.5, DOME, "dome_rib", t(st, "dome"))])
			for c: Array in [[0.8, 0.8], [13.2, 0.8], [0.8, 10.2], [13.2, 10.2]]:
				o.append_array([cyl(c[0], c[1], 0.0, 1.2, 14.0, "pise_wall", wall),
					cone(c[0], c[1], 14.0, 1.4, 2.5, "roof_tile_s", t(st, "dome"))])
		&"rossade":
			o.append(bbox(7.0, 6.0, 0.0, 12.0, 9.0, 6.0))
			o.append_array(par(7.0, 6.0, 6.0, 12.0, 9.0, wall, true))
			o.append_array([card(7.0, 1.5, 0.0, 4.0, 5.0, "gate_horseshoe"), bbox(7.0, 6.0, 6.0, 4.0, 4.0, 5.0),
				roof(7.0, 6.0, 11.0, 4.4, 4.4, 9.0, t(st, "tent")), fin(7.0, 6.0, 19.6)])
			var tops: Array = [t(st, "stripe"), t(st, "dome"), "#3a8a5a", "#d8a020"]
			for k: int in 4:
				var c: Array = [[3.0, 3.0], [11.0, 3.0], [3.0, 9.0], [11.0, 9.0]][k]
				o.append_array([cyl(c[0], c[1], 6.0, 2.2, 3.0, "brick_red"),
					lathe(c[0], c[1], 9.0, 3.0, 3.2, ONION, "dome_stripe", tops[k]), fin(c[0], c[1], 12.0)])
		&"kathaya":
			dd = 10.0
			o.append_array([pbox(7.0, 6.0, 0.0, 12.0, 8.0, 6.0, wall),
				PixelKitHelpers.gb(7.0, 6.0, 6.0, 12.4, 8.4, 2.5, "roof_tile_s", t(st, "roof")),
				tb(7.0, 2.03, 6.0, 6.0, 0.3, 3.0, "pise_wall", wall), card(7.0, 2.0, 0.0, 3.0, 4.0, "door_horseshoe"),
				tb(7.0, 1.0, 4.0, 10.0, 1.6, 0.4, "clapboard", t(st, "wood"))])
			for x: float in [1.5, 12.5]:
				o.append_array([pbox(x, 2.5, 0.0, 3.0, 3.0, 12.0, wall),
					PixelKitHelpers.py(x, 2.5, 12.0, 3.4, 3.4, 2.0, "roof_tile_s", t(st, "roof")), fin(x, 2.5, 14.0)])
			for x: float in [3.0, 5.0, 9.0, 11.0]:
				o.append(tb(x, 1.0, 0.0, 0.6, 0.6, 4.0, "clapboard", t(st, "wood")))
		&"aldurstein":
			dd = 10.0
			var wd: String = t(st, "wood")
			var rf: String = t(st, "roof")
			var fa: String = t(st, "falu")
			o.append_array([tb(7.0, 7.0, 0.0, 13.0, 6.0, 4.0, "clapboard", wd),
				PixelKitHelpers.gb(7.0, 7.0, 4.0, 13.6, 6.6, 3.5, "roof_tile_s", rf),
				tb(7.0, 3.0, 0.0, 6.0, 6.0, 5.0, "clapboard", fa), roof(7.0, 3.0, 5.0, 7.4, 7.4, 2.5, rf),
				tb(7.0, 3.0, 7.5, 4.0, 4.0, 2.5, "clapboard", fa), roof(7.0, 3.0, 10.0, 5.0, 5.0, 2.5, rf),
				tb(7.0, 3.0, 12.5, 2.4, 2.4, 2.0, "clapboard", fa), roof(7.0, 3.0, 14.5, 3.0, 3.0, 4.0, rf),
				fin(7.0, 3.0, 18.5), dp(7.0, 0.0)])
		&"zukei":
			o.append(tb(7.0, 5.5, 0.0, 13.0, 11.0, 4.0, "stone_tile", t(st, "stone"), "stone_tile"))
			var y: float = 4.0
			for w: float in [10.0, 8.4, 6.8, 5.2]:
				o.append_array([tb(7.0, 5.5, y, w, w * 0.8, 2.4, "wall_window", t(st, "plaster")),
					roof(7.0, 5.5, y + 2.4, w + 1.4, w * 0.8 + 1.4, 1.2, t(st, "roof"))])
				y += 3.6
			o.append_array([roof(7.0, 5.5, y, 4.0, 3.4, 2.0, t(st, "roof")), fin(7.0, 5.5, y + 2.0)])
		&"suorr":
			dd = 10.0
			var sl: String = t(st, "slate")
			o.append_array([bbox(7.0, 6.0, 0.0, 13.0, 8.0, 8.0),
				PixelKitHelpers.gb(7.0, 6.0, 8.0, 13.4, 8.4, 3.0, "roof_tile_s", sl), bbox(7.0, 2.5, 0.0, 3.4, 3.4, 16.0),
				card(7.0, 0.75, 12.0, 2.0, 2.0, "clock_face"), roof(7.0, 2.5, 16.0, 4.0, 4.0, 5.0, sl),
				fin(7.0, 2.5, 21.0), dp(4.0, 2.0), dp(10.0, 2.0)])
			for c: Array in [[0.9, 2.4], [13.1, 2.4], [0.9, 9.6], [13.1, 9.6]]:
				o.append_array([bbox(c[0], c[1], 8.0, 1.0, 1.0, 4.0), roof(c[0], c[1], 12.0, 1.2, 1.2, 1.6, sl)])
		&"miliim":
			o.append(pbox(7.0, 6.0, 0.0, 13.0, 9.0, 5.0, wall))
			o.append_array(par(7.0, 6.0, 5.0, 13.0, 9.0, wall))
			o.append(pbox(7.0, 6.5, 5.0, 9.0, 6.0, 4.0, wall))
			o.append_array(par(7.0, 6.5, 9.0, 9.0, 6.0, wall))
			o.append_array([pbox(7.0, 3.5, 0.0, 4.0, 3.0, 14.0, wall), cone(7.0, 3.5, 14.0, 3.0, 3.0, "", wall),
				card(7.0, 1.5, 0.0, 2.0, 3.0, "door_horseshoe")])
			for y: float in [3.0, 6.0, 9.0, 12.0]:
				for x: float in [5.6, 7.0, 8.4]:
					o.append(tb(x, 1.8, y, 0.3, 0.8, 0.3, "bark_g", "#6a4a2a", "bark_g"))
			for x: float in [1.5, 12.5]:
				o.append_array([pbox(x, 3.0, 0.0, 2.6, 2.6, 9.0, wall), cone(x, 3.0, 9.0, 2.6, 2.4, "", wall)])
		&"aerdis":
			var sn: String = t(st, "stone")
			o.append(tb(7.0, 6.0, 0.0, 10.0, 8.0, 7.0, "stone_tile", sn, "stone_tile"))
			o.append_array(par(7.0, 6.0, 7.0, 10.0, 8.0, wall))
			o.append(card(7.0, 2.0, 0.0, 3.0, 4.0, "door_horseshoe"))
			for c: Array in [[2.0, 2.0, 12.0], [12.0, 2.0, 12.0], [2.0, 9.3, 10.0], [12.0, 9.3, 10.0], [7.0, 6.0, 18.0],
					[4.5, 8.0, 14.0]]:
				o.append_array([cyl(c[0], c[1], 0.0, 2.4, c[2], "stone_tile", sn),
					cone(c[0], c[1], c[2], 3.0, 3.6, "roof_tile_s", "#3a6ab0")])
			o.append(fin(7.0, 6.0, 21.6))
		&"copari":
			dd = 10.0
			var pl: String = t(st, "plaster")
			o.append_array([tb(7.0, 6.0, 0.0, 14.0, 8.0, 6.0, "wall_window", pl),
				PixelKitHelpers.gb(7.0, 1.6, 5.4, 8.0, 2.0, 1.8, "", "#f2f0e8"), cyl(7.0, 6.0, 6.0, 6.0, 3.0, "wall_window", pl),
				lathe(7.0, 6.0, 9.0, 6.6, 4.0, DOME, "dome_rib", "#8aa0b0"),
				cyl(7.0, 6.0, 13.0, 1.4, 1.6, "plain_white", "#f2f0e8"), fin(7.0, 6.0, 14.6), dp(7.0, 2.0)])
			for x: float in [3.0, 5.0, 7.0, 9.0, 11.0]:
				o.append(tb(x, 1.4, 0.0, 0.6, 0.6, 5.4, "", "#f2f0e8"))
	return PixelKitHelpers.model(14.0, dd, o, false)
