class_name GuildKitCommon
extends RefCounted

#Guild hall mesh kit: two quad buffers (body and roof), the box emitter and every piece builder (rooms, facades,
#gables, furniture, travel buildings, yards, plaza, fence, scaffold). A GuildKitStyle supplies the stage palette and
#room shapes. Geometry is authored in reserve units: one tile is TILE units, x east and z south from the reserve top
#left, y up from the hall floor. Buf.mesh() scales to world units.

const TILE: float = 6.0
#World units per authored unit across and up.
const SX: float = 0.5
const SY: float = 0.85
const NONE: Color = Color(0.0, 0.0, 0.0, 0.0)
const SHADE_S: float = 0.62
const SHADE_E: float = 0.5
const SHADE_W: float = 0.78

const WD: Color = Color("#7a4c2c")
const WD2: Color = Color("#a06a3c")
const WDK: Color = Color("#4e2f18")
const IRON: Color = Color("#2e2b30")
const STEEL: Color = Color("#9aa3ad")
const RED: Color = Color("#a83a32")
const BLUE: Color = Color("#3a5a8a")
const WHITE: Color = Color("#f2eee6")
const HAY: Color = Color("#d8b85a")
const STONE: Color = Color("#9a968c")
const STONE2: Color = Color("#85817a")
const BRASS: Color = Color("#cf9f38")
const BLACK: Color = Color("#141216")
const SAND: Color = Color("#d8c08a")
const CANVAS: Color = Color("#d8cfc0")
const DIRT: Color = Color("#8a6a48")
const LAMP: Color = Color("#ffcf70")
const DOOR: Color = Color("#3a2416")
const BRONZE: Color = Color("#8a6a3a")
const GOLD: Color = Color("#d9a93a")
const DECK: Color = Color("#6e4526")
const PENNANT: Color = Color("#f28c28")
const BANNER: Color = Color("#2b4f8a")
const LAMP_DAY: Color = Color("#f4dca0")
const POST: Color = Color("#343a46")
const POST2: Color = Color("#262b34")
const WATER: Color = Color("#5ab4d8")
const JET: Color = Color("#cfeaf6")
const POLE: Color = Color("#d8b078")
const POLE2: Color = Color("#a8804a")
const PLANK: Color = Color("#c8945a")
const PLANK2: Color = Color("#8a6038")
const PLANK3: Color = Color("#d8a868")
const NET: Color = Color("#e08a3a")
const NET2: Color = Color("#b86a28")
const CUT: Color = Color("#c4bdb0")
const CUT2: Color = Color("#8e887c")
const GRAVEL: Color = Color("#a89878")
const GRAVEL2: Color = Color("#7e705a")
const SACK: Color = Color("#e8d8b0")
const SACK2: Color = Color("#b8a880")
const BARREL: Color = Color("#8a5a32")
const FLOWERS: Array[Color] = [Color("#e8583f"), Color("#f2d33d"), Color("#c49be8"), Color("#f3ead7")]
const RUG: Color = Color("#7a2e2a")
const BOOKS: Array[Color] = [Color("#a83a32"), Color("#3a5a8a"), Color("#c08a2e"), Color("#2f7a4a"), Color("#6a3a8a")]
const BEACON: Color = Color("#d8402e")
const BEACON_NIGHT: Color = Color("#ff5a4a")
const HL: Color = Color("#f2d33d")
#Top of the room floor slab.
const FLOOR_Y: float = 0.12
#Authored height front walls drop to while the roofs are faded.
const FRONT_DROP: float = 1.0
#Wall inset from a room rect edge.
const INSET: float = 1.4
#Wall run a corner turret takes from each end, and the merlon width.
const TURRET_CLEAR: float = 3.4
const MERLON: float = 1.2
#Fence gap half width in authored units around a gate point.
const GATE_HALF: float = 7.0
#Fence sides in gate records: north and south run along x, east and west along z.
const FENCE_SIDES: PackedStringArray = ["n", "e", "s", "w"]
#Level 1 statue sword tip; larger statues stand cut to it while the roofs are off.
const STATUE_CUT: float = 13.0

var body: Buf = Buf.new()
var roof: Buf = Buf.new()
var style: GuildKitStyle = null
var pal: Dictionary = {}
var tower_pal: Dictionary = {}
#A body box rising above cut_y keeps the part below it and puts the rest in the roof buffer.
var cut_y: float = INF


func _init(kit_style: GuildKitStyle) -> void:
	style = kit_style
	pal = style.pal
	tower_pal = style.tower_pal


func clear() -> void:
	body = Buf.new()
	roof = Buf.new()


#Authored units of a length in image px.
static func px_units(px: float) -> float:
	return px * MapConst.WORLD_PER_PX / SX


#Fence gaps per side from gate records ({side, at}: at in image px from the reserve origin along the side):
#{n, e, s, w} -> [[from, to], ...] in authored units along the side.
static func fence_gaps(gates: Array) -> Dictionary:
	var out: Dictionary = {}
	for side: String in FENCE_SIDES:
		out[side] = []
	for g: Variant in gates:
		var side: String = String((g as Dictionary).get("side", ""))
		if out.has(side):
			var at: float = px_units(float((g as Dictionary).get("at", 0.0)))
			(out[side] as Array).append([at - GATE_HALF, at + GATE_HALF])
	return out


#Authored rect [x0, z0, x1, z1] of a tile rect.
static func rect_units(r: Rect2i) -> Rect2:
	return Rect2(Vector2(r.position) * TILE, Vector2(r.size) * TILE)


static func mul(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)

#Wall height of a room of kind at level lv: the kind height, or its tall height from the level the style names.
func room_height(kind: String, lv: int) -> float:
	var a: Dictionary = style.arch.get(kind, {}) as Dictionary
	var tall: Array = a.get("tall", []) as Array
	if tall.size() == 2 and lv >= int(tall[0]):
		return float(tall[1])
	return float(a.get("h", 7.0))


#Height the scaffold of piece kind id wraps at level lv.
func height_of(id: String, lv: int) -> float:
	if style.heights.has(id):
		return float(style.heights[id])
	return room_height(id, lv)


#Draws part id at level lv over its tile rects in authored units.
func build_part(id: String, lv: int, rects: Array[Rect2], patios: Array[Rect2]) -> void:
	if rects.is_empty():
		return
	var r: Rect2 = rects[0]
	match id:
		"tavern":
			if lv >= 2 and rects.size() > 1:
				r = r.merge(rects[1])
			room(r, "tavern", lv)
			for p: Rect2 in patios:
				patio(p)
		"station":
			station(r, lv)
		"skydocks":
			skydocks(r, lv)
		"teleport":
			teleport(r, lv)
		"sparring":
			sparring_yard(r, lv)
		"obstacle":
			obstacle_yard(r, lv)
		"statue":
			statue(r, lv, style.statue_metal)
		_:
			room(r, id, lv)


#A bedroom over r furnished for bed quality quality.
func build_bed(r: Rect2, quality: int) -> void:
	room(r, "bed", quality)


func build_halls(rects: Array[Rect2]) -> void:
	for r: Rect2 in rects:
		room(r, "hall", 0)


#Plaza at plaza (authored) and the perimeter fence of reserve with gaps in fence_gaps form.
func build_grounds(reserve: Rect2, plaza: Rect2, gaps: Dictionary) -> void:
	_plaza(plaza)
	_fence(reserve, gaps)


#Shape of a room of kind: the style features with the kind's arch entry over them. Plain rooms drop battlements,
#turrets and buttresses.
func shape(kind: String) -> Dictionary:
	var out: Dictionary = style.features.duplicate()
	out.merge(style.arch.get(kind, {}) as Dictionary, true)
	if out.get("plain", false):
		for key: String in ["battlements", "turrets", "buttresses"]:
			out[key] = false
	return out


