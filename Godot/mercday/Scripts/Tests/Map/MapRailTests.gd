class_name MapRailTests extends RefCounted
#Rail bake outputs on the baked data, the railroad source graph and unit cases; reads Baked/ and Art/Map/Source only.
#Run: godot --headless --path . -- --map-rail-tests

const B: String = MapData.BAKED_DIR
const SRC: String = "res://Art/Map/Source/map-paths-railroad.json"
const KEYS: Array[String] = ["rail_aligned", "rail_profile", "rail_bridge_list", "rail_lines", "station_list", "rail_mask",
	"block_raw", "block_level", "sea_frac", "river_mask", "route_network", "props/rail/index", "rail_junctions"]
const JSONS: Dictionary = {"aligned": "rail_aligned", "profile": "rail_profile", "bridges": "rail_bridge_list",
	"lines": "rail_lines", "stations": "station_list", "junctions": "rail_junctions"}
const IMAGES: Dictionary = {"raw": "block_raw", "level": "block_level", "sea": "sea_frac", "river": "river_mask",
	"mask": "rail_mask"}


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var parsed: Variant = MapTestFixtures.json(SRC)
	var src: Dictionary = parsed if parsed is Dictionary else {}
	var d: Dictionary = {"rj": src}
	TestFixtures.check(res, "railroad source loads", not src.is_empty(), SRC)
	if not src.is_empty():
		MapRailCases.check_graph_validates_source(res, d)
	MapRailCases.grade_and_bridge_units(res, d)
	MapRailCases.spur_placer_unit(res)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if ready and not src.is_empty():
		d.merge(_data())
		MapRailCases.profile_matches_aligned(res, d)
		MapRailCases.aligned_offsets_within_limit(res, d)
		MapRailCases.station_degrees(res, d)
		MapRailCases.interior_grade_bound(res, d)
		MapRailCases.line_ends_pinned(res, d)
		MapRailCases.wet_samples_and_deck_height(res, d)
		MapRailCases.cuts_stay_near_track(res, d)
		MapRailCases.cuts_avoid_shore_sea_river(res, d)
		MapRailCases.bed_cells_at_target(res, d)
		MapRailCases.rail_mask_counts(res, d)
		if d["network"] != null:
			MapRailCases.train_edges_join_stations(res, d)
			MapRailCases.train_route_length_and_days(res, d)
			MapRailCases.route_modes_separate(res, d)
		else:
			TestFixtures.check(res, "route_network loads", false, "RouteNetwork.load_baked returned null")
		MapRailCases.bridge_spans_cover_wet_runs(res, d)
		MapRailCases.rail_chunk_index(res, d)
		MapRailCases.stations_match_source(res, d)
		MapRailCases.pieces_cover_lines(res, d)
		MapRailCases.spurs_join_trunks(res, d)
		MapRailCases.truss_seam_nations(res, d)
		MapRailCases.junction_curves(res, d)
		MapRailBendCases.run(res, d)
		MapRailCases.sample_gap_and_trunk_length(res, d)
	return TestFixtures.summarize(res, "MAP RAIL")


#The contract keys plus "changed": ascending indices of every cell where block_level differs from block_raw.
#run merges them into its data dictionary, which already holds "rj", the railroad source.
static func _data() -> Dictionary:
	var d: Dictionary = {"network": RouteNetwork.load_baked()}
	for k: String in JSONS:
		d[k] = MapTestFixtures.json(B + str(JSONS[k]) + ".json")
	for k: String in IMAGES:
		d[k] = MapTestFixtures.baked_bytes(str(IMAGES[k]))
	var raw: PackedByteArray = d["raw"]
	var level: PackedByteArray = d["level"]
	var changed: PackedInt32Array = PackedInt32Array()
	for j: int in raw.size():
		if raw[j] != level[j]:
			changed.append(j)
	d["changed"] = changed
	return d
