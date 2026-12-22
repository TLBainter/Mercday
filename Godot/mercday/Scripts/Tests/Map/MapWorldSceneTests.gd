class_name MapWorldSceneTests extends RefCounted
#World.tscn as loaded: node set, Terrain and Camera setup, bake outputs stay under Baked/, a bake never rewrites scenes.
#Run: godot --headless --path . -- --map-world-tests

const CHILDREN: Array[String] = ["Env", "Camera", "Terrain", "Foliage", "Ground", "Settlements", "Forts", "Routes",
		"Rail", "Structures", "Water", "Placements"]
const START_TARGET: Vector2 = Vector2(2848, 1580)
const VIEW_SCENE: String = "res://Scenes/Map/MapView.tscn"
const DEAD_STEPS: Array[StringName] = [&"MapSourceImport", &"BakeWorldScene"]
const WATER_SHADER: String = "res://Scripts/Map/Shaders/map_water.gdshader"
const WATER_JSON: String = "res://Art/Map/Source/map-water-palette.json"
const CELL_PATH: String = "res://Resources/Map/Baked/cell_color.res"
const WATER_NEEDLES: Array[String] = ["global uniform sampler2D map_cell_index", "global uniform sampler2D map_palette",
	"MODEL_MATRIX", "MAP_PAD", "MAP_IMG_SIZE", "texelFetch", "water_color",
	"global uniform sampler2D map_shore_dist : filter_nearest;", "global uniform float map_water_cover;",
	"s = shore_at(img, grad);", "float phase_in = s + phase + WAVE_WARP * wobble",
	"float phase_out = s - phase * WAVE_BACK_SPEED", "map_water_phase", "water_fine > 0.5",
	"if (map_water_quality >= 1) {", "if (lit > 0.0 && map_light_quality >= 2) {", "if (map_water_quality >= 4) {",
	"mix(1.0, WATER_COVER_SHRINK, map_water_cover)", "1.0 - smoothstep(WATER_FP_FULL * budget, WATER_FP_FAR * budget, fp)",
	"fp <= WATER_FP_OFF", "float water_noise(vec2 p, int octaves)", "col *= 1.0 + face * tint * near;",
	"pow(1.0 - clamp(dot(NORMAL, eye), 0.0, 1.0), 4.0)", "mix(col, sky_horizon_srgb(), f * WATER_FRESNEL_MAX * lit)",
	"reflect(-eye, nrm), v_sun", "col = mix(col, WATER_FOAM_COLOR, foam);",
	"col = mix(col, vec3(1.0), water_fleck(at, drift, phase, spec) * day * lit);",
	"float day = map_daylight.g * (1.0 - map_night);"]
const SHORE_PATH: String = "res://Resources/Map/Baked/shore_dist.res"
#Synthetic shore grid: one seed in a 40 x 3 strip.
const SHORE_STRIP: Vector2i = Vector2i(40, 3)
const SHORE_SEED: Vector2i = Vector2i(1, 1)
const SHORE_ROW_STEP: int = 37
#Palette index below which a cell is land.
const LAND_BELOW: int = 126
const WATER_CLASSES: Array[int] = [0, 1, 2, 5]
const WATER_POINTS: Array[Vector2] = [Vector2(2048, 980), Vector2(-799.5, -499.5), Vector2(4895.5, 2459.5),
	Vector2(-801, 0), Vector2(5000, 0), Vector2(0, 3000)]
const WATER_CELLS: Array[Vector2i] = [Vector2i(1424, 740), Vector2i(0, 0), Vector2i(2847, 1479)]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var baked: bool = MapTestFixtures.require_baked(res, "terrain/index.tres")
	await _case_instance(res, host, baked)
	_case_step_outputs(res)
	_case_water_plane(res)
	await MapWaterCases.run(res, host)
	MapFlowCases.run(res)
	if baked:
		_case_bake_keeps_scenes(res)
	return TestFixtures.summarize(res, "MAP WORLD")


