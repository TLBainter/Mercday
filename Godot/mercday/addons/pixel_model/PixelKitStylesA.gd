@tool
class_name PixelKitStylesA extends RefCounted

#Nation style kits of ME:192-237 (kathaya, aldurstein, zukei, suorr) as one static func per id in ME part order, plus
#the part makers of ME:62-70, 96-102 and 132 that PixelKitStylesB shares. Palette is fixed by the id prefix.

const IDS: PackedStringArray = ["kt_shack", "kt_adobe", "kt_falsefront", "kt_saloon", "kt_mission", "kt_watertower",
	"kt_hacienda", "al_stuga", "al_longhouse", "al_stave", "al_ottoman", "al_mosque", "al_block", "al_warehouse",
	"zk_minka", "zk_machiya", "zk_shop", "zk_temple", "zk_pagoda", "zk_castle", "zk_yagura", "zk_torii_x", "zk_torii_z",
	"su_cottage", "su_terrace", "su_casa", "su_factory", "su_gasholder", "su_cathedral", "su_clocktower", "su_bastion"]
const PRE: Dictionary = {"kt": &"kathaya", "al": &"aldurstein", "zk": &"zukei", "su": &"suorr", "ml": &"miliim",
	"ae": &"aerdis", "co": &"copari"}
#Sub-rect textures (ME:39 sw, ME:62 stonePlain); lathes cannot take them and use plain_white (ME:99 lt).
const SUBS: Dictionary = {"swatch_house_top": ["swatches", Rect2i(0, 0, 1, 1)],
	"swatch_chimney_cap": ["swatches", Rect2i(1, 0, 1, 1)], "swatch_fence_top": ["swatches", Rect2i(2, 0, 1, 1)],
	"swatch_fence_end": ["swatches", Rect2i(3, 0, 1, 1)], "stone_wall_plain": ["stone_wall", Rect2i(0, 13, 8, 5)]}
const CAP := "swatch_chimney_cap"
const DOME: PackedVector2Array = PixelKitBuildingHelpers.DOME

static var _st: StringName = &"kathaya"
static var _r: MapRng = null


static func ids() -> PackedStringArray:
	var out: PackedStringArray = IDS.duplicate()
	out.sort()
	return out


static func build(id: String, _style: StringName, rng: MapRng, _v: int) -> PixelModel:
	return assemble(PixelKitStylesA.new(), id, rng)


#Runs the kit func named id on kits; each returns [W, D, parts].
static func assemble(kits: Object, id: String, rng: MapRng) -> PixelModel:
	if not kits.has_method(id):
		push_error("PixelKitStyles: unknown id " + id)
		return null
	_st = PRE.get(id.left(2), &"kathaya")
	_r = rng
	var row: Array = kits.call(id)
	var parts: Array[PixelPart] = []
	parts.assign(row[2])
	var m: PixelModel = PixelKitHelpers.model(float(row[0]), float(row[1]), parts, false)
	m.id = StringName(id)
	return m


static func t(k: String) -> String:
	return PixelKitBuildingHelpers.pal(_st, k)


static func pa(k: String) -> Array:
	return PixelKitBuildingHelpers.pal_list(_st, k)


static func pk(arr: Array) -> String:
	return String(PixelKitBuildingHelpers.pick(arr, _r))


static func rn() -> float:
	return PixelKitBuildingHelpers.rnd(_r)


static func tx(id: String) -> Dictionary:
	if SUBS.has(id):
		return {"id": StringName(SUBS[id][0]), "sub": StringName(id), "r": SUBS[id][1]}
	return PixelKitHelpers.tex(id)


#Resolves sub-rect ids and drops the tint key when JS leaves it undefined.
static func fix(p: PixelPart, tint: String) -> PixelPart:
	for face: String in p.tex:
		var f: Variant = p.tex[face]
		if f is Dictionary and SUBS.has(String((f as Dictionary).get("id", ""))):
			p.tex[face] = tx(String(f["id"]))
	if tint.is_empty() and p.js_keys.has("tint"):
		p.js_keys.remove_at(p.js_keys.find("tint"))
	return p