#A room of kind at level lv inside r: floor slab, walls in courses, south facade, furniture, extras and a gable or
#hip roof in the roof buffer; battlements put an inset hip behind the parapet. Level 0 leaves the room unfurnished.
#Returns the highest roof point, or 0 when r is too small for walls.
func room(r: Rect2, kind: String, lv: int) -> float:
	var a: Dictionary = shape(kind)
	var x0: float = r.position.x + INSET
	var z0: float = r.position.y + INSET
	var x1: float = r.end.x - INSET
	var z1: float = r.end.y - float(style.front_inset.get(kind, INSET))
	if x1 - x0 < 2.0 or z1 - z0 < 2.0:
		return 0.0
	var wh: float = room_height(kind, lv)
	var turrets: bool = a.get("turrets", false)
	box(body, x0, z0, x1, z1, -0.6, 0.12, pal["floor"], pal["found"])
	shell(x0, z0, x1, z1, wh)
	if lv > 0:
		furnish(kind, x0 + 0.9, z0 + 0.9, x1 - 0.9, z1 - 0.9, lv)
	if not a.get("plain", false):
		facade(x0, x1, z1, wh, a)
	if a.get("buttresses", false):
		buttresses(x0, z0, x1, z1, wh, a)
	var mx: float = (x0 + x1) / 2.0
	var rise: float = float(a.get("rise", 1.5))
	var yt: float = 0.0
	var peak: float = 0.0
	if a.get("battlements", false):
		battlements(x0, z0, x1, z1, wh)
		yt = hip(roof, x0 + 0.9, z0 + 0.9, x1 - 0.9, z1 - 0.9, wh, pal, rise / 1.35)
		peak = yt + 0.6 * rise / 1.35
	elif str(a.get("roof", "gable")) == "hip":
		var ov: float = minf(1.1, INSET - 0.1)
		yt = hip(roof, x0 - ov, z0 - ov, x1 + ov, z1 + ov, wh, pal, rise / 1.35)
		peak = yt + 0.6 * rise / 1.35
	else:
		var axis: String = str(a.get("axis", "x" if x1 - x0 >= z1 - z0 else "z"))
		yt = gable(x0, z0, x1, z1, wh, axis, rise, not a.get("plain", false))
		peak = yt + 0.6
	var chim: String = str(a.get("chim", ""))
	if chim != "":
		var cx: float = x0 + 2.4 if chim == "w" else (x1 - 2.4 if chim == "e" else mx)
		var cz: float = (z0 + z1) / 2.0 + (0.0 if chim == "c" else -1.6)
		chimney(roof, cx, cz, 0.0, yt + 1.4, pal, a.get("steam", false))
		peak = maxf(peak, yt + (7.4 if a.get("steam", false) else 1.9))
	if a.get("cupola", false):
		tower(roof, mx, (z0 + z1) / 2.0, 1.8, yt - 0.6, 3.2, pal, "cupola")
		peak = maxf(peak, yt + 7.5)
	if turrets:
		peak = maxf(peak, turret_set(x0, z0, x1, z1, wh))
	if a.get("porch", false):
		porch(x0, x1, z1)
	if a.get("sign", false):
		box(body, mx + 2.2, z1, mx + 2.5, z1 + 2.6, 3.6, 3.9, pal["trim"])
		box(body, mx + 2.2, z1 + 2.2, mx + 4.6, z1 + 2.4, 1.8, 3.6, WD2, WDK)
	if a.get("banners", false):
		var edge: float = TURRET_CLEAR if turrets else 0.0
		body.front = true
		for bx: float in [mx - 8.5, mx + 6.5]:
			if bx > x0 + edge and bx + 2.0 < x1 - edge:
				box(body, bx, z1, bx + 2.0, z1 + 0.3, wh - 4.6, wh - 0.6, BANNER)
				box(body, bx - 0.2, z1, bx + 2.2, z1 + 0.4, wh - 0.6, wh - 0.3, pal["trim"])
		body.front = false
	return peak


#Merlons along the top of all four walls of the shell x0..x1, z0..z1 standing on wall height h.
func battlements(x0: float, z0: float, x1: float, z1: float, h: float) -> void:
	var t: float = 0.9
	body.front = true
	_merlons(x0, x1, z1 - t, z1, h, true)
	body.front = false
	_merlons(x0, x1, z0, z0 + t, h, true)
	_merlons(z0 + t, z1 - t, x0, x0 + t, h, false)
	_merlons(z0 + t, z1 - t, x1 - t, x1, h, false)


#One merlon row from a to b between c0 and c1 across it; along_x runs along x, else along z.
func _merlons(a: float, b: float, c0: float, c1: float, y: float, along_x: bool) -> void:
	var t: float = a
	while t < b - 0.01:
		var u: float = minf(b, t + MERLON)
		if along_x:
			box(body, t, c0, u, c1, y, y + 1.1, pal["cap"], pal["wall"])
		else:
			box(body, c0, t, c1, u, y, y + 1.1, pal["cap"], pal["wall"])
		t += MERLON * 2.2


#Stepped buttresses on the south, east and west walls of shell x0..x1, z0..z1 of height h, one per bay, clear of the
#door, porch and banners of shape a and of any corner turrets.
func buttresses(x0: float, z0: float, x1: float, z1: float, h: float, a: Dictionary) -> void:
	var mx: float = (x0 + x1) / 2.0
	var keep: float = 4.2 if a.get("barn", false) else (2.0 if a.get("door", false) else 0.0)
	if a.get("porch", false):
		keep = maxf(keep, 7.6)
	if a.get("banners", false):
		keep = maxf(keep, 9.2)
	var edge: float = TURRET_CLEAR if a.get("turrets", false) else 1.0
	var px: float = x0 + 4.2
	body.front = true
	while px < x1 - edge:
		if px > x0 + edge and absf(px - mx) > keep:
			_buttress(px - 0.35, z1, px + 0.35, z1, h, Vector2(0.0, 1.0))
		px += 4.2
	body.front = false
	var pz: float = z0 + 4.2
	while pz < z1 - edge:
		if pz > z0 + edge:
			_buttress(x1, pz - 0.35, x1, pz + 0.35, h, Vector2(1.0, 0.0))
			_buttress(x0, pz - 0.35, x0, pz + 0.35, h, Vector2(-1.0, 0.0))
		pz += 4.2


#One buttress on the wall line x0..x1, z0..z1 jutting along out: a deep lower step and a shallow upper one.
func _buttress(x0: float, z0: float, x1: float, z1: float, h: float, out: Vector2) -> void:
	for s: Vector3 in [Vector3(1.2, 0.12, h * 0.45), Vector3(0.7, h * 0.45, h * 0.75)]:
		var d: Vector2 = out * s.x
		box(body, x0 + minf(d.x, 0.0), z0 + minf(d.y, 0.0), x1 + maxf(d.x, 0.0), z1 + maxf(d.y, 0.0), s.y, s.z,
			pal["cap"], pal["wall2"])


#Turrets on the four corners of shell x0..x1, z0..z1 rising above wall height h; returns the top of their spires.
func turret_set(x0: float, z0: float, x1: float, z1: float, h: float) -> float:
	var a: float = 1.8
	var th: float = h + 3.0
	for p: Vector2 in [Vector2(x0 + 0.9, z0 + 0.9), Vector2(x1 - 0.9, z0 + 0.9), Vector2(x0 + 0.9, z1 - 0.9),
			Vector2(x1 - 0.9, z1 - 0.9)]:
		courses(body, p.x - a, p.y - a, p.x + a, p.y + a, 0.12, th, pal)
		box(body, p.x - 0.25, p.y + a, p.x + 0.25, p.y + a + 0.2, th - 2.6, th - 1.0, pal["glass"], NONE, LAMP)
		box(roof, p.x - a - 0.3, p.y - a - 0.3, p.x + a + 0.3, p.y + a + 0.3, th, th + 0.5, pal["cap"])
		spire(roof, p.x, p.y, a, th + 0.5, a * 2.2, pal)
	return th + 0.5 + a * 2.2 + 2.0


