@tool
class_name BakeRailBridges extends MapBakeStep

#One truss span per bridge run of rail_profile with panel joints and piers over water.
#rail_bridge_list: {version, count, longest, longest_line, spans: [{line, index, i0, i1, len, y0, y1, n_mid, joints,
#piers: [{s, x, z, top, bottom}], nation, nations: [{i0, i1, nation}]}]}. Joints are offsets along the span from i0;
#pier s is a line sample position.

const STAGE := 6
const HELPER_REV := 1
const END_W: float = 9.6
const MID_W: float = 14.4
const TRUSS_H: float = 14.6
const TRUSS_LIFT: float = 0.3
const PIER_DROP: float = 2.0


func _init() -> void:
	inputs = PackedStringArray(["rail_profile", "block_nation"])
	outputs = PackedStringArray(["rail_bridge_list"])


func run(ctx: MapBakeContext) -> bool:
	var prof: Variant = ctx.get_value("rail_profile")
	var nation: Image = ctx.get_image("block_nation")
	if not (prof is Dictionary):
		return ctx.fail("BakeRailBridges: rail_profile missing")
	if nation == null:
		return ctx.fail("BakeRailBridges: block_nation missing")
	var spans: Array = []
	var longest: int = 0
	var longest_line: String = ""
	var piers: int = 0
	var lines: Array = (prof as Dictionary).get("lines", [])
	for li: int in lines.size():
		var line: Dictionary = lines[li]
		var br: PackedByteArray = bytes_of(line["br"])
		var runs_flat: PackedInt32Array = runs(br)
		for r: int in range(0, runs_flat.size(), 2):
			var span: Dictionary = _span(line, li, runs_flat[r], runs_flat[r + 1], nation)
			spans.append(span)
			piers += (span["piers"] as Array).size()
			if int(span["len"]) > longest:
				longest = int(span["len"])
				longest_line = String(line["id"])
	ctx.put_json("rail_bridge_list", {"version": 1, "count": spans.size(), "longest": longest,
		"longest_line": longest_line, "spans": spans})
	ctx.log("rail bridges spans %d longest %d px line %s piers %d" % [spans.size(), longest, longest_line, piers])
	return not ctx.failed


static func bytes_of(values: Array) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(values.size())
	for i: int in values.size():
		out[i] = int(values[i])
	return out


#Maximal runs of nonzero samples as flat [i0, i1, ...], inclusive.
static func runs(br: PackedByteArray) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var start: int = -1
	for i: int in br.size():
		if br[i] != 0 and start < 0:
			start = i
		elif br[i] == 0 and start >= 0:
			out.append_array(PackedInt32Array([start, i - 1]))
			start = -1
	if start >= 0:
		out.append_array(PackedInt32Array([start, br.size() - 1]))
	return out


static func n_mid(span_len: float) -> int:
	return maxi(0, roundi((span_len - 2.0 * END_W) / MID_W))


#Joint offsets from the span start, k = 0..n_mid; empty when the span has no mid panel.
static func joints(span_len: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var n: int = n_mid(span_len)
	if n == 0:
		return out
	var mid: float = (span_len - 2.0 * END_W) / n
	for k: int in n + 1:
		out.append(END_W + k * mid)
	return out


static func _span(line: Dictionary, li: int, i0: int, i1: int, nation: Image) -> Dictionary:
	var src_pts: Array = line["pts"]
	var src_y: Array = line["y"]
	var src_wt: Array = line["wt"]
	var pts: PackedFloat32Array = PackedFloat32Array(src_pts)
	var y: PackedFloat32Array = PackedFloat32Array(src_y)
	var wt: PackedFloat32Array = PackedFloat32Array(src_wt)
	var wet: PackedByteArray = bytes_of(line["wet"])
	var len_px: float = float(i1 - i0)
	var js: PackedFloat32Array = joints(len_px)
	var piers: Array = []
	for off: float in js:
		var s: float = i0 + off
		var k: int = clampi(roundi(s), 0, wet.size() - 1)
		if wet[k] == 0:
			continue
		var a: int = clampi(floori(s), 0, wet.size() - 2)
		var f: float = s - a
		piers.append({"s": s, "x": lerpf(pts[2 * a], pts[2 * a + 2], f), "z": lerpf(pts[2 * a + 1], pts[2 * a + 3], f),
			"top": lerpf(y[a], y[a + 1], f) + 1.0 + TRUSS_LIFT - TRUSS_H, "bottom": wt[k] - PIER_DROP})
	var mid: int = (i0 + i1) >> 1
	return {"line": String(line["id"]), "index": li, "i0": i0, "i1": i1, "len": len_px, "y0": y[i0], "y1": y[i1],
		"n_mid": n_mid(len_px), "joints": Array(js), "piers": piers,
		"nation": BakeRail.nation_at(nation, pts[2 * mid], pts[2 * mid + 1]),
		"nations": nation_runs(pts, i0, i1, nation)}


#Nation runs [{i0, i1, nation}] over i0..i1 by segment midpoint (BakeRail pieces rule) for a truss seam split.
static func nation_runs(pts: PackedFloat32Array, i0: int, i1: int, nation: Image) -> Array:
	var out: Array = []
	for i: int in range(i0, i1):
		var nat: int = BakeRail.segment_nation(nation, pts, i)
		if out.is_empty() or int(out[-1]["nation"]) != nat:
			out.append({"i0": i, "i1": i + 1, "nation": nat})
		else:
			out[-1]["i1"] = i + 1
	return out
