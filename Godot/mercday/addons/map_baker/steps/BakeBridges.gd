@tool
class_name BakeBridges extends MapBakeStep

#Fits the authored bridges to raw block_level, builds one mesh each, reserves the corridor and emits torch sources.
#Positions use image px for x and z like every other place_* layer; fire source y is world y.

const STAGE := 5
const HELPER_REV := 1
const BJ_KEY := "src/map-bridges.json"
const NATIONS_KEY := "src/map-nations.json"
const BAD_NATION_NAME := "Cyfrolaef"
const RW: int = SettlementGrid.RW
const RH: int = SettlementGrid.RH
const MESH_DIR: String = MapData.BAKED_DIR + "bridges/"

func _init() -> void:
	inputs = PackedStringArray(["block_level", "block_nation", "rail_aligned", BJ_KEY, NATIONS_KEY])
	optional = PackedStringArray(["river_mask"])
	outputs = PackedStringArray(["bridge_list", "bridge_occ", "place_bridge", "fire_sources_bridges", "bridges/*"])

func run(ctx: MapBakeContext) -> bool:
	var level: Image = ctx.get_image("block_level")
	var nat_img: Image = ctx.get_image("block_nation")
	var bj: Variant = ctx.get_value(BJ_KEY)
	var rail: Variant = ctx.get_value("rail_aligned")
	if level == null or nat_img == null or not (bj is Dictionary) or not (rail is Array):
		return ctx.fail("BakeBridges: block_level, block_nation, rail_aligned or " + BJ_KEY + " missing")
	var lvl: PackedByteArray = SettlementGrid.bytes_of(level)
	var fit_lvl: PackedByteArray = _wet_levels(lvl, ctx.get_image("river_mask"))
	var nat: PackedByteArray = SettlementGrid.bytes_of(nat_img)
	var bad: int = bad_nation(ctx.get_value(NATIONS_KEY))
	var rail_pts: PackedFloat32Array = PackedFloat32Array()
	for line: Variant in RailJunction.trunks(rail as Array):
		if line is Dictionary:
			rail_pts.append_array(PackedFloat32Array((line as Dictionary).get("pts", [])))
	_clear_meshes()
	var occ: PackedByteArray = SettlementGrid.bytes_of(null)
	var ps: MapPlacementSet = MapPlacementSet.new()
	var rows: Array = []
	var dropped: Array = []
	var fires: Array = []
	var total: int = 0
	for b: Variant in (bj as Dictionary).get("bridges", []):
		var rec: Dictionary = BridgeFit.fit(b as Dictionary, fit_lvl, rail_pts)
		var id: String = String((b as Dictionary).get("id", ""))
		if rec.is_empty():
			dropped.append(id)
			continue
		var idx: int = rows.size()
		_ground(rec, lvl)
		var a: Array = rec["a"]
		var e: Array = rec["b"]
		rec["index"] = idx
		rec["nation_a"] = int(nat[_cell(a[0], a[1])]) & MapData.NATION_MASK
		rec["nation_b"] = int(nat[_cell(e[0], e[1])]) & MapData.NATION_MASK
		rec["nation_mid"] = int(nat[_cell(rec["cx"], rec["cz"])]) & MapData.NATION_MASK
		rec["no_fire"] = bad > 0 and (int(rec["nation_a"]) == bad or int(rec["nation_b"]) == bad)
		rec["torches"] = BridgeFit.torches(rec)
		ctx.put_resource("bridges/ub_" + id, PixelKitBridges.build(rec))
		ps.add(StringName("ub_" + id), Vector3(float(rec["cx"]), float(rec["deck_y"]), float(rec["cz"])), float(rec["yaw"]),
			1.0, Vector4i(int(rec["nation_mid"]), MapGroupState.Kind.ROUTE, idx + 1, 0))
		BridgeFit.stamp_occ(occ, rec)
		total += int(rec["torches"])
		_fire(rec, fires)
		rows.append(rec)
	ctx.put_json("bridge_list", {"version": 1, "count": rows.size(), "dropped": dropped, "torches_total": total, "bridges": rows})
	ctx.put_image("bridge_occ", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, occ), true)
	ctx.put_resource("place_bridge", ps)
	ctx.put_json("fire_sources_bridges", fires)
	ctx.log("bridges placed %d dropped %d torches %d" % [rows.size(), dropped.size(), total])
	return true

static func bad_nation(nations: Variant) -> int:
	var list: Variant = (nations as Dictionary).get("nations", []) if nations is Dictionary else nations
	if not (list is Array):
		return 0
	for n: Variant in list as Array:
		if n is Dictionary and String((n as Dictionary).get("name", "")).contains(BAD_NATION_NAME):
			return int((n as Dictionary).get("id", 0))
	return 0

#River blocks read as river floor for the fit (upland rivers keep land codes in block_level).
static func _wet_levels(lvl: PackedByteArray, river: Image) -> PackedByteArray:
	if river == null:
		return lvl
	var out: PackedByteArray = lvl.duplicate()
	var rv: PackedByteArray = SettlementGrid.bytes_of(river)
	for j: int in rv.size():
		if rv[j] != 0:
			out[j] = MapConst.LEVEL_RIVER_FLOOR
	return out

#Pier and arch ground keep the raw block_level code.
static func _ground(rec: Dictionary, lvl: PackedByteArray) -> void:
	var gc: Array = rec["gc"]
	var pts: Array = rec["pts"]
	for i: int in gc.size():
		var j: int = BridgeFit.cell(float(pts[2 * i]), float(pts[2 * i + 1]))
		gc[i] = -1 if j < 0 else int(lvl[j]) & 127

static func _cell(x: float, z: float) -> int:
	return clampi(floori(z + 0.5) >> 1, 0, RH - 1) * RW + clampi(floori(x + 0.5) >> 1, 0, RW - 1)

static func _clear_meshes() -> void:
	DirAccess.make_dir_recursive_absolute(MESH_DIR)
	for f: String in DirAccess.get_files_at(MESH_DIR):
		if f.begins_with("ub_") and f.ends_with(".res"):
			DirAccess.remove_absolute(MESH_DIR + f)

static func _fire(rec: Dictionary, out: Array) -> void:
	var yaw: float = float(rec["yaw"])
	var sn: float = sin(yaw)
	var cs: float = cos(yaw)
	var k: int = 0
	for o: Vector3 in PixelKitBridges.torch_offsets(rec):
		var pos: Array = [float(rec["cx"]) + o.x * cs + o.z * sn, float(rec["deck_y"]) + o.y, float(rec["cz"]) - o.x * sn + o.z * cs]
		out.append({"pos": pos, "kind": "TORCH", "phase": MapRng.hh(int(rec["index"]), k), "bridge_id": String(rec["id"])})
		k += 1