static func _case_instance(res: Dictionary, host: Node, baked: bool) -> void:
	var packed: PackedScene = load(MapData.WORLD_SCENE) as PackedScene
	TestFixtures.check(res, "World.tscn loads as a PackedScene", packed != null, MapData.WORLD_SCENE)
	if packed == null:
		return
	var root: Node = packed.instantiate()
	TestFixtures.check(res, "World.tscn instantiates", root != null, "")
	if root == null:
		return
	host.add_child(root)
	await host.get_tree().process_frame
	TestFixtures.check(res, "world root is MapWorld", root is MapWorld, root.get_class())
	var names: Array[String] = []
	for child: Node in root.get_children():
		names.append(String(child.name))
	TestFixtures.check(res, "world children are the twelve nodes in order", names == CHILDREN, str(names))
	var terrain: MapLayer = root.get_node_or_null("Terrain") as MapLayer
	var t_ok: bool = terrain != null and terrain.index_path == MapData.TERRAIN_INDEX
	TestFixtures.check(res, "Terrain is a MapLayer on the terrain index", t_ok, terrain.index_path if terrain else "")
	var mat: String = terrain.material.resource_path if terrain != null and terrain.material != null else ""
	TestFixtures.check(res, "Terrain material is terrain.tres", mat == MapData.TERRAIN_MATERIAL, mat)
	var kids: int = terrain.get_child_count(true) if terrain != null else -1
	TestFixtures.check(res, "Terrain holds no chunk before a view rect", kids == 0, "%d children" % kids)
	var cam: MapCamera = root.get_node_or_null("Camera") as MapCamera
	var c_ok: bool = cam != null and cam.start_target == START_TARGET
	TestFixtures.check(res, "Camera is a MapCamera at the start target", c_ok, str(cam.start_target) if cam else "")
	if baked:
		var water: Node3D = root.get_node_or_null("Water") as Node3D
		var gap: float = water.position.distance_to(MapWorldBind.water_position()) if water != null else INF
		TestFixtures.check(res, "Water sits at the bound water position", gap < 0.001, "%f" % gap)
	host.remove_child(root)
	root.free()


static func _case_step_outputs(res: Dictionary) -> void:
	var steps: Array[MapBakeStep] = MapBakeRunner.load_steps()
	var ctx: MapBakeContext = MapBakeContext.new()
	var outside: Array[String] = []
	var dead: Array[String] = []
	for step: MapBakeStep in steps:
		if DEAD_STEPS.has(step.step_name):
			dead.append(String(step.step_name))
		for key: String in step.outputs + step.modifies:
			if not ctx.path_of(key).begins_with(MapData.BAKED_DIR):
				outside.append("%s %s" % [step.step_name, key])
	TestFixtures.check(res, "bake steps load", not steps.is_empty(), "")
	TestFixtures.check(res, "every step writes under Baked/", outside.is_empty(),
		TestFixtures.detail(outside, steps.size(), "steps"))
	TestFixtures.check(res, "no import or world scene step", dead.is_empty(), str(dead))


#A full headless bake leaves the hand-owned scenes byte for byte.
static func _case_bake_keeps_scenes(res: Dictionary) -> void:
	var world_md5: String = FileAccess.get_md5(MapData.WORLD_SCENE)
	var view_md5: String = FileAccess.get_md5(VIEW_SCENE)
	print("MAP WORLD: running the full headless bake (about 12 s)")
	var ok: bool = MapBakeRunner.run_headless(0)
	TestFixtures.check(res, "headless bake succeeds", ok, "")
	var world_same: bool = not world_md5.is_empty() and FileAccess.get_md5(MapData.WORLD_SCENE) == world_md5
	TestFixtures.check(res, "bake leaves World.tscn unchanged", world_same, world_md5)
	var view_same: bool = not view_md5.is_empty() and FileAccess.get_md5(VIEW_SCENE) == view_md5
	TestFixtures.check(res, "bake leaves MapView.tscn unchanged", view_same, view_md5)


