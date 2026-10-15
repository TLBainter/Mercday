@tool
class_name PixelKitCivic extends RefCounted

#Train station (ME:280-292) and dock, harbor, shipyard per nation suite (ME:293-345). Docks are built in a shore frame
#(x = u along the shore, z = v out over the water) with the JS key order, then turned by orient to face the water side.

const U: String = PixelKitBuildingHelpers.UNSET
const DIRS: PackedStringArray = ["s", "n", "e", "w"]
const DOCKS: PackedStringArray = ["dock", "harbor", "shipyard"]
#Dock "_l<level>" copies for plot levels DOCK_LEVEL_MIN..DOCK_LEVEL_MAX; ME:1170 wl parts start WL_LIFT over the water.
const DOCK_LEVEL_MIN := 4
const DOCK_LEVEL_MAX := 7
const WL_LIFT: float = 0.04
#Dock deck plank thickness over the water line; stair steps rise at most STEP_RISE over at most STAIR_RUN along v.
const DECK_TOP: float = 0.5
const STEP_RISE: float = 1.0
const STEP_RUN: float = 0.5
const STAIR_RUN: float = 8.0
const UBX: String = "kind,y,h,tint,tex,x,z,w,d"
const STN_ROOF: String = "#4a4e58"
const STN_CANOPY: String = "#46505c"
const STN_PLAT: String = "#b8b0a4"
const STN_POST: String = "#3a3e44"
#wall tex, wt, roof, rt, quay tex, qt, hull, sail, funnel, tower, lt or ct; "" is a JS null
const DSUITE: Dictionary = {
	"buern": ["pise_wall", "wall", "flat", "", "pise_wall", "wall", "#6e4a2c", "#f2ead8", "", "light", "wall"],
	"vaernebo": ["pise_wall", "wall", "dome", "", "pise_wall", "wall", "#5e4030", "#f2ead8", "", "light", "wall"],
	"rossade": ["pise_wall", "wall", "pyr", "roof", "stone_tile", "#b8b0a4", "#4a3a30", "#e8e0d0", "", "light", "#e8e2d6"],
	"kathaya": ["clapboard", "wood", "gable", "tin", "clapboard", "wood", "#8a5a3a", "#f2ede0", "", "crane", "wood"],
	"aldurstein": ["clapboard", "falu", "gable", "roof", "stone_tile", "stone", "#3a3e44", "#f2f0ea", "", "crane",
		"#c9a040"],
	"zukei": ["shoji_wall", "", "gable", "roof", "stone_tile", "stone", "#6a4a30", "#d8c8a0", "", "light", "plaster"],
	"suorr": ["brick_red", "", "gable", "slate", "stone_tile", "#9a948c", "#2e3238", "", "#b03a32", "crane", "iron"],
	"miliim": ["pise_wall", "mud", "thatch", "", "pise_wall", "mud", "#5a3a22", "#e8dcc0", "", "", ""],
	"aerdis": ["wall_window", "white", "gable", "slate", "stone_tile", "stone", "#2f5a3a", "#f2f0e8", "", "light", "white"],
	"copari": ["corrugated", "rust", "gable", "iron", "brick_red", "", "#3a3632", "", "#2a2a2a", "crane", "rust"],
}
enum { WALL, WT, ROOF, RT, QUAY, QT, HULL, SAIL, FUNNEL, TOWER, TC }


static func ids() -> PackedStringArray:
	var base: PackedStringArray = []
	for k: String in DOCKS:
		for dr: String in DIRS:
			base.append(k + "_" + dr)
			for lv: int in range(DOCK_LEVEL_MIN, DOCK_LEVEL_MAX + 1):
				base.append(k + "_" + dr + "_l%d" % lv)
	var out: PackedStringArray = base.duplicate()
	for dr: String in DIRS:
		out.append("station_" + dr)
	for st: String in PixelKitBuildingHelpers.PALS:
		if st != "buern":
			for id: String in base:
				out.append(id + "@" + st)
	return out


