class_name MapWeatherPools extends Node3D

#Cloud quads, fog sheets, rain streaks, snow flakes, dust streaks and pollen motes as MultiMeshes allocated once at the
#ULTRA tier counts (rain at its closest zoom gain); tiers and kinds change only the visible counts. Positions wrap inside
#camera boxes in the shaders, so the CPU writes only box, size and fade parameters on camera moves. The full screen haze
#quad rides the camera; rain and snow draw after it so the haze never washes them out. The lightning flash quad rides
#the camera too and draws over everything. The heat shimmer quad rides the camera, draws ahead of every other
#transparent pass and shows only while its strength is above 0. Clouds float at a fixed height over CLOUD_BASE_Y and fog
#sheets over the land block under each sheet. A precipitation box resize moves the drops to the new layout over
#SWITCH_S; a resize during one waits for it to end. Rain, snow, dust and pollen draw their full count plus a fade band
#past the wanted count, so a change in amount fades drops in and out. Rain starts under RAIN_TOP_Y and samples the
#nation rain tint and glow fields where each drop falls.

const CLOUD_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cloud.gdshader")
const FOG_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_fog.gdshader")
const POST_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_post.gdshader")
const FLASH_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_flash.gdshader")
const SHIMMER_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_shimmer.gdshader")
const RAIN_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_rain.gdshader")
const SNOW_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_snow.gdshader")
const DUST_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_dust.gdshader")
const POLLEN_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_pollen.gdshader")
#Screen px of a rain streak (width, length at ZOOM_MIN and ZOOM_MAX) and a snow flake (edge at ZOOM_MIN and ZOOM_MAX).
const RAIN_W_PX: float = 2.0
const RAIN_LEN_PX: Vector2 = Vector2(12.0, 22.0)
#Least on-screen share of a rain streak's length seen end on, so close drops looking down stay short.
const RAIN_SEEN_FLOOR: float = 0.5
const SNOW_PX: Vector2 = Vector2(4.5, 6.5)
const RAIN_FALL_S: float = 0.7
const SNOW_FALL_S: float = 7.0
const RAIN_DRIFT: float = 60.0
const SNOW_DRIFT: float = 24.0
const SNOW_FLUTTER: float = 8.0
#Dust streaks (width, length) in screen px, their low skim height, seconds per pass and wind speed.
const DUST_PX: Vector2 = Vector2(5.0, 46.0)
const DUST_FALL_H: float = 40.0
const DUST_FALL_S: float = 2.6
const DUST_DRIFT: float = 260.0
#Pollen motes: edge in screen px, the low layer they sink through, seconds per sink, wind speed and sway.
const POLLEN_PX: float = 15.0
const POLLEN_FALL_H: float = 26.0
const POLLEN_FALL_S: float = 10.0
const POLLEN_DRIFT: float = 34.0
const POLLEN_FLUTTER: float = 5.0
const SEED: int = 7151
const CLOUD_BASE_Y: float = 96.0
#World y the rain columns stay under: the storm mass underside (map_weather_mass mass_h less half MASS_LIFT) less a margin.
const RAIN_TOP_Y: float = 120.0
const SWITCH_S: float = 2.0
#Share of the wanted count, at least FADE_BAND_MIN, over which the drops past it fade out.
const FADE_BAND: float = 0.05
const FADE_BAND_MIN: float = 8.0
const HUGE_AABB: AABB = AABB(Vector3(-50000.0, -5000.0, -50000.0), Vector3(100000.0, 10000.0, 100000.0))