static func tb(x: float, z: float, y: float, w: float, d: float, h: float, side: String, tint: String,
		top: String = "") -> PixelPart:
	return fix(PixelKitHelpers.tb(x, z, y, w, d, h, side, tint, top), tint)


static func gb(x: float, z: float, y: float, w: float, d: float, h: float, tex: String, tint: String) -> PixelPart:
	return PixelKitHelpers.gb(x, z, y, w, d, h, tex, tint)


static func py(x: float, z: float, y: float, w: float, d: float, h: float, tex: String, tint: String) -> PixelPart:
	return PixelKitHelpers.py(x, z, y, w, d, h, tex, tint)


static func pbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	return tb(x, z, y, w, d, h, "pise_wall", t("wall"))


static func bbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	return tb(x, z, y, w, d, h, "brick_red", "", CAP)


static func chim(x: float, z: float, y: float, h: float) -> PixelPart:
	return tb(x, z, y, 0.8, 0.8, h, "stone_wall_plain", "", CAP)


static func post(x: float, z: float, y: float, h: float, tint: String) -> PixelPart:
	return tb(x, z, y, 0.6, 0.6, h, "clapboard", tint)


#ME:124 merlon ring on four sides; bk = brick swallowtail with a JS null tint (key kept, no colour).
static func par(x: float, z: float, y: float, w: float, d: float, bk: bool = false) -> Array:
	var side: String = "merlon_swallowtail" if bk else "merlon_step"
	var top: String = CAP if bk else ""
	var c: String = "" if bk else t("wall")
	var out: Array = [tb(x, z - d / 2 + 0.5, y, w, 1, 2, side, c, top), tb(x, z + d / 2 - 0.5, y, w, 1, 2, side, c, top),
		tb(x - w / 2 + 0.5, z, y, 1, d - 2, 2, side, c, top), tb(x + w / 2 - 0.5, z, y, 1, d - 2, 2, side, c, top)]
	for p: PixelPart in out:
		p.extra["no_top"] = true
		if bk:
			p.js_keys.append("tint")
	return out


#ME:67 card: zf is the front, the part sits 0.12 in front of it; sub-rect ids resolve here.
static func card(x: float, zf: float, y: float, w: float, h: float, tex: String, tint: String = "") -> PixelPart:
	var p: PixelPart = PixelKitBuildingHelpers.card(x, zf, y, w, h, tint, tex)
	p.tex = {"front": tx(tex)}
	return fix(p, tint)


static func fin(x: float, z: float, y: float) -> PixelPart:
	return PixelKitBuildingHelpers.fin(x, z, y)


static func dp(x: float, zf: float) -> PixelPart:
	return card(x, zf, 0, 2, 3, "door_plain")


static func door(x: float, zf: float) -> PixelPart:
	return card(x, zf, 0, 3, 4, "door_horseshoe")


#ME:99 lt: a pise_plain or other sub-rect texture becomes plain_white on a lathe.
static func lathe(x: float, z: float, y: float, w: float, h: float, prof: PackedVector2Array, tex: String,
		tint: String = "") -> PixelPart:
	var id: String = "plain_white" if tex.is_empty() or SUBS.has(tex) else tex
	return fix(PixelKitBuildingHelpers.lathe(x, z, y, PixelKitBuildingHelpers.prof(w / 2.0, h, prof), tint, id), tint)


static func cyl(x: float, z: float, y: float, w: float, h: float, tex: String, tint: String = "") -> PixelPart:
	return lathe(x, z, y, w, h, PixelKitBuildingHelpers.CYL, tex, tint)


static func cone(x: float, z: float, y: float, w: float, h: float, tex: String, tint: String = "") -> PixelPart:
	return lathe(x, z, y, w, h, PixelKitBuildingHelpers.CONE, tex, tint)