static func _case_water_plane(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string(WATER_SHADER)
	var missing: Array[String] = []
	for needle: String in WATER_NEEDLES:
		if not src.contains(needle):
			missing.append(needle)
	TestFixtures.check(res, "water shader samples the cell palette", not src.is_empty() and missing.is_empty(), str(missing))
	var inc: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_common.gdshaderinc")
	var clocked: bool = not src.contains("TIME") and not src.contains("map_anim_frame") and src.contains("map_water_frame")
	TestFixtures.check(res, "water shader animates by the water clock uniforms only",
		clocked and inc.contains("global uniform float map_water_phase;"), "")
	var reach: bool = src.contains("const int SHORE_DIST_MAX = %d;" % BakeShoreDist.SHORE_DIST_MAX)
	TestFixtures.check(res, "water shader shore reach matches BakeShoreDist", reach, "")
	_shore_strip(res)
	_water_tones(res)
	var cell: Image = ResourceLoader.load(CELL_PATH) as Image if ResourceLoader.exists(CELL_PATH) else null
	if cell == null:
		print("SKIP water plane bake | cell_color.res not baked")
		return
	_water_bed(res, cell)
	_water_uv(res, cell.get_data())
	_shore_baked(res, cell.get_data())


static func _water_tones(res: Dictionary) -> void:
	if not MapPalette.is_full():
		print("SKIP water tones | palette.res not baked")
		return
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string(WATER_JSON))
	var classes: Array = json["classes"] if json is Dictionary else []
	var bad: Array[String] = []
	var seen: int = 0
	for entry: Variant in classes:
		var id: int = int(entry["id"])
		if not WATER_CLASSES.has(id):
			continue
		for tone: int in 3:
			var index: int = 128 + id * 4 + tone
			var want: String = String(entry[["light", "base", "dark"][tone]]).trim_prefix("#").to_lower()
			var got: String = MapPalette.color_of(index).to_html(false)
			seen += 1
			if got != want:
				bad.append("%d %s want %s" % [index, got, want])
	var deep_ok: bool = MapPalette.color_of(129) == MapPalette.color_of(255) and MapPalette.color_of(129) == MapConst.DEEP_SEA
	TestFixtures.check(res, "water palette tones match the water palette json", bad.is_empty() and seen == 12 and deep_ok,
		"%d tones, %s, deep %s" % [seen, str(bad), str(deep_ok)])


static func _water_bed(res: Dictionary, cell: Image) -> void:
	var levels: Image = MapData.block_level()
	var cd: PackedByteArray = cell.get_data()
	var lv: PackedByteArray = levels.get_data() if levels != null else PackedByteArray()
	var zero: int = 0
	var water: int = 0
	if lv.size() == cd.size():
		for i: int in cd.size():
			if lv[i] == 0:
				zero += 1
				if cd[i] >= 128:
					water += 1
	var share: float = float(water) / float(maxi(zero, 1))
	var odd: int = cd.count(126) + cd.count(127)
	var tones: String = "%d %d %d" % [cd.count(128), cd.count(129), cd.count(130)]
	var tones_ok: bool = cd.count(128) > 1000 and cd.count(129) > 1000 and cd.count(130) > 1000
	var ok: bool = zero > 0 and share >= 0.999 and odd <= 30 and tones_ok
	var why: String = "%d of %d, empty+reserved %d, tones %s" % [water, zero, odd, tones]
	TestFixtures.check(res, "sea bed cells carry water indices", ok, why)


#CPU mirror of map_water.gdshader: image px = world xz + pad, cell = floor(px / 2), rect edge at 0 and the image size.
static func _water_uv(res: Dictionary, cd: PackedByteArray) -> void:
	var pad: Vector2 = Vector2(MapConst.PAD_L, MapConst.PAD_T)
	var size: Vector2 = Vector2(MapConst.IMG_W, MapConst.IMG_H)
	var cells: Array[Vector2i] = []
	var outside: Array[String] = []
	var wet: int = 0
	for p: Vector2 in WATER_POINTS:
		var v: Vector2 = p + pad
		if v.x < 0.0 or v.y < 0.0 or v.x >= size.x or v.y >= size.y:
			outside.append(str(p))
			continue
		var c: Vector2i = Vector2i(floori(v.x / MapConst.BLOCK_PX), floori(v.y / MapConst.BLOCK_PX))
		cells.append(c)
		if cd[c.y * MapConst.BLOCKS_X + c.x] >= 128:
			wet += 1
	var want_out: Array[String] = [str(WATER_POINTS[3]), str(WATER_POINTS[4]), str(WATER_POINTS[5])]
	var ok: bool = cells == WATER_CELLS and outside == want_out and wet >= 1
	var why: String = "%s outside %s wet %d" % [str(cells), str(outside), wet]
	TestFixtures.check(res, "water uv math maps world points to cells", ok, why)