var clouds: MultiMeshInstance3D = null
var fog: MultiMeshInstance3D = null
var rain: MultiMeshInstance3D = null
var snow: MultiMeshInstance3D = null
var dust: MultiMeshInstance3D = null
var pollen: MultiMeshInstance3D = null
var post: MeshInstance3D = null
var flash: MeshInstance3D = null
var shimmer: MeshInstance3D = null
var _rain_mat: ShaderMaterial = null
var _snow_mat: ShaderMaterial = null
var _dust_mat: ShaderMaterial = null
var _pollen_mat: ShaderMaterial = null
var _cloud_mat: ShaderMaterial = null
var _fog_mat: ShaderMaterial = null
var _post_mat: ShaderMaterial = null
var _flash_mat: ShaderMaterial = null
var _shimmer_mat: ShaderMaterial = null
var _switch: Tween = null
#Box edge waiting for the running switch to end, 0 when none.
var _next_edge: float = 0.0


func _init() -> void:
	name = "WeatherPools"
	_cloud_mat = _material(CLOUD_SHADER, MapConst.CLOUD_SIZE, MapConst.CLOUD_HEIGHT)
	_fog_mat = _material(FOG_SHADER, MapConst.FOG_SHEET_SIZE, MapConst.FOG_SHEET_HEIGHT)
	clouds = _pool("Clouds", _cloud_mat, MapConst.CLOUD_COUNT[MapConst.CLOUD_COUNT.size() - 1], SEED)
	fog = _pool("FogSheets", _fog_mat, MapConst.FOG_SHEET_COUNT[MapConst.FOG_SHEET_COUNT.size() - 1], SEED + 1)
	_rain_mat = _precip_material(RAIN_SHADER, RAIN_FALL_S, RAIN_DRIFT, 0.0, 0)
	_snow_mat = _precip_material(SNOW_SHADER, SNOW_FALL_S, SNOW_DRIFT, SNOW_FLUTTER, 1)
	var looks: MapNationLookTable = MapNationLookTable.shared()
	_rain_mat.set_shader_parameter(&"nation_rain", looks.rain_field())
	_rain_mat.set_shader_parameter(&"nation_glow", looks.glow_field())
	_rain_mat.set_shader_parameter(&"cloud_base", RAIN_TOP_Y)
	_rain_mat.set_shader_parameter(&"seen_floor", RAIN_SEEN_FLOOR)
	rain = _pool("Rain", _rain_mat, rain_pool(), SEED + 2, PlaneMesh.FACE_Z)
	snow = _pool("Snow", _snow_mat, MapConst.SNOW_COUNT[MapConst.SNOW_COUNT.size() - 1], SEED + 3, PlaneMesh.FACE_Z)
	_dust_mat = _precip_material(DUST_SHADER, DUST_FALL_S, DUST_DRIFT, 0.0, 2)
	_dust_mat.set_shader_parameter(&"fall_h", DUST_FALL_H)
	var level: Texture2D = MapData.block_level_texture()
	if level != null:
		_fog_mat.set_shader_parameter(&"ground_level", level)
		_fog_mat.set_shader_parameter(&"has_ground", true)
	_fog_mat.set_shader_parameter(&"follow_ground", true)
	_cloud_mat.set_shader_parameter(&"base_y", CLOUD_BASE_Y)
	dust = _pool("Dust", _dust_mat, MapConst.DUST_COUNT[MapConst.DUST_COUNT.size() - 1], SEED + 4, PlaneMesh.FACE_Z)
	_pollen_mat = _precip_material(POLLEN_SHADER, POLLEN_FALL_S, POLLEN_DRIFT, POLLEN_FLUTTER, 3)
	_pollen_mat.set_shader_parameter(&"fall_h", POLLEN_FALL_H)
	pollen = _pool("Pollen", _pollen_mat, MapConst.POLLEN_COUNT[MapConst.POLLEN_COUNT.size() - 1], SEED + 5,
		PlaneMesh.FACE_Z)
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SHADER
	_post_mat.render_priority = Material.RENDER_PRIORITY_MAX - 1
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	post = _screen_quad("WeatherPost", quad, _post_mat)
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = FLASH_SHADER
	_flash_mat.render_priority = Material.RENDER_PRIORITY_MAX
	flash = _screen_quad("WeatherFlash", quad, _flash_mat)
	_shimmer_mat = ShaderMaterial.new()
	_shimmer_mat.shader = SHIMMER_SHADER
	_shimmer_mat.render_priority = Material.RENDER_PRIORITY_MIN
	shimmer = _screen_quad("HeatShimmer", quad, _shimmer_mat)


