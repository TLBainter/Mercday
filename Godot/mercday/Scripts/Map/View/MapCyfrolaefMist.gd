class_name MapCyfrolaefMist extends Node3D

#Cyfrolaef mist and canopy inside the baked walled-area mask (MapCyfrolaefTable). Every weather tier draws the ray
#marched volume box with STEPS steps and LIGHT_TAPS sky taps; the lowest tier holds the noise still, the top tier adds
#cell noise billows. The volume and canopy draw in their own viewport of ROWS rows on MIST_LAYER, seen by a camera
#that follows the map camera, and the blit box lays it over the map; the map gate drives that viewport with its own. The
#dark canopy shows at every tier. The roaming cloud puffs (MapCyfrolaefPuffs) draw in the mist viewport too and run
#while it draws. Camera moves show the set while the framed ground meets the mask rect, easing the
#fade over FADE_S; the "cyf_mist" token is held while it shows on a visible, unlocked map at a flowing tier, since the
#mist flows with TIME.

const TOKEN: StringName = &"cyf_mist"
const VOLUME_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cyf_mist.gdshader")
const BLIT_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cyf_mist_blit.gdshader")
const CANOPY_SHADER: Shader = preload("res://Scripts/Map/Shaders/map_cyf_canopy.gdshader")
const STEPS: PackedInt32Array = [6, 8, 12, 13, 14]
const LIGHT_TAPS: PackedInt32Array = [0, 0, 2, 2, 2]
const CELLS: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 1.0]
#Colour lift per tier: the still lowest tier has no roaming puffs, so its mist runs brighter and glows more.
const LIFT: PackedFloat32Array = [1.0, 0.0, 0.0, 0.0, 0.0]
#Mist viewport rows per tier, capped at the map viewport rows; the top tier's billows and extra steps pay for its rows.
const ROWS: PackedInt32Array = [240, 280, 320, 296, 272]
#Render layer only the mist camera sees.
const MIST_LAYER: int = 20
const CANOPY_CELL: float = 40.0
#Volume box world y range, tall enough for the layer at the full view lift (cyf_view_lift).
const BOX_Y: Vector2 = Vector2(-200.0, 480.0)
#Cull margin covering the far drop and the larger lean of the box top or bottom about CURVE_REF_Y.
const CULL_MARGIN: float = maxf(maxf(BOX_Y.y - MapConst.CURVE_REF_Y, MapConst.CURVE_REF_Y - BOX_Y.x), 400.0)
#World units over the highest land where the volume's ground search starts.
const LAND_TOP_PAD: float = 2.0
#The framed rect grows by PROBE_GROW before the mask rect test.
const PROBE_GROW: float = 0.25
const FADE_S: float = 1.5
#Outward source flow and rise in px per s.
const FLOW_OUT: float = 6.0
const RISE: float = 0.6
const NOISE_PX: int = 64
const CELLS_PX: int = 32

static var _noise: NoiseTexture3D = null
static var _cells: NoiseTexture3D = null

var volume: MeshInstance3D = null
var canopy: MeshInstance3D = null
var blit: MeshInstance3D = null
var puffs: MapCyfrolaefPuffs = null
var tier: int = GameSettings.WEATHER_DEFAULT
var table: MapCyfrolaefTable = null
var _mats: Array[ShaderMaterial] = []
var _vol_mat: ShaderMaterial = null
var _canopy_mat: ShaderMaterial = null
var _blit_mat: ShaderMaterial = null
var _low: SubViewport = null
var _low_cam: Camera3D = null
var _follow: RemoteTransform3D = null
var _map_vp: SubViewport = null
var _drawing: bool = false
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _holding: bool = false
var _fade: float = 0.0
var _fade_to: float = 0.0
var _tween: Tween = null


