class_name MapLightning extends Node

#Lightning strikes in the world: a one shot Timer at the frame Flash Rate (mean per real minute, exponential gaps) while
#the map shows picks a stormy frame point weighted by its rate, jitters it inside the sample cell and lights only the
#ground, props and clouds within the strike radius (map_strike) for LENGTH_S of envelope() into map_flash: a smooth
#attack from dark, a decay and a second flicker. A rate rise past RATE_REDRAW times the rate a pending gap was drawn at
#draws a new gap. A tinted flash peaks higher than the white one so its colour reads. The screen quad, when given and
#allowed, shows a glow around the strike's screen position while the flash runs; a strike off screen within EDGE_REACH
#radii glows at the nearest frame edge, and a farther one draws no glow. Only the envelope runs per frame, holding the
#"flash" token.

signal struck(pos: Vector2, radius: float)

const TOKEN: StringName = &"flash"
const ATTACK_S: float = 0.07
const ATTACK_FROM: float = 0.0
const FIRST_S: float = 0.12
const DECAY_S: float = 0.32
const FLICKER_AT_S: float = 0.17
const FLICKER_W_S: float = 0.09
const FLICKER: float = 0.75
const LENGTH_S: float = FLICKER_AT_S + DECAY_S
const PEAK: float = 0.55
const PEAK_TINTED: float = 0.95
const MIN_GAP_S: float = 2.0
const RATE_REDRAW: float = 1.25
const COLOR: Vector3 = Vector3(0.86, 0.9, 1.0)
#Light radius in image px: STRIKE_R_MUL of the system radius within STRIKE_R, or ZONE_STRIKE_R for zone weather.
const STRIKE_R_MUL: float = 0.6
const STRIKE_R: Vector2 = Vector2(240.0, 900.0)
const ZONE_STRIKE_R: float = 360.0
#Share of the light radius a strike moves off its frame point.
const JITTER: float = 0.5
#Off screen distance, in screen radii of the light, at which the edge glow has faded out.
const EDGE_REACH: float = 1.0
const EDGE_GLOW: float = 0.5
#Share of the flash the sky takes from a strike on screen.
const SKY_SHARE: float = 0.5
#Screen radius floor in screen heights.
const MIN_R_UV: float = 0.02

var color: Vector3 = COLOR
var rate: float = 0.0
var _drawn_rate: float = 0.0
var screen: MeshInstance3D = null
var screen_on: bool = false
var camera: Camera3D = null
var _t: float = 0.0
var _level: float = 0.0
var _shown: bool = false
var _holding: bool = false
var _gate: MapRenderGate = null
var _timer: Timer = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sources: Array = []
var _fallback: Vector2 = Vector2.ZERO
var _at: Vector2 = Vector2.ZERO
var _r: float = ZONE_STRIKE_R
#Screen glow: xy centre uv, z radius in screen heights, w weight 0..1.
var _glow: Vector4 = Vector4.ZERO


func _init() -> void:
	name = "Lightning"
	set_process(false)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer)
	add_child(_timer)


func _ready() -> void:
	set_process(_level > 0.0)


func setup(gate: MapRenderGate) -> void:
	_gate = gate


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


#Flashes per real minute; 0 stops the strikes.
func set_rate(per_minute: float) -> void:
	rate = maxf(0.0, per_minute)
	if not _timer.is_stopped() and rate > _drawn_rate * RATE_REDRAW:
		_timer.stop()
	_schedule()


#Stormy frame points ({pos, rate, r}) a strike picks from; fallback (image px) stands in without any, as under a pinned
#look.
func set_sources(sources: Array, fallback: Vector2) -> void:
	_sources = sources
	_fallback = fallback


#Off releases the token and clears the flash at once.
func set_shown(on: bool) -> void:
	_shown = on
	if not on:
		_finish()
	_schedule()


#A strike at a picked frame point.
func strike() -> void:
	var src: Dictionary = pick(_sources, _rng.randf())
	var r: float = float(src.get("r", ZONE_STRIKE_R))
	var at: Vector2 = src.get("pos", _fallback)
	var a: float = _rng.randf() * TAU
	strike_at(at + Vector2(cos(a), sin(a)) * sqrt(_rng.randf()) * r * JITTER, r)


#A strike at image px at lighting radius px around it.
func strike_at(at: Vector2, radius: float) -> void:
	_at = at
	_r = maxf(radius, 1.0)
	_glow = screen_glow(camera, _at, _r)
	_t = 0.0
	_level = envelope(0.0)
	_write()
	set_process(true)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, true)
	struck.emit(_at, _r)


#Moves a running flash to t seconds after its strike.
func seek(t: float) -> void:
	_t = clampf(t, 0.0, LENGTH_S)
	_level = envelope(_t)
	_write()


func sources() -> Array:
	return _sources


func level() -> float:
	return _level


func strike_pos() -> Vector2:
	return _at


func strike_radius() -> float:
	return _r


func glow() -> Vector4:
	return _glow


func is_holding() -> bool:
	return _holding


func is_scheduled() -> bool:
	return not _timer.is_stopped()