#Four walls 0.9 thick in courses with trim corner posts.
func shell(x0: float, z0: float, x1: float, z1: float, h: float) -> void:
	var t: float = 0.9
	body.front = true
	courses(body, x0, z1 - t, x1, z1, 0.12, h, pal)
	body.front = false
	courses(body, x0, z0, x1, z0 + t, 0.12, h, pal)
	courses(body, x0, z0 + t, x0 + t, z1 - t, 0.12, h, pal)
	courses(body, x1 - t, z0 + t, x1, z1 - t, 0.12, h, pal)
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		var px: float = clampf(p.x, x0 + 0.2, x1 - 0.2)
		var pz: float = clampf(p.y, z0 + 0.2, z1 - 0.2)
		box(body, px - 0.2, pz - 0.2, px + 0.2, pz + 0.2, 0.0, h + 0.3, pal["trim"])


#South face: glazed windows with shutters and sills, trim bay posts, and the door or barn door; all of it front.
func facade(x0: float, x1: float, z1: float, h: float, a: Dictionary) -> void:
	body.front = true
	_facade(x0, x1, z1, h, a)
	body.front = false


func _facade(x0: float, x1: float, z1: float, h: float, a: Dictionary) -> void:
	var mx: float = (x0 + x1) / 2.0
	var dw: float = 3.4 if a.get("barn", false) else (1.2 if a.get("door", false) else 0.0)
	if h >= 4.6:
		var floors: int = 2 if h >= 11.0 else 1
		var x: float = x0 + 2.2
		while x + 1.4 <= x1 - 1.2:
			if dw <= 0.0 or x + 1.4 < mx - dw - 0.8 or x > mx + dw + 0.8:
				for f: int in floors:
					var y: float = f * 4.6
					box(body, x, z1, x + 1.4, z1 + 0.2, y + 2.6, y + 4.4, pal["glass"], NONE, LAMP)
					box(body, x - 0.5, z1, x, z1 + 0.3, y + 2.6, y + 4.4, pal["acc"])
					box(body, x + 1.4, z1, x + 1.9, z1 + 0.3, y + 2.6, y + 4.4, pal["acc"])
					box(body, x - 0.2, z1, x + 1.6, z1 + 0.35, y + 2.3, y + 2.6, pal["trim"])
			x += 4.2
	var px: float = x0 + 4.2
	while px < x1 - 1.0:
		if dw <= 0.0 or absf(px - mx) > dw + 0.6:
			box(body, px - 0.15, z1, px + 0.15, z1 + 0.25, 0.12, h, pal["trim"])
		px += 4.2
	if dw > 0.0:
		var dh: float = 4.8 if a.get("barn", false) else 3.8
		box(body, mx - dw, z1, mx + dw, z1 + 0.15, 0.12, dh, DOOR)
		box(body, mx - dw - 0.3, z1, mx + dw + 0.3, z1 + 0.3, dh, dh + 0.4, pal["trim"])
		if a.get("barn", false):
			box(body, mx - dw, z1 + 0.15, mx + dw, z1 + 0.3, dh * 0.5 - 0.2, dh * 0.5 + 0.2, pal["trim"])


#Stepped gable over the walls: slope strips with an overhang along the ridge, wall fill between and a ridge cap.
#Returns the ridge height.
func gable(x0: float, z0: float, x1: float, z1: float, y: float, axis: String, rise: float, gwin: bool) -> float:
	var ax: bool = axis == "x"
	var s0: float = z0 if ax else x0
	var s1: float = z1 if ax else x1
	var l0: float = x0 if ax else z0
	var l1: float = x1 if ax else z1
	var w: float = s1 - s0
	var n: int = clampi(roundi(w / 3.4), 3, 6)
	var ov: float = minf(1.1, INSET - 0.1)
	var stp: float = (w / 2.0 + 0.6) / n
	for i: int in n:
		var a: float = -0.6 + i * stp
		var y0: float = y + i * rise
		var c: Color = pal["roof2"] if i % 2 else pal["roof"]
		_sl(s0 + a, s0 + a + stp + 0.05, l0 - ov, l1 + ov, y0, y0 + rise + 0.3, c, mul(c, 0.82), ax)
		_sl(s1 - a - stp - 0.05, s1 - a, l0 - ov, l1 + ov, y0, y0 + rise + 0.3, c, mul(c, 0.82), ax)
		if s0 + a + stp < s1 - a - stp:
			_sl(s0 + a + stp, s1 - a - stp, l0, l1, y0, y0 + rise, NONE, pal["wall2"] if i % 2 else pal["wall"], ax)
	var yt: float = y + n * rise
	var sm: float = (s0 + s1) / 2.0
	_sl(sm - 0.6, sm + 0.6, l0 - ov - 0.2, l1 + ov + 0.2, yt - 0.1, yt + 0.6, pal["cap"], pal["cap"], ax)
	if gwin:
		var gy: float = y + rise * 1.2
		if ax:
			box(roof, l1, sm - 0.7, l1 + 0.2, sm + 0.7, gy, gy + 1.4, pal["glass"], NONE, LAMP)
		else:
			box(roof, sm - 0.7, l1, sm + 0.7, l1 + 0.2, gy, gy + 1.4, pal["glass"], NONE, LAMP)
	return yt


#Roof box given across (s) and along (l) the ridge.
func _sl(s0: float, s1: float, l0: float, l1: float, y0: float, y1: float, t: Color, side: Color, ax: bool) -> void:
	if ax:
		box(roof, l0, s0, l1, s1, y0, y1, t, side)
	else:
		box(roof, s0, l0, s1, l1, y0, y1, t, side)


func porch(x0: float, x1: float, z1: float) -> void:
	var mx: float = (x0 + x1) / 2.0
	var a: float = mx - minf(7.0, mx - x0)
	var b: float = mx + minf(7.0, x1 - mx)
	var zo: float = z1 + 3.9
	box(body, a, z1, b, zo, -0.4, 0.4, pal["floor"], pal["found"])
	var x: float = a + 0.3
	while x <= b - 0.3:
		box(body, x - 0.3, zo - 0.7, x + 0.3, zo - 0.1, 0.4, 5.2, pal["trim"])
		x += 3.5
	box(body, b - 0.6, zo - 0.7, b, zo - 0.1, 0.4, 5.2, pal["trim"])
	box(roof, a, z1, b, zo, 5.2, 5.8, pal["roof2"], mul(pal["roof2"], 0.82))


#Platform along the north edge, a centre hall between two wings, a canopy over the platform, benches and lamps;
#a clock tower from level 2.
func station(r: Rect2, lv: int) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var z1: float = r.end.y
	var zp: float = z0 + 4.5
	var mx: float = (x0 + x1) / 2.0
	var hc: float = 11.5 if lv >= 2 else 9.5
	var wing: Rect2 = Rect2(x0, zp + 3.0 - INSET, mx - hc / 2.0 - x0 + INSET, z1 - zp - 3.0 + INSET)
	room(wing, "house", 0)
	room(Rect2(mx + hc / 2.0 - INSET, wing.position.y, x1 - mx - hc / 2.0 + INSET, wing.size.y), "house", 0)
	var hall: Rect2 = Rect2(mx - hc / 2.0 - INSET, zp - INSET + 0.6, hc + 2.0 * INSET, z1 - zp + INSET - 0.6)
	room(hall, "library", 0)
	GuildKitSpecial.platform(self, r, zp, lv, pal["roof2"])
	if lv >= 2:
		tower(roof, mx, z1 - 5.0, 2.0, 0.0, 13.0 + (3.0 if lv >= 4 else 0.0), pal, "clock")