static func shift(parts: Array, dx: float, dz: float) -> Array:
	for p: PixelPart in parts:
		p.x += dx
		p.z += dz
	return parts


static func kt_shack() -> Array:
	return [3, 3, [tb(1.5, 1.5, 0, 3, 3, 3, "clapboard", t("wood")),
		tb(1.5, 1.5, 3, 3.4, 3.4, 0.5, "corrugated", t("tin"), "corrugated"), dp(1.5, 0)]]


static func kt_adobe() -> Array:
	var h: float = 4.0 if rn() < 0.5 else 3.0
	var o: Array = [pbox(2.5, 2, 0, 5, 4, h)] + par(2.5, 2, h, 5, 4) + [dp(2.5, 0)]
	for x: float in [1.0, 2.0, 3.0, 4.0]:
		o.append(card(x, 0, h - 1, 0.5, 0.5, "swatch_fence_end"))
	return [5, 4, o]


static func kt_falsefront() -> Array:
	var c: String = pk(pa("boards"))
	return [6, 6, [tb(3, 3.75, 0, 6, 4.5, 5, "clapboard", c), gb(3, 4, 5, 6.4, 4, 2, "roof_tile_s", t("tin")),
		tb(3, 1.53, 5, 6, 0.3, 3, "clapboard", c), card(3, 1.45, 5.6, 4, 2, "sign_board"),
		tb(3, 0.75, 3.4, 6, 1.5, 0.4, "clapboard", t("wood"), "clapboard"), post(0.4, 0.3, 0, 3.4, t("wood")),
		post(5.6, 0.3, 0, 3.4, t("wood")), dp(3, 1.5)]]


static func kt_saloon() -> Array:
	var o: Array = [tb(4, 3.75, 0, 8, 4.5, 7, "clapboard", pk(pa("boards"))),
		gb(4, 4, 7, 8.4, 4, 2, "roof_tile_s", t("tin")), tb(4, 1.53, 7, 8, 0.3, 2, "clapboard", t("wood")),
		card(4, 1.45, 7.3, 5, 2, "sign_board"), tb(4, 0.75, 3.4, 8, 1.5, 0.4, "clapboard", t("wood"), "clapboard"),
		card(4, 0.17, 3.8, 8, 1, "fence")]
	for x: float in [0.4, 4.0, 7.6]:
		o.append(post(x, 0.3, 0, 3.4, t("wood")))
	return [8, 6, o + [dp(4, 1.5)]]


static func kt_mission() -> Array:
	return [8, 10, [pbox(4.5, 6, 0, 6, 8, 6), gb(4.5, 6.1, 6, 6.4, 8.2, 2.5, "roof_tile_s", t("roof")),
		tb(4.5, 2.03, 6, 6, 0.3, 3, "pise_wall", t("wall")), card(4.5, 1.95, 7.6, 1.2, 1.2, CAP), door(4.5, 2),
		pbox(1, 2.8, 0, 2, 2, 10), py(1, 2.8, 10, 2.4, 2.4, 2, "roof_tile_s", t("roof"))]]


static func kt_watertower() -> Array:
	var o: Array = []
	for q: Array in [[0.8, 0.8], [3.2, 0.8], [0.8, 3.2], [3.2, 3.2]]:
		o.append(post(q[0], q[1], 0, 6, t("wood")))
	return [4, 4, o + [cyl(2, 2, 6, 4, 3, "clapboard", t("wood")), cone(2, 2, 9, 4.4, 1.5, "roof_tile_s", t("tin"))]]


static func kt_hacienda() -> Array:
	return [9, 8, [pbox(4.5, 6.5, 0, 9, 3, 4), gb(4.5, 6.5, 4, 9.4, 3.4, 1.5, "roof_tile_s", t("roof")),
		pbox(1.25, 3, 0, 2.5, 4, 3.5), pbox(7.75, 3, 0, 2.5, 4, 3.5),
		gb(1.25, 3, 3.5, 2.9, 4.4, 1.2, "roof_tile_s", t("roof")), gb(7.75, 3, 3.5, 2.9, 4.4, 1.2, "roof_tile_s", t("roof")),
		dp(4.5, 5), pbox(4.5, 0.4, 0, 4, 0.8, 1.5)]]