#The source whose cumulative rate share first passes u in 0..1; empty without sources.
static func pick(sources: Array, u: float) -> Dictionary:
	var total: float = 0.0
	for s: Dictionary in sources:
		total += maxf(float(s.get("rate", 0.0)), 0.0)
	if total <= 0.0:
		return {}
	var acc: float = 0.0
	for s: Dictionary in sources:
		acc += maxf(float(s.get("rate", 0.0)), 0.0) / total
		if u < acc:
			return s
	return sources[sources.size() - 1]


#Light radius px of a strike in a system of radius r; zone weather without one.
static func radius_for(system_r: float) -> float:
	if system_r <= 0.0:
		return ZONE_STRIKE_R
	return clampf(system_r * STRIKE_R_MUL, STRIKE_R.x, STRIKE_R.y)


#Screen glow of a strike at image px at with light radius r: (centre uv, radius in screen heights, weight). On screen the
#glow centres on the strike at full weight; off screen it sits on the nearest frame edge at up to EDGE_GLOW, easing to 0
#at EDGE_REACH screen radii out. Without a camera, or behind it, there is no glow.
static func screen_glow(cam: Camera3D, at: Vector2, r: float) -> Vector4:
	if cam == null or not cam.is_inside_tree():
		return Vector4.ZERO
	var y: float = 0.0
	if cam is MapCamera:
		y = (cam as MapCamera).ground_y(at)
	var w: Vector3 = MapCurve.bend(MapSpace.img_to_world(at, y))
	var edge: Vector3 = MapCurve.bend(MapSpace.img_to_world(at + Vector2(r, 0.0), y))
	if cam.is_position_behind(w):
		return Vector4.ZERO
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return Vector4.ZERO
	var px: Vector2 = cam.unproject_position(w)
	var r_px: float = px.distance_to(cam.unproject_position(edge)) if not cam.is_position_behind(edge) else size.y
	return glow_for(px / size, maxf(r_px / size.y, MIN_R_UV), size.x / size.y)


#Screen glow from a strike at uv with radius r_uv (screen heights) on a frame of the given aspect.
static func glow_for(uv: Vector2, r_uv: float, aspect: float) -> Vector4:
	var inside: Vector2 = uv.clamp(Vector2.ZERO, Vector2.ONE)
	var off: float = ((uv - inside) * Vector2(aspect, 1.0)).length()
	if off <= 0.0:
		return Vector4(uv.x, uv.y, r_uv, 1.0)
	var k: float = 1.0 - smoothstep(0.0, 1.0, off / (r_uv * EDGE_REACH))
	return Vector4(inside.x, inside.y, r_uv, EDGE_GLOW * k)


#Flash light t seconds after a strike: eases from ATTACK_FROM to 1 over ATTACK_S and falls over FIRST_S; a second pulse
#rises over FLICKER_W_S to FLICKER at FLICKER_AT_S and fades over DECAY_S; 0 from LENGTH_S on.
static func envelope(t: float) -> float:
	if t < 0.0 or t >= LENGTH_S:
		return 0.0
	if t < ATTACK_S:
		return lerpf(ATTACK_FROM, 1.0, smoothstep(0.0, 1.0, t / ATTACK_S))
	var main: float = pow(maxf(0.0, 1.0 - (t - ATTACK_S) / FIRST_S), 2.0)
	var flick: float = 0.0
	var d: float = t - FLICKER_AT_S
	if d > -FLICKER_W_S and d < 0.0:
		flick = FLICKER * (1.0 + d / FLICKER_W_S)
	elif d >= 0.0:
		flick = FLICKER * pow(maxf(0.0, 1.0 - d / DECAY_S), 2.0)
	return clampf(maxf(main, flick), 0.0, 1.0)


#Peak map_flash intensity for a flash colour: PEAK for the white flash, up to PEAK_TINTED as it leaves white.
static func peak_for(c: Vector3) -> float:
	return lerpf(PEAK, PEAK_TINTED, clampf(c.distance_to(COLOR) * 2.0, 0.0, 1.0))


func _process(delta: float) -> void:
	_t += delta
	_level = envelope(_t)
	if _t >= LENGTH_S:
		_finish()
		return
	_write()


func _finish() -> void:
	_t = LENGTH_S
	_level = 0.0
	_write()
	set_process(false)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


func _write() -> void:
	MapUniforms.set_flash(Vector4(color.x, color.y, color.z, peak_for(color) * _level))
	MapUniforms.set_strike(Vector4(_at.x, _at.y, _r, SKY_SHARE * _glow.w))
	if screen != null and is_instance_valid(screen):
		screen.visible = screen_on and _level > 0.0 and _glow.w > 0.0
		var m: ShaderMaterial = screen.material_override as ShaderMaterial
		if m != null and m.get_shader_parameter(&"glow") != _glow:
			m.set_shader_parameter(&"glow", _glow)


func _schedule() -> void:
	if not _shown or rate <= 0.0:
		_timer.stop()
		return
	if not _timer.is_stopped():
		return
	_drawn_rate = rate
	_timer.start(maxf(MIN_GAP_S, -log(1.0 - _rng.randf() * 0.999) * 60.0 / rate))


func _on_timer() -> void:
	if _shown and rate > 0.0:
		strike()
	_schedule()
