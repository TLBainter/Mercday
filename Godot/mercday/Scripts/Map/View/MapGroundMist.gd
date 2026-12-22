class_name MapGroundMist extends Node3D

#Ground mist: one full screen quad under the camera running map_ground_mist, which marches each pixel's ray through the
#mist layer over the ground the depth buffer shows. Sources are the MapMistAreas ellipses, uploaded once at setup, and
#the Mist draw atmosphere patches nearest the framed ground, uploaded after them on each camera move and clock tick,
#each with its rule's Mist look (tint, glow, density, height, flow, edge, billow scale, wind streak, rise, sparkle,
#crisp top, ground hug, opacity and fill). Per weather tier the pass takes STEPS ray steps and scales density and
#height; tier and show changes ease the fade uniform over FADE_S. Camera moves write the zoom alpha and the plane for
#sky rays, and hide the quad once the framed ground holds no source and the fade is out. Above the lowest tier the
#mist flows with TIME, so the "mist" token is held while the quad shows on a visible, unlocked map; at the lowest tier
#only the areas with Mist Tier 0 show, held still, and no token is held.

const TOKEN: StringName = &"mist"
const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_ground_mist.gdshader")
const STEPS: PackedInt32Array = [2, 3, 5, 6, 7]
const AMOUNT: PackedFloat32Array = [1.2, 0.75, 0.9, 0.95, 1.0]
const THICK: PackedFloat32Array = [0.9, 0.75, 0.9, 0.95, 1.0]
const WISPS: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 1.0]
const ZOOM_FLOOR: float = 0.55
const FADE_S: float = 1.5
#The framed rect grows by PROBE_GROW before the area test.
const PROBE_GROW: float = 0.25
#Shader source slots: the fixed mist areas first, then the nearest Mist draw atmosphere patches.
const SLOTS: int = 20
const PATCH_SLOTS: int = SLOTS - MapMistAreaTable.MAX
const PATCH_TIER: int = 1
#Lowest tier at which rising curls and sparkle glints draw.
const RISE_TIER: int = GameSettings.MapQuality.AVERAGE
const SPARKLE_TIER: int = GameSettings.MapQuality.LOW
#Style, body and veil of a fixed area: scale, streak, rise, sparkle; density, hug, crisp, unused; opacity, fill, unused.
const AREA_STYLE: Vector4 = Vector4(1.0, 0.0, 0.0, 0.0)
const AREA_BODY: Vector4 = Vector4(1.0, 0.0, 0.0, 0.0)
const AREA_VEIL: Vector4 = Vector4(0.88, 0.0, 0.0, 0.0)
const ARRAYS: PackedStringArray = ["area_shape", "area_tint", "area_glow", "area_form", "area_style", "area_body",
	"area_veil"]

var mesh: MeshInstance3D = null
var tier: int = GameSettings.WEATHER_DEFAULT
var _mat: ShaderMaterial = null
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _holding: bool = false
var _framed: bool = false
var _fade_to: float = 0.0
var _tween: Tween = null
var _areas: MapMistAreaTable = null
#ARRAYS of the fixed areas and of the patches.
var _fixed: Array = _arrays()
var _patch: Array = _arrays()
var _patch_box: Rect2 = Rect2()
var _clock: ClockRunner = null


func _init() -> void:
	name = "GroundMist"
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = Material.RENDER_PRIORITY_MAX - 3
	_mat.set_shader_parameter(&"zoom_alpha", 1.0)
	_mat.set_shader_parameter(&"fade", 0.0)
	_mat.set_shader_parameter(&"base_y", 0.0)
	var level: Texture2D = MapData.block_level_texture()
	if level != null:
		_mat.set_shader_parameter(&"ground_level", level)
		_mat.set_shader_parameter(&"has_ground", true)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	mesh = MeshInstance3D.new()
	mesh.name = "Veil"
	mesh.mesh = quad
	mesh.material_override = _mat
	mesh.extra_cull_margin = 16384.0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = Vector3(0.0, 0.0, -2.0)
	mesh.visible = false
	set_sources(MapMistAreaTable.shared())


func setup(view: Control, camera: MapCamera, gate: MapRenderGate = null) -> void:
	_view = view
	_camera = camera
	_gate = gate
	camera.add_child(mesh)
	camera.moved.connect(_on_moved)
	view.visibility_changed.connect(_on_shown)
	if view is MapView:
		(view as MapView).lock_changed.connect(_on_shown.unbind(1))
	GameSettings.map_weather_changed.connect(set_tier)
	_write_tier(GameSettings.map_weather)
	_bind_clock()
	_on_moved()


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
	_clock = null
	if mesh != null and is_instance_valid(mesh) and mesh.get_parent() != null:
		mesh.queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and mesh != null and is_instance_valid(mesh) and mesh.get_parent() == null:
		mesh.free()


