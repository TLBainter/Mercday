@tool
class_name PixelKitBuern extends RefCounted

#Buern family kits (ME:162-189). The style is an "@style" id suffix, else the call style when it is a Buern family style.

const U: String = PixelKitBuildingHelpers.UNSET
const IDS: PackedStringArray = ["hut", "stall", "dar", "riad", "tower_house", "domed", "hammam", "merchant",
	"caravanserai", "minaret", "kremlin_tower", "stepped_kasbah", "l_house", "round_tower", "cathedral", "shatyor",
	"windcatcher"]
const COPIES: PackedStringArray = ["vaernebo", "rossade"]
const TENT: PackedVector2Array = [Vector2(0, 1), Vector2(1, 0.08)]


static func ids() -> PackedStringArray:
	var out: PackedStringArray = IDS.duplicate()
	for st: String in COPIES:
		for id: String in IDS:
			out.append(id + "@" + st)
	return out


static func build(id: String, style: StringName, rng: MapRng, _v: int) -> PixelModel:
	var at: PackedStringArray = id.split("@")
	var t: String = at[1] if at.size() > 1 else String(style)
	if not (t in PixelKitBuildingHelpers.BUERN_FAMILY):
		t = "buern"
	var p: Array[PixelPart] = []
	var wd: Vector2 = _kit(at[0], t, rng, p)
	if wd == Vector2.ZERO:
		return null
	return PixelKitHelpers.model(wd.x, wd.y, p, false)