#Lattice mooring tower with deck, mast and beacon over a terminal room; crane from 3, flags from 4, a second
#mast with a catwalk at 5.
func skydocks(r: Rect2, lv: int) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var z1: float = r.end.y
	var top_y: float = room(Rect2(x0, z0 + 19.0 - INSET, r.size.x, z1 - z0 - 19.0 + INSET), "skydocks", lv)
	cut_y = tower_cut(lv)
	var ht: float = 24.0 + 5.0 * (lv - 1)
	_mast(x0 + 11.0, z0 + 10.0, 5.0, ht, true)
	GuildKitSpecial.airships(self, r, Vector3(x0 + 11.0, ht - 0.6, z0 + 10.0), lv, pal, top_y)
	if lv >= 3:
		box(body, x1 - 6.5, z0 + 3.5, x1 - 5.5, z0 + 4.5, 0.0, 14.0, HL, mul(HL, 0.8))
		box(body, x1 - 12.0, z0 + 3.6, x1 - 2.0, z0 + 4.4, 14.0, 14.8, HL, mul(HL, 0.8))
		box(body, x1 - 11.2, z0 + 3.9, x1 - 11.0, z0 + 4.1, 9.0, 14.0, BLACK)
		for c: Vector3 in [Vector3(-12.0, 13.0, 0.0), Vector3(-9.5, 13.0, 0.0), Vector3(-12.0, 15.0, 0.0), Vector3(-10.8, 14.0, 1.8)]:
			box(body, x1 + c.x, z0 + c.y, x1 + c.x + 2.2, z0 + c.y + 1.8, c.z, c.z + 1.8, WD2, WDK)
	if lv >= 5:
		_mast(x0 + 28.0, z0 + 9.0, 3.0, ht, false)
		box(body, x0 + 18.0, z0 + 8.4, x0 + 25.0, z0 + 9.6, ht - 0.4, ht, DECK, WDK)
		railing(body, x0 + 18.0, z0 + 8.4, x0 + 25.0, z0 + 9.6, ht, WDK)
	cut_y = INF


#Height the sky-docks masts, their moored airships and the wizard tower stand cut to while the roofs are off: the
#sky-docks terminal wall height.
func tower_cut(lv: int) -> float:
	return room_height("skydocks", lv)


func _mast(cx: float, cz: float, a: float, ht: float, main: bool) -> void:
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		box(body, cx + s.x * a - 0.4, cz + s.y * a - 0.4, cx + s.x * a + 0.4, cz + s.y * a + 0.4, 0.0, ht, WD, WDK)
	var y: float = 4.0
	while y < ht - 1.0:
		box(body, cx - a, cz + a - 0.2, cx + a, cz + a + 0.2, y, y + 0.4, WDK)
		box(body, cx - a, cz - a - 0.2, cx + a, cz - a + 0.2, y, y + 0.4, WDK)
		box(body, cx - a - 0.2, cz - a, cx - a + 0.2, cz + a, y, y + 0.4, WDK)
		box(body, cx + a - 0.2, cz - a, cx + a + 0.2, cz + a, y, y + 0.4, WDK)
		y += 4.0
	var d: float = a + 2.0 if main else a + 1.0
	box(body, cx - d, cz - d, cx + d, cz + d, ht - 0.6, ht, DECK, WDK)
	railing(body, cx - d, cz - d, cx + d, cz + d, ht, WDK)
	var ly: float = 1.0
	while ly < ht - 0.6:
		box(body, cx - 0.9, cz + a + 0.5, cx + 0.9, cz + a + 0.75, ly, ly + 0.25, WD2)
		ly += 1.2
	box(body, cx - 1.0, cz + a + 0.4, cx - 0.8, cz + a + 0.8, 0.0, ht, WDK)
	box(body, cx + 0.8, cz + a + 0.4, cx + 1.0, cz + a + 0.8, 0.0, ht, WDK)
	var mh: float = ht + (8.0 if main else 5.0)
	box(body, cx - 0.35, cz - 0.35, cx + 0.35, cz + 0.35, ht, mh, IRON)
	lit_box(body, cx - 0.7, cz - 0.7, cx + 0.7, cz + 0.7, mh, mh + 1.2, BEACON, BEACON_NIGHT)
	if main:
		box(body, cx + d - 0.6, cz - d + 0.2, cx + d - 0.3, cz - d + 0.5, ht, ht + 4.0, IRON)
		box(body, cx + d - 3.0, cz - d + 0.2, cx + d - 0.6, cz - d + 0.6, ht + 2.8, ht + 3.8, PENNANT)
		lamp(body, cx - d + 0.9, cz + d - 0.9, ht, 1.2)
		lamp(body, cx + d - 0.9, cz + d - 0.9, ht, 1.2)


#Wizard tower: banded walls with slits and a rune ring per level in the style rune colours, a stepped spire in the
#tower palette with a cap ring and star in its trim, a glowing orb, and corner turrets from level 3.
func teleport(r: Rect2, lv: int) -> void:
	var cx: float = r.get_center().x
	var cz: float = r.get_center().y
	var a: float = minf(r.size.x, r.size.y) / 2.0 - 2.2
	var h: float = 26.0 + lv * 4.0 - 12.0
	cut_y = tower_cut(lv)
	box(body, cx - a - 0.6, cz - a - 0.6, cx + a + 0.6, cz + a + 0.6, -0.6, 0.6, STONE, STONE2)
	courses(body, cx - a, cz - a, cx + a, cz + a, 0.6, h, tower_pal)
	var y: float = 3.0
	while y + 2.4 < h:
		for sx: float in [-a * 0.5, 0.0, a * 0.5]:
			box(body, cx + sx - 0.3, cz + a, cx + sx + 0.3, cz + a + 0.2, y, y + 2.4, style.rune, NONE, style.rune_night)
		y += 4.8
	GuildKitSpecial.runes(self, cx, cz, a, h, lv, style.rune_night, style.rune)
	box(body, cx - 1.0, cz + a, cx + 1.0, cz + a + 0.2, 0.6, 4.0, DOOR)
	box(roof, cx - a - 0.5, cz - a - 0.5, cx + a + 0.5, cz + a + 0.5, h, h + 0.8, tower_pal["trim"])
	spire(roof, cx, cz, a, h + 0.8, 10.0, tower_pal)
	var top_y: float = h + 0.8 + 10.0 + 2.0
	box(roof, cx - 0.8, cz - 0.2, cx + 0.8, cz + 0.2, top_y, top_y + 0.4, tower_pal["trim"])
	box(roof, cx - 0.2, cz - 0.2, cx + 0.2, cz + 0.2, top_y - 0.6, top_y + 1.0, tower_pal["trim"])
	lit_box(roof, cx - 0.6, cz - 0.6, cx + 0.6, cz + 0.6, top_y + 1.0, top_y + 2.2, style.rune_night, style.rune_night)
	if lv >= 3:
		for sx: float in [-1.0, 1.0]:
			var tx: float = cx + sx * (a - 0.6)
			var tz: float = cz + a - 0.6
			courses(body, tx - 1.6, tz - 1.6, tx + 1.6, tz + 1.6, 0.6, h * 0.6, tower_pal)
			lit_box(body, tx - 0.25, tz + 1.6, tx + 0.25, tz + 1.8, h * 0.3, h * 0.3 + 1.6, style.rune, style.rune_night)
			spire(roof, tx, tz, 1.6, h * 0.6, 4.0, tower_pal)
	cut_y = INF


func _plaza(r: Rect2) -> void:
	var z: float = r.position.y
	var k: int = 0
	while z < r.end.y - 0.01:
		var x: float = r.position.x
		var j: int = k
		while x < r.end.x - 0.01:
			top(body, x, z, minf(r.end.x, x + 3.0), minf(r.end.y, z + 3.0), 0.15, STONE if j % 2 == 0 else STONE2)
			x += 3.0
			j += 1
		z += 3.0
		k += 1
	var fx: float = r.position.x + 6.0
	var fz: float = r.end.y - 4.0
	box(body, fx - 0.8, fz - 0.8, fx + 0.8, fz + 0.8, 0.15, 0.9, STONE2)
	box(body, fx - 0.25, fz - 0.25, fx + 0.25, fz + 0.25, 0.9, 16.0, STEEL)
	box(body, fx - 5.0, fz - 0.15, fx - 0.25, fz + 0.15, 12.5, 15.5, BANNER)
	box(body, fx - 0.4, fz - 0.4, fx + 0.4, fz + 0.4, 16.0, 16.6, GOLD)
	lamp(body, r.position.x + 2.0, r.position.y + 2.5, 0.15, 4.0)
	lamp(body, r.end.x - 2.0, r.position.y + 2.5, 0.15, 4.0)
	lamp(body, r.end.x - 2.0, r.end.y - 3.0, 0.15, 4.0)
	for i: int in 2:
		var px: float = r.position.x + 11.0 + i * 8.0
		var pz: float = r.end.y - 4.5
		box(body, px, pz, px + 6.0, pz + 2.6, 0.15, 1.3, WD, WDK)
		for f: int in 4:
			box(body, px + 0.5 + f * 1.4, pz + 0.6, px + 1.5 + f * 1.4, pz + 2.0, 1.3, 1.9, FLOWERS[(f + i) % FLOWERS.size()])


