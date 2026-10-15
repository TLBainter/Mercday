@tool
class_name RouteSpurs extends MapBakeStep

const STAGE := 5
const END_PX: float = 8.0
const BRIDGE_END_PX: float = 12.0
const LABEL_PX: float = 40.0
const GAP_PX: float = 3.0
const SPLIT: Vector2 = Vector2(-1.0e9, -1.0e9)
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y


func _init() -> void:
	step_name = &"RouteSpurs"
	stage = STAGE
	inputs = PackedStringArray(["route_shaped", "settlements", "labels", "bridge_list", "occupancy"])
	outputs = PackedStringArray(["route_lines"])


func run(ctx: MapBakeContext) -> bool:
	var shaped: Variant = ctx.get_value("route_shaped")
	var blist: Variant = ctx.get_value("bridge_list")
	var sets: Variant = ctx.get_value("settlements")
	var img: Image = ctx.get_image("occupancy")
	if not (shaped is Dictionary) or not (blist is Dictionary) or not (sets is Dictionary) or img == null:
		return ctx.fail("RouteSpurs: route_shaped, bridge_list, settlements or occupancy missing")
	var occ: PackedByteArray = img.get_data()
	if occ.size() != RW * RH:
		return ctx.fail("RouteSpurs: occupancy is not %dx%d" % [RW, RH])
	for s_v: Variant in (sets as Dictionary).get("settlements", []):
		var rect: Array = (s_v as Dictionary).get("rect", [])
		if rect.size() < 4:
			continue
		for z: int in range(maxi(0, floori(float(rect[1]) / 2.0)), mini(RH, ceili(float(rect[3]) / 2.0))):
			for x: int in range(maxi(0, floori(float(rect[0]) / 2.0)), mini(RW, ceili(float(rect[2]) / 2.0))):
				occ[z * RW + x] = 2
	var keep: PackedVector2Array = PackedVector2Array()
	for b: Variant in (blist as Dictionary).get("bridges", []):
		var bp: Array = (b as Dictionary)["pts"]
		keep.append(Vector2(float(bp[0]), float(bp[1])))
		keep.append(Vector2(float(bp[bp.size() - 2]), float(bp[bp.size() - 1])))
	keep.append(SPLIT)
	var labels: Variant = ctx.get_value("labels")
	if labels is MapLabelSet:
		for tier: int in [MapLabelSet.Tier.CAPITAL, MapLabelSet.Tier.CITY, MapLabelSet.Tier.POI]:
			for i: int in (labels as MapLabelSet).of_tier(tier):
				keep.append(Vector2((labels as MapLabelSet).pos[i].x, (labels as MapLabelSet).pos[i].z))
	var lines: Array = (shaped as Dictionary).get("lines", [])
	var cut: PackedInt32Array = dead(lines, keep, occ)
	var out: Array = []
	var gaps: int = 0
	for li: int in lines.size():
		if cut.has(li):
			continue
		var pts: Array = (lines[li] as Dictionary)["pts"]
		for k: int in range(2, pts.size() - 1, 2):
			if Vector2(float(pts[k]), float(pts[k + 1])).distance_to(Vector2(float(pts[k - 2]), float(pts[k - 1]))) > GAP_PX:
				gaps += 1
		out.append(lines[li])
	ctx.put_json("route_lines", {"version": 1, "lines": out})
	ctx.log("spurs dropped %d lines %d gaps %d" % [cut.size(), out.size(), gaps])
	return true


#Indices of lines to drop, repeated until stable. Keep points before SPLIT are bridge ends (BRIDGE_END_PX), the rest
#LABEL_PX; with no SPLIT every point uses LABEL_PX. occ 2 marks settlement cells. A "manual" line is never cut.
static func dead(lines: Array, keep_pts: PackedVector2Array, occ: PackedByteArray) -> PackedInt32Array:
	var pts: Array = []
	var buckets: Dictionary = {}
	for li: int in lines.size():
		var p: PackedFloat32Array = PackedFloat32Array((lines[li] as Dictionary)["pts"])
		pts.append(p)
		for k: int in range(0, p.size() - 1, 2):
			var key: int = (int(MapRng.jround(p[k])) >> 3) * 4096 + (int(MapRng.jround(p[k + 1])) >> 3)
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append_array([li, k])
	var cut: Array = []
	cut.resize(lines.size())
	cut.fill(false)
	var st: Dictionary = {"pts": pts, "buckets": buckets, "cut": cut, "keep": keep_pts, "nb": keep_pts.find(SPLIT),
		"occ": occ}
	var changed: bool = true
	while changed:
		changed = false
		for li: int in lines.size():
			var p: PackedFloat32Array = pts[li]
			if cut[li] or p.size() < 4 or bool((lines[li] as Dictionary).get("manual", false)):
				continue
			var a: Vector2 = Vector2(p[0], p[1])
			var b: Vector2 = Vector2(p[p.size() - 2], p[p.size() - 1])
			if not _live(a, li, st) or not _live(b, li, st):
				cut[li] = true
				changed = true
	var out: PackedInt32Array = PackedInt32Array()
	for li: int in lines.size():
		if cut[li]:
			out.append(li)
	return out


static func _live(p: Vector2, li: int, st: Dictionary) -> bool:
	var pts: Array = st["pts"]
	var cut: Array = st["cut"]
	var buckets: Dictionary = st["buckets"]
	var bx: int = int(MapRng.jround(p.x)) >> 3
	var bz: int = int(MapRng.jround(p.y)) >> 3
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var bucket: Array = buckets.get((bx + dx) * 4096 + bz + dz, [])
			for e: int in range(0, bucket.size(), 2):
				var lj: int = bucket[e]
				var q: PackedFloat32Array = pts[lj]
				var k: int = bucket[e + 1]
				if lj != li and not cut[lj] and Vector2(q[k], q[k + 1]).distance_to(p) < END_PX:
					return true
	var occ: PackedByteArray = st["occ"]
	for oz: int in range(-8, 9, 2):
		for ox: int in range(-8, 9, 2):
			var j: int = RouteShape.cell_of(p + Vector2(ox, oz))
			if j >= 0 and occ[j] == 2:
				return true
	var keep: PackedVector2Array = st["keep"]
	for i: int in keep.size():
		if p.distance_to(keep[i]) < (BRIDGE_END_PX if i < int(st["nb"]) else LABEL_PX):
			return true
	return false
