@tool
class_name PixelKitTemples extends RefCounted

#Temple kits (one per temple POI) and the landmarks lm_cave, lm_cave_snow, lm_college, lm_sky_city.
#Fixed colours; style is ignored. An exact landmark is built at EXACT_SCALE.

const IDS: PackedStringArray = ["lm_cave", "lm_cave_snow", "lm_college", "lm_sky_city", "t_dead", "t_dragons",
	"t_elements", "t_knowledge", "t_life", "t_monk", "t_night", "t_roserun", "t_shadows", "t_stars", "t_war"]
const EXACT_SCALE: float = 2.0
const STN: String = "stone_tile"
const WIN: String = "wall_window"
const ROOF: String = "roof_tile_s"
const PW: String = "plain_white"
const SLATE: String = "#3a4250"


static func ids() -> PackedStringArray:
	return IDS.duplicate()


static func build(id: String, _style: StringName, _rng: MapRng, _v: int) -> PixelModel:
	match id:
		"t_stars":
			return PixelKitCores.finish(id, 12.0, 12.0, t_stars())
		"t_roserun":
			return PixelKitCores.finish(id, 12.0, 11.0, t_roserun())
		"t_war":
			return PixelKitCores.finish(id, 12.0, 12.0, t_war())
		"t_monk":
			return PixelKitCores.finish(id, 12.0, 12.0, t_monk())
		"t_dragons":
			return PixelKitCores.finish(id, 12.0, 11.0, t_dragons())
		"t_knowledge":
			return PixelKitCores.finish(id, 13.0, 11.0, t_knowledge())
		"t_dead":
			return PixelKitCores.finish(id, 12.0, 12.0, t_dead())
		"t_shadows":
			return PixelKitCores.finish(id, 12.0, 12.0, t_shadows())
		"t_life":
			return PixelKitCores.finish(id, 12.0, 12.0, t_life())
		"t_night":
			return PixelKitCores.finish(id, 12.0, 12.0, t_night())
		"t_elements":
			return PixelKitCores.finish(id, 12.0, 12.0, t_elements())
		"lm_cave":
			return PixelKitCores.finish(id, 10.0 * EXACT_SCALE, 7.0 * EXACT_SCALE, scaled(lm_cave(), EXACT_SCALE))
		"lm_cave_snow":
			var o: Array[PixelPart] = lm_cave()
			o.append_array(lm_cave_snow_caps())
			return PixelKitCores.finish(id, 10.0 * EXACT_SCALE, 7.0 * EXACT_SCALE, scaled(o, EXACT_SCALE))
		"lm_college":
			return PixelKitCores.finish(id, 26.0, 22.0, lm_college())
		"lm_sky_city":
			return PixelKitSkyCity.build(id)
	push_error("PixelKitTemples: unknown id " + id)
	return null


static func tb(x: float, z: float, y: float, w: float, d: float, h: float, side: String, tint: String,
		top: String = "") -> PixelPart:
	return PixelKitHelpers.tb(x, z, y, w, d, h, side, tint, top)


#Stone box with a stone top (the JS S helper).
static func st(x: float, z: float, y: float, w: float, d: float, h: float, tint: String) -> PixelPart:
	return tb(x, z, y, w, d, h, STN, tint, STN)


static func py(x: float, z: float, y: float, w: float, d: float, h: float, t: String, tint: String) -> PixelPart:
	return PixelKitHelpers.py(x, z, y, w, d, h, t, tint)


static func gb(x: float, z: float, y: float, w: float, d: float, h: float, t: String, tint: String) -> PixelPart:
	return PixelKitHelpers.gb(x, z, y, w, d, h, t, tint)


#Every x, z, y, w, d and h times s.
static func scaled(parts: Array[PixelPart], s: float) -> Array[PixelPart]:
	for p: PixelPart in parts:
		p.x *= s
		p.z *= s
		p.y *= s
		p.w *= s
		p.d *= s
		p.h *= s
	return parts


static func t_stars() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.0, 0.0, 12.0, 12.0, 1.0, "#d8dce8"),
		PixelKitCores.cyl(6.0, 6.5, 1.0, 7.0, 5.0, WIN, "#e8ecf4"),
		PixelKitCores.lathe(6.0, 6.5, 6.0, 7.6, 4.0, PixelKitBuildingHelpers.DOME, "dome_rib", "#3a4a8a"),
		PixelKitCores.fin(6.0, 6.5, 9.8)]
	for c: Array in [[1.5, 1.5], [10.5, 1.5], [1.5, 10.5], [10.5, 10.5]]:
		o.append_array([st(c[0], c[1], 1.0, 0.8, 0.8, 6.0, "#e0e4f0"), py(c[0], c[1], 7.0, 0.9, 0.9, 1.0, PW, "#f2d33d")])
	return o