func _fence(r: Rect2, gaps: Dictionary) -> void:
	var x0: float = r.position.x + INSET
	var z0: float = r.position.y + INSET
	var x1: float = r.end.x - INSET
	var z1: float = r.end.y - INSET
	_fence_run(x0, x1, z0, true, gaps.get("n", []) as Array)
	_fence_run(x0, x1, z1, true, gaps.get("s", []) as Array)
	_fence_run(z0, z1, x0, false, gaps.get("w", []) as Array)
	_fence_run(z0, z1, x1, false, gaps.get("e", []) as Array)


#Piers every 3 and two rails along one side; along_x runs from a to b at fixed z c, else along z at fixed x c.
func _fence_run(a: float, b: float, c: float, along_x: bool, gaps: Array) -> void:
	var t: float = a
	while t < b - 0.01:
		var u: float = minf(b, t + 3.0)
		var open: bool = false
		for g: Array in gaps:
			if u > float(g[0]) and t < float(g[1]):
				open = true
		if not open:
			_fb(t, t + 0.7, c, along_x, 0.0, 2.4, 0.35, WDK)
			_fb(t, u, c, along_x, 1.5, 1.85, 0.15, WD)
			_fb(t, u, c, along_x, 0.6, 0.9, 0.15, WD)
		t = u
	var shut: bool = true
	for g: Array in gaps:
		if b > float(g[0]) - 0.01 and b - 0.7 < float(g[1]):
			shut = false
	if shut:
		_fb(b - 0.7, b, c, along_x, 0.0, 2.4, 0.35, WDK)


func _fb(t0: float, t1: float, c: float, along_x: bool, y0: float, y1: float, half: float, col: Color) -> void:
	if along_x:
		box(body, t0, c - half, t1, c + half, y0, y1, col)
	else:
		box(body, c - half, t0, c + half, t1, y0, y1, col)

#Furniture on the floor inside x0..x1, z0..z1: bunks and lockers per barracks level, shelves per library level,
#crates per skydocks level, and the bed, bathroom and second bed per bed quality.
func furnish(kind: String, x0: float, z0: float, x1: float, z1: float, lv: int) -> void:
	var mx: float = (x0 + x1) / 2.0
	var mz: float = (z0 + z1) / 2.0
	match kind:
		"barracks":
			for i: int in lv + 1:
				var x: float = x0 + 1.0 + i * 5.5
				if x + 4.0 > x1:
					break
				_fu(x, z0 + 0.2, x + 4.0, z0 + 0.9, 0.0, 2.6, WD)
				for k: int in 4:
					_fu(x + 0.5 + k, z0 + 0.9, x + 0.75 + k, z0 + 1.1, 0.4, 3.2, STEEL)
			for i: int in lv:
				var x: float = x0 + 2.0 + i * 4.0
				_fu(x, z1 - 2.2, x + 1.4, z1 - 1.2, 0.0, 3.0, STEEL)
				_fu(x + 0.3, z1 - 2.0, x + 1.1, z1 - 1.4, 3.0, 3.8, STEEL)
				_fu(x1 - 3.0 - i * 3.0, mz - 1.0, x1 - 1.0 - i * 3.0, mz + 0.4, 0.0, 1.3, WD2)
				_fu(x1 - 3.0 - i * 3.0, mz + 0.4, x1 - 1.0 - i * 3.0, mz + 0.5, 0.9, 1.1, BRASS)
		"library":
			for i: int in lv + 1:
				var x: float = x0 + 0.5 + i * 7.2
				if x + 6.5 > x1:
					break
				_fu(x, z0 + 0.2, x + 6.5, z0 + 1.4, 0.0, 3.4, WD)
				for k: int in 8:
					for s: Vector2 in [Vector2(0.4, 1.4), Vector2(1.8, 2.8)]:
						_fu(x + 0.4 + k * 0.75, z0 + 1.4, x + 1.0 + k * 0.75, z0 + 1.55, s.x, s.y, BOOKS[(k + i) % BOOKS.size()])
			_fu(mx - 2.5, mz, mx + 2.5, mz + 2.0, 0.0, 1.4, WD2)
			lit_box(body, mx + 1.2, mz + 0.4, mx + 1.8, mz + 1.0, FLOOR_Y + 1.4, FLOOR_Y + 2.1, LAMP, LAMP)
			_fu(mx - 0.8, mz + 2.4, mx + 0.8, mz + 3.4, 0.0, 0.9, WD)
		"skydocks":
			for i: int in lv + 2:
				var cx: float = x0 + 1.0 + (i % 3) * 3.0
				var cz: float = z1 - 3.0 - floorf(i / 3.0) * 3.0
				_fu(cx, cz, cx + 2.4, cz + 2.4, 0.0, 1.8, WD2)
		"bed":
			var bw: float = 5.0 if lv >= 2 else 3.2
			var bx: float = x0 + 0.6
			_bed(bx, z0 + 0.4, bw, 6.0, BLUE)
			_fu(bx + bw + 0.4, z0 + 0.3, bx + bw + 2.2, z0 + 2.1, 0.0, 1.3, WD2)
			lit_box(body, bx + bw + 0.9, z0 + 0.8, bx + bw + 1.7, z0 + 1.6, FLOOR_Y + 1.3, FLOOR_Y + 2.4, LAMP, LAMP)
			if lv >= 3:
				_fu(x1 - 6.0, z0, x1 - 5.6, z1 - 4.0, 0.0, 2.0, pal["wall"])
				_fu(x1 - 5.2, z0 + 0.4, x1 - 0.4, z0 + 3.0, 0.0, 1.2, WHITE)
				_fu(x1 - 2.0, z0 + 4.0, x1 - 0.6, z0 + 5.5, 0.0, 1.0, WHITE)
			if lv >= 4:
				_fu(x0 + 0.6, z1 - 3.8, x0 + 7.0, z1 - 0.5, 0.0, 1.0, WD)
				_fu(x0 + 0.8, z1 - 3.6, x0 + 6.8, z1 - 0.7, 1.0, 1.4, WHITE)
				_fu(x0 + 2.4, z1 - 3.6, x0 + 6.8, z1 - 0.7, 1.4, 1.6, RED)
			top(body, mx - 2.0, mz - 1.0, mx + 2.0, mz + 2.0, FLOOR_Y + 0.04, RUG)


#Bed frame w wide and l long from bx, bz with sheet, blanket, pillow and headboard.
func _bed(bx: float, bz: float, w: float, l: float, blanket: Color) -> void:
	_fu(bx, bz, bx + w, bz + l, 0.0, 1.0, WD)
	_fu(bx + 0.2, bz + 0.2, bx + w - 0.2, bz + l - 0.2, 1.0, 1.4, WHITE)
	_fu(bx + 0.2, bz + 1.9, bx + w - 0.2, bz + l - 0.2, 1.4, 1.6, blanket)
	_fu(bx + 0.5, bz + 0.3, bx + w - 0.5, bz + 1.5, 1.4, 1.9, WHITE)
	_fu(bx, bz - 0.1, bx + w, bz + 0.3, 0.0, 2.4, WD)


