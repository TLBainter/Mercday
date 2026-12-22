@tool
class_name BakeSettleLight extends MapBakeStep

#RGBA8 night light map over PLAY_RECT at TEXEL image px. Emitters are placed buildings and forts, street lamps and
#plazas, each with its TSVs/MapLights.tsv row; torch and brazier pools stay in light_map. R holds the light that goes
#out late at night, G the rest, B the weighted tone (0 fire, 1 pale) and A the weighted emitter top in world y, which
#caps how high on a facade light reaches. Light falls off as (1 - d / radius)^2 from the emitter footprint, drops by
#BLOCK_GAIN per building or wall crossed, is blurred into pools and saturated. Ruins, the crater and nations with no
#glow colour stay dark.

const STAGE := 10
const TEXEL: int = 4
const W: int = MapConst.PLAY_W / TEXEL
const H: int = MapConst.PLAY_H / TEXEL
const OX: float = 800.0
const OZ: float = 500.0
const INSIDE_GAIN: float = 0.35
const BLOCK_GAIN: float = 0.3
const MAX_BLOCKS: int = 3
const SATURATE: float = 1.3
const LAMP_STEP: int = 12
const LAMP_MIN_WIDTH: int = 4
const LAMP_KINDS: PackedStringArray = ["capital", "city"]
const LAMP_LIFT: float = 6.0
const PLAZA_LIFT: float = 3.0
const TONE_JITTER: float = 0.08
const WALL: int = -1
const FALLBACK_BOX: AABB = AABB(Vector3(-3.0, 0.0, -6.0), Vector3(6.0, 6.0, 6.0))
const KIT_PATH: String = "kits/%s.res"


func _init() -> void:
	inputs = PackedStringArray(["settlements", "settle_layout", "place_settlement", "place_fort", "wall_occ",
		"block_nation", MapLightsTable.PATH, "kits/*"])
	outputs = PackedStringArray(["settle_light"])


func run(ctx: MapBakeContext) -> bool:
	var sets: Variant = ctx.get_value("settlements")
	var layout: Variant = ctx.get_value("settle_layout")
	var nat: Image = ctx.get_image("block_nation")
	var walls: Image = ctx.get_image("wall_occ")
	var parts: Array[MapPlacementSet] = []
	for key: String in ["place_settlement", "place_fort"]:
		var ps: MapPlacementSet = ctx.get_value(key) as MapPlacementSet
		if ps == null:
			return ctx.fail("BakeSettleLight: %s missing" % key)
		parts.append(ps)
	if not (sets is Dictionary) or not (layout is Dictionary) or nat == null or walls == null:
		return ctx.fail("BakeSettleLight: settlements, settle_layout, block_nation or wall_occ missing")
	var table: MapLightsTable = MapLightsTable.from_file()
	for e: String in table.errors:
		ctx.log("WARN " + e)
	var boxes: Dictionary = {}
	var box_of: Callable = func(model: String) -> AABB:
		if not boxes.has(model):
			var mesh: Mesh = ResourceLoader.load(ctx.path_of(KIT_PATH % model), "", ResourceLoader.CACHE_MODE_IGNORE) as Mesh
			boxes[model] = mesh.get_aabb() if mesh != null else FALLBACK_BOX
		return boxes[model]
	var got: Dictionary = gather(table, sets, layout, parts, nat, box_of)
	for m: String in got["missing"]:
		ctx.log("WARN MapLights has no row for " + m)
	ctx.put_image("settle_light", build(got["emitters"], got["blockers"], walls), true)
	ctx.log("settle_light %dx%d emitters %d blockers %d %s" % [W, H, (got["emitters"] as Array).size(),
		(got["blockers"] as Array).size(), JSON.stringify(got["counts"], "", true)])
	return not ctx.failed


static func is_dark_nation(n: int) -> bool:
	return n != 0 and MapNations.glow_color(n).a <= 0.0


#Settlement owner -> {"kind", "size_t", "ruin"} from settlements.json rows.
static func owners_of(doc: Dictionary) -> Dictionary:
	var by_owner: Dictionary = {}
	for r: Variant in doc.get("settlements", []):
		var row: Dictionary = r
		var size_t: float = clampf(float(row.get("buildings", 0)) / MapConst.SETTLE_LIGHT_SIZE_FULL, 0.0, 1.0)
		by_owner[int(row.get("owner", -1))] = {"kind": String(row.get("kind", "")), "size_t": size_t,
			"ruin": bool(row.get("ruin", false))}
	return by_owner