#The haze, flash and shimmer quads go under the camera so they stay in the frustum.
func attach_post(camera: Camera3D) -> void:
	for q: MeshInstance3D in [post, flash, shimmer]:
		if q.get_parent() != null:
			q.get_parent().remove_child(q)
		camera.add_child(q)


func _exit_tree() -> void:
	for q: Variant in [post, flash, shimmer]:
		if q == null or not is_instance_valid(q):
			continue
		if q.get_parent() == null:
			q.free()
		else:
			q.queue_free()


static func _screen_quad(node_name: String, quad: QuadMesh, mat: ShaderMaterial) -> MeshInstance3D:
	var q: MeshInstance3D = MeshInstance3D.new()
	q.name = node_name
	q.mesh = quad
	q.material_override = mat
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0.0, 0.0, -2.0)
	q.visible = false
	return q


func set_counts(n_clouds: int, n_fog: int) -> void:
	clouds.multimesh.visible_instance_count = clampi(n_clouds, 0, clouds.multimesh.instance_count)
	fog.multimesh.visible_instance_count = clampi(n_fog, 0, fog.multimesh.instance_count)
	clouds.visible = clouds.multimesh.visible_instance_count > 0
	fog.visible = fog.multimesh.visible_instance_count > 0


#Rain instances: the ULTRA tier count at the closest zoom gain plus its fade band.
static func rain_pool() -> int:
	return ceili(MapConst.RAIN_COUNT[MapConst.RAIN_COUNT.size() - 1] * MapConst.RAIN_ZOOM_GAIN * (1.0 + FADE_BAND))


func set_precip_counts(n_rain: int, n_snow: int, n_dust: int = 0, n_pollen: int = 0) -> void:
	for pair: Array in [[rain, n_rain, _rain_mat], [snow, n_snow, _snow_mat], [dust, n_dust, _dust_mat],
			[pollen, n_pollen, _pollen_mat]]:
		var inst: MultiMeshInstance3D = pair[0]
		var n: int = int(pair[1])
		var band: float = maxf(n * FADE_BAND, FADE_BAND_MIN)
		_param(pair[2], &"shown_n", float(n))
		_param(pair[2], &"fade_band", band)
		var drawn: int = ceili(n + band) if n > 0 else 0
		inst.multimesh.visible_instance_count = clampi(drawn, 0, inst.multimesh.instance_count)
		inst.visible = inst.multimesh.visible_instance_count > 0


#Wanted count of a precipitation pool: rain, snow, dust or pollen.
func shown_count(pool: StringName) -> int:
	return int(param(pool, &"shown_n")) if (pool_node(pool) as MultiMeshInstance3D).visible else 0


func pool_node(pool: StringName) -> Node3D:
	return {&"clouds": clouds, &"fog": fog, &"rain": rain, &"snow": snow, &"dust": dust,
		&"pollen": pollen}.get(pool)


#Frame peak rain, snow, dust and pollen of the weather field; each drop keeps its share of the peak where it falls.
func set_field_peak(peak: Vector3, pollen_peak: float = 0.0) -> void:
	_param(_rain_mat, &"field_peak", peak.x)
	_param(_snow_mat, &"field_peak", peak.y)
	_param(_dust_mat, &"field_peak", peak.z)
	_param(_pollen_mat, &"field_peak", pollen_peak)


