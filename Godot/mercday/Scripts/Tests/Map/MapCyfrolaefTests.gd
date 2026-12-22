class_name MapCyfrolaefTests extends RefCounted
#Cyfrolaef mist: the source and look tables, the baked walled-area mask and its source hash, density by source, height
#and border, the tier set of volume and canopy, tendril pools, spawns and fades, the shaders, the gate tokens,
#the view lift of far low views, and the Shadetrail ground mist staying area-only.
#Run: godot --headless --path . -- --map-cyf-mist-tests

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
const CRATER: Vector2 = Vector2(1175.0, 1635.0)
const EFFARSWYD: Vector2 = Vector2(1545.0, 1522.0)
const CENTRE: Vector2 = Vector2(1479.0, 1574.0)
const NORTH_OUT: Vector2 = Vector2(1100.0, 1300.0)
const SOUTH_OUT: Vector2 = Vector2(1600.0, 1880.0)
const WEST_SEA: Vector2 = Vector2(860.0, 1640.0)
const WEST_CLIFF_SEA: Vector2 = Vector2(960.0, 1640.0)
#Billow noise high enough that the thin base layer shows at ground height.
const HIGH_BILLOW: float = 0.8
const EAST_OUT: Vector2 = Vector2(2040.0, 1720.0)
const SHADETRAIL: Vector2 = Vector2(3781.0, 2051.0)
const SHADERS: PackedStringArray = ["map_cyf_mist", "map_cyf_mist_blit", "map_cyf_canopy", "map_cyf_tendril",
	"map_cyf_puff"]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_tables(res)
	_case_shaders(res)
	_case_view_lift(res)
	_case_ground_mist(res)
	if MapTestFixtures.require_baked(res, MapCyfrolaefTable.MASK_KEY):
		_case_mask(res)
		_case_density(res)
		_case_spill(res)
		_case_tendrils(res, host)
		_case_puffs(res, host)
		await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP CYF MIST")


static func _case_tables(res: Dictionary) -> void:
	var t: MapCyfrolaefTable = MapCyfrolaefTable.shared()
	TestFixtures.check(res, "MapCyfrolaefSources.tsv and MapCyfrolaefMist.tsv load without errors, crater first",
		t.errors.is_empty() and t.sources.size() >= 3 and (t.sources[0]["a"] as Vector2).distance_to(CRATER) < 1.0,
		str(t.errors))
	var bad: MapCyfrolaefTable = MapCyfrolaefTable.from_rows([{"Name": "A", "Kind": "blob", "Radius": "4"},
		{"Name": "B", "Kind": "point", "Radius": "0"}] as Array[Dictionary], [{"Key": "Nope", "Value": "1"},
		{"Key": "Tint", "Value": "purple"}, {"Key": "Band Top", "Value": "900"}] as Array[Dictionary])
	TestFixtures.check(res, "unknown kinds, empty radii, unknown keys and bad colours are refused; numbers clamp",
		bad.sources.is_empty() and bad.errors.size() == 4 and bad.num("Band Top") == 64.0
		and bad.color("Tint") == MapCyfrolaefTable.DEFAULTS["Tint"], str(bad.errors))
	var tiers: MapCyfrolaefTable = MapCyfrolaefTable.from_rows([] as Array[Dictionary], [{"Key": "Block Px", "Value": "3"},
		{"Key": "Alpha Steps", "Value": "1,2,3,99,5"}, {"Key": "Shade Steps", "Value": "4,5"}] as Array[Dictionary])
	TestFixtures.check(res, "per tier keys take one value for all tiers or one per tier, clamp, and refuse other counts",
		tiers.errors.size() == 1 and tiers.tier_num("Block Px", 0) == 3.0 and tiers.tier_num("Block Px", 3) == 3.0
		and tiers.tier_num("Alpha Steps", 1) == 2.0 and tiers.tier_num("Alpha Steps", 3) == 32.0
		and tiers.tier_num("Shade Steps", 2) == float(MapCyfrolaefTable.TIER_DEFAULTS["Shade Steps"][2]), str(tiers.errors))
	var blocky: bool = true
	for q: int in MapCyfrolaefTable.TIERS:
		blocky = blocky and t.tier_num("Block Px", q) >= 1.0 and t.tier_num("Alpha Steps", q) >= 2.0
	TestFixtures.check(res, "the mist and tendrils draw in blocks with cut alpha levels at every tier", blocky)
	TestFixtures.check(res, "the tint stays a deep midtone purple over a near-black shadow and the canopy is see-through",
		t.color("Tint").b > t.color("Tint").g and t.color("Tint").v > 0.3 and t.color("Tint").v < 0.65
		and t.color("Shadow Tint").v < 0.15 and t.color("Canopy Tint").v < 0.2
		and t.num("Canopy Alpha") <= 0.6 and t.num("Cloud Darken") <= 1.0)
	TestFixtures.check(res, "tendril lives run min to max and the plume share is a share",
		t.num("Tendril Life Max") >= t.num("Tendril Life Min") and t.num("Plume Share") >= 0.0
		and t.num("Plume Share") <= 1.0)


