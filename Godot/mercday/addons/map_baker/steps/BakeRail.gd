@tool
class_name BakeRail extends MapBakeStep

#Splits each rail line into mesh pieces at nation changes and deck changes, and marks buffer stops at free line ends.
#rail_lines: {version, dead_ends, lines: [{id, from, to, pieces: [{i0, i1, nation, deck}], stops: [0 and/or 1]}]}.

const STAGE := 6
const STOP_R: float = 6.0


func _init() -> void:
	step_name = &"BakeRail"
	stage = STAGE
	inputs = PackedStringArray(["rail_profile", "block_nation"])
	outputs = PackedStringArray(["rail_lines"])


func run(ctx: MapBakeContext) -> bool:
	var prof: Variant = ctx.get_value("rail_profile")
	var nation: Image = ctx.get_image("block_nation")
	if not (prof is Dictionary):
		return ctx.fail("BakeRail: rail_profile missing")
	if nation == null:
		return ctx.fail("BakeRail: block_nation missing")
	var src: Array = (prof as Dictionary).get("lines", [])
	var stop_sets: Array = stops(src)
	var out: Array = []
	var piece_total: int = 0
	var dead_ends: int = 0
	for li: int in src.size():
		var line: Dictionary = src[li]
		var raw_pts: Array = line["pts"]
		var pts: PackedFloat32Array = PackedFloat32Array(raw_pts)
		var br: PackedByteArray = BakeRailBridges.bytes_of(line["br"])
		var mid_nation: Callable = func(i: int) -> int:
			return _nation_at(nation, (pts[2 * i] + pts[2 * i + 2]) * 0.5, (pts[2 * i + 1] + pts[2 * i + 3]) * 0.5)
		var pcs: Array = pieces(pts.size() >> 1, br, mid_nation)
		piece_total += pcs.size()
		dead_ends += (stop_sets[li] as Array).size()
		out.append({"id": line["id"], "from": line["from"], "to": line["to"], "pieces": pcs, "stops": stop_sets[li]})
	ctx.put_json("rail_lines", {"version": 1, "dead_ends": dead_ends, "lines": out})
	ctx.log("rail lines %d pieces %d dead_ends %d" % [out.size(), piece_total, dead_ends])
	return not ctx.failed


#Maximal runs of segments (i, i + 1) with equal nation and deck flag; consecutive pieces share the boundary sample.
static func pieces(n: int, br: PackedByteArray, nation_of: Callable) -> Array:
	var out: Array = []
	var start: int = 0
	var cur_nation: int = 0
	var cur_deck: bool = false
	for i: int in n - 1:
		var deck: bool = br[i] != 0 and br[i + 1] != 0
		var nat: int = int(nation_of.call(i))
		if i > 0 and (nat != cur_nation or deck != cur_deck):
			out.append({"i0": start, "i1": i, "nation": cur_nation, "deck": cur_deck})
			start = i
		cur_nation = nat
		cur_deck = deck
	if n > 1:
		out.append({"i0": start, "i1": n - 1, "nation": cur_nation, "deck": cur_deck})
	return out


#Per line the ends (0 first sample, 1 last sample) with no end of another line within STOP_R px.
static func stops(lines: Array) -> Array:
	var ends: Array = []
	for line: Dictionary in lines:
		var raw_pts: Array = line["pts"]
		var m: int = raw_pts.size()
		ends.append(PackedVector2Array([Vector2(float(raw_pts[0]), float(raw_pts[1])),
			Vector2(float(raw_pts[m - 2]), float(raw_pts[m - 1]))]))
	var out: Array = []
	for li: int in ends.size():
		var free: Array = []
		for e: int in 2:
			var here: Vector2 = (ends[li] as PackedVector2Array)[e]
			var shared: bool = false
			for lj: int in ends.size():
				var other: PackedVector2Array = ends[lj]
				if lj != li and (other[0].distance_to(here) < STOP_R or other[1].distance_to(here) < STOP_R):
					shared = true
			if not shared:
				free.append(e)
		out.append(free)
	return out


static func _nation_at(nation: Image, x: float, z: float) -> int:
	var cx: int = clampi(int(MapRng.jround(x)) >> 1, 0, nation.get_width() - 1)
	var cz: int = clampi(int(MapRng.jround(z)) >> 1, 0, nation.get_height() - 1)
	return nation.get_pixel(cx, cz).r8