#origin_img and edge in image px; zoom_t 0 at ZOOM_MIN, 1 at ZOOM_MAX; fall_h keeps the falling column under the
#camera. The shaders turn the screen px sizes into world units per instance depth, so far drops keep their size.
func set_precip_box(origin_img: Vector2, edge: float, ground_y: float, zoom_t: float,
		fall_h: float = MapConst.PRECIP_FALL_H) -> void:
	var centre: Vector2 = origin_img + Vector2(edge, edge) * 0.5
	var size: float = float(_rain_mat.get_shader_parameter(&"box_size"))
	if not is_equal_approx(edge, size):
		if is_switching() or not is_inside_tree():
			_next_edge = edge
			if not is_inside_tree():
				_end_switch()
		else:
			_start_switch(size, edge)
	size = float(_rain_mat.get_shader_parameter(&"box_size"))
	var from: Vector4 = _rain_mat.get_shader_parameter(&"box_from")
	for m: ShaderMaterial in [_rain_mat, _snow_mat, _dust_mat, _pollen_mat]:
		_param(m, &"box_origin", centre - Vector2(size, size) * 0.5)
		_param(m, &"box_from", Vector4(centre.x - from.z * 0.5, centre.y - from.z * 0.5, from.z, 0.0))
		_param(m, &"base_y", ground_y)
	_param(_rain_mat, &"fall_h", fall_h)
	_param(_snow_mat, &"fall_h", fall_h)
	_param(_dust_mat, &"quad_px", DUST_PX * lerpf(1.0, 1.4, zoom_t))
	_param(_pollen_mat, &"quad_px", Vector2.ONE * POLLEN_PX * lerpf(1.0, 1.3, zoom_t))
	_param(_rain_mat, &"quad_px", Vector2(RAIN_W_PX, lerpf(RAIN_LEN_PX.x, RAIN_LEN_PX.y, zoom_t)))
	_param(_snow_mat, &"quad_px", Vector2.ONE * lerpf(SNOW_PX.x, SNOW_PX.y, zoom_t))


func set_cloud_tint(v: Vector3) -> void:
	_param(_cloud_mat, &"cloud_tint", v)


func set_dust(tint: Vector3, amount: float) -> void:
	_param(_dust_mat, &"dust_tint", tint)
	_param(_dust_mat, &"amount", amount)


func set_pollen(amount: float) -> void:
	_param(_pollen_mat, &"amount", amount)


func is_switching() -> bool:
	return _switch != null and _switch.is_valid() and _switch.is_running()


func _start_switch(from_edge: float, to_edge: float) -> void:
	for m: ShaderMaterial in [_rain_mat, _snow_mat, _dust_mat, _pollen_mat]:
		m.set_shader_parameter(&"box_from", Vector4(0.0, 0.0, from_edge, 0.0))
		m.set_shader_parameter(&"box_size", to_edge)
	_set_blend(0.0)
	_switch = create_tween()
	_switch.tween_method(_set_blend, 0.0, 1.0, SWITCH_S)
	_switch.tween_callback(_end_switch)


func _set_blend(v: float) -> void:
	for m: ShaderMaterial in [_rain_mat, _snow_mat, _dust_mat, _pollen_mat]:
		m.set_shader_parameter(&"blend", v)


#Ends the layout move; a queued edge starts the next one, or lands at once outside the tree.
func _end_switch() -> void:
	_switch = null
	_set_blend(1.0)
	var size: float = float(_rain_mat.get_shader_parameter(&"box_size"))
	for m: ShaderMaterial in [_rain_mat, _snow_mat, _dust_mat, _pollen_mat]:
		m.set_shader_parameter(&"box_from", Vector4(0.0, 0.0, size, 0.0))
	var edge: float = _next_edge
	_next_edge = 0.0
	if edge <= 0.0 or is_equal_approx(edge, size):
		return
	if is_inside_tree():
		_start_switch(size, edge)
	else:
		for m: ShaderMaterial in [_rain_mat, _snow_mat, _dust_mat, _pollen_mat]:
			m.set_shader_parameter(&"box_size", edge)
			m.set_shader_parameter(&"box_from", Vector4(0.0, 0.0, edge, 0.0))