static func _case_mask(res: Dictionary) -> void:
	var t: MapCyfrolaefTable = MapCyfrolaefTable.shared()
	var m: Image = MapCyfrolaefTable.mask_image()
	TestFixtures.check(res, "the mask covers MASK_SIZE texels", m.get_size() == MapCyfrolaefTable.MASK_SIZE, str(m.get_size()))
	var outside: Array = []
	for s: Dictionary in t.sources:
		for p: Vector2 in [s["a"], s["b"]]:
			if MapCyfrolaefTable.inside_px(p) <= 0.0:
				outside.append(s["name"])
	TestFixtures.check(res, "every source sits inside the walled area", outside.is_empty(), str(outside))
	TestFixtures.check(res, "the mask is clear north of the north wall, south of the south wall and on the west sea",
		MapCyfrolaefTable.inside_px(NORTH_OUT) == 0.0 and MapCyfrolaefTable.inside_px(SOUTH_OUT) == 0.0
		and MapCyfrolaefTable.inside_px(WEST_SEA) == 0.0 and MapCyfrolaefTable.inside_px(CRATER) > 0.0,
		"%f %f %f %f" % [MapCyfrolaefTable.inside_px(NORTH_OUT), MapCyfrolaefTable.inside_px(SOUTH_OUT),
		MapCyfrolaefTable.inside_px(WEST_SEA), MapCyfrolaefTable.inside_px(CRATER)])
	var far: Vector2 = MapCyfrolaefTable.bbox().position - Vector2(50.0, 50.0)
	TestFixtures.check(res, "outside the mask rect reads clear", MapCyfrolaefTable.mask_at(far) == Color(0, 0, 0, 0))
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + MapCyfrolaefTable.META_KEY
		+ ".json"))
	TestFixtures.check(res, "the baked mask matches the source rows", meta is Dictionary
		and str((meta as Dictionary).get("source_hash", "")) == t.source_hash(), str(meta))


static func _case_density(res: Dictionary) -> void:
	var t: MapCyfrolaefTable = MapCyfrolaefTable.shared()
	var interior: Vector2 = _inside_away(t, t.num("Wall Reach") * 3.0)
	var crater: float = t.density_at(CRATER, 1.0, HIGH_BILLOW)
	var scar: float = t.density_at(EFFARSWYD, 1.0, HIGH_BILLOW)
	var far: float = t.density_at(interior, 1.0, HIGH_BILLOW) if interior != Vector2.INF else -1.0
	TestFixtures.check(res, "density: crater over the Effarswyd scar over the far interior, which keeps a base on the billows",
		crater > scar and scar > far and far > 0.0 and t.density_at(NORTH_OUT) == 0.0 and t.density_at(SOUTH_OUT) == 0.0,
		"%f %f %f at %s" % [crater, scar, far, interior])
	var h1: float = t.density_at(CRATER, 1.0)
	var h10: float = t.density_at(CRATER, 10.0)
	var top: float = t.top_at(CRATER)
	TestFixtures.check(res, "density thins with height and ends at the band top", h1 > h10 and h10 > 0.0
		and t.density_at(CRATER, top + 1.0) == 0.0, "%f %f" % [h1, h10])
	var edge: Vector2 = _edge_point(t, 5.0)
	var calm: MapCyfrolaefTable = MapCyfrolaefTable.from_rows(_source_rows(t), _param_rows("Border Pressure", "0"))
	var pressed: float = t.density_at(edge) if edge != Vector2.INF else 0.0
	var plain: float = calm.density_at(edge) if edge != Vector2.INF else 0.0
	TestFixtures.check(res, "the border presses mist toward the walls, thicker than the body alone, never past them",
		edge != Vector2.INF and pressed > plain and pressed > 0.0 and t.density_at(_outside_of(edge)) == 0.0,
		"%s %f %f" % [edge, pressed, plain])