#Strength gain and tone shift for one settlement owner; 1 and 0 when the owner is unknown.
static func owner_gain(info: Dictionary) -> Vector2:
	if info.is_empty():
		return Vector2(1.0, 0.0)
	var size_t: float = float(info["size_t"])
	var g: float = float(MapConst.SETTLE_LIGHT_KIND_GAIN.get(String(info["kind"]), 1.0))
	return Vector2(g * (1.0 + MapConst.SETTLE_LIGHT_SIZE_GAIN * size_t), MapConst.SETTLE_LIGHT_SIZE_TONE * size_t)


static func jitter(a: int, b: int) -> float:
	var h: int = (a * 73856093) ^ (b * 19349663)
	return (float(absi(h) % 1001) / 1000.0 * 2.0 - 1.0) * TONE_JITTER


static func nation_at(nat: Image, x: float, z: float) -> int:
	var px: int = clampi(floori(x * nat.get_width() / MapConst.IMG_W), 0, nat.get_width() - 1)
	var pz: int = clampi(floori(z * nat.get_height() / MapConst.IMG_H), 0, nat.get_height() - 1)
	return nat.get_pixel(px, pz).r8 & 127


#Emitters {"rect", "s", "r", "tone", "late", "top", "id"} and blockers {"rect", "id"} from every light source.
#parts holds the settlement and fort placement sets; box_of(model) -> AABB of the kit mesh.
static func gather(table: MapLightsTable, sets: Dictionary, layout: Dictionary, parts: Array[MapPlacementSet],
		nat: Image, box_of: Callable) -> Dictionary:
	var owners: Dictionary = owners_of(sets)
	var ruins: Array[Rect2] = BakeFires.ruin_rects(sets)
	var emitters: Array = []
	var blockers: Array = []
	var counts: Dictionary = {"dark": 0, "ruin": 0, "crater": 0, "unlit": 0}
	var missing: Dictionary = {}
	var base_y: Dictionary = {}
	for k: int in parts.size():
		var ps: MapPlacementSet = parts[k]
		for i: int in ps.count():
			var model: String = ps.model_of(i)
			var p: Vector3 = ps.pos(i)
			var owner: int = ps.tag[4 * i + 2]
			var info: Dictionary = owners.get(owner, {})
			var box: AABB = box_of.call(model)
			var sc: float = ps.xform[5 * i + 4]
			var foot: Rect2 = Rect2(p.x + box.position.x * sc, p.z + box.position.z * sc, box.size.x * sc, box.size.z * sc)
			blockers.append({"rect": foot, "id": blockers.size() + 1})
			var acc: Vector2 = base_y.get(owner, Vector2.ZERO)
			base_y[owner] = acc + Vector2(p.y, 1.0)
			var row: Dictionary = table.row_for(model)
			if row.is_empty():
				missing[PixelLitSwap.base_id(model)] = true
				continue
			if float(row["strength"]) <= 0.0 or float(row["radius"]) <= 0.0:
				counts["unlit"] += 1
				continue
			if bool(info.get("ruin", false)) or BakeFires.in_ruin(p.x, p.z, ruins):
				counts["ruin"] += 1
				continue
			if BakeFires.in_crater(p.x, p.z):
				counts["crater"] += 1
				continue
			if is_dark_nation(nation_at(nat, p.x, p.z)) or is_dark_nation(ps.tag[4 * i] & 127):
				counts["dark"] += 1
				continue
			var at: Rect2 = foot
			match int(row["shape"]):
				MapLightsTable.SHAPE_DOOR:
					at = Rect2(foot.get_center().x, foot.end.y, 0.0, 0.0)
				MapLightsTable.SHAPE_POINT:
					at = Rect2(p.x, p.z, 0.0, 0.0)
			emitters.append(_emitter(row, at, owner_gain(info), p.y + box.end.y * sc, blockers.size(), jitter(i, k * 7919 + owner)))
	_street_lights(table, layout, owners, base_y, nat, emitters, counts)
	var names: PackedStringArray = PackedStringArray(missing.keys())
	names.sort()
	return {"emitters": emitters, "blockers": blockers, "counts": counts, "missing": names}


static func _emitter(row: Dictionary, at: Rect2, gain: Vector2, top: float, id: int, jit: float) -> Dictionary:
	return {"rect": at, "s": float(row["strength"]) * gain.x, "r": float(row["radius"]),
		"tone": clampf(float(row["tone"]) + gain.y + jit, 0.0, 1.0), "late": float(row["late"]), "top": top, "id": id}