func _init() -> void:
	name = "CyfrolaefMist"
	table = MapCyfrolaefTable.shared()
	var rect: Rect2 = MapCyfrolaefTable.bbox()
	var centre: Vector2 = MapSpace.img_to_map(rect.get_center()) * MapConst.WORLD_PER_PX
	_vol_mat = _material(VOLUME_SHADER, Material.RENDER_PRIORITY_MAX - 4)
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(rect.size.x, BOX_Y.y - BOX_Y.x, rect.size.y)
	var at: Vector3 = Vector3(centre.x, (BOX_Y.x + BOX_Y.y) * 0.5, centre.y)
	volume = _mesh("Volume", box, _vol_mat, at)
	_blit_mat = _material(BLIT_SHADER, Material.RENDER_PRIORITY_MAX - 4)
	blit = _mesh("Blit", box, _blit_mat, at)
	_canopy_mat = _material(CANOPY_SHADER, Material.RENDER_PRIORITY_MAX - 2)
	canopy = _mesh("Canopy", _plane(rect.size, CANOPY_CELL), _canopy_mat,
		Vector3(centre.x, table.num("Canopy Height"), centre.y))
	for mi: MeshInstance3D in [volume, canopy]:
		mi.layers = 1 << (MIST_LAYER - 1)
	puffs = MapCyfrolaefPuffs.new()
	puffs.mesh.layers = 1 << (MIST_LAYER - 1)
	_mats.append(puffs.material)
	add_child(puffs)
	_add_low()
	_write_look()


#The mist viewport: premultiplied linear colour over a clear target, no MSAA, drawn only on demand.
func _add_low() -> void:
	_low = SubViewport.new()
	_low.name = "MistView"
	_low.transparent_bg = true
	_low.use_hdr_2d = true
	_low.msaa_3d = Viewport.MSAA_DISABLED
	_low.positional_shadow_atlas_size = 0
	_low.gui_disable_input = true
	_low.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_low.size = Vector2i(2, 2)
	add_child(_low)
	_low_cam = Camera3D.new()
	_low_cam.name = "MistCamera"
	_low_cam.cull_mask = 1 << (MIST_LAYER - 1)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_low_cam.environment = env
	_low.add_child(_low_cam)
	_low_cam.current = true


func setup(view: Control, camera: MapCamera, gate: MapRenderGate = null) -> void:
	_view = view
	_camera = camera
	_gate = gate
	puffs.setup(camera)
	_map_vp = camera.get_viewport() as SubViewport
	_low.world_3d = camera.get_world_3d()
	_blit_mat.set_shader_parameter(&"mist_tex", _low.get_texture())
	camera.set_cull_mask_value(MIST_LAYER, false)
	_follow = RemoteTransform3D.new()
	_follow.name = "MistFollow"
	_follow.update_scale = false
	camera.add_child(_follow)
	_follow.remote_path = _follow.get_path_to(_low_cam)
	if _map_vp != null:
		_map_vp.size_changed.connect(_fit_low)
	camera.moved.connect(_on_moved)
	view.visibility_changed.connect(_on_shown)
	if view is MapView:
		(view as MapView).lock_changed.connect(_on_shown.unbind(1))
	GameSettings.map_weather_changed.connect(set_tier)
	_write_tier(GameSettings.map_weather)
	_on_moved()


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)
	_set_drawing(false)


#Sizes the mist viewport to the tier rows at the map aspect and matches the map camera lens.
func _fit_low() -> void:
	if _map_vp == null or _camera == null:
		return
	var full: Vector2i = _map_vp.size
	var rows: int = clampi(ROWS[tier], 1, maxi(full.y, 1))
	_low.size = Vector2i(maxi(roundi(float(full.x) * rows / maxi(full.y, 1)), 1), rows)
	_low_cam.fov = _camera.fov
	_low_cam.near = _camera.near
	_low_cam.far = _camera.far
	_low_cam.keep_aspect = _camera.keep_aspect


func _material(shader: Shader, priority: int) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	_mats.append(mat)
	return mat