static func _case_spill(res: Dictionary) -> void:
	var t: MapCyfrolaefTable = MapCyfrolaefTable.shared()
	TestFixtures.check(res, "cloud lives run min to max, the count fits the pool and the coast spill runs 10 to 40 px",
		t.num("Cloud Life Max") >= t.num("Cloud Life Min") and t.num("Cloud Count") <= MapCyfrolaefTable.CLOUD_POOL
		and t.num("Cloud Count") > 0.0 and t.num("Coast Spill") >= 10.0 and t.num("Coast Spill") <= 40.0
		and t.num("Coast Density") < 1.0)
	var sp: Image = MapCyfrolaefTable.spill_image()
	TestFixtures.check(res, "the spill covers MASK_SIZE texels", sp != null and sp.get_size() == MapCyfrolaefTable.MASK_SIZE)
	var edge: Vector2 = WEST_SEA
	while edge.x < WEST_CLIFF_SEA.x + 200.0 and MapCyfrolaefTable.inside_px(edge) <= 0.0:
		edge.x += 2.0
	var cliff: float = MapCyfrolaefTable.spill_at(edge - Vector2(MapCyfrolaefTable.MASK_TEXEL * 1.5, 0.0))
	var off: float = MapCyfrolaefTable.spill_at(edge - Vector2(t.num("Coast Spill") * 2.0, 0.0))
	TestFixtures.check(res, "the spill leaks a short way past the west cliff, gone by twice Coast Spill, no mist on water",
		cliff > 0.5 and off < 0.001 and not MapCyfrolaefTable.is_land(WEST_CLIFF_SEA)
		and t.density_at(WEST_CLIFF_SEA) == 0.0 and t.density_at(WEST_SEA) == 0.0, "%s %f %f" % [edge, cliff, off])
	TestFixtures.check(res, "no spill past the north wall, the south wall or the east wall ends",
		maxf(MapCyfrolaefTable.spill_at(NORTH_OUT), MapCyfrolaefTable.spill_at(SOUTH_OUT)) < 0.001
		and MapCyfrolaefTable.spill_at(EAST_OUT) < 0.001 and t.density_at(EAST_OUT) == 0.0,
		"%.9f %.9f %.9f %.9f" % [MapCyfrolaefTable.spill_at(NORTH_OUT), MapCyfrolaefTable.spill_at(SOUTH_OUT),
		MapCyfrolaefTable.spill_at(EAST_OUT), t.density_at(EAST_OUT)])
	var inland: Vector2 = WEST_CLIFF_SEA + Vector2(120.0, 0.0)
	TestFixtures.check(res, "the mist stops at the west cliff and holds inland of it",
		t.density_at(inland) > 0.0, "%f" % t.density_at(inland))
	var face: Vector2 = _edge_point(t, 5.0)
	var flat: MapCyfrolaefTable = MapCyfrolaefTable.from_rows(_source_rows(t), _param_rows("Climb Density", "0"))
	var mid: float = t.num("Wall Height") * t.num("Wall Climb") * 0.4
	var low: float = t.density_at(face, mid) if face != Vector2.INF else 0.0
	TestFixtures.check(res, "a band climbs the inner wall face, thinning upward and gone by the wall top",
		face != Vector2.INF and low > flat.density_at(face, mid) and t.density_at(face, mid * 0.25) > low
		and t.density_at(face, t.num("Wall Height")) < low * 0.2, "%s %f %f" % [face, low, flat.density_at(face, mid)])


static func _case_puffs(res: Dictionary, host: Node) -> void:
	var puffs: MapCyfrolaefPuffs = MapTestFixtures.node(host, MapCyfrolaefPuffs.new()) as MapCyfrolaefPuffs
	puffs.rng.seed = 17
	var counts: Array = range(GameSettings.QUALITY_NAMES.size()).map(puffs.count_for)
	TestFixtures.check(res, "cloud puffs: none at the minimal tier, Cloud Count at the top tiers, from one pool allocated once",
		counts[Q.MINIMAL] == 0 and counts[Q.LOW] > 0 and counts[Q.ULTRA] == int(puffs.table.num("Cloud Count"))
		and puffs.multimesh.instance_count == MapCyfrolaefPuffs.POOL, str(counts))
	var fades: bool = MapCyfrolaefPuffs.life_alpha(0.0, 30.0) == 0.0 and MapCyfrolaefPuffs.life_alpha(30.0, 30.0) == 0.0
	var prev: float = 0.0
	for i: int in range(1, 9):
		var a: float = MapCyfrolaefPuffs.life_alpha(30.0 * MapCyfrolaefPuffs.FADE_SHARE * i / 8.0, 30.0)
		fades = fades and a >= prev and a - prev < 0.3
		prev = a
	TestFixtures.check(res, "puffs appear and disappear with eased fades", fades
		and is_equal_approx(MapCyfrolaefPuffs.life_alpha(15.0, 30.0), 1.0))
	var box: Rect2 = MapCyfrolaefTable.bbox()
	var bad: int = 0
	var found: int = 0
	for i: int in 600:
		var p: Vector2 = puffs.spawn_point(box)
		if p == Vector2.INF:
			continue
		found += 1
		var m: Color = MapCyfrolaefTable.mask_at(p)
		if m.r * 255.0 <= MapCyfrolaefPuffs.SPAWN_INSIDE:
			bad += 1
		if m.b * 255.0 <= puffs.table.num("Wall Reach") * MapCyfrolaefPuffs.SPAWN_WALL:
			bad += 1
	TestFixtures.check(res, "puffs start well inside the walls, never by a wall or past the coast",
		bad == 0 and found > 300, "bad %d found %d" % [bad, found])
	puffs.set_tier(Q.AVERAGE)
	var now: float = MapWind.shader_time()
	puffs.spawn_at(0, CRATER, now)
	var head: float = puffs.multimesh.get_instance_custom_data(0).a * TAU
	var life: float = puffs._ends[0] - now
	TestFixtures.check(res, "a puff lives Cloud Life Min to Max and heads downwind within the spread",
		life >= puffs.table.num("Cloud Life Min") - 0.01 and life <= puffs.table.num("Cloud Life Max") + 0.01
		and absf(angle_difference(head, MapCyfrolaefPuffs.WIND.angle())) <= MapCyfrolaefPuffs.HEAD_SPREAD + 0.01,
		"%f %f" % [life, head])
	MapTestFixtures.drop(puffs)