static func build(id: String, style: StringName, rng: MapRng, _v: int) -> PixelModel:
	var at: PackedStringArray = id.split("@")
	var t: String = at[1] if at.size() > 1 else String(style)
	var bits: PackedStringArray = at[0].split("_")
	if bits.size() < 2 or not DIRS.has(bits[1]):
		return null
	var dr: String = bits[1].to_upper()
	if bits[0] == "station":
		return station(dr)
	if not DOCKS.has(bits[0]):
		return null
	var s: Array = DSUITE.get(t, DSUITE["buern"])
	var p: Array[PixelPart] = []
	var wd: Vector2 = Vector2.ZERO
	var dy: float = deck_rise(int(bits[2].substr(1))) if bits.size() > 2 else 0.0
	match bits[0]:
		"dock":
			wd = dock(s, t, rng, p, dy)
		"harbor":
			wd = harbor(s, t, p)
		"shipyard":
			wd = shipyard(s, t, p)
	orient(wd.x, wd.y, dr, p)
	if bits.size() > 2:
		for q: PixelPart in p:
			if q.extra.has("wl"):
				q.y -= dy
			if q.extra.has("toDeck"):
				q.h += dy
	var ns: bool = dr == "S" or dr == "N"
	return PixelKitHelpers.model(wd.x if ns else wd.y, wd.y if ns else wd.x, p, false)


#ME:1171 part units from the plot level top down to the dock water line WL.
static func deck_rise(level: int) -> float:
	return (MapSpace.level_to_y(level) - MapSpace.height_to_y(MapConst.WATER_H) - WL_LIFT) / PixelPrim.KY


#The deck plank and piles ride the water line in "_l<n>" copies; dy is that copy's deck_rise, 0 for the plain preview.
static func dock(s: Array, t: String, rng: MapRng, p: Array[PixelPart], dy: float) -> Vector2:
	shed(p, 3, 2.5, 5, 4, 3, s, t)
	p.append(PixelKitBuildingHelpers.flag(ubx(7, 9, 0, 2.2, 10, DECK_TOP, "deck_plank", "#9a7048"), "wl", "tex"))
	piles(p, 7, 6, 13, 0.9)
	boat(p, 4.4, 10.5, 5, s, false)
	if PixelKitBuildingHelpers.rnd(rng) < 0.6:
		boat(p, 9.2, 11.5, 3.4, s, false)
	stairs(p, 7, 4, 2.2, dy - DECK_TOP)
	return Vector2(10, 14)


#Solid steps from the plot top at the shore edge v down to a deck top drop units lower; none when drop <= 0.
static func stairs(p: Array[PixelPart], u: float, v: float, wu: float, drop: float) -> void:
	if drop <= 0.0:
		return
	var n: int = ceili(drop / STEP_RISE)
	var run: float = minf(STEP_RUN, STAIR_RUN / n)
	for i: int in n:
		p.append(ubx(u, v + (i + 0.5) * run, -drop, wu, run, drop * (n - i) / n, "deck_plank", "#9a7048"))


static func harbor(s: Array, t: String, p: Array[PixelPart]) -> Vector2:
	var qt: String = dt(t, s[QT])
	shed(p, 5, 3.2, 9, 5, 4, s, t)
	p.append(deck(ubx(7, 8, -0.3, 14, 2, 0, s[QUAY], qt)))
	p.append(deck(ubx(12.2, 11, -0.3, 2, 4, 0, s[QUAY], qt)))
	for u: float in [2.0, 6.0, 10.0]:
		p.append(ubx(u, 8.6, 0, 0.4, 0.4, 0.6, "plain_white", "#2a2a2a"))
	boat(p, 6, 10.6, 8, s, true)
	tower(p, 12.2, 11.6, s, t)
	return Vector2(14, 13)


