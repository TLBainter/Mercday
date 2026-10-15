@tool
class_name PixelKitStylesB extends RefCounted

#Nation style kits of ME:238-283 (miliim, aerdis, copari) in ME part order; part makers live in PixelKitStylesA.
#ml_bridge and ml_citadel belong to PixelKitForts.

const IDS: PackedStringArray = ["ml_rondavel", "ml_granary", "ml_compound", "ml_mudhouse", "ml_market", "ml_mosque",
	"ml_palace", "ml_tower", "ae_cottage", "ae_longcottage", "ae_pub", "ae_terrace", "ae_chapel", "ae_roundtower",
	"ae_wizard", "ae_keep", "co_shack", "co_tenement", "co_mansard", "co_victorian", "co_warehouse", "co_bauhaus",
	"co_colonial"]
const FLAG := "#e04040"


static func ids() -> PackedStringArray:
	var out: PackedStringArray = IDS.duplicate()
	out.sort()
	return out


static func build(id: String, _style: StringName, rng: MapRng, _v: int) -> PixelModel:
	return PixelKitStylesA.assemble(PixelKitStylesB.new(), id, rng)


static func t(k: String) -> String:
	return PixelKitStylesA.t(k)


static func ml_rondavel() -> Array:
	return [3, 3, [PixelKitStylesA.cyl(1.5, 1.5, 0, 3, 2.5, "pise_wall", PixelKitStylesA.pk([t("mud"), t("ochre"), t("lime")])),
		PixelKitStylesA.cone(1.5, 1.5, 2.5, 3.8, 2.8, "thatch", t("thatch"))]]


static func ml_granary() -> Array:
	return [2, 2, [PixelKitStylesA.cyl(1, 1, 0, 1, 0.8, "", t("wood")), PixelKitStylesA.cyl(1, 1, 0.8, 2, 2, "pise_wall",
		t("mud")),
		PixelKitStylesA.cone(1, 1, 2.8, 2.6, 2, "thatch", t("thatch"))]]


static func ml_compound() -> Array:
	var o: Array = [PixelKitStylesA.pbox(2, 0.4, 0, 4, 0.8, 2), PixelKitStylesA.pbox(7, 0.4, 0, 2, 0.8, 2),
		PixelKitStylesA.pbox(4, 6.6, 0, 8, 0.8, 2),
		PixelKitStylesA.pbox(0.4, 3.5, 0, 0.8, 5.4, 2), PixelKitStylesA.pbox(7.6, 3.5, 0, 0.8, 5.4, 2)]
	o.append_array(PixelKitStylesA.shift(ml_rondavel()[2], 1, 3))
	o.append_array(PixelKitStylesA.shift(ml_rondavel()[2], 4, 3.2))
	o.append_array(PixelKitStylesA.shift(ml_granary()[2], 5, 0.9))
	return [8, 7, o]


static func ml_mudhouse() -> Array:
	var h: float = 4.0 if PixelKitStylesA.rn() < 0.5 else 5.0
	var o: Array = [PixelKitStylesA.pbox(2.5, 2.5, 0, 5, 5, h)] + PixelKitStylesA.par(2.5, 2.5, h, 5, 5)
	for x: float in [0.4, 4.6]:
		o.append(PixelKitStylesA.cone(x, 0.4, h, 0.8, 1.8, "", t("wall")))
	for x: float in [1.5, 2.5, 3.5]:
		o.append(PixelKitStylesA.card(x, 0, h - 1.5, 0.4, 0.4, "swatch_fence_end"))
	return [5, 5, o + [PixelKitStylesA.dp(2.5, 0)]]


static func ml_mosque() -> Array:
	var o: Array = [PixelKitStylesA.pbox(5, 5, 0, 10, 8, 5)] + PixelKitStylesA.par(5, 5, 5, 10, 8)
	for x: float in [1.5, 5.0, 8.5]:
		var h: float = 11.0 if x == 5.0 else 9.0
		o.append_array([PixelKitStylesA.pbox(x, 1.5, 0, 2.2, 2.2, h), PixelKitStylesA.cone(x, 1.5, h, 2.2, 2, "", t("wall"))])
		for y: float in [3.0, 5.0, 7.0]:
			o.append(PixelKitStylesA.card(x, 0.4, y, 2.6, 0.3, "swatch_fence_end"))
	return [10, 9, o + [PixelKitStylesA.card(5, 0.4, 0, 2, 3, "door_plain")]]


static func ml_palace() -> Array:
	var o: Array = [PixelKitStylesA.pbox(4.5, 4, 0, 9, 8, 4)] + PixelKitStylesA.par(4.5, 4, 4, 9, 8) + [PixelKitStylesA.pbox(4.5,
		4.5, 4, 6, 5, 3)]
	o.append_array(PixelKitStylesA.par(4.5, 4.5, 7, 6, 5))
	for q: Array in [[0.5, 0.5], [8.5, 0.5], [0.5, 7.5], [8.5, 7.5]]:
		o.append(PixelKitStylesA.cone(q[0], q[1], 4, 1.2, 2.4, "", t("wall")))
	return [9, 8, o + [PixelKitStylesA.card(4.5, 0, 0, 3, 4, "door_horseshoe")]]


