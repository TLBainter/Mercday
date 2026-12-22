@tool
class_name BakeFires extends MapBakeStep

#Bridge torch and wall brazier rows to fire placements and fire_list; fires inside a ruin rect are listed, not placed.
#Torch rows carry the flame top, so the base is TORCH_DROP lower; brazier rows already carry the base.
#Placement colour r + g / 255 is the base height above the prop ground the map_prop shear starts from (0..255).

const STAGE := 8
const HELPER_REV := 3
const TORCH_DROP: float = 3.0
const CRATER: Vector2 = Vector2(1175.0, 1625.0)
const TORCH: StringName = &"fire_torch"
const BRAZIER: StringName = &"fire_brazier"


func _init() -> void:
	inputs = PackedStringArray(["fire_sources_bridges", "fire_sources_walls", "bridge_list", "wall_runs", "block_nation",
		"settlements"])
	outputs = PackedStringArray(["fire_placements", "fire_list"])


func run(ctx: MapBakeContext) -> bool:
	var nat: Image = ctx.get_image("block_nation")
	if nat == null:
		return ctx.fail("BakeFires: block_nation missing")
	if not (ctx.get_value("settlements") is Dictionary):
		return ctx.fail("BakeFires: settlements missing")
	var rects: Array[Rect2] = ruin_rects(ctx.get_value("settlements"))
	var srcs: Array = []
	for key: String in ["fire_sources_bridges", "fire_sources_walls"]:
		var v: Variant = ctx.get_value(key)
		if not (v is Array):
			return ctx.fail("BakeFires: %s missing" % key)
		srcs.append(v)
	var ids: Array[Dictionary] = []
	for pair: PackedStringArray in [PackedStringArray(["bridge_list", "bridges"]), PackedStringArray(["wall_runs", "walls"])]:
		var doc: Variant = ctx.get_value(pair[0])
		if not (doc is Dictionary) or not ((doc as Dictionary).get(pair[1]) is Array):
			return ctx.fail("BakeFires: %s missing" % pair[0])
		var by_id: Dictionary = {}
		for item: Variant in (doc as Dictionary)[pair[1]]:
			by_id[String((item as Dictionary).get("id", ""))] = item
		ids.append(by_id)
	var ps: MapPlacementSet = MapPlacementSet.new()
	var rows: Array = []
	var excluded: int = 0
	for k: int in 2:
		var n: int = _scan(ctx, srcs[k] as Array, "TORCH" if k == 0 else "BRAZIER", ids[k], nat, ps, rows, rects)
		if n < 0:
			return false
		excluded += n
	ps.sort_by_chunk()
	ctx.put_resource("fire_placements", ps)
	ctx.put_json("fire_list", {"version": 1, "count": rows.size() - excluded, "excluded": excluded, "rows": rows})
	ctx.log("fires torch %d brazier %d excluded %d placements %d"
		% [(srcs[0] as Array).size(), (srcs[1] as Array).size(), excluded, ps.count()])
	_log_heights(ctx, rows)
	return not ctx.failed


#Logs the h range per kind and the rows without a ground ("h" null).
static func _log_heights(ctx: MapBakeContext, rows: Array) -> void:
	for kind: String in ["TORCH", "BRAZIER"]:
		var lo: float = INF
		var hi: float = -INF
		var missing: int = 0
		for r: Dictionary in rows:
			if String(r["kind"]) != kind:
				continue
			if not (r["h"] is float):
				missing += 1
				continue
			lo = minf(lo, float(r["h"]))
			hi = maxf(hi, float(r["h"]))
		ctx.log("fire_h %s min %.3f max %.3f no_ground %d" % [kind, lo, hi, missing])