#Furniture box standing on the room floor.
func _fu(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, col: Color) -> void:
	box(body, x0, z0, x1, z1, FLOOR_Y + y0, FLOOR_Y + y1, col)


#Top, south, east and west faces of an axis box; the north and bottom faces never face the map camera.
#top NONE leaves the top open; side NONE takes the top colour. night is the glow colour or NONE.
func box(b: Buf, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, top: Color,
		side: Color = NONE, night: Color = NONE) -> void:
	var ax: float = minf(x0, x1)
	var bx: float = maxf(x0, x1)
	var az: float = minf(z0, z1)
	var bz: float = maxf(z0, z1)
	var ay: float = minf(y0, y1)
	var by: float = maxf(y0, y1)
	var s: Color = side if side.a > 0.0 else top
	if b == body and by > cut_y + 0.001:
		if ay < cut_y - 0.001:
			box(body, ax, az, bx, bz, ay, cut_y, s, s, night)
		box(roof, ax, az, bx, bz, maxf(ay, cut_y), by, top, side, night)
		return
	if top.a > 0.0:
		b.quad(Vector3(ax, by, az), Vector3(ax, by, bz), Vector3(bx, by, az), Vector3(bx, by, bz), top, night, 1.0)
	b.quad(Vector3(ax, by, bz), Vector3(ax, ay, bz), Vector3(bx, by, bz), Vector3(bx, ay, bz), s, night, SHADE_S)
	b.quad(Vector3(bx, by, az), Vector3(bx, ay, az), Vector3(bx, by, bz), Vector3(bx, ay, bz), s, night, SHADE_E)
	b.quad(Vector3(ax, by, az), Vector3(ax, ay, az), Vector3(ax, by, bz), Vector3(ax, ay, bz), s, night, SHADE_W)


#A box whose every face glows: col by day, night colour after dark.
func lit_box(b: Buf, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, col: Color, night: Color) -> void:
	box(b, x0, z0, x1, z1, y0, y1, col, col, night)


func top(b: Buf, x0: float, z0: float, x1: float, z1: float, y: float, col: Color, night: Color = NONE) -> void:
	b.quad(Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z0), Vector3(x1, y, z1), col, night, 1.0)


#Stacked wall courses bh high in wall and wall2, capped with cap on the top course.
func courses(b: Buf, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, palette: Dictionary) -> void:
	var y: float = y0
	var k: int = 0
	var bh: float = float(palette["bh"])
	while y < y1 - 0.01 and k < 64:
		var y2: float = minf(y1, y + bh)
		box(b, x0, z0, x1, z1, y, y2, palette["cap"] if y2 >= y1 - 0.01 else NONE, palette["wall2"] if k % 2 else palette["wall"])
		y = y2
		k += 1


func chimney(b: Buf, x: float, z: float, y0: float, h: float, palette: Dictionary, steam: bool) -> void:
	box(b, x - 0.7, z - 0.7, x + 0.7, z + 0.7, y0, y0 + h, palette["chim"], mul(palette["chim"], 0.95))
	box(b, x - 0.9, z - 0.9, x + 0.9, z + 0.9, y0 + h, y0 + h + 0.5, IRON)
	if steam:
		for p: Vector3 in [Vector3(0.2, 1.4, 0.7), Vector3(-0.5, 2.8, 0.9), Vector3(0.6, 4.4, 1.1)]:
			box(b, x + p.x - p.z, z - p.z, x + p.x + p.z, z + p.z, y0 + h + p.y, y0 + h + p.y + p.z * 1.4, WHITE)


#Stepped hip: tiers inset toward a ridge cap; k scales the tier height. Returns the top of the last tier.
func hip(b: Buf, x0: float, z0: float, x1: float, z1: float, y: float, palette: Dictionary, k: float = 1.0) -> float:
	var w: float = x1 - x0
	var d: float = z1 - z0
	var m: float = minf(w, d)
	var n: int = clampi(roundi(m / 3.6), 2, 8)
	var stp: float = (m / 2.0 - 0.8) / n
	for i: int in n:
		var ins: float = 0.0 if i == 0 else i * stp
		var c: Color = palette["roof2"] if i % 2 else palette["roof"]
		box(b, x0 + ins, z0 + ins, x1 - ins, z1 - ins, y + i * 1.35 * k, y + (i + 1) * 1.35 * k, c, mul(c, 0.9))
	var ins2: float = (n - 1) * stp + 0.6
	var yt: float = y + n * 1.35 * k
	if w >= d and x1 - ins2 > x0 + ins2:
		box(b, x0 + ins2, (z0 + z1) / 2.0 - 0.5, x1 - ins2, (z0 + z1) / 2.0 + 0.5, yt, yt + 0.6 * k, palette["trim"])
	elif z1 - ins2 > z0 + ins2:
		box(b, (x0 + x1) / 2.0 - 0.5, z0 + ins2, (x0 + x1) / 2.0 + 0.5, z1 - ins2, yt, yt + 0.6 * k, palette["trim"])
	return yt


func spire(b: Buf, cx: float, cz: float, a: float, y: float, h: float, palette: Dictionary) -> void:
	for i: int in 6:
		var r: float = a * (1.0 - i / 6.0) + 0.2
		var c: Color = palette["roof2"] if i % 2 else palette["roof"]
		box(b, cx - r, cz - r, cx + r, cz + r, y + i * h / 6.0, y + (i + 1) * h / 6.0, c)
	box(b, cx - 0.15, cz - 0.15, cx + 0.15, cz + 0.15, y + h, y + h + 2.0, palette["cap"])


#Square tower in courses with glass slits; cap "cupola" or "clock".
func tower(b: Buf, cx: float, cz: float, a: float, y0: float, h: float, palette: Dictionary, cap: String) -> void:
	courses(b, cx - a, cz - a, cx + a, cz + a, y0, y0 + h, palette)
	var y: float = y0 + 2.5
	while y + 1.6 < y0 + h:
		box(b, cx - 0.3, cz + a, cx + 0.3, cz + a + 0.2, y, y + 1.6, palette["glass"], NONE, LAMP)
		y += 3.2
	var yt: float = y0 + h
	if cap == "clock":
		box(b, cx - a * 0.7, cz + a, cx + a * 0.7, cz + a + 0.25, yt - a * 1.6, yt - 0.2, palette["acc"])
		box(b, cx - 0.15, cz + a + 0.25, cx + 0.15, cz + a + 0.4, yt - a * 1.2, yt - a * 0.4, BLACK)
		box(b, cx, cz + a + 0.25, cx + a * 0.4, cz + a + 0.4, yt - a * 0.95, yt - a * 0.75, BLACK)
		box(b, cx - a - 0.4, cz - a - 0.4, cx + a + 0.4, cz + a + 0.4, yt, yt + 0.6, palette["cap"])
		spire(b, cx, cz, a + 0.3, yt + 0.6, a * 1.8, palette)
	elif cap == "cupola":
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			box(b, cx + s.x * a - 0.2, cz + s.y * a - 0.2, cx + s.x * a + 0.2, cz + s.y * a + 0.2, yt, yt + 2.2, palette["cap"])
		box(b, cx - a * 0.6, cz - a * 0.6, cx + a * 0.6, cz + a * 0.6, yt, yt + 1.4, BRASS)
		hip(b, cx - a - 0.3, cz - a - 0.3, cx + a + 0.3, cz + a + 0.3, yt + 2.2, palette, 0.8)


#Iron post with a lantern that glows at night; h is the post height.
func lamp(b: Buf, x: float, z: float, y: float, h: float) -> void:
	box(b, x - 0.3, z - 0.3, x + 0.3, z + 0.3, y, y + h, POST, POST2)
	lit_box(b, x - 0.9, z - 0.9, x + 0.9, z + 0.9, y + h, y + h + 1.6, LAMP_DAY, LAMP)
	box(b, x - 1.1, z - 1.1, x + 1.1, z + 1.1, y + h + 1.6, y + h + 2.1, POST)
	box(b, x - 0.25, z - 0.25, x + 0.25, z + 0.25, y + h + 2.1, y + h + 2.7, POST)