static func t_roserun() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 5.5, 0.0, 12.0, 11.0, 0.8, "#e8c8c8")]
	for k: int in 8:
		var a: float = float(k) / 8.0 * PI * 2.0
		o.append(tb(6.0 + cos(a) * 3.4, 5.5 + sin(a) * 3.4, 0.8, 0.6, 0.6, 4.0, "", "#f4e4e4"))
	o.append_array([PixelKitCores.cyl(6.0, 5.5, 4.8, 8.4, 0.8, "", "#f0d8d8"),
		PixelKitCores.lathe(6.0, 5.5, 5.6, 6.0, 2.6, PixelKitBuildingHelpers.DOME, "dome_rib", "#d86a8a"),
		PixelKitCores.fin(6.0, 5.5, 8.0)])
	for c: Array in [[1.2, 1.2], [10.8, 1.2], [1.2, 9.8], [10.8, 9.8], [1.2, 5.5], [10.8, 5.5]]:
		o.append(PixelKitHelpers.can(c[0], c[1], 0.8, 1.6, 1.4, 1.0, "#c84a6a"))
	return o


static func t_war() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.0, 0.0, 12.0, 12.0, 2.2, "#7a3a30"), st(6.0, 6.5, 2.2, 9.0, 9.0, 2.2, "#8a4434"),
		st(6.0, 7.0, 4.4, 6.0, 6.0, 2.2, "#9a4e3a"), PixelKitCores.bbox(6.0, 7.2, 6.6, 3.0, 3.0, 2.2),
		st(6.0, 0.8, 0.0, 3.0, 1.6, 2.2, "#6a3028")]
	for x: float in [0.8, 11.2]:
		o.append_array([st(x, 0.8, 0.0, 0.8, 0.8, 5.0, "#3a2a28"), py(x, 0.8, 5.0, 1.0, 1.0, 1.4, ROOF, "#a03020"),
			tb(x, 2.0, 2.2, 0.8, 0.8, 0.4, PW, "#ff8a2a")])
	return o


static func t_monk() -> Array[PixelPart]:
	var wl: String = "#c8b898"
	var hl: String = "#d0c0a0"
	var rf: String = "#8a4a30"
	var o: Array[PixelPart] = [st(6.0, 0.5, 0.0, 12.0, 1.0, 2.5, wl), st(6.0, 11.5, 0.0, 12.0, 1.0, 2.5, wl),
		st(0.5, 6.0, 0.0, 1.0, 10.0, 2.5, wl), st(11.5, 6.0, 0.0, 1.0, 10.0, 2.5, wl),
		PixelKitCores.card(6.0, 0.0, 0.0, 2.0, 2.4, "door_horseshoe"),
		st(6.0, 8.5, 0.0, 6.0, 4.0, 4.0, hl), gb(6.0, 8.5, 4.0, 6.4, 4.4, 2.5, ROOF, rf), st(10.0, 8.5, 0.0, 2.2, 2.2, 8.0, hl),
		py(10.0, 8.5, 8.0, 2.6, 2.6, 2.0, ROOF, rf),
		tb(3.0, 4.0, 0.0, 4.0, 3.0, 3.0, "clapboard", "#8a6a44"), gb(3.0, 4.0, 3.0, 4.4, 3.4, 1.4, ROOF, "#6a4a30"),
		PixelKitStylesA.chim(4.4, 4.6, 3.0, 2.4), PixelKitHelpers.can(8.0, 4.0, 0.0, 3.0, 3.0, 0.3, "#6a9a40")]
	for x: float in [2.0, 3.0, 4.0, 5.0]:
		o.append(PixelKitCores.cyl(x, 1.6, 0.0, 0.8, 1.0, "clapboard", "#7a5434"))
	return o


