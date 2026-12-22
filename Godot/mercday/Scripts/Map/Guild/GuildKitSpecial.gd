class_name GuildKitSpecial

#Special pieces every guild kit draws over one GuildKitCommon: station platform, moored airships, tower runes and the
#statue fountain. Colours come from the kit palettes passed in; all geometry stays inside the rect given.

const CANOPY_Y: float = 8.2
const HULL_SLICES: int = 7
const HULL_Y: float = 13.0
#Gap from the terminal roof top to the bottom of a moored gondola.
const ROOF_CLEAR: float = 1.5
const GONDOLA_DROP: float = 1.6
const RUNE_STYLES: int = 4


#Platform slab along the north edge of r with an edge strip, canopy on posts, benches, lamps and from level 2 a lit
#departures board and luggage trolleys. zp is the south edge of the platform; roof is the canopy colour.
static func platform(k: GuildKitCommon, r: Rect2, zp: float, lv: int, roof: Color) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var mx: float = (x0 + x1) / 2.0
	k.box(k.body, x0 + 0.5, z0 + 0.5, x1 - 0.5, zp, -0.4, 1.2, GuildKitCommon.STONE, GuildKitCommon.STONE2)
	k.box(k.body, x0 + 0.5, z0 + 0.5, x1 - 0.5, z0 + 0.9, 1.2, 1.25, GuildKitCommon.HL)
	k.box(k.body, x0 + 0.5, zp - 0.5, x1 - 0.5, zp - 0.2, 1.2, 1.25, GuildKitCommon.IRON)
	var px: float = x0 + 3.0
	while px <= x1 - 3.0:
		k.box(k.body, px - 0.25, z0 + 1.2, px + 0.25, z0 + 1.7, 1.2, CANOPY_Y, GuildKitCommon.POST, GuildKitCommon.POST2)
		px += 6.0
	k.box(k.roof, x0 + 2.0, z0 + 0.6, x1 - 2.0, zp + 0.4, CANOPY_Y, CANOPY_Y + 0.5, roof, GuildKitCommon.mul(roof, 0.82))
	for bx: float in [x0 + 8.0, mx - 3.0, x1 - 14.0]:
		k.box(k.body, bx, zp - 1.6, bx + 4.0, zp - 0.8, 1.2, 2.0, GuildKitCommon.WD2, GuildKitCommon.WDK)
	k.lamp(k.body, x0 + 1.6, zp - 1.2, 1.2, 4.0)
	k.lamp(k.body, x1 - 1.6, zp - 1.2, 1.2, 4.0)
	if lv >= 2:
		k.box(k.body, mx - 2.5, z0 + 1.0, mx + 2.5, z0 + 1.4, 4.2, 6.6, GuildKitCommon.IRON)
		k.lit_box(k.body, mx - 2.2, z0 + 1.4, mx + 2.2, z0 + 1.6, 4.5, 6.3, GuildKitCommon.LAMP_DAY, GuildKitCommon.LAMP)
		for tx: float in [x0 + 18.0, x1 - 20.0]:
			k.box(k.body, tx, zp - 2.2, tx + 2.0, zp - 1.2, 1.2, 1.5, GuildKitCommon.WDK)
			k.box(k.body, tx + 0.2, zp - 2.0, tx + 1.8, zp - 1.4, 1.5, 2.6, GuildKitCommon.PLANK2, GuildKitCommon.WDK)


#Number of airships a sky-dock of level lv keeps moored.
static func airship_count(lv: int) -> int:
	return 2 if lv >= 5 else 1


#Airships moored along the south side of the sky-docks rect r over a terminal roof whose top is roof_top, tethered
#to the mast deck at mast. pal supplies the envelope stripe and tail colours; one airship at levels 1 to 4, two
#smaller ones side by side from level 5. Returns the bottom of the gondolas.
static func airships(k: GuildKitCommon, r: Rect2, mast: Vector3, lv: int, pal: Dictionary, roof_top: float) -> float:
	var x0: float = r.position.x
	var zc: float = r.position.y + 27.0
	var count: int = airship_count(lv)
	var length: float = 24.0 if count == 1 else 15.0
	var radius: float = 4.5 if count == 1 else 3.2
	var hull_y: float = maxf(HULL_Y, roof_top + ROOF_CLEAR + GONDOLA_DROP)
	for i: int in count:
		var cx: float = x0 + r.size.x / 2.0 if count == 1 else x0 + 10.5 + 15.5 * i
		airship(k, cx, zc, length, radius, pal, hull_y)
		var bow: float = cx - length / 2.0 + 1.0
		_tether(k, mast.x + 1.5 * i, mast.z, mast.y, bow, zc - radius, hull_y + radius * 0.8)
	return hull_y - GONDOLA_DROP