static func _kit(k: String, t: String, rng: MapRng, p: Array[PixelPart]) -> Vector2:
	var wall: String = PixelKitBuildingHelpers.pal(t, "wall")
	var dome: String = PixelKitBuildingHelpers.pal(t, "dome")
	match k:
		"dar":
			var h: float = 5.0 if PixelKitBuildingHelpers.rnd(rng) < 0.4 else 4.0
			p.append(pbox(2.5, 2.5, 0, 5, 5, h, t))
			par(p, 2.5, 2.5, h, 5, 5, t)
			p.append(door(2.5, 0))
			return Vector2(5, 5)
		"riad":
			var dx: float = 2.5 if PixelKitBuildingHelpers.rnd(rng) < 0.5 else 5.5
			var ox: float = 8.0 - dx
			p.append(pbox(4, 3, 0, 8, 6, 5, t))
			par(p, 4, 3, 5, 8, 6, t)
			p.append_array([band(4, 0, 4, 8), door(dx, 0), PixelKitBuildingHelpers.card(ox, 0, 2, 2, 2, U, "mashrabiya"),
				pbox(ox, 3.5, 5, 3, 2, 2, t), PixelKitBuildingHelpers.card(ox, 2.5, 6, 4, 1, PixelKitBuildingHelpers.pal(t, "awn"),
					"awning_stripe")])
			return Vector2(8, 6)
		"tower_house":
			p.append(pbox(3.5, 3.5, 0, 6, 6, 9, t))
			par(p, 3.5, 3.5, 9, 6, 6, t)
			p.append(door(3.5, 0.5))
			for c: Vector2 in [Vector2(1, 1), Vector2(6, 1), Vector2(1, 6), Vector2(6, 6)]:
				p.append_array([pbox(c.x, c.y, 0, 2, 2, 11, t), cbox(c.x, c.y, 11, 2, 2, t)])
			return Vector2(7, 7)
		"domed":
			p.append(pbox(3, 3, 0, 6, 6, 4, t))
			par(p, 3, 3, 4, 6, 6, t)
			p.append_array([door(3, 0), lat(3, 3, 4, 3, 2, PixelKitBuildingHelpers.CYL, "pise_wall", wall),
				lat(3, 3, 6, 4, 4, PixelKitBuildingHelpers.ONION, "dome_rib", dome), PixelKitBuildingHelpers.fin(3, 3, 9.6)])
			return Vector2(6, 6)
		"hammam":
			p.append(pbox(4, 3, 0, 8, 6, 4, t))
			par(p, 4, 3, 4, 8, 6, t)
			p.append(door(4, 0))
			for x: float in [2.0, 4.0, 6.0]:
				p.append_array([lat(x, 3, 4, 2, 1, PixelKitBuildingHelpers.CYL, "pise_wall", wall), lat(x, 3, 5, 2, 2,
					PixelKitBuildingHelpers.ONION, "dome_rib", dome)])
			return Vector2(8, 6)
		"merchant":
			p.append_array([pbox(5, 3, 0, 9, 5, 5, t), PixelKitBuildingHelpers.roofp(&"pyr", 5, 3, 5, 10, 6, 3, "roof_tile_s",
				PixelKitBuildingHelpers.pal(t, "roof")),
				PixelKitBuildingHelpers.card(5, 0.5, 4, 9, 1, PixelKitBuildingHelpers.pal(t, "awn"), "awning_stripe"), door(2.5, 0.5),
					door(7.5, 0.5)])
			return Vector2(10, 6)
		"caravanserai":
			p.append_array([pbox(1.5, 1, 0, 3, 2, 4, t), pbox(8.5, 1, 0, 3, 2, 4, t), pbox(5, 7, 0, 10, 2, 4, t),
				pbox(1, 4, 0, 2, 4, 4, t), pbox(9, 4, 0, 2, 4, 4, t), pbox(5, 1.5, 0, 4, 3, 6, t)])
			par(p, 5, 1.5, 6, 4, 3, t)
			p.append_array([door(5, 0), band(5, 0, 5, 4)])
			for c: Rect2 in [Rect2(1.5, 0.5, 3, 1), Rect2(8.5, 0.5, 3, 1), Rect2(5, 7.5, 10, 1), Rect2(0.5, 4, 1, 4),
					Rect2(9.5, 4, 1, 4)]:
				p.append(cbox(c.position.x, c.position.y, 4, c.size.x, c.size.y, t))
			return Vector2(10, 8)
		"minaret":
			p.append_array([pbox(1.5, 1.5, 0, 3, 3, 12, t, "minaret_sebka"), pbox(1.5, 1.5, 12, 2, 2, 2, t),
				lat(1.5, 1.5, 14, 3, 3, PixelKitBuildingHelpers.ONION, "dome_rib", dome), PixelKitBuildingHelpers.fin(1.5, 1.5, 16.6)])
			return Vector2(3, 3)
		"hut":
			p.append(pbox(1.5, 1.5, 0, 3, 3, 3, t))
			par(p, 1.5, 1.5, 3, 3, 3, t)
			p.append(PixelKitBuildingHelpers.card(1.5, 0, 0, 1, 2, U, "door_small"))
			return Vector2(3, 3)
		"stall":
			p.append_array([pbox(2.5, 2, 0, 4, 3, 2, t), PixelKitBuildingHelpers.box(0.75, 0.75, 2, 0.5, 0.5, 1, "sw3", U, "sw3"),
				PixelKitBuildingHelpers.box(4.25, 0.75, 2, 0.5, 0.5, 1, "sw3", U, "sw3"),
				PixelKitBuildingHelpers.box(2.5, 2, 3, 5, 4, 1, "awning_stripe", PixelKitBuildingHelpers.pal(t, "awn"), "awning_stripe")])
			return Vector2(5, 4)
		"stepped_kasbah":
			p.append(pbox(4, 4, 0, 8, 8, 4, t))
			par(p, 4, 4, 4, 8, 8, t)
			p.append_array([door(4, 0), band(4, 0, 3, 8), pbox(4.5, 4.5, 4, 5, 5, 3, t)])
			par(p, 4.5, 4.5, 7, 5, 5, t)
			p.append_array([PixelKitBuildingHelpers.card(4.5, 2, 4.5, 2, 2, U, "mashrabiya"), pbox(5, 5, 7, 3, 3, 3, t)])
			par(p, 5, 5, 10, 3, 3, t)
			return Vector2(8, 8)
		"l_house":
			p.append(pbox(4.5, 2, 0, 9, 4, 4, t))
			par(p, 4.5, 2, 4, 9, 4, t)
			p.append_array([door(6.5, 0), PixelKitBuildingHelpers.card(2.5, 0, 1, 2, 2, U, "mashrabiya"), band(4.5, 0, 3, 9),
				pbox(2.5, 6, 0, 5, 4, 6, t)])
			par(p, 2.5, 6, 6, 5, 4, t)
			p.append_array([lat(2.5, 6, 6, 2, 1, PixelKitBuildingHelpers.CYL, "pise_wall", wall),
				lat(2.5, 6, 7, 3, 3, PixelKitBuildingHelpers.ONION, "dome_rib", dome), PixelKitBuildingHelpers.fin(2.5, 6, 9.6)])
			return Vector2(9, 8)
		"round_tower":
			p.append_array([lat(2.5, 2.5, 0, 4, 10, PixelKitBuildingHelpers.CYL, "pise_wall", wall), lat(2.5, 2.5, 10, 5, 1,
				PixelKitBuildingHelpers.CYL, "pise_wall", wall),
				lat(2.5, 2.5, 11, 4, 4, PixelKitBuildingHelpers.ONION, "dome_rib", dome), PixelKitBuildingHelpers.fin(2.5, 2.5, 14.6),
				PixelKitBuildingHelpers.card(2.5, 0.5, 0, 3, 4, U, "door_horseshoe"), band(2.5, 0.5, 8, 2)])
			return Vector2(5, 5)
		"cathedral":
			p.append_array([pbox(4, 4, 0, 8, 8, 6, t), PixelKitBuildingHelpers.card(4, 0, 0, 5, 6, U, "gate_horseshoe"), band(4, 0, 5,
				8),
				lat(4, 4, 6, 3, 3, PixelKitBuildingHelpers.CYL, "pise_wall", wall), lat(4, 4, 9, 4, 4, PixelKitBuildingHelpers.ONION,
					"dome_rib", dome),
				PixelKitBuildingHelpers.fin(4, 4, 12.6)])
			for c: Vector2 in [Vector2(1.75, 1.75), Vector2(6.25, 1.75), Vector2(1.75, 6.25), Vector2(6.25, 6.25)]:
				p.append_array([lat(c.x, c.y, 6, 1.5, 2, PixelKitBuildingHelpers.CYL, "pise_wall", wall),
					lat(c.x, c.y, 8, 2, 2, PixelKitBuildingHelpers.ONION, "dome_stripe", PixelKitBuildingHelpers.pal(t, "stripe"))])
			return Vector2(8, 8)
		"shatyor":
			p.append(bbox(2, 2, 0, 4, 4, 7))
			par(p, 2, 2, 7, 4, 4, t, true)
			p.append_array([lat(2, 2, 7, 3, 2, PixelKitBuildingHelpers.CYL, "brick_red", U), lat(2, 2, 9, 3, 6, TENT, "roof_tile_s",
				PixelKitBuildingHelpers.pal(t, "tent")),
				lat(2, 2, 14.6, 1.5, 1.5, PixelKitBuildingHelpers.ONION, "dome_rib", dome), PixelKitBuildingHelpers.fin(2, 2, 15.8)])
			return Vector2(4, 4)
		"windcatcher":
			p.append(pbox(3, 3, 0, 6, 6, 5, t))
			par(p, 3, 3, 5, 6, 6, t)
			p.append_array([door(2, 0), pbox(4.5, 4.5, 5, 2, 2, 6, t), PixelKitBuildingHelpers.card(4.5, 3.5, 8, 2, 2, U, "mashrabiya"),
				cbox(4.5, 4.5, 11, 2, 2, t)])
			return Vector2(6, 6)
		"kremlin_tower":
			p.append(bbox(2, 2, 0, 4, 4, 8))
			par(p, 2, 2, 8, 4, 4, t, true)
			p.append_array([PixelKitBuildingHelpers.roofp(&"pyr", 2, 2, 8, 3, 3, 5, "roof_tile_s", PixelKitBuildingHelpers.pal(t,
				"tent")),
				lat(2, 2, 12.5, 2, 2, PixelKitBuildingHelpers.ONION, "dome_stripe", dome), PixelKitBuildingHelpers.fin(2, 2, 14.3)])
			return Vector2(4, 4)
	return Vector2.ZERO


