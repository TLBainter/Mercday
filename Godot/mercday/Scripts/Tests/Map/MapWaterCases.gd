class_name MapWaterCases extends RefCounted
#Water clock, the sea look shader terms (flecks, tide and sea cell constants), water cover share and the view's water
#tokens (MINIMAL loops on the anim clock, LOW and up hold the gate and run the water clock, ULTRA shows the fine mesh); run
#inside --map-world-tests.

const SEA_REGION: String = "halen_ocean"
const SEA_HALF: Vector2 = Vector2(192.0, 128.0)
const LAND_REGION: String = "suorran_plains"
const LAND_HALF: float = 96.0
const COAST_HALF: Vector2 = Vector2(256.0, 64.0)
const TIME_CALLS: int = 1000
const UPDATE_US_MAX: float = 2000.0


static func run(res: Dictionary, host: Node) -> void:
	MapWaterClockCases.run(res, host)
	_case_sea_look(res)
	if not MapTestFixtures.require_baked(res, "cell_color.res"):
		return
	_case_cover(res)
	await _case_tokens(res, host)


#The shader draws sun flecks as its only sun highlight and never reads TIME; fleck, tide and sea cell constants sit in
#their working ranges, the tide reach within the baked shore distance.
static func _case_sea_look(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string(MapWaterClockCases.SHADER)
	TestFixtures.check(res, "map_water.gdshader draws flecks, holds no glitter or spec terms and never reads TIME",
		not src.is_empty() and not src.to_lower().contains("glitter") and src.contains("float water_fleck(")
		and not src.contains("WATER_SPEC_") and not src.contains("TIME"), "")
	var k: Dictionary = {}
	for name: String in ["WATER_FLECK_SPEC_LO", "WATER_FLECK_SPEC_HI", "WATER_FLECK_CUT", "WATER_FLECK_GAIN",
			"WATER_TIDE_AMP", "WATER_TIDE_REACH", "SHORE_DIST_MAX", "WATER_GRID", "WATER_POSTER"]:
		k[name] = MapWaterClockCases.shader_const(src, name)
	var ok: bool = float(k.WATER_FLECK_SPEC_LO) < float(k.WATER_FLECK_SPEC_HI)
	ok = ok and float(k.WATER_FLECK_CUT) > 0.0 and float(k.WATER_FLECK_CUT) < 1.0 and float(k.WATER_FLECK_GAIN) > 0.0
	ok = ok and float(k.WATER_TIDE_AMP) > 0.0 and float(k.WATER_TIDE_REACH) > 0.0
	ok = ok and float(k.WATER_TIDE_REACH) <= float(k.SHORE_DIST_MAX)
	ok = ok and float(k.WATER_GRID) >= 1.0 and float(k.WATER_POSTER) >= 1.0 and MapConst.WATER_TIDE_S > 0.0
	TestFixtures.check(res, "fleck, tide and sea cell constants are ordered and the tide reach stays within SHORE_DIST_MAX",
		ok, "%s tide %.1f s" % [k, MapConst.WATER_TIDE_S])


static func _case_cover(res: Dictionary) -> void:
	var sea_rect: Rect2 = Rect2(region_px(SEA_REGION) - SEA_HALF, SEA_HALF * 2.0)
	var land: Vector2 = region_px(LAND_REGION)
	var land_rect: Rect2 = Rect2(land - Vector2(LAND_HALF, LAND_HALF), Vector2(LAND_HALF, LAND_HALF) * 2.0)
	var sea: float = MapWaterCover.fraction(sea_rect)
	var dry: float = MapWaterCover.fraction(land_rect)
	TestFixtures.check(res, "water cover over open sea is above 0.95", sea > 0.95, "%.3f" % sea)
	TestFixtures.check(res, "water cover over the Suorran Plains is below 0.1", land.x >= 0.0 and dry < 0.1,
		"%s cover %.3f" % [land, dry])
	var coast: Vector2 = _coast_px()
	var coast_cover: float = MapWaterCover.fraction(Rect2(coast - COAST_HALF, COAST_HALF * 2.0))
	TestFixtures.check(res, "water cover across a coast is between 0.05 and 0.95",
		coast.x >= 0.0 and coast_cover > 0.05 and coast_cover < 0.95, "%s cover %.3f" % [coast, coast_cover])
	var cover: MapWaterCover = MapWaterCover.new()
	var first: bool = cover.update(sea_rect)
	var nudge: bool = cover.update(Rect2(sea_rect.position + Vector2(1.0, 0.0), sea_rect.size))
	var calm: bool = cover.update(Rect2(sea_rect.position + Vector2(64.0, 32.0), sea_rect.size))
	var to_land: bool = cover.update(land_rect)
	var wrote: Variant = MapUniforms.last(&"map_water_cover")
	var ok: bool = (first and not nudge and not calm and to_land and cover.writes() == 2
		and wrote is float and is_equal_approx(float(wrote), cover.last()))
	TestFixtures.check(res, "water cover writes on the first rect and on a 1/32 move only", ok,
		"first %s nudge %s calm %s land %s writes %d last %s" % [first, nudge, calm, to_land, cover.writes(), wrote])
	var t0: int = Time.get_ticks_usec()
	var probe: MapWaterCover = MapWaterCover.new()
	for i: int in TIME_CALLS:
		probe.update(Rect2(Vector2(float(i % 64) * 64.0, 8.0), sea_rect.size))
	var per_us: float = float(Time.get_ticks_usec() - t0) / float(TIME_CALLS)
	TestFixtures.check(res, "one water cover update stays under 2000 us", per_us < UPDATE_US_MAX, "%.2f us" % per_us)
	MapUniforms.set_water_cover(0.0)


static func _case_tokens(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var anim: MapAnimClock = null
	for n: Node in view.get_children():
		if n is MapAnimClock:
			anim = n as MapAnimClock
	var gate: MapRenderGate = view.gate()
	var clock: MapWaterClock = view.water_clock()
	var fine_path: NodePath = NodePath("Container/Viewport/World/" + String(MapView.WATER_FINE))
	var fine: MeshInstance3D = view.get_node_or_null(fine_path) as MeshInstance3D
	if anim == null or gate == null or clock == null or fine == null:
		TestFixtures.check(res, "the view holds an anim clock, a gate, a water clock and the fine mesh", false,
			"%s %s %s %s" % [anim, gate, clock, fine])
		MapTestFixtures.drop(view)
		return
	var state: Callable = func() -> Array:
		return [anim.holds(MapView.WATER_TOKEN), gate.is_held(MapView.WATER_TOKEN), clock.is_running(), fine.visible]
	view.apply_water_quality(GameSettings.MapQuality.MINIMAL)
	var low: Array = state.call()
	var low_q: Variant = MapUniforms.last(&"map_water_quality")
	view.apply_water_quality(GameSettings.MapQuality.LOW)
	var mid: Array = state.call()
	var mid_q: Variant = MapUniforms.last(&"map_water_quality")
	view.hide()
	var hid: Array = state.call()
	view.show()
	var back: Array = state.call()
	view.apply_water_quality(GameSettings.MapQuality.ULTRA)
	var top: Array = state.call()
	view.apply_water_quality(GameSettings.MapQuality.MINIMAL)
	var dropped: Array = state.call()
	var clip: ArrayMesh = fine.mesh as ArrayMesh
	var verts: int = clip.surface_get_array_len(0) if clip != null and clip.get_surface_count() > 0 else 0
	var swell: Variant = fine.get_instance_shader_parameter(&"water_fine")
	var snap: float = MapWaterMesh.snap_px()
	var snapped: bool = (is_equal_approx(fposmod(fine.position.x, snap), 0.0)
		and is_equal_approx(fposmod(fine.position.z, snap), 0.0))
	var at_y: bool = is_equal_approx(fine.position.y, MapWorldBind.water_position().y)
	MapTestFixtures.rows(res, [
		["water anim, gate, clock and fine mesh at MINIMAL", low, [true, false, false, false]],
		["water anim, gate, clock and fine mesh at LOW", mid, [true, true, true, false]],
		["water tokens and clock when hidden", hid, [false, false, false, false]],
		["water tokens and clock when shown again", back, [true, true, true, false]],
		["fine mesh shows at ULTRA only", top, [true, true, true, true]],
		["water gate token and clock released on the drop to MINIMAL", dropped, [true, false, false, false]],
		["apply_water_quality writes map_water_quality MINIMAL then LOW", [low_q, mid_q],
			[GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.LOW]],
		["fine mesh is the clipmap with the swell flag set, snapped at the water height",
			[verts, swell, fine.cast_shadow, snapped, at_y],
			[MapWaterMesh.vertex_total(), 1.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, true, true]],
	])
	TestFixtures.check(res, "clipmap vertex total stays under 135000", verts > 0 and verts < 135000,
		"%d vertices" % verts)
	var flat_bands: int = _flat_morph_bands(clip) if verts > 0 else -1
	TestFixtures.check(res, "every clipmap vertex keeps a morph band wider than 0 as stored in the mesh",
		flat_bands == 0, "%d vertices with morph end <= start" % flat_bands)
	view.apply_water_quality(GameSettings.map_water_quality)
	MapTestFixtures.drop(view)
	MapUniforms.set_water_quality(GameSettings.map_water_quality)


#Vertices whose stored UV2.x (morph end) is not above UV.y (morph start); the shader divides by their difference.
static func _flat_morph_bands(clip: ArrayMesh) -> int:
	var arrays: Array = clip.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if uv.size() != uv2.size() or uv.is_empty():
		return -1
	var flat: int = 0
	for i: int in uv.size():
		if uv2[i].x <= uv[i].y:
			flat += 1
	return flat


#Image px of a baked region's anchor; (-1, -1) when it is missing.
static func region_px(key: String) -> Vector2:
	var regions: Variant = MapTestFixtures.baked_json("regions").get("regions", [])
	for r: Variant in (regions if regions is Array else []):
		if r is Dictionary and str((r as Dictionary).get("key", "")) == key:
			return Vector2(float(r["x"]), float(r["z"]))
	return Vector2(-1.0, -1.0)


#Image px of the first water cell touching land on the centre row; (-1, -1) when none.
static func _coast_px() -> Vector2:
	var cd: PackedByteArray = MapData.cell_color().get_data()
	var row: int = MapConst.BLOCKS_Y >> 1
	for x: int in range(1, MapConst.BLOCKS_X):
		var i: int = row * MapConst.BLOCKS_X + x
		if cd[i - 1] >= MapWaterCover.WATER_INDEX_MIN and cd[i] < MapWaterCover.WATER_INDEX_MIN:
			return Vector2(float(x * MapConst.BLOCK_PX), float(row * MapConst.BLOCK_PX))
	return Vector2(-1.0, -1.0)