#One airship centred on cx, cz with its hull bottom at hull_y: a stepped envelope with a stripe, tail fins, a gondola
#with lit windows hanging GONDOLA_DROP below and a nose cap.
static func airship(k: GuildKitCommon, cx: float, cz: float, length: float, radius: float, pal: Dictionary,
		hull_y: float) -> void:
	var body_col: Color = GuildKitCommon.CANVAS
	var stripe: Color = pal.get("acc", GuildKitCommon.RED) as Color
	var fin: Color = pal.get("roof", GuildKitCommon.WDK) as Color
	var yc: float = hull_y + radius
	var slice: float = length / HULL_SLICES
	for i: int in HULL_SLICES:
		var t: float = (float(i) + 0.5) / HULL_SLICES * 2.0 - 1.0
		var rr: float = radius * sqrt(maxf(1.0 - t * t, 0.12))
		var xa: float = cx - length / 2.0 + slice * i
		var col: Color = stripe if i == HULL_SLICES / 2 else body_col
		k.box(k.body, xa, cz - rr, xa + slice, cz + rr, yc - rr * 0.7, yc + rr * 0.7, col, GuildKitCommon.mul(col, 0.9))
		k.box(k.body, xa, cz - rr * 0.7, xa + slice, cz + rr * 0.7, yc - rr, yc + rr, col, GuildKitCommon.mul(col, 0.9))
	var tail: float = cx + length / 2.0
	k.box(k.body, tail - 0.2, cz - 0.2, tail + 0.4, cz + 0.2, yc - radius * 1.1, yc + radius * 1.1, fin)
	k.box(k.body, tail - 0.2, cz - radius * 0.9, tail + 0.4, cz + radius * 0.9, yc - 0.2, yc + 0.2, fin)
	var gl: float = length * 0.3
	k.box(k.body, cx - gl / 2.0, cz - 1.0, cx + gl / 2.0, cz + 1.0, hull_y - GONDOLA_DROP, hull_y + 0.2,
		GuildKitCommon.WD2, GuildKitCommon.WDK)
	k.lit_box(k.body, cx - gl / 2.0 + 0.5, cz + 1.0, cx + gl / 2.0 - 0.5, cz + 1.2, hull_y - 1.1, hull_y - 0.3,
		GuildKitCommon.LAMP_DAY, GuildKitCommon.LAMP)
	k.box(k.body, cx - length / 2.0 - 0.4, cz - 0.3, cx - length / 2.0, cz + 0.3, yc - 0.3, yc + 0.3, GuildKitCommon.BRASS)


static func _tether(k: GuildKitCommon, mx: float, mz: float, deck_y: float, bx: float, bz: float, by: float) -> void:
	var x: float = clampf(bx, mx - 1.0, mx + 12.0)
	k.box(k.body, x - 0.1, mz + 7.0, x + 0.1, bz, by, by + 0.2, GuildKitCommon.WDK)
	k.box(k.body, x - 0.1, mz + 7.0, x + 0.1, mz + 7.2, by, deck_y, GuildKitCommon.WDK)


#Glyph rows of glowing runes on the south, east and west faces of a tower of half width a around cx, cz, one row per
#level in height h, plus a ring of lit stones on the ground.
static func runes(k: GuildKitCommon, cx: float, cz: float, a: float, h: float, lv: int, glow: Color, glow_day: Color) -> void:
	for i: int in lv:
		var ry: float = h * (i + 1) / (lv + 1)
		k.lit_box(k.body, cx - a - 0.25, cz - a - 0.25, cx + a + 0.25, cz + a + 0.25, ry, ry + 0.5, glow_day, glow)
		for n: int in 4:
			var off: float = a * (-0.75 + 0.5 * n)
			var style: int = (i * 3 + n) % RUNE_STYLES
			_glyph(k, Vector3(cx + off, ry - 1.8, cz + a), style, 0, glow_day, glow)
			if n % 2 == 0:
				_glyph(k, Vector3(cx + a, ry - 1.8, cz + off), style, 1, glow_day, glow)
				_glyph(k, Vector3(cx - a, ry - 1.8, cz + off), style, 2, glow_day, glow)
	var rr: float = a + 1.4
	for p: Vector2 in [Vector2(-rr, -rr), Vector2(rr, -rr), Vector2(-rr, rr), Vector2(rr, rr), Vector2(0, rr), Vector2(-rr, 0),
			Vector2(rr, 0)]:
		k.lit_box(k.body, cx + p.x - 0.5, cz + p.y - 0.5, cx + p.x + 0.5, cz + p.y + 0.5, 0.0, 0.3, glow_day, glow)