#Uploads the area arrays.
func set_sources(areas: MapMistAreaTable) -> void:
	_areas = areas
	var shape: PackedVector4Array = PackedVector4Array()
	var tint: PackedVector4Array = PackedVector4Array()
	var glow: PackedVector4Array = PackedVector4Array()
	var form: PackedVector4Array = PackedVector4Array()
	var style: PackedVector4Array = PackedVector4Array()
	var body: PackedVector4Array = PackedVector4Array()
	var veil: PackedVector4Array = PackedVector4Array()
	for a: Dictionary in areas.areas:
		var c: Vector2 = a["centre"]
		var r: Vector2 = a["radii"]
		var t: Vector3 = a["mist_tint"]
		var g: Vector3 = a["mist_glow"]
		shape.append(Vector4(c.x, c.y, r.x, r.y))
		tint.append(Vector4(t.x, t.y, t.z, float(a["mist"])))
		glow.append(Vector4(g.x, g.y, g.z, float(a["mist_shine"])))
		form.append(Vector4(float(a["mist_height"]), float(a["mist_flow"]), float(a["edge"]), float(a["mist_tier"])))
		style.append(AREA_STYLE)
		body.append(AREA_BODY)
		veil.append(AREA_VEIL)
	_fixed = [shape, tint, glow, form, style, body, veil]
	_upload()


#Uploads Mist draw atmosphere snapshots (MapAtmoSim.snapshot), nearest first, after the fixed areas.
func set_patches(snaps: Array[Dictionary]) -> void:
	var out: Array = _arrays()
	var blank: Dictionary = {}
	_patch_box = Rect2()
	for snap: Dictionary in snaps.slice(0, PATCH_SLOTS):
		var c: Vector2 = snap["at"]
		var k: float = sqrt(float(snap["aspect"]))
		var r: Vector2 = Vector2(float(snap["r"]) * k, float(snap["r"]) / k)
		var turn: float = float(snap["turn"])
		var radii: Vector2 = Vector2(Vector2(r.x * cos(turn), r.y * sin(turn)).length(),
			Vector2(r.x * sin(turn), r.y * cos(turn)).length())
		var look: Dictionary = snap.get("look", {})
		if look.is_empty():
			if blank.is_empty():
				blank = MapAtmosphereRules.blank_look()
			look = blank
		var tint: Vector3 = look["tint"]
		var glow: Vector3 = look["glow"]
		out[0].append(Vector4(c.x, c.y, radii.x, radii.y))
		out[1].append(Vector4(tint.x, tint.y, tint.z, float(snap["i"])))
		out[2].append(Vector4(glow.x, glow.y, glow.z, float(look["shine"])))
		out[3].append(Vector4(float(look["height"]), float(look["flow"]), float(look["edge"]), PATCH_TIER))
		out[4].append(Vector4(float(look["scale"]), float(look["streak"]), float(look["rise"]), float(look["sparkle"])))
		out[5].append(Vector4(float(look["density"]), float(look["hug"]), float(look["crisp"]), 0.0))
		out[6].append(Vector4(float(look["opacity"]), float(look["fill"]), 0.0, 0.0))
		var box: Rect2 = Rect2(c - radii, radii * 2.0)
		_patch_box = box if _patch_box.size == Vector2.ZERO else _patch_box.merge(box)
	_patch = out
	_upload()


func patch_count() -> int:
	return (_patch[0] as PackedVector4Array).size()


static func _arrays() -> Array:
	var out: Array = []
	for k: int in ARRAYS.size():
		out.append(PackedVector4Array())
	return out


func _upload() -> void:
	var all: Array = []
	for k: int in ARRAYS.size():
		var a: PackedVector4Array = (_fixed[k] as PackedVector4Array).duplicate()
		a.append_array(_patch[k])
		all.append(a)
	var n: int = (all[0] as PackedVector4Array).size()
	for k: int in ARRAYS.size():
		var a: PackedVector4Array = all[k]
		a.resize(SLOTS)
		for i: int in range(n, SLOTS):
			a[i] = Vector4.ZERO
		_mat.set_shader_parameter(StringName(ARRAYS[k]), a)
	_mat.set_shader_parameter(&"area_count", mini(n, SLOTS))


func set_tier(q: int) -> void:
	_write_tier(q)
	_on_moved()
	_refresh_token()