static func shipyard(s: Array, t: String, p: Array[PixelPart]) -> Vector2:
	var gt: String = dt(t, s[TC]) if s[TOWER] == "crane" else ""
	gt = "#6a6e72" if gt.is_empty() else gt
	shed(p, 3, 3, 5, 5, 4, s, t)
	p.append(deck(ubx(8.5, 9, -0.3, 4, 10, 0, "deck_plank", "#7a6a58")))
	p.append(ubx(8.5, 9, 0, 2.4, 7, 1.6, "deck_plank", s[HULL]))
	for v: float in [6.0, 7.5, 9.0, 10.5, 12.0]:
		p.append(ubx(8.5, v, 1.6, 2.8, 0.3, 1.4, "plain_white", "#8a6240"))
	for v: float in [5.5, 12.5]:
		p.append_array([ubx(6.2, v, 0, 0.5, 0.5, 6, "plain_white", gt), ubx(10.8, v, 0, 0.5, 0.5, 6, "plain_white", gt),
			ubx(8.5, v, 6, 5.2, 0.5, 0.5, "plain_white", gt)])
	p.append_array([ubx(6.2, 9, 6, 0.5, 7.5, 0.5, "plain_white", gt), ubx(10.8, 9, 6, 0.5, 7.5, 0.5, "plain_white", gt),
		ubx(8.5, 8, 5.5, 1.2, 1.2, 0.8, "plain_white", "#3a3e44")])
	return Vector2(12, 14)


#ME:333 dTint: "" (null) stays null, a "#" colour is itself, else the palette key or null
static func dt(t: String, k: String) -> String:
	if k.is_empty() or k.begins_with("#"):
		return k
	return PixelKitBuildingHelpers.pal(t, k)


static func shed(p: Array[PixelPart], u: float, v: float, wu: float, wv: float, h: float, s: Array, t: String) -> void:
	var wt: String = dt(t, s[WT])
	p.append(ubx(u, v, 0, wu, wv, h, s[WALL], wt, ""))
	match String(s[ROOF]):
		"gable", "pyr":
			p.append(uroof(StringName(s[ROOF]), u, v, h, wu + 0.4, wv + 0.4, 1.8, "roof_tile_s", dt(t, s[RT])))
		"thatch":
			p.append(uroof(&"gable", u, v, h, wu + 0.6, wv + 0.6, 2.2, "thatch", PixelKitBuildingHelpers.pal(t, "thatch")))
		_:
			p.append(ubx(u, v, h, wu, wv, 0.5, "", wt))
			if s[ROOF] == "dome":
				p.append(ulathe(u, v, h + 0.5, minf(wu, wv) * 0.6, 1.6, PixelKitBuildingHelpers.DOME, "roof_tile_s",
					PixelKitBuildingHelpers.pal(t, "dome")))


#ME:340 boat; along_u lays it along the shore
static func boat(p: Array[PixelPart], u: float, v: float, n: float, s: Array, along_u: bool) -> void:
	var bw: float = 1.8
	var o: Array[PixelPart] = [ubx(u, v, 0, n if along_u else bw, bw if along_u else n, 1, "deck_plank", s[HULL]),
		ubx(u, v, 1, n - 0.6 if along_u else bw - 0.6, bw - 0.6 if along_u else n - 0.6, 0.15, "deck_plank", "#c8a878")]
	if not String(s[FUNNEL]).is_empty():
		o.append(ubx(u, v, 1, n * 0.35 if along_u else 1.2, 1.2 if along_u else n * 0.35, 1, "wall_window", "#e8e4dc"))
		o.append(ulathe(u, v, 0, 0.8, 3, PixelKitBuildingHelpers.CYL, "plain_white", s[FUNNEL]))
		o.append(ulathe(u, v, 2, 0.8, 1.2, PixelKitBuildingHelpers.CYL, "plain_white", s[FUNNEL]))
	else:
		o.append(ubx(u, v, 1, 0.25, 0.25, n * 0.9 + 1, "plain_white", "#5a3d24"))
		if not String(s[SAIL]).is_empty():
			o.append(ubx(u, v, 2.2, n * 0.6 if along_u else 0.15, 0.15 if along_u else n * 0.6, n * 0.6, "plain_white", s[SAIL]))
	for q: PixelPart in o:
		if q.kind == &"lathe":
			q.y += 1.0
			PixelKitBuildingHelpers.flag(q, "wl", "x")
		else:
			PixelKitBuildingHelpers.flag(q, "wl", "tex")
	p.append_array(o)