#One rune glyph 1.2 wide and 1.4 tall standing out 0.2 from a wall at at (x, y, z); face 0 is the south wall with the
#glyph along x, 1 the east wall and 2 the west wall with it along z. Style picks the stroke pattern.
static func _glyph(k: GuildKitCommon, at: Vector3, style: int, face: int, glow_day: Color, glow: Color) -> void:
	for s: Array in _strokes(style):
		var u0: float = float(s[0]) - 0.6
		var u1: float = float(s[1]) - 0.6
		var y0: float = at.y + float(s[2])
		var y1: float = at.y + float(s[3])
		if face == 0:
			k.lit_box(k.body, at.x + u0, at.z, at.x + u1, at.z + 0.2, y0, y1, glow_day, glow)
		elif face == 1:
			k.lit_box(k.body, at.x, at.z + u0, at.x + 0.2, at.z + u1, y0, y1, glow_day, glow)
		else:
			k.lit_box(k.body, at.x - 0.2, at.z + u0, at.x, at.z + u1, y0, y1, glow_day, glow)


#Strokes of a glyph as [u0, u1, y0, y1] in a 1.2 by 1.4 cell.
static func _strokes(style: int) -> Array:
	match style % RUNE_STYLES:
		0:
			return [[0.5, 0.7, 0.0, 1.4], [0.1, 1.1, 0.8, 1.0]]
		1:
			return [[0.0, 0.2, 0.0, 1.4], [1.0, 1.2, 0.0, 1.4], [0.2, 1.0, 0.6, 0.8]]
		2:
			return [[0.0, 1.2, 0.0, 0.2], [0.5, 0.7, 0.2, 1.4], [0.0, 0.5, 1.2, 1.4]]
	return [[0.1, 0.4, 0.0, 0.5], [0.8, 1.1, 0.9, 1.4], [0.5, 0.7, 0.4, 1.0]]


#Statue fountain: a stone basin around cx, cz with a water surface and four corner jets with glowing sprays; rim is the stone.
static func fountain(k: GuildKitCommon, cx: float, cz: float, rim: Color) -> void:
	var rim2: Color = GuildKitCommon.mul(rim, 0.88)
	k.box(k.body, cx - 9.0, cz - 9.0, cx + 9.0, cz - 8.0, 0.1, 1.4, rim)
	k.box(k.body, cx - 9.0, cz + 8.0, cx + 9.0, cz + 9.0, 0.1, 1.4, rim)
	k.box(k.body, cx - 9.0, cz - 8.0, cx - 8.0, cz + 8.0, 0.1, 1.4, rim)
	k.box(k.body, cx + 8.0, cz - 8.0, cx + 9.0, cz + 8.0, 0.1, 1.4, rim)
	k.top(k.body, cx - 8.0, cz - 8.0, cx + 8.0, cz + 8.0, 1.0, GuildKitCommon.WATER)
	for p: Vector2 in [Vector2(-5.5, -5.5), Vector2(5.5, -5.5), Vector2(-5.5, 5.5), Vector2(5.5, 5.5)]:
		k.box(k.body, cx + p.x - 0.5, cz + p.y - 0.5, cx + p.x + 0.5, cz + p.y + 0.5, 0.1, 1.6, rim2)
		k.lit_box(k.body, cx + p.x - 0.15, cz + p.y - 0.15, cx + p.x + 0.15, cz + p.y + 0.15, 1.6, 3.6, GuildKitCommon.JET,
			GuildKitCommon.JET)
		k.top(k.body, cx + p.x - 1.2, cz + p.y - 1.2, cx + p.x + 1.2, cz + p.y + 1.2, 1.05, GuildKitCommon.JET, GuildKitCommon.JET)