func _write_tier(q: int) -> void:
	tier = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	_mat.set_shader_parameter(&"tier", tier)
	_mat.set_shader_parameter(&"flowing", tier > GameSettings.MapQuality.MINIMAL)
	_mat.set_shader_parameter(&"steps", STEPS[tier])
	_mat.set_shader_parameter(&"amount", AMOUNT[tier])
	_mat.set_shader_parameter(&"thick", THICK[tier])
	_mat.set_shader_parameter(&"wisps", WISPS[tier])
	_mat.set_shader_parameter(&"rise_on", 1.0 if tier >= RISE_TIER else 0.0)
	_mat.set_shader_parameter(&"sparkle_on", 1.0 if tier >= SPARKLE_TIER else 0.0)


static func steps_for(q: int) -> int:
	return STEPS[clampi(q, 0, STEPS.size() - 1)]


static func zoom_alpha(zoom: float) -> float:
	return lerpf(1.0, ZOOM_FLOOR, clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, zoom), 0.0, 1.0))


#Ray steps the pass runs this frame, 0 while hidden.
func visible_count() -> int:
	return int(param(&"steps")) if mesh.visible else 0


func is_holding() -> bool:
	return _holding


func is_fading() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func param(key: StringName) -> Variant:
	return _mat.get_shader_parameter(key)


#True when a mist source or patch at tier q shows anywhere over rect (image px) grown by PROBE_GROW.
func frames_mist(rect: Rect2, q: int) -> bool:
	var r: Rect2 = rect.grow_individual(rect.size.x * PROBE_GROW, rect.size.y * PROBE_GROW, rect.size.x * PROBE_GROW,
		rect.size.y * PROBE_GROW)
	if patch_count() > 0 and q >= PATCH_TIER and _patch_box.intersects(r):
		return true
	return _areas != null and _areas.overlaps(r, q)


#Shows the pass where want holds and eases the fade toward it; the quad hides once a fade out ends.
func show_mist(want: bool, instant: bool = false) -> void:
	var to: float = 1.0 if want else 0.0
	if want:
		mesh.visible = true
	var settled: bool = is_equal_approx(float(param(&"fade")), to)
	if is_equal_approx(to, _fade_to) and not instant and (is_fading() or settled):
		return
	_fade_to = to
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if instant or settled or not is_inside_tree():
		_finish_fade(to)
		return
	var from: float = float(param(&"fade"))
	_tween = create_tween()
	_tween.tween_method(_set_fade, from, to, FADE_S * absf(to - from)).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(_finish_fade.bind(to))
	_refresh_token()


func _set_fade(v: float) -> void:
	_mat.set_shader_parameter(&"fade", v)


func _finish_fade(to: float) -> void:
	_set_fade(to)
	if to <= 0.0:
		mesh.visible = false
	_refresh_token()


func _refresh_token() -> void:
	var want: bool = mesh.visible and tier > GameSettings.MapQuality.MINIMAL and MapWeather.view_shown(_view)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, want)


func _on_moved() -> void:
	if _camera == null or _view == null or not _view.is_visible_in_tree():
		return
	var zoom_a: float = zoom_alpha(_camera.zoom())
	if not is_equal_approx(float(param(&"zoom_alpha")), zoom_a):
		_mat.set_shader_parameter(&"zoom_alpha", zoom_a)
	var ground: float = _camera.ground_y(_camera.target())
	if not is_equal_approx(float(param(&"base_y")), ground):
		_mat.set_shader_parameter(&"base_y", ground)
	var framed: Rect2 = MapAtmosphere.framed_ground(_camera, ground)
	var s: MapWeatherSim = MapWeather.sim()
	if s != null and s.atmo != null:
		var near: Array[Dictionary] = []
		for snap: Dictionary in s.atmo.mist_near(framed.get_center(), PATCH_SLOTS, CampaignClock.now()):
			if float(snap["d"]) < framed.size.length() * (0.5 + PROBE_GROW):
				near.append(snap)
		set_patches(near)
	_framed = frames_mist(framed, tier)
	show_mist(_framed)


func _on_shown() -> void:
	_bind_clock()
	if MapWeather.view_shown(_view):
		_on_moved()
	_refresh_token()


#Patches move and grow between camera moves, so each tick on a shown map refreshes them as a move does.
func _on_ticked(_from_minute: int, _to_minute: int) -> void:
	if MapWeather.view_shown(_view):
		_on_moved()


func _bind_clock() -> void:
	var clock: ClockRunner = GameState.clock
	if clock == _clock:
		return
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
	_clock = clock
	if _clock != null:
		_clock.ticked.connect(_on_ticked)