#Lamps along wide streets of cities and capitals, and one pool per plaza, at the mean building base of the site.
static func _street_lights(table: MapLightsTable, layout: Dictionary, owners: Dictionary, base_y: Dictionary,
		nat: Image, emitters: Array, counts: Dictionary) -> void:
	var lamp: Dictionary = table.row_for("lamp")
	var plaza: Dictionary = table.row_for("plaza")
	var n: int = 0
	for s: Variant in layout.get("sites", []):
		var site: Dictionary = s
		var owner: int = int(site.get("owner", -1))
		var info: Dictionary = owners.get(owner, {})
		var acc: Vector2 = base_y.get(owner, Vector2.ZERO)
		if info.is_empty() or bool(info["ruin"]) or acc.y <= 0.0:
			continue
		if is_dark_nation(int(site.get("nation", 0)) & 127) or is_dark_nation(nation_at(nat, float(site["x"]), float(site["z"]))):
			counts["dark"] += 1
			continue
		var y: float = acc.x / acc.y
		var gain: Vector2 = owner_gain(info)
		if not plaza.is_empty() and float(plaza["strength"]) > 0.0:
			for pz: Variant in site.get("plazas", []):
				var a: Array = pz
				emitters.append(_emitter(plaza, Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3])), gain,
					y + PLAZA_LIFT, 0, jitter(owner, n)))
				n += 1
		if lamp.is_empty() or float(lamp["strength"]) <= 0.0 or not LAMP_KINDS.has(String(info["kind"])):
			continue
		for st: Variant in site.get("streets", []):
			var street: Dictionary = st
			if int(street.get("w", 0)) < LAMP_MIN_WIDTH:
				continue
			var pts: Array = street.get("pts", [])
			for j: int in range(0, pts.size() / 2, LAMP_STEP):
				var at: Rect2 = Rect2(float(pts[2 * j]), float(pts[2 * j + 1]), 0.0, 0.0)
				if BakeFires.in_crater(at.position.x, at.position.y):
					continue
				emitters.append(_emitter(lamp, at, gain, y + LAMP_LIFT, 0, jitter(owner, n)))
				n += 1


#Occlusion grid: blocker id per texel whose centre lies in its footprint (or the texel at its centre), WALL on walls.
static func occ_grid(blockers: Array, walls: Image) -> PackedInt32Array:
	var occ: PackedInt32Array = PackedInt32Array()
	occ.resize(W * H)
	if walls != null:
		var ww: int = walls.get_width()
		var wh: int = walls.get_height()
		var data: PackedByteArray = walls.get_data()
		var step: int = data.size() / (ww * wh)
		for tz: int in H:
			for tx: int in W:
				var c: Vector2 = texel_centre(tx, tz)
				var hit: bool = false
				for oz: int in 2:
					for ox: int in 2:
						var px: int = clampi(floori((c.x - 1.0 + 2.0 * ox) * ww / MapConst.IMG_W), 0, ww - 1)
						var pz: int = clampi(floori((c.y - 1.0 + 2.0 * oz) * wh / MapConst.IMG_H), 0, wh - 1)
						hit = hit or data[(pz * ww + px) * step] != 0
				if hit:
					occ[tz * W + tx] = WALL
	for b: Dictionary in blockers:
		var r: Rect2 = b["rect"]
		var x0: int = maxi(ceili((r.position.x - OX) / TEXEL - 0.5), 0)
		var x1: int = mini(floori((r.end.x - OX) / TEXEL - 0.5), W - 1)
		var z0: int = maxi(ceili((r.position.y - OZ) / TEXEL - 0.5), 0)
		var z1: int = mini(floori((r.end.y - OZ) / TEXEL - 0.5), H - 1)
		if x0 > x1 or z0 > z1:
			var t: Vector2i = texel_of(r.get_center())
			if t.x >= 0:
				occ[t.y * W + t.x] = int(b["id"])
			continue
		for tz: int in range(z0, z1 + 1):
			for tx: int in range(x0, x1 + 1):
				occ[tz * W + tx] = int(b["id"])
	return occ


static func texel_centre(tx: int, tz: int) -> Vector2:
	return Vector2(OX + (tx + 0.5) * TEXEL, OZ + (tz + 0.5) * TEXEL)


#Texel holding image px p, or (-1, -1) outside the play rect.
static func texel_of(p: Vector2) -> Vector2i:
	var tx: int = floori((p.x - OX) / TEXEL)
	var tz: int = floori((p.y - OZ) / TEXEL)
	return Vector2i(tx, tz) if tx >= 0 and tx < W and tz >= 0 and tz < H else Vector2i(-1, -1)


#Blocks crossed between texel centre c and emitter point q, skipping the emitter's and the receiver's own building.
static func blocks_between(occ: PackedInt32Array, c: Vector2, q: Vector2, own: int, recv: int) -> int:
	var steps: int = ceili(c.distance_to(q) / TEXEL)
	var last: int = 0
	var n: int = 0
	for k: int in range(1, steps):
		var t: Vector2i = texel_of(c.lerp(q, float(k) / steps))
		if t.x < 0:
			continue
		var v: int = occ[t.y * W + t.x]
		if v == 0 or v == own or v == recv:
			last = 0
			continue
		if v != last:
			n += 1
			if n >= MAX_BLOCKS:
				return n
		last = v
	return n


