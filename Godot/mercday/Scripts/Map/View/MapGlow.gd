class_name MapGlow extends Node

#Glow level rides GameSettings.map_light_quality: MINIMAL none, LOW minimal, AVERAGE default, HIGH high, ULTRA
#maximum. Writes map_glow (HDR boost by zoom, centre band) and the Environment glow pass at default, high and maximum.
#Fog raises the threshold. No render token: it changes only on setting, camera and fog events; a setting change eases
#the Environment glow intensity over INTENSITY_EASE_S, marking the gate dirty each frame of the ease.

#Screen uv radius of the centre swell; past the screen corners, so the centre keeps only a gentle emphasis.
const CENTRE_BAND: float = 1.2
const INTENSITY_EASE_S: float = 0.3

var level: int = MapConst.GLOW_MINIMAL
var _env: Environment = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _fog: float = 0.0
var _intensity: float = 0.0
var _intensity_goal: float = 0.0


func _init() -> void:
	name = "Glow"
	set_process(false)


func setup(env: Environment, camera: MapCamera, atmosphere: MapAtmosphere) -> void:
	_env = env
	_camera = camera
	_gate = get_parent().get_node_or_null("Gate") as MapRenderGate if get_parent() != null else null
	_intensity = intensity_for(GameSettings.map_light_quality)
	_intensity_goal = _intensity
	camera.moved.connect(_write_uniform)
	if atmosphere != null:
		atmosphere.fog_changed.connect(set_fog)
		_fog = (MapUniforms.last(&"map_fog") as Vector4).w if MapUniforms.last(&"map_fog") is Vector4 else 0.0
	GameSettings.map_light_quality_changed.connect(set_level)
	set_level(GameSettings.map_light_quality)


func set_level(q: int) -> void:
	level = clampi(q, MapConst.GLOW_NONE, MapConst.GLOW_MAXIMUM)
	apply_environment(_env, level, _fog)
	_intensity_goal = intensity_for(level)
	if _env != null and _env.glow_enabled and not is_equal_approx(_intensity, _intensity_goal):
		_env.glow_intensity = _intensity
		set_process(true)
	else:
		_intensity = _intensity_goal
		set_process(false)
	_write_uniform()


func _process(delta: float) -> void:
	var span: float = absf(intensity_for(MapConst.GLOW_MAXIMUM) - intensity_for(MapConst.GLOW_DEFAULT))
	_intensity = move_toward(_intensity, _intensity_goal, maxf(span, 0.001) * delta / INTENSITY_EASE_S)
	if _env != null:
		_env.glow_intensity = _intensity
	if _intensity == _intensity_goal or _env == null or not _env.glow_enabled:
		_intensity = _intensity_goal
		set_process(false)
	if _gate != null and is_instance_valid(_gate):
		_gate.mark_dirty()


func intensity() -> float:
	return _intensity


func set_fog(density: float) -> void:
	_fog = density
	apply_environment(_env, level, _fog)


static func zoom_weight(zoom: float) -> float:
	var t: float = clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, zoom), 0.0, 1.0)
	return lerpf(MapConst.GLOW_ZOOM_FAR, 1.0, t)


#Mirrors glow_boost in map_common: 1 at the screen centre, 0 at the band edge.
static func centre_weight(screen_uv: Vector2) -> float:
	return 1.0 - smoothstep(0.0, CENTRE_BAND, screen_uv.distance_to(Vector2(0.5, 0.5)))


static func uniform_for(q: int, zoom: float) -> Vector2:
	return Vector2(MapConst.GLOW_HDR_BOOST[clampi(q, 0, 4)] * zoom_weight(zoom), CENTRE_BAND)


static func apply_environment(env: Environment, q: int, fog: float) -> void:
	if env == null:
		return
	var levels: int = MapConst.GLOW_ENV_LEVELS[clampi(q, 0, 4)]
	env.glow_enabled = levels > 0
	if levels <= 0:
		return
	for i: int in 7:
		env.set_glow_level(i, 1.0 if i < levels else 0.0)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_normalized = false
	env.glow_intensity = intensity_for(q)
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = MapConst.GLOW_HDR_THRESHOLD + MapConst.GLOW_FOG_THRESHOLD * clampf(fog, 0.0, 1.0)


static func intensity_for(q: int) -> float:
	return 0.8 if q >= MapConst.GLOW_MAXIMUM else 0.6


func _write_uniform() -> void:
	MapUniforms.set_glow(uniform_for(level, _camera.zoom() if _camera != null else MapConst.ZOOM_MIN))