func railing(b: Buf, x0: float, z0: float, x1: float, z1: float, y: float, col: Color) -> void:
	var h: float = 2.2
	box(b, x0, z0, x1, z0 + 0.3, y + h - 0.3, y + h, col)
	box(b, x0, z1 - 0.3, x1, z1, y + h - 0.3, y + h, col)
	box(b, x0, z0, x0 + 0.3, z1, y + h - 0.3, y + h, col)
	box(b, x1 - 0.3, z0, x1, z1, y + h - 0.3, y + h, col)
	var x: float = x0
	while x <= x1 + 0.01:
		var xa: float = clampf(x, x0 + 0.15, x1 - 0.15)
		box(b, xa - 0.15, z1 - 0.3, xa + 0.15, z1, y, y + h, col)
		box(b, xa - 0.15, z0, xa + 0.15, z0 + 0.3, y, y + h, col)
		x += 3.0
	var z: float = z0 + 3.0
	while z < z1 - 0.5:
		box(b, x0, z - 0.15, x0 + 0.3, z + 0.15, y, y + h, col)
		box(b, x1 - 0.3, z - 0.15, x1, z + 0.15, y, y + h, col)
		z += 3.0


#Plank deck with posts, rails and a table under a red umbrella.
func patio(r: Rect2) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var z1: float = r.end.y
	box(body, x0, z0, x1, z1, -0.4, 0.5, NONE, WDK)
	var z: float = z0
	var k: int = 0
	while z < z1 - 0.01:
		top(body, x0, z, x1, minf(z1, z + 1.0), 0.5, DECK if k % 2 else WD2)
		z += 1.0
		k += 1
	var x: float = x0 + 0.2
	while x <= x1 - 0.4:
		for zz: float in [z0 + 0.2, z1 - 0.6]:
			box(body, x, zz, x + 0.4, zz + 0.4, 0.5, 2.2, WDK)
		x += 2.0
	z = z0 + 0.2
	while z <= z1 - 0.4:
		for xx: float in [x0 + 0.2, x1 - 0.6]:
			box(body, xx, z, xx + 0.4, z + 0.4, 0.5, 2.2, WDK)
		z += 2.0
	box(body, x0, z1 - 0.6, x1, z1 - 0.2, 1.8, 2.2, WD2)
	box(body, x1 - 0.6, z0, x1 - 0.2, z1, 1.8, 2.2, WD2)
	var tx: float = r.get_center().x
	var tz: float = r.get_center().y
	var u: float = minf(2.3, minf(r.size.x, r.size.y) / 2.0 - 0.2)
	box(body, tx - 1.0, tz - 1.0, tx + 1.0, tz + 1.0, 0.5, 1.9, WD2)
	box(body, tx - 0.2, tz - 0.2, tx + 0.2, tz + 0.2, 1.9, 4.6, WDK)
	box(body, tx - u, tz - u, tx + u, tz + u, 4.6, 5.2, RED)


#Sand ring with posts and ropes; one training dummy per level.
func sparring_yard(r: Rect2, lv: int) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	var x1: float = r.end.x
	var z1: float = r.end.y
	box(body, x0 + 0.5, z0 + 0.5, x1 - 0.5, z1 - 0.5, -0.2, 0.4, SAND, mul(SAND, 0.8))
	var a: float = x0 + 4.0
	var b: float = z0 + 4.0
	var c: float = x1 - 4.0
	var d: float = z1 - 4.0
	top(body, a, b, c, d, 0.45, CANVAS)
	for p: Vector2 in [Vector2(a, b), Vector2(c, b), Vector2(a, d), Vector2(c, d)]:
		box(body, p.x - 0.5, p.y - 0.5, p.x + 0.5, p.y + 0.5, 0.4, 3.8, RED)
	for h: float in [2.4, 3.3]:
		box(body, a, b - 0.12, c, b + 0.12, h, h + 0.25, RED)
		box(body, a, d - 0.12, c, d + 0.12, h, h + 0.25, RED)
		box(body, a - 0.12, b, a + 0.12, d, h, h + 0.25, RED)
		box(body, c - 0.12, b, c + 0.12, d, h, h + 0.25, RED)
	for i: int in lv:
		var x: float = x0 + 1.0 + i * 2.2
		box(body, x, z1 - 2.2, x + 0.4, z1 - 1.8, 0.4, 3.4, WD)
		box(body, x - 0.6, z1 - 2.3, x + 1.0, z1 - 1.7, 2.4, 3.4, HAY)


#Dirt course with hurdles and a beam; a wall from level 2, tyres from 3, a rope frame from 4.
func obstacle_yard(r: Rect2, lv: int) -> void:
	var x0: float = r.position.x
	var z0: float = r.position.y
	box(body, x0 + 0.5, z0 + 0.5, r.end.x - 0.5, r.end.y - 0.5, -0.2, 0.4, DIRT, mul(DIRT, 0.8))
	for p: Vector2 in [Vector2(x0 + 8.0, z0 + 8.0), Vector2(x0 + 8.0, z0 + 20.0)]:
		_yb(p.x - 2.4, p.y - 0.3, p.x - 1.8, p.y + 0.3, 0.0, 2.2, WHITE)
		_yb(p.x + 1.8, p.y - 0.3, p.x + 2.4, p.y + 0.3, 0.0, 2.2, WHITE)
		_yb(p.x - 2.4, p.y - 0.25, p.x + 2.4, p.y + 0.25, 1.8, 2.3, RED)
	_yb(x0 + 4.0, z0 + 32.0, x0 + 20.0, z0 + 32.8, 0.8, 1.4, WD2)
	_yb(x0 + 6.0, z0 + 32.0, x0 + 6.6, z0 + 32.8, 0.0, 0.8, WD)
	_yb(x0 + 17.0, z0 + 32.0, x0 + 17.6, z0 + 32.8, 0.0, 0.8, WD)
	if lv >= 2:
		_yb(x0 + 26.0, z0 + 6.0, x0 + 32.0, z0 + 7.2, 0.0, 4.5, WD)
	if lv >= 3:
		for i: int in 6:
			var tx: float = x0 + 25.0 + (i % 3) * 2.6
			var tz: float = z0 + 18.0 + floorf(i / 3.0) * 2.6
			_yb(tx, tz, tx + 1.8, tz + 1.8, 0.0, 0.7, BLACK)
	if lv >= 4:
		_yb(x0 + 28.0, z0 + 30.0, x0 + 28.6, z0 + 30.6, 0.0, 6.0, WD)
		_yb(x0 + 35.0, z0 + 30.0, x0 + 35.6, z0 + 30.6, 0.0, 6.0, WD)
		_yb(x0 + 28.0, z0 + 30.0, x0 + 35.6, z0 + 30.6, 6.0, 6.5, WD)
		_yb(x0 + 31.6, z0 + 30.2, x0 + 31.9, z0 + 30.5, 1.0, 6.0, HAY)


#Figure in metal with a steel sword on a stone plinth: 1.4x from level 2, a fountain basin with four glowing jets from level 3.
#Anything above the level 1 height goes in the roof buffer.
func statue(r: Rect2, lv: int, metal: Color) -> void:
	var cx: float = r.get_center().x
	var cz: float = r.get_center().y
	if lv >= 3:
		GuildKitSpecial.fountain(self, cx, cz, STONE)
	var k: float = 1.4 if lv >= 2 else 1.0
	var parts: Array = [[-3, -3, 3, 3, 0.1, 0.6, STONE], [-1.8, -1.8, 1.8, 1.8, 0.6, 3, STONE2],
		[-0.9, -0.5, 0.9, 0.5, 3, 5.5, metal], [-1.1, -0.6, 1.1, 0.6, 5.5, 7.8, metal], [-0.6, -0.5, 0.6, 0.5, 7.8, 9, metal],
		[1.1, -0.3, 1.6, 0.3, 6.5, 10, metal], [1.2, -0.15, 1.5, 0.15, 10, STATUE_CUT, STEEL]]
	cut_y = STATUE_CUT
	for q: Array in parts:
		box(body, cx + float(q[0]) * k, cz + float(q[1]) * k, cx + float(q[2]) * k, cz + float(q[3]) * k,
			float(q[4]) * k, float(q[5]) * k, q[6])
	cut_y = INF