static func pbox(x: float, z: float, y: float, w: float, d: float, h: float, t: String,
		side: String = "pise_wall") -> PixelPart:
	return PixelKitBuildingHelpers.box(x, z, y, w, d, h, side, PixelKitBuildingHelpers.pal(t, "wall"))


static func cbox(x: float, z: float, y: float, w: float, d: float, t: String) -> PixelPart:
	var p: PixelPart = PixelKitBuildingHelpers.box(x, z, y, w, d, 2, "merlon_step", PixelKitBuildingHelpers.pal(t, "wall"))
	p.extra["no_top"] = true
	return p


static func bbox(x: float, z: float, y: float, w: float, d: float, h: float) -> PixelPart:
	return PixelKitBuildingHelpers.box(x, z, y, w, d, h, "brick_red", U, "sw1")


#ME:124 par: four parapet walls on a w x d block; bk is the brick swallowtail kind with a null tint
static func par(p: Array[PixelPart], x: float, z: float, y: float, w: float, d: float, t: String,
		bk: bool = false) -> void:
	var c: String = "merlon_swallowtail" if bk else "merlon_step"
	var top: String = "sw1" if bk else ""
	var tint: String = "" if bk else PixelKitBuildingHelpers.pal(t, "wall")
	for r: Rect2 in [Rect2(x, z - d / 2 + 0.5, w, 1), Rect2(x, z + d / 2 - 0.5, w, 1), Rect2(x - w / 2 + 0.5, z, 1, d - 2),
			Rect2(x + w / 2 - 0.5, z, 1, d - 2)]:
		p.append(PixelKitBuildingHelpers.box(r.position.x, r.position.y, y, r.size.x, r.size.y, 2, c, tint, top))
		p[-1].extra["no_top"] = true


static func door(x: float, zf: float) -> PixelPart:
	return PixelKitBuildingHelpers.card(x, zf, 0, 3, 4, U, "door_horseshoe")


static func band(x: float, zf: float, y: float, w: float) -> PixelPart:
	return PixelKitBuildingHelpers.card(x, zf, y, w, 1, U, "zellige_band")


static func lat(x: float, z: float, y: float, w: float, h: float, unit: PackedVector2Array, tex_id: String,
		tint: String) -> PixelPart:
	return PixelKitBuildingHelpers.lathe_w(x, z, y, w, h, unit, tex_id, tint)