func _mesh(node_name: String, m: Mesh, mat: ShaderMaterial, at: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = CULL_MARGIN
	mi.visible = false
	add_child(mi)
	return mi


static func _plane(size: Vector2, cell: float) -> PlaneMesh:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = maxi(1, roundi(size.x / cell) - 1)
	plane.subdivide_depth = maxi(1, roundi(size.y / cell) - 1)
	return plane


static func noise_textures() -> Array[NoiseTexture3D]:
	if _noise == null:
		_noise = _noise_texture(NOISE_PX, FastNoiseLite.TYPE_PERLIN, 4.0 / NOISE_PX, 4, 11)
		_cells = _noise_texture(CELLS_PX, FastNoiseLite.TYPE_CELLULAR, 3.0 / CELLS_PX, 1, 23)
	return [_noise, _cells]


static func _noise_texture(px: int, kind: FastNoiseLite.NoiseType, freq: float, octaves: int, seed: int) -> NoiseTexture3D:
	var n: FastNoiseLite = FastNoiseLite.new()
	n.noise_type = kind
	n.frequency = freq
	n.seed = seed
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = octaves
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var tex: NoiseTexture3D = NoiseTexture3D.new()
	tex.width = px
	tex.height = px
	tex.depth = px
	tex.seamless = true
	tex.normalize = true
	tex.noise = n
	return tex


#Writes the table look, the mask and the noise to every material.
func _write_look() -> void:
	var noise: Array[NoiseTexture3D] = noise_textures()
	var mask: ImageTexture = MapCyfrolaefTable.mask_texture()
	var level: Texture2D = MapData.block_level_texture()
	var nation: Texture2D = MapData.block_lift_texture()
	var ground: Texture2D = MapCyfrolaefTable.ground_texture()
	var spill: ImageTexture = MapCyfrolaefTable.spill_texture()
	var coast: Vector4 = Vector4(table.num("Coast Density"), table.num("Wall Climb"), table.num("Climb Density"),
		MapCyfrolaefTable.SEA_Y)
	var band: Vector4 = Vector4(table.num("Band Top"), table.num("Thin Height"), table.num("Pooling"),
		table.num("Density"))
	var border: Vector4 = Vector4(table.num("Base Density"), table.num("Border Pressure"), table.num("Border Width"),
		table.num("Noise Scale"))
	var rows: Array[PackedVector4Array] = table.source_uniforms()
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter(&"cyf_src_ab", rows[0])
		mat.set_shader_parameter(&"cyf_src_k", rows[1])
		mat.set_shader_parameter(&"cyf_src_n", rows[0].size())
		mat.set_shader_parameter(&"cyf_mask", mask)
		mat.set_shader_parameter(&"cyf_ground", ground)
		mat.set_shader_parameter(&"cyf_spill", spill)
		mat.set_shader_parameter(&"cyf_coast", coast)
		mat.set_shader_parameter(&"cyf_plume_h", table.num("Plume Height"))
		mat.set_shader_parameter(&"cyf_wall", Vector2(table.num("Wall Reach"), table.num("Wall Height")))
		mat.set_shader_parameter(&"cyf_noise", noise[0])
		mat.set_shader_parameter(&"cyf_cells", noise[1])
		mat.set_shader_parameter(&"cyf_tint", _rgb(table.color("Tint")))
		mat.set_shader_parameter(&"cyf_shadow", _rgb(table.color("Shadow Tint")))
		mat.set_shader_parameter(&"cyf_glow", _rgb(table.color("Glow")))
		mat.set_shader_parameter(&"cyf_band", band)
		mat.set_shader_parameter(&"cyf_border", border)
		mat.set_shader_parameter(&"cyf_flow", Vector4(table.num("Wind Drift"), FLOW_OUT, RISE, 0.0))
		mat.set_shader_parameter(&"fade", 0.0)
		if level != null and nation != null:
			mat.set_shader_parameter(&"ground_level", level)
			mat.set_shader_parameter(&"cyf_nation", nation)
			mat.set_shader_parameter(&"has_ground", true)
	_vol_mat.set_shader_parameter(&"ground_top", MapCyfrolaefTable.land_top() + LAND_TOP_PAD)
	_canopy_mat.set_shader_parameter(&"canopy_tint", _rgb(table.color("Canopy Tint")))
	_canopy_mat.set_shader_parameter(&"max_alpha", table.num("Canopy Alpha"))


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func set_tier(q: int) -> void:
	_write_tier(q)
	_on_moved()


func _write_tier(q: int) -> void:
	tier = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	_fit_low()
	_vol_mat.set_shader_parameter(&"steps", STEPS[tier])
	_vol_mat.set_shader_parameter(&"light_taps", LIGHT_TAPS[tier])
	_vol_mat.set_shader_parameter(&"colour_lift", LIFT[tier])
	var flow: Vector4 = Vector4(table.num("Wind Drift"), FLOW_OUT, RISE, CELLS[tier])
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter(&"cyf_flow", flow)
	_vol_mat.set_shader_parameter(&"flowing", tier >= GameSettings.MapQuality.LOW)
	_canopy_mat.set_shader_parameter(&"flowing", tier >= GameSettings.MapQuality.LOW)
	_blit_mat.set_shader_parameter(&"block_px", table.tier_num("Block Px", tier))
	_blit_mat.set_shader_parameter(&"alpha_steps", table.tier_num("Alpha Steps", tier))
	_blit_mat.set_shader_parameter(&"shade_steps", table.tier_num("Shade Steps", tier))
	puffs.set_tier(tier)
	if _gate != null:
		_gate.mark_dirty()
	_apply_visible()


static func steps_for(q: int) -> int:
	return STEPS[clampi(q, 0, STEPS.size() - 1)]


#Meshes drawn this frame: the volume and the canopy; the blit goes with them.
func visible_count() -> int:
	var n: int = 0
	for mi: MeshInstance3D in [volume, canopy]:
		n += 1 if mi.visible else 0
	return n


func is_holding() -> bool:
	return _holding


#Viewports the set draws in besides the map's own: the mist viewport while it draws.
func render_viewports() -> Array[SubViewport]:
	var out: Array[SubViewport] = []
	if _drawing:
		out.append(_low)
	return out


#Shows or hides the volume alone while the set shows; the canopy stays.
func set_volume_shown(on: bool) -> void:
	volume.visible = on
	blit.visible = on or canopy.visible
	_refresh_token()


func is_fading() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func fade() -> float:
	return _fade


func param(key: StringName) -> Variant:
	return _vol_mat.get_shader_parameter(key)


#True when the framed rect (image px), grown by PROBE_GROW, meets the mask rect of a baked mask.
static func frames_mist(rect: Rect2) -> bool:
	if not MapCyfrolaefTable.has_mask():
		return false
	var r: Rect2 = rect.grow_individual(rect.size.x * PROBE_GROW, rect.size.y * PROBE_GROW, rect.size.x * PROBE_GROW,
		rect.size.y * PROBE_GROW)
	return r.intersects(MapCyfrolaefTable.bbox())


#Shows the set where want holds and eases the fade toward it (a cut at the still lowest tier); the meshes hide once
#a fade out ends.
func show_mist(want: bool, instant: bool = false) -> void:
	var to: float = 1.0 if want else 0.0
	var settled: bool = is_equal_approx(_fade, to)
	if is_equal_approx(to, _fade_to) and not instant and (is_fading() or settled):
		return
	_fade_to = to
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if want:
		_apply_visible()
	if instant or settled or not is_inside_tree() or tier < GameSettings.MapQuality.LOW:
		_finish_fade(to)
		return
	_tween = create_tween()
	_tween.tween_method(_set_fade, _fade, to, FADE_S * absf(to - _fade)).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(_finish_fade.bind(to))
	_refresh_token()


func _set_fade(v: float) -> void:
	_fade = v
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter(&"fade", v)


func _finish_fade(to: float) -> void:
	_tween = null
	_set_fade(to)
	_apply_visible()
	_refresh_token()


#Mesh visibility from the tier while the set shows or fades; all hidden once faded out.
func _apply_visible() -> void:
	var on: bool = _fade_to > 0.0 or _fade > 0.0
	volume.visible = on and STEPS[tier] > 0
	canopy.visible = on
	blit.visible = on
	_refresh_token()


func _refresh_token() -> void:
	var want: bool = canopy.visible and tier >= GameSettings.MapQuality.LOW and MapWeather.view_shown(_view)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, want)
	_set_drawing(blit.visible and MapWeather.view_shown(_view))
	puffs.set_running(_drawing and tier >= GameSettings.MapQuality.LOW)


#The mist viewport follows the map gate while the blit shows on a shown map; with no gate it draws every frame.
func _set_drawing(on: bool) -> void:
	if on == _drawing or _low == null:
		return
	_drawing = on
	if _gate == null:
		_low.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	elif on:
		_gate.follow(_low)
	else:
		_gate.unfollow(_low)


func _on_moved() -> void:
	if _camera == null or _view == null or not _view.is_visible_in_tree():
		return
	var ground: float = _camera.ground_y(_camera.target())
	show_mist(frames_mist(MapAtmosphere.framed_ground(_camera, ground)))


func _on_shown() -> void:
	if MapWeather.view_shown(_view):
		_on_moved()
	_refresh_token()