#The look table rows with key set to value.
static func _param_rows(key: String, value: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = TsvReader.load_header_rows(MapCyfrolaefTable.PARAMS_PATH)
	for row: Dictionary in rows:
		if str(row.get("Key", "")) == key:
			row["Value"] = value
	return rows


static func _source_rows(t: MapCyfrolaefTable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for s: Dictionary in t.sources:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		rows.append({"Name": s["name"], "Kind": s["kind"], "X": str(a.x), "Y": str(a.y), "X2": str(b.x), "Y2": str(b.y),
			"Strength": str(s["strength"]), "Radius": str(s["radius"]), "Rise": str(s["rise"])})
	return rows


#The mask point at least dist px inside with the least source strength; INF when none.
static func _inside_away(t: MapCyfrolaefTable, dist: float) -> Vector2:
	var box: Rect2 = MapCyfrolaefTable.bbox()
	var best: Vector2 = Vector2.INF
	var least: float = INF
	for y: int in range(int(box.position.y), int(box.end.y), 8):
		for x: int in range(int(box.position.x), int(box.end.x), 8):
			var p: Vector2 = Vector2(x, y)
			if MapCyfrolaefTable.inside_px(p) >= dist and t.strength_at(p).x < least:
				least = t.strength_at(p).x
				best = p
	return best


#The point near dist px inside a land border with the least source strength; INF when none.
static func _edge_point(t: MapCyfrolaefTable, dist: float) -> Vector2:
	var box: Rect2 = MapCyfrolaefTable.bbox()
	var best: Vector2 = Vector2.INF
	var least: float = INF
	for y: int in range(int(box.position.y), int(box.end.y), 2):
		for x: int in range(int(box.position.x), int(box.end.x), 4):
			var p: Vector2 = Vector2(x, y)
			var m: Color = MapCyfrolaefTable.mask_at(p)
			if absf(m.r * 255.0 - dist) < 1.0 and m.b * 255.0 < dist + 2.0 and t.strength_at(p).x < least:
				least = t.strength_at(p).x
				best = p
	return best


#The nearest point straight up or down from p that the mask holds clear.
static func _outside_of(p: Vector2) -> Vector2:
	for d: int in range(1, 40):
		for s: float in [-1.0, 1.0]:
			var q: Vector2 = p + Vector2(0.0, s * d)
			if MapCyfrolaefTable.inside_px(q) == 0.0:
				return q + Vector2(0.0, s * 2.0)
	return p


static func _case_shaders(res: Dictionary) -> void:
	var common: String = "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"
	MapTestFixtures.shader_calls(res, "the common include reads the mask, 3D noise, flow, band and the positioned flash",
		common, ["cyf_mask", "sampler3D cyf_noise", "cyf_flow_at", "cyf_band", "flash_k_at", "weather_grade_at"])
	MapTestFixtures.shader_calls(res, "the common include reads the coastal spill and the wall climb band",
		common, ["cyf_spill_at", "cyf_coast", "cyf_wall_face", "CYF_SPILL_MIN"])
	MapTestFixtures.shader_calls(res, "cloud puffs drift from their custom data and march an ellipsoid over the ground",
		"res://Scripts/Map/Shaders/map_cyf_puff.gdshader", ["INSTANCE_CUSTOM", "puff_drift", "PUFF_STEPS",
		"cyf_block_y", "cyf_spill_at", "cyf_wall_hold", "cyf_graded", "PUFF_RIM"])
	MapTestFixtures.shader_calls(res, "the volume marches to the block ground and the plumes with a sky light march",
		"res://Scripts/Map/Shaders/map_cyf_mist.gdshader", ["ground_t", "cyf_block_y", "INV_VIEW_MATRIX",
		"light_taps", "cyf_plume", "MAX_STEPS", "flowing"])
	MapTestFixtures.shader_calls(res, "the block ground rides the hover lift of its nation, islets and sea left level",
		common, ["cyf_nation", "cyf_lift_at", "cyf_block_y", "group_lift", "KIND_NATION"])
	MapTestFixtures.shader_calls(res, "the blit lays the mist viewport over the map and thins it over the scene",
		"res://Scripts/Map/Shaders/map_cyf_mist_blit.gdshader", ["mist_tex", "depth_tex", "cyf_layer_reach",
		"block_px", "cyf_steps", "cyf_shade_steps"])
	MapTestFixtures.shader_calls(res, "a pixel on a land block edge takes the higher block, whose face stands there",
		"res://Scripts/Map/Shaders/map_cyf_mist_blit.gdshader", ["face_side", "EDGE_SHARE", "FACE_DEPTH", "cyf_block_y"])
	MapTestFixtures.shader_calls(res, "tendrils sit on the lifted block ground",
		"res://Scripts/Map/Shaders/map_cyf_tendril.gdshader", ["cyf_block_y"])
	MapTestFixtures.shader_calls(res, "the canopy sits on the lifted block ground",
		"res://Scripts/Map/Shaders/map_cyf_canopy.gdshader", ["cyf_block_y"])
	MapTestFixtures.shader_calls(res, "the canopy looks under itself along the view ray in its local bent frame",
		"res://Scripts/Map/Shaders/map_cyf_canopy.gdshader", ["planet_untilt(normalize(planet_place(v_w)"])
	MapTestFixtures.shader_calls(res, "the volume brackets its ground march between the bent highest and lowest land",
		"res://Scripts/Map/Shaders/map_cyf_mist.gdshader", ["planet_ray_t(eye, dir, ground_top + MAP_LIFT)",
		"planet_ray_t(eye, dir, MAP_LAND_MIN_Y)"])
	MapTestFixtures.shader_calls(res, "the blit judges steep faces and the facing side against the bent ground up",
		"res://Scripts/Map/Shaders/map_cyf_mist_blit.gdshader", ["planet_untilt(nrm, pu.xz)",
		"planet_untilt(eye - p, pu.xz)"])
	MapTestFixtures.shader_calls(res, "the canopy eases in from the edge and follows cloud cover",
		"res://Scripts/Map/Shaders/map_cyf_canopy.gdshader", ["edge_px", "map_cloud_cover", "max_alpha"])
	MapTestFixtures.shader_calls(res, "tendrils grow, sway and fade from their custom data",
		"res://Scripts/Map/Shaders/map_cyf_tendril.gdshader", ["INSTANCE_CUSTOM", "fade_in", "fade_out", "tip_tint",
		"block_px", "cyf_steps", "cyf_dither"])
	MapTestFixtures.shader_calls(res, "the volume and the blit stretch the layer up for a far low view",
		"res://Scripts/Map/Shaders/map_cyf_mist.gdshader", ["cyf_view_lift", "cyf_stretch_at"])
	MapTestFixtures.shader_calls(res, "the blit keeps the stretched layer where it rises over the wall line",
		"res://Scripts/Map/Shaders/map_cyf_mist_blit.gdshader", ["cyf_view_lift", "cyf_stretch_at", "over_keep",
		"OVER_LIFT"])
	var none_camera: bool = true
	for s: String in SHADERS:
		var src: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/%s.gdshader" % s)
		none_camera = none_camera and not src.contains("CAMERA_POSITION_WORLD") and not src.contains("base_y")
	TestFixtures.check(res, "no Cyfrolaef pass places mist by the camera", none_camera)
	var steps: bool = MapCyfrolaefMist.steps_for(Q.MINIMAL) > 0
	for q: int in range(1, GameSettings.QUALITY_NAMES.size()):
		steps = steps and MapCyfrolaefMist.steps_for(q) > MapCyfrolaefMist.steps_for(q - 1)
	TestFixtures.check(res, "tiers: every tier marches the volume, each higher tier more steps, ultra the cell billows",
		steps and MapCyfrolaefMist.CELLS[Q.ULTRA] > 0.0 and MapCyfrolaefMist.CELLS[Q.AVERAGE] == 0.0
		and MapCyfrolaefMist.LIGHT_TAPS[Q.MINIMAL] == 0 and MapCyfrolaefMist.LIGHT_TAPS[Q.ULTRA] > 0,
		"%s %s" % [range(GameSettings.QUALITY_NAMES.size()).map(MapCyfrolaefMist.steps_for), MapCyfrolaefMist.CELLS])


#Vec2 or float constant name from shader source src, as floats; empty when missing.
static func _shader_const(src: String, name: String) -> PackedFloat32Array:
	var re: RegEx = RegEx.create_from_string("const (?:float|vec[24]) %s = (?:vec[24]\\()?([0-9., ]+)" % name)
	var m: RegExMatch = re.search(src)
	var out: PackedFloat32Array = PackedFloat32Array()
	if m != null:
		for part: String in m.get_string(1).split(",", false):
			if part.strip_edges().is_valid_float():
				out.append(part.strip_edges().to_float())
	return out


#cyf_view_lift for look point at (map px) and pitch in degrees, from the include constants k.
static func _view_lift(k: Dictionary, at: Vector2, pitch: float) -> float:
	var lo: Vector2 = Vector2(k.walled[0], k.walled[1]) - Vector2(MapConst.PAD_L, MapConst.PAD_T)
	var hi: Vector2 = Vector2(k.walled[2], k.walled[3]) - Vector2(MapConst.PAD_L, MapConst.PAD_T)
	var off: Vector2 = (lo - at).max(at - hi).max(Vector2.ZERO)
	var low: float = 1.0 - smoothstep(k.pitch[0], k.pitch[1], pitch)
	return 1.0 + (k.max[0] - 1.0) * smoothstep(k.far[0], k.far[1], off.length()) * low


static func _case_view_lift(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc")
	var k: Dictionary = {"origin": _shader_const(src, "CYF_ORIGIN"), "span": _shader_const(src, "CYF_SPAN"),
		"max": _shader_const(src, "CYF_LIFT_MAX"), "far": _shader_const(src, "CYF_LIFT_FAR"),
		"pitch": _shader_const(src, "CYF_LIFT_PITCH"), "edge": _shader_const(src, "CYF_LIFT_EDGE"),
		"walled": _shader_const(src, "CYF_WALLED")}
	var sizes: Array = k.values().map(func(a: PackedFloat32Array) -> int: return a.size())
	var found: bool = sizes == [2, 2, 1, 2, 2, 1, 4]
	TestFixtures.check(res, "the common include holds the walled-area rect and the view lift constants", found,
		str(sizes))
	if not found:
		return
	var origin: Vector2 = Vector2(k.origin[0], k.origin[1])
	TestFixtures.check(res, "the include walled-area rect starts at the mask origin",
		origin == MapCyfrolaefTable.MASK_ORIGIN, "%s %s" % [origin, MapCyfrolaefTable.MASK_ORIGIN])
	var bounds: Rect2 = Rect2(k.walled[0], k.walled[1], k.walled[2] - k.walled[0], k.walled[3] - k.walled[1])
	var outside: Array[Vector2] = []
	var area: Rect2 = MapCyfrolaefTable.bbox()
	for y: int in range(int(area.position.y), int(area.end.y), int(MapCyfrolaefTable.MASK_TEXEL)):
		for x: int in range(int(area.position.x), int(area.end.x), int(MapCyfrolaefTable.MASK_TEXEL)):
			var at: Vector2 = Vector2(x, y) + Vector2.ONE * MapCyfrolaefTable.MASK_TEXEL * 0.5
			if MapCyfrolaefTable.inside_px(at) > 0.0 and not bounds.has_point(at) and outside.size() < 4:
				outside.append(at)
	TestFixtures.check(res, "the include walled-area bounds hold every mask texel inside the walled area",
		outside.is_empty(), str(outside))
	var near: float = MapCamera.pitch_for(MapConst.ZOOM_MIN)
	var steep: float = MapCamera.pitch_for(MapConst.ZOOM_MAX)
	var inside: Vector2 = CENTRE - Vector2(MapConst.PAD_L, MapConst.PAD_T)
	var far_south: Vector2 = Vector2(500.0, 2150.0)
	TestFixtures.check(res, "the widest view pitch is under the lift pitch band and the steepest over it",
		near < k.pitch[0] and steep > k.pitch[1], "%.1f %.1f %s" % [near, steep, k.pitch])
	var at_inside: float = _view_lift(k, inside, near)
	var at_steep: float = _view_lift(k, far_south, steep)
	var at_far: float = _view_lift(k, far_south, near)
	TestFixtures.check(res, "view lift: none over the walled area or looking steeply down, near full far south and low",
		is_equal_approx(at_inside, 1.0) and is_equal_approx(at_steep, 1.0) and at_far > 1.0 + (k.max[0] - 1.0) * 0.9,
		"%.2f %.2f %.2f" % [at_inside, at_steep, at_far])
	var jump: float = 0.0
	var falls: bool = false
	var prev: float = _view_lift(k, Vector2(500.0, 1500.0), near)
	for i: int in range(1, 451):
		var v: float = _view_lift(k, Vector2(500.0, 1500.0 + 2.0 * i), near)
		jump = maxf(jump, absf(v - prev))
		falls = falls or v < prev - 0.0001
		prev = v
	prev = _view_lift(k, far_south, MapConst.CAM_PITCH_MIN_DEG)
	for i: int in range(1, 185):
		var v: float = _view_lift(k, far_south, MapConst.CAM_PITCH_MIN_DEG + 0.25 * i)
		jump = maxf(jump, absf(v - prev))
		falls = falls or (v > prev + 0.0001)
		prev = v
	TestFixtures.check(res, "view lift eases without a jump as the look point pans out and the view tilts down",
		jump < 0.8 and not falls, "jump %.3f" % jump)
	TestFixtures.check(res, "the stretch eases in from the walled-area edge over a positive inside distance",
		k.edge[0] > 0.0, str(k.edge))


static func _case_ground_mist(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string("res://Scripts/Map/View/MapGroundMist.gd")
	var sh: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_ground_mist.gdshader")
	TestFixtures.check(res, "the ground mist is area-only: no nation look path", not src.contains("MapNationLookTable")
		and not src.contains("look_tex") and not sh.contains("map_nation_field") and not sh.contains("look_tex"))
	var areas: MapMistAreaTable = MapMistAreaTable.shared()
	var shade: Dictionary = areas.areas[0] if not areas.areas.is_empty() else {}
	TestFixtures.check(res, "Shadetrail keeps its white mist area", str(shade.get("name", "")) == "Shadetrail"
		and (shade["mist_tint"] as Vector3).x > 0.85 if not shade.is_empty() else false)


static func _case_tendrils(res: Dictionary, host: Node) -> void:
	var pools: bool = true
	for q: int in range(1, GameSettings.QUALITY_NAMES.size()):
		pools = pools and MapCyfrolaefTendrils.pool_for(q) > MapCyfrolaefTendrils.pool_for(q - 1)
	TestFixtures.check(res, "tendril pools grow per particle tier up to the pool size", pools
		and MapCyfrolaefTendrils.pool_for(Q.ULTRA) == MapCyfrolaefTendrils.POOL, str(MapCyfrolaefTendrils.VISIBLE))
	var fades: bool = MapCyfrolaefTendrils.life_alpha(0.0, 10.0) == 0.0 and MapCyfrolaefTendrils.life_alpha(10.0, 10.0) == 0.0
	var prev: float = 0.0
	for i: int in range(1, 9):
		var a: float = MapCyfrolaefTendrils.life_alpha(MapCyfrolaefTendrils.FADE_IN * i / 8.0, 10.0)
		fades = fades and a >= prev and a - prev < 0.3
		prev = a
	TestFixtures.check(res, "tendrils are clear at birth and death and ease in with no step", fades
		and is_equal_approx(MapCyfrolaefTendrils.life_alpha(5.0, 10.0), 1.0))
	var tendrils: MapCyfrolaefTendrils = MapTestFixtures.node(host, MapCyfrolaefTendrils.new()) as MapCyfrolaefTendrils
	tendrils.rng.seed = 41
	var box: Rect2 = MapCyfrolaefTable.bbox().grow(200.0)
	var bad: int = 0
	var found: int = 0
	var near: int = 0
	for i: int in 1000:
		var p: Vector2 = tendrils.spawn_point(box)
		if p == Vector2.INF:
			continue
		found += 1
		if MapCyfrolaefTable.inside_px(p) <= 0.0:
			bad += 1
		if p.distance_to(CRATER) < 160.0:
			near += 1
	TestFixtures.check(res, "1000 spawn draws land inside the walls only, most often near the crater", bad == 0 and found > 300
		and near * 1.0 / found > 0.08, "bad %d found %d near %d" % [bad, found, near])
	TestFixtures.check(res, "a rect off Cyfrolaef spawns nothing",
		tendrils.spawn_point(Rect2(SHADETRAIL, Vector2(200.0, 200.0))) == Vector2.INF)
	tendrils.set_tier(Q.MINIMAL)
	var now: float = MapWind.shader_time()
	var slots: Array = []
	for i: int in MapCyfrolaefTendrils.pool_for(Q.MINIMAL) + 3:
		slots.append(tendrils.spawn_at(CRATER, i % 3 == 0, now))
	var life: float = tendrils._ends[int(slots[0])] - now
	TestFixtures.check(res, "spawns reuse the oldest slot within the tier pool and live Tendril Life Min to Max",
		int(slots[MapCyfrolaefTendrils.pool_for(Q.MINIMAL)]) == int(slots[0])
		and slots.max() < MapCyfrolaefTendrils.pool_for(Q.MINIMAL)
		and tendrils.multimesh.visible_instance_count == MapCyfrolaefTendrils.pool_for(Q.MINIMAL)
		and life >= tendrils.table.num("Tendril Life Min") and life <= tendrils.table.num("Tendril Life Max"),
		"%s %f" % [slots, life])
	MapTestFixtures.drop(tendrils)


static func _state(mist: MapCyfrolaefMist) -> String:
	return "tier %d meshes %d vol %s fade %.2f hold %s steps %s" % [mist.tier, mist.visible_count(), mist.volume.visible,
		mist.fade(), mist.is_holding(), mist.param(&"steps")]


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved_w: int = GameSettings.map_weather
	var saved_p: int = GameSettings.map_particles
	GameSettings.set_map_weather(Q.AVERAGE, false)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var mist: MapCyfrolaefMist = view.find_child("CyfrolaefMist", true, false) as MapCyfrolaefMist
	var tendrils: MapCyfrolaefTendrils = view.find_child("CyfrolaefTendrils", true, false) as MapCyfrolaefTendrils
	if mist == null or tendrils == null:
		TestFixtures.check(res, "MapView has CyfrolaefMist and CyfrolaefTendrils", false)
		GameSettings.set_map_weather(saved_w, false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	MapShot._pose(cam, CRATER, MapConst.ZOOM_MIN)
	mist._on_moved()
	mist.show_mist(true, true)
	TestFixtures.check(res, "framed crater shows the volume and canopy at the average tier and holds the mist token",
		mist.volume.visible and mist.canopy.visible and mist.visible_count() == 2 and int(mist.param(&"steps")) ==
		MapCyfrolaefMist.STEPS[Q.AVERAGE] and mist.is_holding() and gate.is_held(MapCyfrolaefMist.TOKEN), _state(mist))
	MapShot._pose(cam, CRATER + Vector2(30.0, 20.0), MapConst.ZOOM_MIN)
	mist._on_moved()
	TestFixtures.check(res, "a camera nudge inside Cyfrolaef starts no fade and moves no mist uniform", not mist.is_fading()
		and is_equal_approx(mist.fade(), 1.0))
	mist.set_tier(Q.MINIMAL)
	TestFixtures.check(res, "the minimal tier holds the volume still and lets an idle map rest",
		mist.volume.visible and mist.visible_count() == 2 and not mist.is_holding() and not bool(mist.param(&"flowing"))
		and int(mist.param(&"steps")) == MapCyfrolaefMist.STEPS[Q.MINIMAL], _state(mist))
	mist.set_tier(Q.LOW)
	TestFixtures.check(res, "the low tier lets the volume flow and holds the token", mist.visible_count() == 2
		and bool(mist.param(&"flowing")) and mist.is_holding(), _state(mist))
	mist.set_tier(Q.ULTRA)
	TestFixtures.check(res, "the ultra tier marches the most steps with cell billows", int(mist.param(&"steps")) ==
		MapCyfrolaefMist.STEPS[Q.ULTRA] and (mist.param(&"cyf_flow") as Vector4).w > 0.5)
	TestFixtures.check(res, "framing: the mask rect is framed, Shadetrail is not",
		MapCyfrolaefMist.frames_mist(Rect2(CENTRE, Vector2(100.0, 100.0)))
		and not MapCyfrolaefMist.frames_mist(Rect2(SHADETRAIL, Vector2(100.0, 100.0))))
	MapShot._pose(cam, SHADETRAIL, MapConst.ZOOM_MAX)
	mist._on_moved()
	var fading: bool = mist.is_fading()
	var framed: Rect2 = MapAtmosphere.framed_ground(cam, cam.ground_y(cam.target()))
	mist.show_mist(false, true)
	TestFixtures.check(res, "leaving Cyfrolaef fades the set out, then hides it and drops the token", fading
		and mist.visible_count() == 0 and not mist.is_holding() and not gate.is_held(MapCyfrolaefMist.TOKEN),
		"%s %s %s" % [fading, framed, _state(mist)])
	MapShot._pose(cam, CRATER, MapConst.ZOOM_MIN)
	GameSettings.set_map_particles(Q.LOW, false)
	tendrils.set_tier(Q.LOW)
	tendrils.spawn_at(CRATER, false, MapWind.shader_time())
	tendrils._refresh()
	var held: bool = tendrils.is_holding() and gate.is_held(MapCyfrolaefTendrils.TOKEN) and tendrils.mesh.visible
	var t0: int = Time.get_ticks_usec()
	for i: int in 20:
		tendrils._tick()
	var tick_ms: float = (Time.get_ticks_usec() - t0) / 20000.0
	t0 = Time.get_ticks_usec()
	for i: int in 20:
		mist._on_moved()
	var move_ms: float = (Time.get_ticks_usec() - t0) / 20000.0
	TestFixtures.check(res, "a live tendril holds its token; spawn tick and mist camera move each under 1 ms",
		held and tick_ms < 1.0 and move_ms < 1.0, "tick %.3f ms, move %.3f ms" % [tick_ms, move_ms])
	var ticking: bool = tendrils.timer_running()
	mist.set_tier(Q.AVERAGE)
	mist.show_mist(true, true)
	var puffing: bool = mist.puffs.timer_running() and mist.puffs.mesh.visible and mist.puffs.live_count() > 0
	view.visible = false
	TestFixtures.check(res, "a hidden map drops both tokens and stops the tendril and puff ticks",
		not tendrils.is_holding() and not mist.is_holding() and not gate.is_held(MapCyfrolaefTendrils.TOKEN)
		and not gate.is_held(MapCyfrolaefMist.TOKEN) and ticking and not tendrils.timer_running()
		and puffing and not mist.puffs.timer_running() and not mist.puffs.mesh.visible, "puffs %s" % puffing)
	view.visible = true
	TestFixtures.check(res, "showing the map again restarts the tendril and puff ticks", tendrils.timer_running()
		and mist.puffs.timer_running())
	GameSettings.set_map_weather(saved_w, false)
	GameSettings.set_map_particles(saved_p, false)
	MapTestFixtures.drop(view)