#Appends one fire_list row per source row and places the rows outside every ruin rect; returns the excluded count or -1.
func _scan(ctx: MapBakeContext, src: Array, kind: String, ids: Dictionary, nat: Image, ps: MapPlacementSet,
		rows: Array, rects: Array[Rect2]) -> int:
	var torch: bool = kind == "TORCH"
	var out: int = 0
	for r: Variant in src:
		if not (r is Dictionary) or not ((r as Dictionary).get("pos") is Array):
			ctx.fail("BakeFires: bad row in %s sources" % kind)
			return -1
		var row: Dictionary = r
		if String(row.get("kind", "")) != kind:
			ctx.fail("BakeFires: bad kind %s" % String(row.get("kind", "")))
			return -1
		var id: String = String(row.get("bridge_id" if torch else "wall_id", ""))
		if not ids.has(id):
			ctx.fail("BakeFires: no %s %s" % ["bridge" if torch else "wall", id])
			return -1
		var info: Dictionary = ids[id]
		var p: Array = row["pos"]
		var x: float = float(p[0])
		var z: float = float(p[2])
		var y: float = float(p[1])
		var phase: float = float(row.get("phase", 0.0))
		var yaw: float = 0.0
		var tag: Vector4i
		if torch:
			if not (info.has("cx") and info.has("cz")):
				ctx.fail("BakeFires: bridge %s has no cx" % id)
				return -1
			y -= TORCH_DROP
			yaw = float(info["yaw"])
			var nb: int = nat.get_pixel(clampi(int(info["cx"]) >> 1, 0, nat.get_width() - 1),
					clampi(int(info["cz"]) >> 1, 0, nat.get_height() - 1)).r8
			tag = torch_tag(int(info["nation_mid"]), nb, int(info["index"]), phase)
		else:
			tag = brazier_tag(int(info["nation"]), phase)
		var inside: bool = in_ruin(x, z, rects)
		var g: float = ground_y(torch, info, row)
		var h: float = clampf(y - g, 0.0, 255.0) if not is_nan(g) else 0.0
		rows.append({"kind": kind, "id": id, "x": x, "y": y, "z": z, "yaw": yaw, "tag": [tag.x, tag.y, tag.z, tag.w],
			"out": inside, "h": null if is_nan(g) else h})
		out += 1 if inside else 0
		if not inside:
			ps.add(TORCH if torch else BRAZIER, Vector3(x, y, z), yaw, 1.0, tag, -1, height_color(h))
	return out


#World y the map_prop shear under the fire starts from: the bridge deck_y, else the wall ground under the brazier's
#tower sample (WallPath.ground). NAN when the row or its bridge or wall lacks it.
static func ground_y(torch: bool, info: Dictionary, row: Dictionary) -> float:
	if torch:
		return float(info["deck_y"]) if info.has("deck_y") else NAN
	var gy: Variant = info.get("gy")
	var tw: Variant = info.get("towers")
	var k: int = int(row.get("tower", -1))
	if not (gy is Array and tw is Array) or k < 0 or k >= (tw as Array).size():
		return NAN
	var s: int = int((tw as Array)[k])
	return float((gy as Array)[s]) if s >= 0 and s < (gy as Array).size() else NAN


#h clamped to 0..255 as Color8(whole units, 1/255 steps, 0, 255).
static func height_color(h: float) -> Color:
	var c: float = clampf(h, 0.0, 255.0)
	var hi: int = floori(c)
	return Color8(hi, roundi((c - float(hi)) * 255.0), 0, 255)


static func frame_of(phase: float) -> int:
	return clampi(floori(phase * 4.0), 0, 3)


static func in_crater(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(CRATER) < MapConst.GLOW_CRATER_PX


#Rows of settlements.json with ruin true; rect [x0, z0, x1, z1] inclusive image px becomes Rect2(x0, z0, x1 - x0, z1 - z0).
static func ruin_rects(doc: Variant) -> Array[Rect2]:
	var found: Array[Rect2] = []
	var list: Variant = (doc as Dictionary).get("settlements") if doc is Dictionary else null
	for r: Variant in (list if list is Array else []):
		if not (r is Dictionary) or not bool((r as Dictionary).get("ruin", false)):
			continue
		var a: Variant = (r as Dictionary).get("rect")
		if a is Array and (a as Array).size() == 4:
			found.append(Rect2(float(a[0]), float(a[1]), float(a[2]) - float(a[0]), float(a[3]) - float(a[1])))
	return found


static func in_ruin(x: float, z: float, rects: Array[Rect2]) -> bool:
	for rc: Rect2 in rects:
		if rc.position.x <= x and x <= rc.end.x and rc.position.y <= z and z <= rc.end.y:
			return true
	return false


static func torch_tag(nation_mid: int, block_byte: int, bridge_index: int, phase: float) -> Vector4i:
	return Vector4i(BakeChunkMerge.tag_nation_byte(nation_mid, block_byte), MapGroupState.Kind.ROUTE, bridge_index + 1,
		frame_of(phase))


#map_sprite adds w to the frame before % MAP_FIRE_FRAMES; STRUCT_BIT 8 keeps the frame while MAP_FIRE_FRAMES divides 8.
static func brazier_tag(wall_nation: int, phase: float) -> Vector4i:
	return Vector4i(wall_nation & MapData.NATION_MASK, 0, 0, frame_of(phase) | BakeWalls.STRUCT_BIT)