#Cells straight out from one seed read their distance up to SHORE_DIST_MAX and open sea past it.
static func _shore_strip(res: Dictionary) -> void:
	var seeds: PackedByteArray = PackedByteArray()
	seeds.resize(SHORE_STRIP.x * SHORE_STRIP.y)
	seeds[SHORE_SEED.y * SHORE_STRIP.x + SHORE_SEED.x] = 1
	var d: PackedByteArray = BakeShoreDist.build(seeds, SHORE_STRIP.x, SHORE_STRIP.y)
	var row: int = SHORE_SEED.y * SHORE_STRIP.x + SHORE_SEED.x
	var bad: Array[String] = []
	for k: int in BakeShoreDist.SHORE_DIST_MAX + 1:
		if d[row + k] != k:
			bad.append("%d reads %d" % [k, d[row + k]])
	var far: int = d[row + BakeShoreDist.SHORE_DIST_MAX + 2]
	TestFixtures.check(res, "shore distance counts cells out from a seed", bad.is_empty(), ", ".join(bad))
	TestFixtures.check(res, "shore distance past the reach reads open sea", far == BakeShoreDist.OPEN_SEA, "%d" % far)


#A water cell touching land reads 0 or 1 in the baked shore_dist; a water cell SHORE_DIST_MAX + 2 cells further out
#with no land within SHORE_DIST_MAX + 1 cells reads open sea.
static func _shore_baked(res: Dictionary, cd: PackedByteArray) -> void:
	var img: Image = ResourceLoader.load(SHORE_PATH) as Image if ResourceLoader.exists(SHORE_PATH) else null
	if img == null:
		print("SKIP shore distance bake | shore_dist.res not baked")
		return
	var sized: bool = img.get_width() == MapConst.BLOCKS_X and img.get_height() == MapConst.BLOCKS_Y
	TestFixtures.check(res, "shore_dist is one texel per map cell", sized, "%dx%d" % [img.get_width(), img.get_height()])
	if not sized:
		return
	var sd: PackedByteArray = img.get_data()
	var out: int = BakeShoreDist.SHORE_DIST_MAX + 2
	var coast: Vector2i = Vector2i(-1, -1)
	var sea: Vector2i = Vector2i(-1, -1)
	for y: int in range(SHORE_ROW_STEP, MapConst.BLOCKS_Y, SHORE_ROW_STEP):
		for x: int in range(1, MapConst.BLOCKS_X - out - 1):
			var c: Vector2i = Vector2i(x, y)
			var far: Vector2i = Vector2i(x + out, y)
			if (cd[y * MapConst.BLOCKS_X + x] >= 128 and cd[y * MapConst.BLOCKS_X + x - 1] < LAND_BELOW
					and not land_within(cd, far, out - 1)):
				coast = c
				sea = far
				break
		if coast.x >= 0:
			break
	var near_v: int = sd[coast.y * MapConst.BLOCKS_X + coast.x] if coast.x >= 0 else -1
	TestFixtures.check(res, "shore distance of a coast cell is 0 or 1", near_v == 0 or near_v == 1,
		"%s reads %d" % [coast, near_v])
	var far_v: int = sd[sea.y * MapConst.BLOCKS_X + sea.x] if sea.x >= 0 else -1
	TestFixtures.check(res, "shore distance %d cells out to sea reads open sea" % out, far_v == BakeShoreDist.OPEN_SEA,
		"%s reads %d" % [sea, far_v])


#True when a land cell lies within r cells (square reach) of c; read straight from the land data, off-map cells skipped.
static func land_within(cd: PackedByteArray, c: Vector2i, r: int) -> bool:
	for y: int in range(maxi(c.y - r, 0), mini(c.y + r, MapConst.BLOCKS_Y - 1) + 1):
		for x: int in range(maxi(c.x - r, 0), mini(c.x + r, MapConst.BLOCKS_X - 1) + 1):
			if cd[y * MapConst.BLOCKS_X + x] < LAND_BELOW:
				return true
	return false