static func t_dragons() -> Array[PixelPart]:
	var red: String = "#c03a2a"
	var green: String = "#2a6a4a"
	var o: Array[PixelPart] = [st(6.0, 5.5, 0.0, 12.0, 11.0, 1.0, "#b0a090"), tb(6.0, 6.5, 1.0, 8.0, 6.0, 3.0, WIN, red),
		py(6.0, 6.5, 4.0, 10.0, 8.0, 1.6, ROOF, green), tb(6.0, 6.5, 5.6, 5.0, 4.0, 2.0, WIN, red),
		py(6.0, 6.5, 7.6, 7.0, 5.6, 1.6, ROOF, green), py(6.0, 6.5, 9.2, 3.0, 2.4, 1.6, ROOF, "#d8a020")]
	for x: float in [2.0, 10.0]:
		o.append_array([PixelKitCores.cyl(x, 1.6, 1.0, 0.9, 5.0, PW, "#3a9a5a"), PixelKitCores.fin(x, 1.6, 6.0)])
	return o


static func t_knowledge() -> Array[PixelPart]:
	var cream: String = "#f2ece0"
	var grey: String = "#8a8a7a"
	var o: Array[PixelPart] = [st(6.5, 5.5, 0.0, 13.0, 11.0, 1.0, "#e8e0d0"), tb(6.5, 6.5, 1.0, 9.0, 7.0, 5.0, WIN, "#e0d8c4"),
		gb(6.5, 2.4, 6.0, 12.0, 2.6, 2.0, "", cream), gb(6.5, 6.5, 6.0, 9.6, 7.6, 1.6, ROOF, grey),
		tb(11.0, 8.0, 1.0, 2.4, 2.4, 7.0, WIN, "#d8d0bc"), py(11.0, 8.0, 8.0, 2.8, 2.8, 1.6, ROOF, grey)]
	var x: float = 2.0
	while x <= 11.0:
		o.append(tb(x, 1.6, 1.0, 0.7, 0.7, 5.0, "", cream))
		x += 1.8
	return o


static func t_dead() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.0, 0.0, 12.0, 12.0, 0.8, "#5a5652"), py(6.0, 6.5, 0.8, 9.0, 9.0, 7.0, STN, "#6a6660"),
		PixelKitCores.card(6.0, 2.0, 0.8, 2.0, 2.4, "door_horseshoe")]
	for x: float in [1.5, 10.5]:
		o.append_array([st(x, 1.5, 0.8, 0.8, 0.8, 5.0, "#3a3836"), py(x, 1.5, 5.8, 0.9, 0.9, 0.8, STN, "#3a3836")])
		for z: float in [4.5, 7.0, 9.5]:
			o.append(st(x, z, 0.8, 1.2, 2.0, 0.8, "#8a8680"))
	return o


static func t_shadows() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.5, 0.0, 9.0, 8.0, 6.0, "#2e2a36"), gb(6.0, 6.5, 6.0, 9.4, 8.4, 3.0, ROOF, "#3a3048"),
		PixelKitCores.card(6.0, 2.4, 3.0, 1.6, 2.0, "window_glow", "#9a5aff")]
	for c: Array in [[1.5, 2.0, 10.0], [10.5, 2.0, 10.0], [6.0, 1.5, 14.0], [1.5, 11.0, 8.0], [10.5, 11.0, 8.0]]:
		o.append_array([st(c[0], c[1], 0.0, 1.6, 1.6, c[2], "#26222e"), py(c[0], c[1], c[2], 1.8, 1.8, 5.0, ROOF, "#5a3a7a")])
	return o


static func t_life() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.0, 0.0, 12.0, 12.0, 1.0, "#f2eee4"), tb(6.0, 2.6, 1.0, 5.0, 2.4, 0.2, PW, "#5aa8d8"),
		tb(6.0, 7.5, 1.0, 1.4, 1.4, 4.0, "bark_g", "#7a5a3a", "bark_g"),
		PixelKitHelpers.can(6.0, 7.5, 5.0, 8.0, 7.0, 2.4, "#4aa848"), PixelKitHelpers.can(6.0, 7.5, 7.4, 5.6, 5.0, 1.4, "#5ab858"),
		PixelKitHelpers.can(6.0, 7.5, 8.8, 3.0, 3.0, 0.8, "#6ac868")]
	for c: Array in [[1.8, 10.4], [10.2, 10.4]]:
		o.append_array([PixelKitCores.cyl(c[0], c[1], 1.0, 2.0, 2.4, PW, "#f2f0e8"),
			py(c[0], c[1], 3.4, 2.4, 2.4, 1.2, ROOF, "#d8c890")])
	return o