static func al_stuga() -> Array:
	return [3, 4, [tb(1.5, 2, 0, 3, 4, 3, "clapboard", pk([t("falu"), t("falu"), "#d8b040", "#e8e4dc"])),
		gb(1.5, 2, 3, 3.6, 4.4, 2, "roof_tile_s", t("roof")), dp(1.5, 0)]]


static func al_longhouse() -> Array:
	return [9, 5, [tb(4.5, 2.5, 0, 9, 4, 3, "clapboard", t("wood")), gb(4.5, 2.5, 3, 9.6, 5, 3.5, "thatch", t("turf")),
		dp(4.5, 0.5)]]


static func al_stave() -> Array:
	return [6, 6, [tb(3, 3, 0, 5, 5, 4, "clapboard", t("wood")), py(3, 3, 4, 6.4, 6.4, 2.5, "roof_tile_s", t("roof")),
		tb(3, 3, 5.5, 3, 3, 2.5, "clapboard", t("wood")), py(3, 3, 8, 4, 4, 2, "roof_tile_s", t("roof")),
		tb(3, 3, 9, 1.6, 1.6, 2, "clapboard", t("wood")), cone(3, 3, 11, 2, 5, "roof_tile_s", t("roof")), dp(3, 0.5)]]


static func al_ottoman() -> Array:
	return [6, 5, [tb(3, 2.75, 0, 5, 4.5, 3, "wall_window", t("stone")), tb(3, 2.5, 3, 6, 5, 3, "half_timber", ""),
		py(3, 2.5, 6, 6.6, 5.6, 2, "roof_tile_s", t("tile")), dp(3, 0.5)]]


static func al_mosque() -> Array:
	var o: Array = [tb(5, 5, 0, 8, 8, 5, "wall_window", t("stone")), cyl(5, 5, 5, 4, 1, "wall_window", t("stone")),
		lathe(5, 5, 6, 6, 3.5, DOME, "roof_tile_s", t("lead")), fin(5, 5, 9.4)]
	for x: float in [2.5, 7.5]:
		o.append(lathe(x, 2, 5, 2.5, 1.5, DOME, "roof_tile_s", t("lead")))
	for x: float in [0.75, 9.25]:
		o.append_array([cyl(x, 1, 0, 1.4, 14, "wall_window", t("stone")), cyl(x, 1, 10, 2, 0.6, "", t("stone")),
			cone(x, 1, 14, 1.4, 4, "roof_tile_s", t("lead"))])
	return [10, 9, o + [door(5, 1)]]


static func al_block() -> Array:
	var h: float = 6 + floorf(rn() * 3)
	return [6, 5, [tb(3, 2.5, 0, 6, 5, h, "wall_window", pk([t("block"), "#d8c8a0", "#a8c0c8"])),
		tb(3, 2.5, h, 6, 5, 0.6, "", "#8a8a8a"), dp(3, 0)]]


static func al_warehouse() -> Array:
	return [8, 5, [tb(4, 2.5, 0, 8, 5, 4, "clapboard", t("falu")), gb(4, 2.5, 4, 8.4, 5.4, 2, "roof_tile_s", t("roof")),
		card(4, 0, 0, 3, 3, "clapboard", t("wood"))]]


static func zk_minka() -> Array:
	return [4, 4, [tb(2, 2, 0, 4, 4, 2.5, "shoji_wall", ""), gb(2, 2, 2.5, 4.6, 4.6, 3, "thatch", t("thatch")), dp(2, 0)]]


