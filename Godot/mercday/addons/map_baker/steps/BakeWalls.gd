@tool
class_name BakeWalls extends MapBakeStep

#Bakes the great walls: runs, pieces, towers, doors, culverts, grates, braziers, occupancy and meshes.
#Wall chunk meshes and BakeFires brazier tags carry STRUCT_BIT in CUSTOM0 w (map_common STRUCT_BIT): no crater rule.

const STAGE := 7
const HELPER_REV := 2
const WALLS_KEY := "src/map-walls.json"
const WALL_DIR := "structures/walls"
const OCC_WALL: int = 3
const STRUCT_BIT: int = 8
const IMAGES: PackedStringArray = ["block_level", "block_nation", "sea_frac", "river_mask", "trail_mask", "palisade_occ"]
const TOWER_KITS: PackedStringArray = ["gw_tower", "gw_brazier", "gw_door"]
const RUN_ARRAYS: PackedStringArray = ["pts", "nrm", "gy", "top", "hU", "flags", "towers"]
#Per-wall count slots, in log order; N_SURFACE holds the largest surface and sums as a max.
enum { N_SAMPLES, N_TOWERS, N_BRAZIERS, N_CULVERTS, N_GRATES, N_BUTTS, N_MERLONS, N_DOORS, N_BAND, N_SURFACE, N_SLOTS }

var _occ: PackedByteArray = PackedByteArray()

func _init() -> void:
	inputs = PackedStringArray([WALLS_KEY, BakeBridges.NATIONS_KEY]) + IMAGES
	outputs = PackedStringArray(["wall_runs", "wall_placements", "wall_tower_placements", "fire_sources_walls", "wall_occ",
		"wall_meshes", "structures/walls/*"])

func run(ctx: MapBakeContext) -> bool:
	var doc: Variant = ctx.get_value(WALLS_KEY)
	if not (doc is Dictionary):
		return ctx.fail("BakeWalls: %s missing" % WALLS_KEY)
	var nations: Variant = ctx.get_value(BakeBridges.NATIONS_KEY)
	if nations == null:
		return ctx.fail("BakeWalls: %s missing" % BakeBridges.NATIONS_KEY)
	var m: Dictionary = {}
	for key: String in IMAGES:
		if ctx.get_image(key) == null:
			return ctx.fail("BakeWalls: %s missing" % key)
		m[key] = SettlementGrid.bytes_of(ctx.get_image(key))
	WallMesh.clear(WALL_DIR)
	var po: PackedByteArray = m["palisade_occ"]
	_occ = po.duplicate()
	for j: int in _occ.size():
		if _occ[j] != 0:
			_occ[j] = OCC_WALL
	var runs: Array = []
	var flat: Array = []
	var tall: Array = []
	var fires: Array = []
	var mesh_rows: Array = []
	var tot: Array[int] = _slots()
	var wi: int = 0
	for w: Variant in (doc as Dictionary).get("walls", []):
		if not (w is Dictionary) or String((w as Dictionary).get("style", "")) != "stone":
			continue
		var c: Array[int] = _wall(ctx, w as Dictionary, wi, m, [runs, flat, tall, fires, mesh_rows])
		if ctx.failed:
			return false
		for k: int in c.size():
			tot[k] = maxi(tot[k], c[k]) if k == N_SURFACE else tot[k] + c[k]
		wi += 1
	ctx.put_json("wall_runs", {"version": 1, "walls": runs})
	ctx.put_json("wall_placements", {"version": 1, "count": flat.size(), "pieces": flat})
	ctx.put_json("wall_tower_placements", {"version": 1, "count": tall.size(), "pieces": tall})
	ctx.put_json("fire_sources_walls", fires)
	ctx.put_json("wall_meshes", {"version": 1, "meshes": mesh_rows})
	ctx.put_image("wall_occ", Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8, _occ), true)
	ctx.log(("walls %d samples %d towers %d braziers %d culverts %d grates %d butts %d merlons %d doors %d band_cells %d "
		% ([wi] + tot.slice(0, N_SURFACE))) + "meshes %d max_surface %d" % [mesh_rows.size(), tot[N_SURFACE]])
	return not ctx.failed