static func t_night() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 7.0, 0.0, 6.0, 10.0, 6.0, "#3a3a4a"), gb(6.0, 7.0, 6.0, 6.4, 10.4, 3.6, ROOF, "#24242e")]
	for x: float in [2.2, 9.8]:
		o.append_array([st(x, 1.6, 0.0, 2.4, 2.4, 12.0, "#30303e"), py(x, 1.6, 12.0, 2.6, 2.6, 7.0, ROOF, "#1e1e28")])
	o.append_array([PixelKitCores.card(6.0, 1.9, 6.0, 2.0, 2.0, "window_glow", "#7a8aff"),
		PixelKitCores.card(6.0, 1.9, 0.0, 2.0, 3.0, "door_horseshoe")])
	return o


static func t_elements() -> Array[PixelPart]:
	var o: Array[PixelPart] = [st(6.0, 6.0, 0.0, 12.0, 12.0, 0.5, "#c8c0b0"),
		PixelKitCores.cyl(6.0, 6.0, 0.5, 5.0, 4.0, WIN, "#e8e0d0"),
		PixelKitCores.lathe(6.0, 6.0, 4.5, 5.6, 3.0, PixelKitBuildingHelpers.DOME, "dome_rib", "#d8c890"),
		PixelKitCores.fin(6.0, 6.0, 7.4)]
	for c: Array in [[1.6, 1.6, "#c84a2a"], [10.4, 1.6, "#3a7ac8"], [1.6, 10.4, "#7a6a3a"], [10.4, 10.4, "#e8eef4"]]:
		o.append_array([PixelKitCores.cyl(c[0], c[1], 0.5, 2.4, 8.0, STN, c[2]),
			PixelKitCores.cone(c[0], c[1], 8.5, 2.8, 3.0, ROOF, c[2])])
	return o


#Unscaled; the R helper is rk with a default tint.
static func lm_cave() -> Array[PixelPart]:
	var o: Array[PixelPart] = []
	for r: Array in [[1.4, 3.0, 0.0, 2.8, 5.0, 3.6, "#5e5650"], [8.6, 3.0, 0.0, 2.8, 5.0, 3.4, "#5e5650"],
			[5.0, 4.6, 0.0, 4.4, 2.6, 4.4, "#686058"], [5.0, 1.6, 3.0, 5.6, 2.4, 1.6, "#746c64"],
			[3.2, 1.2, 0.0, 1.0, 1.6, 3.2, "#6e6660"], [6.8, 1.2, 0.0, 1.0, 1.6, 3.1, "#6e6660"]]:
		o.append(PixelKitHelpers.rk(r[0], r[1], r[2], r[3], r[4], r[5], r[6]))
	o.append_array([tb(5.0, 1.6, 0.0, 2.8, 1.6, 3.0, PW, "#0e0b10", PW), tb(5.0, 0.9, 0.0, 2.4, 0.2, 2.6, PW, "#1c1418", PW)])
	for r: Array in [[4.3, 0.9, 2.5, 0.4, 0.3, 0.5, "#544c46"], [5.7, 0.9, 2.4, 0.4, 0.3, 0.6, "#544c46"],
			[5.0, 0.9, 2.6, 0.3, 0.3, 0.4, "#4a423e"], [0.6, 0.6, 0.0, 1.2, 1.2, 0.9, "#7a726a"],
			[9.4, 0.8, 0.0, 1.4, 1.2, 1.1, "#7a726a"], [2.6, 5.6, 3.6, 2.2, 1.6, 1.2, "#625a54"],
			[7.6, 5.4, 3.4, 2.0, 1.6, 1.0, "#625a54"]]:
		o.append(PixelKitHelpers.rk(r[0], r[1], r[2], r[3], r[4], r[5], r[6]))
	return o


#Snow caps pushed onto lm_cave.
static func lm_cave_snow_caps() -> Array[PixelPart]:
	return [tb(1.4, 3.2, 3.6, 2.6, 4.4, 0.4, PW, "#eef2f6", PW), tb(8.6, 3.2, 3.4, 2.6, 4.4, 0.4, PW, "#eef2f6", PW),
		tb(5.0, 4.6, 4.4, 4.2, 2.4, 0.4, PW, "#e4eaf0", PW), tb(5.0, 1.6, 4.6, 5.4, 2.2, 0.35, PW, "#f4f7fa", PW),
		tb(2.6, 5.6, 4.8, 2.0, 1.4, 0.3, PW, "#eef2f6", PW)]


#Windowed wall with a stone top (the JS Wn helper).
static func wn(x: float, z: float, y: float, w: float, d: float, h: float, tint: String = "#9a948c") -> PixelPart:
	return tb(x, z, y, w, d, h, WIN, tint, STN)