static func build(emitters: Array, blockers: Array, walls: Image) -> Image:
	var occ: PackedInt32Array = occ_grid(blockers, walls)
	var late: PackedFloat32Array = PackedFloat32Array()
	var early: PackedFloat32Array = PackedFloat32Array()
	var tone: PackedFloat32Array = PackedFloat32Array()
	var top: PackedFloat32Array = PackedFloat32Array()
	var sum: PackedFloat32Array = PackedFloat32Array()
	late.resize(W * H)
	early.resize(W * H)
	tone.resize(W * H)
	top.resize(W * H)
	sum.resize(W * H)
	for e: Dictionary in emitters:
		var rect: Rect2 = e["rect"]
		var s: float = e["s"]
		var r: float = e["r"]
		var own: int = e["id"]
		var x0: int = maxi(floori((rect.position.x - r - OX) / TEXEL), 0)
		var x1: int = mini(floori((rect.end.x + r - OX) / TEXEL), W - 1)
		var z0: int = maxi(floori((rect.position.y - r - OZ) / TEXEL), 0)
		var z1: int = mini(floori((rect.end.y + r - OZ) / TEXEL), H - 1)
		for tz: int in range(z0, z1 + 1):
			for tx: int in range(x0, x1 + 1):
				var c: Vector2 = texel_centre(tx, tz)
				var q: Vector2 = Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
				var d: float = c.distance_to(q)
				if d >= r:
					continue
				var j: int = tz * W + tx
				var f: float = s * INSIDE_GAIN if rect.has_area() and d <= 0.0 else s * pow(1.0 - d / r, 2.0)
				if d > TEXEL:
					f *= pow(BLOCK_GAIN, blocks_between(occ, c, q, own, occ[j]))
				late[j] += f * float(e["late"])
				early[j] += f * (1.0 - float(e["late"]))
				tone[j] += f * float(e["tone"])
				top[j] += f * float(e["top"])
				sum[j] += f
	late = _blur(late)
	early = _blur(early)
	var rgba: PackedByteArray = PackedByteArray()
	rgba.resize(W * H * 4)
	for j: int in W * H:
		rgba[4 * j] = _byte(1.0 - exp(-SATURATE * late[j]))
		rgba[4 * j + 1] = _byte(1.0 - exp(-SATURATE * early[j]))
		if sum[j] > 0.0:
			rgba[4 * j + 2] = _byte(tone[j] / sum[j])
			rgba[4 * j + 3] = clampi(roundi(top[j] / sum[j]), 1, 254)
	_spread(rgba)
	return Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, rgba)


static func _byte(v: float) -> int:
	return clampi(roundi(v * 255.0), 0, 255)


#Separable 1 4 6 4 1 blur.
static func _blur(src: PackedFloat32Array) -> PackedFloat32Array:
	var k: PackedFloat32Array = PackedFloat32Array([1.0 / 16.0, 4.0 / 16.0, 6.0 / 16.0, 4.0 / 16.0, 1.0 / 16.0])
	var mid: PackedFloat32Array = PackedFloat32Array()
	mid.resize(W * H)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(W * H)
	for z: int in H:
		for x: int in W:
			var v: float = 0.0
			for o: int in 5:
				v += src[z * W + clampi(x + o - 2, 0, W - 1)] * k[o]
			mid[z * W + x] = v
	for z: int in H:
		for x: int in W:
			var v: float = 0.0
			for o: int in 5:
				v += mid[clampi(z + o - 2, 0, H - 1) * W + x] * k[o]
			out[z * W + x] = v
	return out


#Blur spreads light past the last lit texel; those texels take tone and top from a lit neighbour.
static func _spread(rgba: PackedByteArray) -> void:
	for pass_i: int in 2:
		var src: PackedByteArray = rgba.duplicate()
		for z: int in H:
			for x: int in W:
				var j: int = z * W + x
				if src[4 * j + 3] != 0 or (rgba[4 * j] == 0 and rgba[4 * j + 1] == 0):
					continue
				for o: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var nx: int = x + o.x
					var nz: int = z + o.y
					if nx < 0 or nx >= W or nz < 0 or nz >= H or src[4 * (nz * W + nx) + 3] == 0:
						continue
					var n: int = nz * W + nx
					rgba[4 * j + 2] = src[4 * n + 2]
					rgba[4 * j + 3] = src[4 * n + 3]
					break