#Scaffold cage inside r: poles, plank decks every 4.5, netting, braces, a hoist and material piles, seeded by key.
#h is the height of the building it wraps.
func scaffold(r: Rect2, h: float, key: String) -> void:
	var b: Buf = roof
	var pw: float = 0.7
	var x0: float = r.position.x + 1.6
	var z0: float = r.position.y + 1.6
	var x1: float = r.end.x - 2.6
	var z1: float = r.end.y - 2.2
	if x1 - x0 < 2.0 or z1 - z0 < 2.0:
		return
	var H: float = h + 7.0
	var hash_value: int = 0
	for i: int in key.length():
		hash_value = (hash_value * 31 + key.unicode_at(i)) & 0x7fffffff
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash_value
	var xs: Array[float] = []
	var zs: Array[float] = []
	var nx: int = maxi(1, roundi((x1 - x0) / 6.0))
	var nz: int = maxi(1, roundi((z1 - z0) / 6.0))
	for i: int in nx + 1:
		xs.append(x0 + (x1 - x0) * i / nx)
	for i: int in nz + 1:
		zs.append(z0 + (z1 - z0) * i / nz)
	for x: float in xs:
		for z: float in [z0, z1]:
			box(b, x - pw, z - pw, x + pw, z + pw, 0.0, H, POLE, POLE2)
	for z: float in zs:
		for x: float in [x0, x1]:
			box(b, x - pw, z - pw, x + pw, z + pw, 0.0, H, POLE, POLE2)
	var y: float = 4.5
	while y < H:
		box(b, x0 - 1.0, z1 - 0.6, x1 + 1.0, z1 + 1.4, y, y + 0.6, PLANK, PLANK2)
		box(b, x0 - 1.0, z0 - 1.4, x1 + 1.0, z0 + 0.6, y, y + 0.6, PLANK, PLANK2)
		box(b, x0 - 1.4, z0, x0 + 0.6, z1, y, y + 0.6, PLANK, PLANK2)
		box(b, x1 - 0.6, z0, x1 + 1.4, z1, y, y + 0.6, PLANK, PLANK2)
		box(b, x0 - 1.0, z1 + 1.1, x1 + 1.0, z1 + 1.5, y + 1.8, y + 2.3, POLE, POLE2)
		y += 4.5
	for i: int in xs.size() - 1:
		if (i + key.length() % 2) % 2 == 0:
			box(b, xs[i] + pw, z1 + 0.9, xs[i + 1] - pw, z1 + 1.15, 1.2, H - 1.5, NET, NET2)
	for i: int in zs.size() - 1:
		if i % 2 == 1:
			box(b, x1 + 0.9, zs[i] + pw, x1 + 1.15, zs[i + 1] - pw, 1.2, H - 1.5, NET, NET2)
	for i: int in xs.size() - 1:
		for s: int in 8:
			var f: float = s / 8.0
			var bx: float = xs[i] + (xs[i + 1] - xs[i]) * f
			var by: float = 0.6 + f * minf(H - 2.0, 9.0)
			box(b, bx - 0.4, z1 + 1.5, bx + 0.5, z1 + 1.9, by, by + 0.8, POLE2)
	box(b, x1 - pw, z0 - pw, x1 + pw, z0 + pw, H, H + 6.0, POLE, POLE2)
	box(b, x1 - 5.0, z0 - 0.4, x1 + 0.6, z0 + 0.4, H + 5.0, H + 5.8, POLE, POLE2)
	box(b, x1 - 4.4, z0 - 0.1, x1 - 4.2, z0 + 0.1, H - 1.0, H + 5.0, BLACK)
	box(b, x1 - 5.0, z0 - 0.6, x1 - 3.6, z0 + 0.6, H - 2.4, H - 1.0, IRON)
	_materials(x0 + 1.5, z0 + 1.5, x1 - 1.5, z1 - 1.5, rng)


func _materials(x0: float, z0: float, x1: float, z1: float, rng: RandomNumberGenerator) -> void:
	if x1 - x0 < 6.0 or z1 - z0 < 6.0:
		return
	var b: Buf = roof
	var sx: float = x0 + rng.randf() * maxf(0.0, x1 - x0 - 18.0)
	var sz: float = z1 - 6.0
	for l: int in 2 + rng.randi_range(0, 1):
		for q: int in 3:
			box(b, sx + q * 1.3, sz, sx + q * 1.3 + 1.2, sz + 6.0, l * 0.9, l * 0.9 + 0.85, PLANK if l % 2 else PLANK3, PLANK2)
	if sx + 8.6 <= x1:
		for p: Vector3 in [Vector3(0, 0, 0), Vector3(1.9, 0, 0), Vector3(0, 1.7, 0), Vector3(1.9, 1.7, 0), Vector3(0.9, 0.8, 1)]:
			box(b, sx + 5.0 + p.x, sz + 0.6 + p.y, sx + 6.7 + p.x, sz + 2.1 + p.y, p.z * 1.3, p.z * 1.3 + 1.25, CUT, CUT2)
	if sx + 13.6 <= x1:
		for l: int in 3:
			box(b, sx + 8.4 + l * 0.8, sz + 2.4 + l * 0.5, sx + 13.6 - l * 0.8, sz + 5.6 - l * 0.5, l * 0.7, l * 0.7 + 0.75,
				GRAVEL, GRAVEL2)
	if sx + 17.8 <= x1:
		box(b, sx + 14.5, sz + 0.8, sx + 15.9, sz + 1.8, 0.0, 1.1, SACK, SACK2)
		box(b, sx + 16.4, sz + 0.6, sx + 17.8, sz + 2.0, 0.0, 1.9, BARREL, WDK)


func _yb(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, col: Color) -> void:
	box(body, x0, z0, x1, z1, 0.4 + y0, 0.4 + y1, col)


#Quads in authored units with day colour, night colour and glow; mesh() scales them to world units. Quads added while
#front is set carry colour alpha 0: front wall vertices the guild shader drops when the roofs fade.
class Buf:
	var pos: PackedVector3Array = PackedVector3Array()
	var col: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var front: bool = false

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, day: Color, night: Color, shade: float) -> void:
		var d: Color = Color(day.r * shade, day.g * shade, day.b * shade, 0.0 if front else 1.0)
		var glow: float = 1.0 if night.a > 0.0 else 0.0
		var n: Color = Color(night.r * shade, night.g * shade, night.b * shade) if glow > 0.0 else d
		pos.append_array(PackedVector3Array([p0, p1, p2, p3]))
		for i: int in 4:
			col.append(d)
			uv.append(Vector2(n.r, n.g))
			uv2.append(Vector2(n.b, glow))

	func vertex_count() -> int:
		return pos.size()

	#Authored-unit bounds of every vertex; an empty buffer gives an empty AABB.
	func bounds() -> AABB:
		if pos.is_empty():
			return AABB()
		var out: AABB = AABB(pos[0], Vector3.ZERO)
		for p: Vector3 in pos:
			out = out.expand(p)
		return out

	func mesh() -> ArrayMesh:
		var out: ArrayMesh = ArrayMesh.new()
		var n: int = pos.size()
		if n == 0:
			return out
		var verts: PackedVector3Array = PackedVector3Array()
		verts.resize(n)
		for i: int in n:
			verts[i] = Vector3(pos[i].x * GuildKitCommon.SX, pos[i].y * GuildKitCommon.SY, pos[i].z * GuildKitCommon.SX)
		var index: PackedInt32Array = PackedInt32Array()
		for base: int in range(0, n, 4):
			index.append_array(PackedInt32Array([base, base + 1, base + 2, base + 2, base + 1, base + 3]))
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = col
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = index
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out