#One stone wall; out = [runs, flat, tall, fires, mesh_rows]. Returns samples, towers, braziers, culverts, grates, butts,
#merlons, doors, band cells and max surface.
func _wall(ctx: MapBakeContext, w: Dictionary, wi: int, m: Dictionary, out: Array) -> Array[int]:
	var c: Array[int] = _slots()
	var wr: Dictionary = WallPath.trace(w, m["block_level"], m["sea_frac"], m["river_mask"])
	var id: String = wr["id"]
	var nat: int = nation_of(w, ctx.get_value(BakeBridges.NATIONS_KEY), m["block_nation"])
	if nat < 0:
		ctx.fail("BakeWalls: %s nation %s not in map-nations.json" % [id, String(w.get("nation", ""))])
		return c
	wr["nation"] = nat
	var band: PackedInt32Array = WallPath.band_cells(wr["pts"])
	var trail: PackedByteArray = m["trail_mask"]
	var hits: int = 0
	for j: int in band:
		hits += 1 if trail[j] != 0 else 0
		_occ[j] = OCC_WALL
	if hits > 0:
		ctx.fail("BakeWalls: %s has %d trail cells in its band" % [id, hits])
		return c
	c[N_BAND] = band.size()
	var pcs: Array = WallMesh.pieces(wr)
	var kits: Dictionary = {"gw_tower": 0, "gw_brazier": 0, "gw_grate": 0, "gw_butt": 0, "gw_merlon": 0, "gw_door": 0}
	for r: Dictionary in pcs:
		var kit: String = r["kit"]
		kits[kit] = int(kits.get(kit, 0)) + 1
		c[N_CULVERTS] += 1 if kit == "gw_seg" and float(r["lift"]) > 0.0 else 0
		((out[2] if TOWER_KITS.has(kit) else out[1]) as Array).append(r)
	(out[3] as Array).append_array(WallMesh.fire_rows(wr, wi, pcs))
	c[N_SURFACE] = WallMesh.save_all(ctx, WALL_DIR, id, WallMesh.build_chunks(pcs, STRUCT_BIT), nat, out[4])
	if ctx.failed:
		return c
	var flg: PackedByteArray = wr["flags"]
	var wet: int = 0
	var riv: int = 0
	for f: int in flg:
		wet += f & 1
		riv += (f >> 1) & 1
	var tw: PackedInt32Array = wr["towers"]
	c[N_SAMPLES] = flg.size()
	c[N_TOWERS] = tw.size()
	c[N_BRAZIERS] = kits["gw_brazier"]
	c[N_GRATES] = kits["gw_grate"]
	c[N_BUTTS] = kits["gw_butt"]
	c[N_MERLONS] = kits["gw_merlon"]
	c[N_DOORS] = kits["gw_door"]
	for e: Array in [["braziers", c[N_BRAZIERS], c[N_TOWERS]], ["culverts", c[N_CULVERTS], wet],
			["grates", c[N_GRATES], 2 * riv]]:
		if int(e[1]) != int(e[2]):
			ctx.fail("BakeWalls: %s %s %d expected %d" % [id, e[0], e[1], e[2]])
			return c
	var jr: Dictionary = wr.duplicate()
	for key: String in RUN_ARRAYS:
		var v: Variant = wr[key]
		jr[key] = Array(v)
	(out[0] as Array).append(jr)
	ctx.log("wall %s samples %d towers %d braziers %d culverts %d grates %d butts %d merlons %d doors %d nation %d lvl %.2f"
		% ([id] + c.slice(0, N_BAND) + [nat, float(wr["lvl"])]))
	return c


static func _slots() -> Array[int]:
	var c: Array[int] = []
	c.resize(N_SLOTS)
	c.fill(0)
	return c

#noLift gives 0; a "nation" name matches a map-nations.json entry exactly (-1 when none); else the block byte at natPt.
static func nation_of(w: Dictionary, nations: Variant, nat: PackedByteArray) -> int:
	var nl: Variant = w.get("noLift", false)
	if nl is bool and nl:
		return 0
	var nm: Variant = w.get("nation", null)
	if nm is String:
		var list: Variant = (nations as Dictionary).get("nations", []) if nations is Dictionary else nations
		if list is Array:
			for e: Variant in list as Array:
				if e is Dictionary and String((e as Dictionary).get("name", "")) == nm:
					return int((e as Dictionary).get("id", 0))
		return -1
	var pt: Variant = w.get("natPt", null)
	var at: Vector2 = WallPath.NAT_PT
	if pt is Array and (pt as Array).size() >= 2:
		at = Vector2(float(pt[0]), float(pt[1]))
	if nat.is_empty():
		return 0
	return nat[WallPath.cell(at.x, at.y)] & MapData.NATION_MASK