static func ml_market() -> Array:
	var o: Array = []
	for q: Array in [[0.4, 0.4], [5.6, 0.4], [0.4, 4.6], [5.6, 4.6]]:
		o.append(PixelKitStylesA.tb(q[0], q[1], 0, 0.4, 0.4, 2.6, "", t("wood")))
	return [6, 5, o + [PixelKitStylesA.tb(3, 2.5, 2.6, 6.4, 5.4, 0.6, "thatch", t("thatch"), "thatch"),
		PixelKitStylesA.tb(3, 2.5, 0, 4, 2, 1, "pise_wall", t("ochre"))]]


static func ml_tower() -> Array:
	return [3, 3, [PixelKitStylesA.pbox(1.5, 1.5, 0, 2.6, 2.6, 7), PixelKitStylesA.cone(1.5, 1.5, 7, 2.6, 2.4, "", t("wall")),
		PixelKitStylesA.card(1.5, 0.2, 3, 3, 0.3, "swatch_fence_end"), PixelKitStylesA.card(1.5, 0.2, 5, 3, 0.3, "swatch_fence_end")]]


static func ae_cottage() -> Array:
	return [4, 3, [PixelKitStylesA.tb(2, 1.5, 0, 4, 3, 2.5, "wall_window", t("white")),
		PixelKitStylesA.gb(2, 1.5, 2.5, 4.4, 3.6, 2.4, "thatch", t("thatch")), PixelKitStylesA.chim(3.4, 1.5, 3,
			2.6), PixelKitStylesA.dp(1.5, 0)]]


static func ae_longcottage() -> Array:
	return [8, 4, [PixelKitStylesA.tb(4, 2, 0, 8, 3.4, 2.8, "wall_window", t("white")), PixelKitStylesA.gb(4, 2, 2.8, 8.4, 4, 2.6,
		"thatch", t("thatch")),
		PixelKitStylesA.chim(0.8, 2, 3.4, 2.6), PixelKitStylesA.chim(7.2, 2, 3.4, 2.6), PixelKitStylesA.dp(3, 0.3)]]


static func ae_roundtower() -> Array:
	return [3, 3, [PixelKitStylesA.cyl(1.5, 1.5, 0, 2.8, 15, "stone_tile", t("stone")),
		PixelKitStylesA.cone(1.5, 1.5, 15, 3, 3.6, "roof_tile_s", t("stone")), PixelKitStylesA.card(1.5, 0.2, 5, 0.6, 1.2,
			PixelKitStylesA.CAP)]]


static func ae_chapel() -> Array:
	return [6, 8, [PixelKitStylesA.tb(3, 4.5, 0, 5, 7, 4, "stone_tile", t("stone"), "stone_tile"),
		PixelKitStylesA.gb(3, 4.5, 4, 5.4, 7.4, 3.6, "roof_tile_s", t("slate")),
		PixelKitStylesA.tb(3, 1.2, 0, 2.4, 2.4, 9, "stone_tile", t("stone"), "stone_tile"),
		PixelKitStylesA.py(3, 1.2, 9, 2.8, 2.8, 2, "roof_tile_s", t("slate")), PixelKitStylesA.card(3, 0, 0, 1.4, 2.4, "door_plain"),
		PixelKitStylesA.card(3, 1.32, 11, 0.4, 2, "", t("stone")), PixelKitStylesA.card(3, 1.3, 11.9, 1.4, 0.4, "", t("stone"))]]


static func ae_wizard() -> Array:
	return [4, 4, [PixelKitStylesA.cyl(2, 2, 0, 3.4, 10, "stone_tile", t("stone")), PixelKitStylesA.cyl(2, 2, 10, 4.2, 1.6,
		"stone_tile", t("stone")),
		PixelKitStylesA.cone(2, 2, 11.6, 4.4, 7, "roof_tile_s", t("magic")), PixelKitStylesA.fin(2, 2, 18.4), PixelKitStylesA.card(2,
			0.3, 0, 1.2, 2.2, "door_plain"),
		PixelKitStylesA.card(2, 0.25, 6, 0.8, 1, "window_glow"), PixelKitStylesA.card(2, 0.25, 8.4, 0.8, 1, "window_glow")]]


static func ae_pub() -> Array:
	return [7, 5, [PixelKitStylesA.tb(3.5, 2.5, 0, 7, 5, 4.5, "wall_window", t("white")),
		PixelKitStylesA.card(3.5, 0, 0, 7, 3, "wall_window",
			PixelKitStylesA.pk(PixelKitStylesA.pa("fronts"))), PixelKitStylesA.card(3.5, -0.02, 2.6, 5, 0.8, "sign_board"),
		PixelKitStylesA.gb(3.5, 2.5, 4.5, 7.4, 5.4, 2.2, "roof_tile_s", t("slate")), PixelKitStylesA.dp(3.5, 0)]]