#Ends a running layout move on the newest box.
func settle_box() -> void:
	if _switch != null and _switch.is_valid():
		_switch.kill()
	_end_switch()


#Box origin of the clouds and fog sheets; ground_y is the land under the camera target, which the fog sheets fall
#back to without the level texture.
func set_box(origin_img: Vector2, ground_y: float) -> void:
	_param(_cloud_mat, &"box_origin", origin_img)
	_param(_fog_mat, &"box_origin", origin_img)
	_param(_fog_mat, &"base_y", ground_y)


func set_zoom_alpha(cloud_a: float, fog_a: float) -> void:
	_param(_cloud_mat, &"zoom_alpha", cloud_a)
	_param(_fog_mat, &"zoom_alpha", fog_a)


func set_flash_lit(v: float) -> void:
	_param(_cloud_mat, &"flash_lit", v)


func set_post(on: bool, vignette: float) -> void:
	post.visible = on
	_param(_post_mat, &"vignette", vignette)


#Heat ripple strength 0..1; 0 hides the quad, so no screen copy runs.
func set_shimmer(strength: float) -> void:
	_param(_shimmer_mat, &"strength", strength)
	shimmer.visible = strength > 0.0


func param(pool: StringName, key: StringName) -> Variant:
	var m: ShaderMaterial = {&"clouds": _cloud_mat, &"fog": _fog_mat, &"post": _post_mat, &"flash": _flash_mat,
		&"rain": _rain_mat, &"snow": _snow_mat, &"dust": _dust_mat, &"pollen": _pollen_mat,
		&"shimmer": _shimmer_mat}.get(pool)
	return null if m == null else m.get_shader_parameter(key)


static func _param(m: ShaderMaterial, key: StringName, v: Variant) -> void:
	if m.get_shader_parameter(key) != v:
		m.set_shader_parameter(key, v)


static func _material(shader: Shader, size: float, lift: float) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter(&"box_size", MapConst.WEATHER_BOX_PX)
	m.set_shader_parameter(&"quad_size", size)
	m.set_shader_parameter(&"lift", lift)
	m.set_shader_parameter(&"drift", MapConst.WEATHER_DRIFT)
	return m


static func _precip_material(shader: Shader, fall_s: float, drift: float, flutter: float,
		field_key: int) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter(&"fall_h", MapConst.PRECIP_FALL_H)
	m.set_shader_parameter(&"fall_s", fall_s)
	m.set_shader_parameter(&"drift", drift)
	m.set_shader_parameter(&"flutter", flutter)
	m.set_shader_parameter(&"box_size", MapConst.WEATHER_BOX_PX)
	m.set_shader_parameter(&"box_from", Vector4(0.0, 0.0, MapConst.WEATHER_BOX_PX, 0.0))
	m.set_shader_parameter(&"blend", 1.0)
	m.set_shader_parameter(&"shown_n", 0.0)
	m.set_shader_parameter(&"fade_band", FADE_BAND_MIN)
	m.set_shader_parameter(&"field_key", field_key)
	m.set_shader_parameter(&"field_peak", 0.0)
	m.render_priority = Material.RENDER_PRIORITY_MAX
	var level: Texture2D = MapData.block_level_texture()
	if level != null:
		m.set_shader_parameter(&"ground_level", level)
		m.set_shader_parameter(&"has_ground", true)
	return m


func _pool(node_name: String, mat: ShaderMaterial, count: int, rng_seed: int,
		facing: PlaneMesh.Orientation = PlaneMesh.FACE_Y) -> MultiMeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = facing
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	mm.visible_instance_count = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i: int in count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf_range(0.6, 1.4), rng.randf()))
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.custom_aabb = HUGE_AABB
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visible = false
	add_child(inst)
	return inst