static func zk_machiya() -> Array:
	return [5, 6, [tb(2.5, 3, 0, 5, 6, 3, "shoji_wall", ""), gb(2.5, 3, 3, 5.6, 6.6, 1, "roof_tile_s", t("roof")),
		tb(2.5, 3.6, 3, 5, 4.6, 2.5, "shoji_wall", ""), gb(2.5, 3.6, 5.5, 5.6, 5.2, 1.8, "roof_tile_s", t("roof")),
		dp(2.5, 0)]]


static func zk_shop() -> Array:
	var h: float = 4 + floorf(rn() * 3)
	return [4, 5, [tb(2, 2.5, 0, 4, 5, h, "strip_window", pk([t("gray"), t("plaster"), "#b8c0c4"])),
		tb(2, 2.5, h, 4, 5, 0.5, "", "#7a7a7a"), card(2, 0, h - 1.5, 2, 1, "sign_board", t("red")), dp(2, 0)]]


static func zk_temple() -> Array:
	return [9, 9, [tb(4.5, 4.5, 0, 9, 9, 1, "stone_tile", t("stone"), "stone_tile"), tb(4.5, 4.5, 1, 6, 6, 4, "shoji_wall", ""),
		py(4.5, 4.5, 5, 10, 10, 2, "roof_tile_s", t("roof")), tb(4.5, 4.5, 6, 4, 4, 1.5, "shoji_wall", ""),
		gb(4.5, 4.5, 7.5, 6, 5, 3, "roof_tile_s", t("roof")), tb(1.6, 1.6, 1, 0.6, 0.6, 4, "", t("red")),
		tb(7.4, 1.6, 1, 0.6, 0.6, 4, "", t("red"))]]


static func zk_pagoda() -> Array:
	var o: Array = [tb(2.5, 2.5, 0, 5, 5, 0.6, "stone_tile", t("stone"), "stone_tile")]
	var y: float = 0.6
	for i: int in 5:
		var w: float = 3.4 - i * 0.4
		o.append_array([tb(2.5, 2.5, y, w, w, 1.6, "shoji_wall", ""), py(2.5, 2.5, y + 1.6, w + 2, w + 2, 0.9, "roof_tile_s",
			t("roof"))])
		y += 2.1
	o.append(cyl(2.5, 2.5, y - 0.3, 0.4, 3, "", "#c9a040"))
	return [5, 5, o]


static func zk_castle() -> Array:
	return [9, 8, [tb(4.5, 4, 0, 9, 8, 3, "stone_tile", t("stone"), "stone_tile"),
		tb(4.5, 4, 3, 7, 6, 3, "wall_window", t("plaster")), py(4.5, 4, 6, 8.4, 7.4, 1.6, "roof_tile_s", t("roof")),
		tb(4.5, 4, 6.8, 5, 4, 2.5, "wall_window", t("plaster")), gb(4.5, 4, 9.3, 6, 5, 1.6, "roof_tile_s", t("roof")),
		tb(4.5, 4, 10.2, 3, 2.6, 2, "wall_window", t("plaster")), py(4.5, 4, 12.2, 4.4, 4, 2, "roof_tile_s", t("roof")),
		card(4.5, 0, 0, 2, 2.5, "door_plain")]]


static func zk_yagura() -> Array:
	return [3, 3, [tb(1.5, 1.5, 0, 3, 3, 2.5, "stone_tile", t("stone"), "stone_tile"),
		tb(1.5, 1.5, 2.5, 2.4, 2.4, 2.4, "wall_window", t("plaster")), py(1.5, 1.5, 4.9, 3.4, 3.4, 1.6, "roof_tile_s", t("roof"))]]


#ME:226 torii; along x = crossbar along x (road runs N-S), along z swaps x/z and w/d.
static func torii(along_x: bool) -> Array:
	var o: Array = []
	for b: Array in [[0.4, 0.5, 0, 0.6, 0.6, 5, t("red")], [4.6, 0.5, 0, 0.6, 0.6, 5, t("red")],
			[2.5, 0.5, 5, 6, 0.7, 0.6, "#2a2a2a"], [2.5, 0.5, 4, 4.6, 0.5, 0.4, t("red")]]:
		if along_x:
			o.append(tb(b[0], b[1], b[2], b[3], b[4], b[5], "", b[6]))
		else:
			o.append(tb(b[1], b[0], b[2], b[4], b[3], b[5], "", b[6]))
	return [5 if along_x else 1, 1 if along_x else 5, o]