static func piles(p: Array[PixelPart], u: float, v0: float, v1: float, gap: float) -> void:
	var v: float = v0
	while v <= v1:
		for du: float in [-gap, gap]:
			p.append(PixelKitBuildingHelpers.flag(ubx(u + du, v, -0.5, 0.35, 0.35, 0.5, "plain_white", "#4a3226"), "wl", "tex"))
		v += 2.0


static func tower(p: Array[PixelPart], u: float, v: float, s: Array, t: String) -> void:
	if s[TOWER] == "light":
		var c: String = dt(t, s[TC])
		c = "#f0ece0" if c.is_empty() else c
		p.append_array([ulathe(u, v, 0, 1.8, 6, PixelKitBuildingHelpers.CYL, "plain_white", c),
			ulathe(u, v, 3, 1.9, 0.6, PixelKitBuildingHelpers.CYL, "plain_white", "#b03a32"),
			ulathe(u, v, 6, 1.4, 1, PixelKitBuildingHelpers.CYL, "window_glow", U),
				ulathe(u, v, 7, 1.8, 1.2, PixelKitBuildingHelpers.CONE, "roof_tile_s", "#3a3e44")])
	elif s[TOWER] == "crane":
		var c: String = dt(t, s[TC])
		c = "#8a6a3a" if c.is_empty() else c
		p.append_array([ubx(u, v, 0, 1.4, 1.4, 6, "plain_white", c), ubx(u, v - 1.5, 6, 0.6, 5, 0.6, "plain_white", c),
			ubx(u, v + 1.4, 5.4, 1, 1, 1, "plain_white", "#3a3e44"), ubx(u, v - 3.6, 3, 0.15, 0.15, 3, "plain_white", "#2a2a2a")])


#ME:331 ubx in the shore frame: x z w d hold u v wu wv until orient
static func ubx(u: float, v: float, y: float, wu: float, wv: float, h: float, side: String, tint: String,
		top: String = "-") -> PixelPart:
	return PixelKitBuildingHelpers.part(&"box", UBX, [y, h, u, v, wu, wv], tint,
		PixelKitBuildingHelpers.faces("top,front,left,right", [side if top == U else top, side]))


static func uroof(kind: StringName, u: float, v: float, y: float, wu: float, wv: float, h: float, tex_id: String,
		tint: String) -> PixelPart:
	return PixelKitBuildingHelpers.part(kind, UBX, [y, h, u, v, wu, wv], tint, PixelKitBuildingHelpers.faces("s,n,l,r", [tex_id]))


static func ulathe(u: float, v: float, y: float, w: float, h: float, unit: PackedVector2Array, tex_id: String,
		tint: String) -> PixelPart:
	var q: PixelPart = PixelKitBuildingHelpers.lathe_w(u, v, y, w, h, unit, tex_id, tint)
	var ks: PackedStringArray = UBX.split(",")
	ks.insert(ks.find("tint"), "prof")
	if tint == U:
		ks.remove_at(ks.find("tint"))
	q.js_keys = ks
	return q


static func deck(q: PixelPart) -> PixelPart:
	return PixelKitBuildingHelpers.flag(PixelKitBuildingHelpers.flag(q, "wl", "tex"), "toDeck", "tex")