static func ae_terrace() -> Array:
	var o: Array = []
	for x: float in [1.5, 4.5, 7.5]:
		o.append_array([PixelKitStylesA.tb(x, 2, 0, 3, 4, 5, "wall_window",
			PixelKitStylesA.pk(PixelKitStylesA.pa("fronts") + [t("white")])), PixelKitStylesA.dp(x, 0)])
	return [9, 4, o + [PixelKitStylesA.gb(4.5, 2, 5, 9.4, 4.4, 2, "roof_tile_s", t("slate"))]]


static func ae_keep() -> Array:
	var o: Array = [PixelKitStylesA.tb(4, 3.5, 0, 7, 6, 8, "stone_tile", t("stone"), "stone_tile")] + PixelKitStylesA.par(4, 3.5,
		8, 7, 6)
	for q: Array in [[0.9, 0.9], [7.1, 0.9], [0.9, 6.1], [7.1, 6.1]]:
		o.append_array([PixelKitStylesA.cyl(q[0], q[1], 0, 1.8, 10, "stone_tile", t("stone")),
			PixelKitStylesA.cone(q[0], q[1], 10, 2.2, 3, "roof_tile_s", t("slate"))])
	return [8, 7, o + [PixelKitStylesA.card(4, 0.5, 0, 2, 3, "door_horseshoe")]]


static func co_shack() -> Array:
	return [3, 3, [PixelKitStylesA.tb(1.5, 1.5, 0, 3, 3, 2.6, "corrugated", PixelKitStylesA.pk([t("rust"), t("iron"), "#7a7060"])),
		PixelKitStylesA.tb(1.5, 1.5, 2.6, 3.4, 3.4, 0.4, "corrugated", t("rust"), "corrugated"), PixelKitStylesA.dp(1.5, 0)]]


static func co_tenement() -> Array:
	var h: float = 7 + floorf(PixelKitStylesA.rn() * 3)
	return [6, 5, [PixelKitStylesA.bbox(3, 2.5, 0, 6, 5, h)] + PixelKitStylesA.par(3, 2.5, h, 6, 5, true) + [PixelKitStylesA.dp(3,
		0)]]


static func co_mansard() -> Array:
	return [6, 5, [PixelKitStylesA.tb(3, 2.5, 0, 6, 5, 5, "wall_window", t("plaster")),
		PixelKitStylesA.py(3, 2.5, 5, 6.4, 5.4, 3, "roof_tile_s", t("slate")), PixelKitStylesA.card(1.8, 0.3, 5.4, 1, 1.2,
			"wall_window", t("plaster")),
		PixelKitStylesA.card(4.2, 0.3, 5.4, 1, 1.2, "wall_window", t("plaster")), PixelKitStylesA.dp(3, 0)]]


static func co_victorian() -> Array:
	var c: String = PixelKitStylesA.pk(PixelKitStylesA.pa("pastels"))
	return [5, 5, [PixelKitStylesA.tb(2.5, 2.5, 0, 5, 5, 6, "clapboard", c), PixelKitStylesA.gb(2.5, 2.5, 6, 5.4, 5.4, 3,
		"roof_tile_s", t("slate")),
		PixelKitStylesA.cyl(0.9, 0.9, 0, 1.8, 8, "clapboard", c), PixelKitStylesA.cone(0.9, 0.9, 8, 2.2, 3, "roof_tile_s",
			t("slate")), PixelKitStylesA.dp(3, 0)]]


static func co_warehouse() -> Array:
	return [10, 6, [PixelKitStylesA.tb(5, 3, 0, 10, 6, 5, "corrugated", t("rust")),
		PixelKitStylesA.gb(5, 3, 5, 10.4, 6.4, 1.4, "corrugated", t("iron")), PixelKitStylesA.cyl(9, 5, 0, 1.2, 11, "brick_red"),
		PixelKitStylesA.card(3.5, 0, 0, 3, 3.5, "corrugated", t("iron")), PixelKitStylesA.card(7, 0, 3, 3, 1, "sign_board")]]


static func co_bauhaus() -> Array:
	return [7, 5, [PixelKitStylesA.tb(3, 2.5, 0, 6, 5, 6, "strip_window", t("bau")), PixelKitStylesA.tb(6.25, 2, 0, 1.5, 4, 8,
		"strip_window", t("bau")),
		PixelKitStylesA.tb(3, 2.5, 6, 6.2, 5.2, 0.4, "", "#bcbcbc"), PixelKitStylesA.card(2, 0, 0, 2, 2.6, "door_plain")]]


static func co_colonial() -> Array:
	var o: Array = [PixelKitStylesA.tb(4, 4, 0, 8, 6, 6, "wall_window", t("plaster")),
		PixelKitStylesA.py(4, 4, 6, 8.6, 6.6, 2.4, "roof_tile_s", t("terra")), PixelKitStylesA.tb(4, 0.6, 2.8, 8, 1.2, 0.4,
			"clapboard", t("plaster"))]
	for x: float in [0.4, 2.8, 5.2, 7.6]:
		o.append(PixelKitStylesA.post(x, 0.3, 0, 2.8, t("plaster")))
	return [8, 7, o + [PixelKitStylesA.door(4, 1), PixelKitStylesA.card(4, 1, 4.5, 1.4, 1, "flag_cloth", FLAG)]]