static func lm_college() -> Array[PixelPart]:
	var grass: String = "#5a8a44"
	var tower: String = "#a29c94"
	var o: Array[PixelPart] = [st(13.0, 11.0, 0.0, 26.0, 22.0, 0.3, "#7a7670"),
		wn(13.0, 13.5, 0.0, 6.0, 13.0, 7.0), gb(13.0, 13.5, 7.0, 6.4, 13.4, 4.0, ROOF, SLATE),
		wn(13.0, 12.0, 0.0, 14.0, 4.0, 6.4, "#948e86"), gb(13.0, 12.0, 6.4, 14.4, 4.4, 3.4, ROOF, SLATE),
		st(13.0, 20.6, 0.0, 4.4, 2.2, 6.0, "#8a847c"), py(13.0, 20.6, 6.0, 4.6, 2.4, 2.6, ROOF, SLATE)]
	for x: float in [10.4, 15.6]:
		o.append_array([st(x, 6.4, 0.0, 2.6, 2.6, 12.0, tower), st(x, 6.4, 12.0, 2.2, 2.2, 1.2, "#b0aaa2"),
			py(x, 6.4, 13.2, 2.2, 2.2, 7.0, ROOF, SLATE), tb(x, 5.05, 4.0, 1.0, 0.2, 3.0, WIN, "#c8a040", STN)])
	o.append_array([st(13.0, 5.6, 0.0, 2.6, 1.2, 6.0, tower), tb(13.0, 4.95, 0.0, 1.6, 0.2, 2.6, PW, "#2a2026", PW),
		tb(13.0, 4.95, 3.4, 1.8, 0.2, 1.8, WIN, "#c8a040", STN), py(13.0, 13.5, 11.0, 1.4, 1.4, 5.0, ROOF, SLATE)])
	for z: float in [9.2, 15.0, 17.6]:
		for x: float in [9.2, 16.8]:
			o.append_array([st(x, z, 0.0, 1.6, 0.8, 4.6, "#7e7872"), py(x, z, 4.6, 0.8, 0.8, 1.4, ROOF, SLATE)])
	o.append_array([wn(4.6, 7.0, 0.0, 7.6, 2.4, 4.4), gb(4.6, 7.0, 4.4, 8.0, 2.8, 2.0, ROOF, SLATE),
		wn(1.4, 12.5, 0.0, 2.4, 8.6, 4.4), gb(1.4, 12.5, 4.4, 2.8, 9.0, 2.0, ROOF, SLATE),
		wn(4.6, 18.0, 0.0, 7.6, 2.4, 4.4), gb(4.6, 18.0, 4.4, 8.0, 2.8, 2.0, ROOF, SLATE),
		wn(7.6, 12.5, 0.0, 1.6, 8.6, 3.2, "#8a847c"), PixelKitHelpers.can(4.6, 12.5, 0.3, 4.2, 8.4, 0.1, grass),
		st(4.6, 12.5, 0.4, 1.0, 1.0, 1.2, "#b0aaa2"), py(1.4, 7.0, 6.4, 2.0, 2.0, 3.0, ROOF, SLATE)])
	o.append_array([wn(22.2, 9.0, 0.0, 6.4, 4.4, 5.4), gb(22.2, 9.0, 5.4, 6.8, 4.8, 3.0, ROOF, SLATE),
		st(22.6, 17.0, 0.0, 3.0, 3.0, 13.0, tower), tb(22.6, 15.45, 9.0, 1.2, 0.2, 2.0, PW, "#2a2026", PW),
		py(22.6, 17.0, 13.0, 3.4, 3.4, 5.0, ROOF, SLATE), wn(20.0, 13.4, 0.0, 2.2, 4.0, 3.6),
		gb(20.0, 13.4, 3.6, 2.6, 4.4, 1.6, ROOF, SLATE)])
	o.append_array([st(13.0, 1.2, 0.0, 6.0, 2.0, 3.6, "#8e8a86"), tb(13.0, 0.15, 0.0, 2.0, 0.2, 2.4, PW, "#2a2026", PW),
		st(10.4, 1.2, 3.6, 0.9, 1.6, 0.8, "#8e8a86"), st(13.0, 1.2, 3.6, 0.9, 1.6, 0.8, "#8e8a86"),
		st(15.6, 1.2, 3.6, 0.9, 1.6, 0.8, "#8e8a86"), PixelKitHelpers.can(21.0, 3.0, 0.3, 8.0, 4.0, 0.1, grass),
		PixelKitHelpers.can(5.0, 2.6, 0.3, 7.0, 3.0, 0.1, grass)])
	return o