#ME:334 orient: the water side faces dir
static func orient(wu: float, dv: float, dr: String, p: Array[PixelPart]) -> void:
	for q: PixelPart in p:
		var u: float = q.x
		var v: float = q.z
		var a: float = q.w
		if dr == "S":
			q.z = dv - v
		elif dr == "E" or dr == "W":
			q.x = v if dr == "E" else dv - v
			q.z = wu - u
			q.w = q.d
			q.d = a


static func station(dr: String) -> PixelModel:
	var p: Array[PixelPart] = []
	var ns: bool = dr == "S" or dr == "N"
	var f: float = -1.0 if dr == "S" or dr == "W" else 1.0
	var a: float = 1.0 if dr == "S" or dr == "W" else 5.0
	var c: float = 4.0 if dr == "S" or dr == "W" else 2.0
	if ns:
		p.append_array([PixelKitBuildingHelpers.box(6, a, 0, 12, 2, 0.6, "stone_tile", STN_PLAT, "stone_tile"),
			PixelKitBuildingHelpers.box(6, a, 3.2, 12.4, 2.2, 0.3, "corrugated", STN_CANOPY, "corrugated")])
		for x: float in [0.8, 4.0, 8.0, 11.2]:
			p.append(PixelKitBuildingHelpers.box(x, a + 0.6 * f, 0.6, 0.4, 0.4, 2.6, "", STN_POST))
		p.append_array([bbox(6, c, 0, 10, 4, 4),
			PixelKitBuildingHelpers.roofp(&"gable", 6, c, 4, 10.4, 4.4, 2, "roof_tile_s", STN_ROOF),
			bbox(6, c, 4, 2.4, 2.4, 4.2), PixelKitBuildingHelpers.roofp(&"pyr", 6, c, 8.2, 3, 3, 2.2, "roof_tile_s", STN_ROOF),
			PixelKitBuildingHelpers.card(6, c - 1.2, 6.2, 1.4, 1.4, U, "clock_face"),
				PixelKitBuildingHelpers.card(3.5, c - 2, 3.2, 3, 1, U, "sign_board"),
			PixelKitBuildingHelpers.card(2, c - 2, 0, 2, 3, U, "door_plain"),
				PixelKitBuildingHelpers.card(10, c - 2, 0, 2, 3, U, "door_plain")])
		return PixelKitHelpers.model(12, 6, p, false)
	p.append_array([PixelKitBuildingHelpers.box(a, 6, 0, 2, 12, 0.6, "stone_tile", STN_PLAT, "stone_tile"),
		PixelKitBuildingHelpers.box(a, 6, 3.2, 2.2, 12.4, 0.3, "corrugated", STN_CANOPY, "corrugated")])
	for z: float in [0.8, 4.0, 8.0, 11.2]:
		p.append(PixelKitBuildingHelpers.box(a + 0.6 * f, z, 0.6, 0.4, 0.4, 2.6, "", STN_POST))
	p.append_array([bbox(c, 6, 0, 4, 10, 4),
		PixelKitBuildingHelpers.roofp(&"pyr", c, 3.5, 4, 4.4, 5.2, 2, "roof_tile_s", STN_ROOF),
		PixelKitBuildingHelpers.roofp(&"pyr", c, 8.5, 4, 4.4, 5.2, 2, "roof_tile_s", STN_ROOF), bbox(c, 6, 4, 2.4, 2.4, 4.2),
		PixelKitBuildingHelpers.roofp(&"pyr", c, 6, 8.2, 3, 3, 2.2, "roof_tile_s", STN_ROOF),
			PixelKitBuildingHelpers.card(c, 4.8, 6.2, 1.4, 1.4, U, "clock_face"),
		PixelKitBuildingHelpers.card(c, 1, 0, 2, 3, U, "door_plain"), PixelKitBuildingHelpers.card(c, 1, 3.2, 3, 1, U, "sign_board")])
	return PixelKitHelpers.model(6, 12, p, false)


static func bbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	return PixelKitBuildingHelpers.box(x, z, y, w, d, h, "brick_red", U, "sw1")