static func zk_torii_x() -> Array:
	return torii(true)


static func zk_torii_z() -> Array:
	return torii(false)


static func su_cottage() -> Array:
	return [3, 4, [bbox(1.5, 2, 0, 3, 4, 3), gb(1.5, 2, 3, 3.4, 4.4, 1.6, "roof_tile_s", t("slate")), dp(1.5, 0)]]


static func su_terrace() -> Array:
	var o: Array = [bbox(5, 2, 0, 10, 4, 5), gb(5, 2, 5, 10.4, 4.4, 2, "roof_tile_s", "#4a4e58")]
	for x: float in [1.7, 5.0, 8.3]:
		o.append_array([chim(x, 2.2, 5.8, 2.2), dp(x, 0)])
	return [10, 4, o]


static func su_factory() -> Array:
	var o: Array = [bbox(5, 4, 0, 10, 8, 5)]
	for z: float in [1.35, 4.0, 6.65]:
		o.append(gb(5, z, 5, 10, 2.7, 1.8, "corrugated", t("iron")))
	return [10, 8, o + [cyl(8.5, 6.5, 0, 1.6, 15, "brick_red"), cyl(8.5, 6.5, 15, 1.8, 0.6, "", t("soot")),
		card(3, 0, 0, 3, 3, "corrugated", t("iron"))]]


static func su_gasholder() -> Array:
	var o: Array = [cyl(3, 3, 0, 6, 5, "corrugated", t("iron")), lathe(3, 3, 5, 6, 0.8, DOME, "corrugated", t("iron"))]
	for q: Array in [[0.4, 0.4], [5.6, 0.4], [0.4, 5.6], [5.6, 5.6]]:
		o.append(tb(q[0], q[1], 0, 0.4, 0.4, 6.5, "", t("soot")))
	return [6, 6, o]


static func su_casa() -> Array:
	var h: float = 6.0 if rn() < 0.4 else 4.0
	return [5, 5, [tb(2.5, 2.5, 0, 5, 5, h, "wall_window", t("stucco")), py(2.5, 2.5, h, 5.6, 5.6, 1.6, "roof_tile_s", t("terra")),
		card(2.5, 0, h - 2.2, 3, 0.6, "fence"), dp(2.5, 0)]]


static func su_cathedral() -> Array:
	return [9, 10, [tb(5, 6, 0, 7, 8, 7, "wall_window", t("stucco")), gb(5, 6, 7, 7.4, 8.4, 3, "roof_tile_s", t("terra")),
		tb(5, 6.5, 0, 9, 2.4, 6, "wall_window", t("stucco")), gb(5, 6.5, 6, 9.4, 2.8, 1.6, "roof_tile_s", t("terra")),
		tb(2, 2, 0, 3, 3, 14, "wall_window", t("stucco")), py(2, 2, 14, 3.4, 3.4, 1, "roof_tile_s", t("terra")),
		lathe(2, 2, 15, 2.4, 2.4, DOME, "roof_tile_s", t("terra")), fin(2, 2, 17.2), door(6, 2)]]


static func su_clocktower() -> Array:
	return [4, 4, [bbox(2, 2, 0, 3, 3, 13), tb(2, 2, 13, 3.6, 3.6, 1, "stone_wall_plain", "", CAP),
		card(2, 0.5, 10.5, 2, 2, "clock_face"), py(2, 2, 14, 3.6, 3.6, 5, "roof_tile_s", t("slate")), fin(2, 2, 18.6)]]


static func su_bastion() -> Array:
	return [4, 4, [cyl(2, 2, 0, 4, 7, "brick_red"), cyl(2, 2, 7, 4.4, 1, "", t("slate"))]]
