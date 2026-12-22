class_name MapWeatherMasses extends Node3D

#Weather systems drawn in the world: one MultiMesh allocated once at SYSTEM_MASS_MAX, two instances per system (a flat
#cloud mass and an upright curtain), so a system change rewrites transforms and the visible count only.
#INSTANCE_CUSTOM is (radius px, intensity, seed, style) and COLOR the tint. Style 0 mass, 1 rain, 2 snow, 3 dust, 4 storm.
#A system that appears fades in over FADE_S and one that leaves, or changes kind, stays as a ghost fading out over
#FADE_S. COLOR.a carries the fade as the shader time it began: t for a fade in, -(t + 1) for a fade out, so the shader
#runs the fade between writes.

const SHADER: Shader = preload("res://Scripts/Map/Shaders/map_weather_mass.gdshader")
const MASS: int = 0
const RAIN: int = 1
const SNOW: int = 2
const DUST: int = 3
const STORM: int = 4
const STYLE: Dictionary = {&"light_rain": RAIN, &"heavy_rain": RAIN, &"thunderstorm": STORM, &"seastorm": STORM,
	&"snow": SNOW, &"blizzard": SNOW, &"sandstorm": DUST}
const CURTAIN_TINT: Dictionary = {RAIN: Color(0.62, 0.67, 0.76), SNOW: Color(0.93, 0.95, 1.0),
	STORM: Color(0.38, 0.41, 0.5)}
#Below this intensity a system draws nothing.
const MIN_I: float = 0.05
const FADE_S: float = MapConst.WEATHER_FADE_S

var mesh: MultiMeshInstance3D = null
var _mat: ShaderMaterial = null
#"id:kind" -> {entry, at (shader time the fade began), in (fading in or shown)}.
var _live: Dictionary = {}


func _init() -> void:
	name = "WeatherMasses"
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = Material.RENDER_PRIORITY_MAX - 2
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Z
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MapConst.SYSTEM_MASS_MAX
	mm.visible_instance_count = 0
	mesh = MultiMeshInstance3D.new()
	mesh.name = "Masses"
	mesh.multimesh = mm
	mesh.material_override = _mat
	mesh.custom_aabb = MapWeatherPools.HUGE_AABB
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	add_child(mesh)
	_mat.set_shader_parameter(&"fade_s", FADE_S)
	_mat.set_shader_parameter(&"time_roll", MapWind.time_roll())
	_mat.set_shader_parameter(&"rain_tint", _vec3(CURTAIN_TINT[RAIN]))
	_mat.set_shader_parameter(&"snow_tint", _vec3(CURTAIN_TINT[SNOW]))
	_mat.set_shader_parameter(&"dust_tint", MapWeatherKinds.shared().dust_tint())


static func _vec3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func style_of(kind: StringName) -> int:
	return int(STYLE.get(kind, MASS))


#entries: {pos Vector2 img px, ground float world y, r px, i 0..1, kind StringName, id int, nation int optional, turn
#radians and aspect optional}; the nation's Cloud Tint and Rain Tint replace the kind tints by their weight. Returns
#the visible count, ghosts included.
func set_systems(entries: Array) -> int:
	var now: float = MapWind.shader_time()
	var present: Dictionary = {}
	for e: Dictionary in entries:
		if float(e["i"]) < MIN_I:
			continue
		var key: String = "%d:%s" % [int(e.get("id", 0)), e["kind"]]
		present[key] = true
		var rec: Dictionary = _live.get(key, {})
		if rec.is_empty():
			rec = {"at": now, "in": true}
		elif not bool(rec["in"]):
			rec = {"at": _wrap(now - fade_of(rec, now) * FADE_S), "in": true}
		rec["entry"] = e
		_live[key] = rec
	for key: String in _live.keys():
		if present.has(key):
			continue
		var rec: Dictionary = _live[key]
		if bool(rec["in"]):
			rec["at"] = _wrap(now - (1.0 - fade_of(rec, now)) * FADE_S)
			rec["in"] = false
		elif fade_of(rec, now) <= 0.0:
			_live.erase(key)
	return _rebuild()


#Ends every fade: shown systems at full, ghosts gone.
func settle() -> void:
	var now: float = MapWind.shader_time()
	for key: String in _live.keys():
		if bool(_live[key]["in"]):
			_live[key]["at"] = _wrap(now - FADE_S)
		else:
			_live.erase(key)
	_rebuild()


static func _wrap(t: float) -> float:
	return fposmod(t, MapWind.time_roll())


#Fade 0..1 of a record at shader time now.
static func fade_of(rec: Dictionary, now: float) -> float:
	var dt: float = now - float(rec["at"])
	if dt < -MapWind.time_roll() * 0.5:
		dt += MapWind.time_roll()
	var k: float = clampf(dt / FADE_S, 0.0, 1.0)
	return k if bool(rec["in"]) else 1.0 - k


func _rebuild() -> int:
	var mm: MultiMesh = mesh.multimesh
	var kinds: MapWeatherKinds = MapWeatherKinds.shared()
	var nations: MapNationLookTable = MapNationLookTable.shared()
	var n: int = 0
	for rec: Dictionary in _live.values():
		var e: Dictionary = rec["entry"]
		if n + 2 > mm.instance_count:
			break
		var code: float = float(rec["at"]) if bool(rec["in"]) else -float(rec["at"]) - 1.0
		var i: float = float(e["i"])
		var kind: StringName = e["kind"]
		var look: Dictionary = kinds.profile(kind)
		var at: Vector3 = MapSpace.img_to_world(e["pos"], float(e["ground"]))
		var phase: float = fposmod(float(e.get("id", 0)) * 0.6180339, 1.0)
		var nation: Dictionary = nations.look_of(int(e.get("nation", 0)))
		_put(n, at, Vector4(float(e["r"]), i, phase, MASS), mass_tint(look, nation, i), code,
			mass_basis(float(e.get("turn", 0.0)), float(e.get("aspect", 1.0))))
		n += 1
		var style: int = style_of(kind)
		if style == MASS or not curtain_shown(e):
			continue
		_put(n, at, Vector4(float(e["r"]), i, phase, style), curtain_tint(style, look, nation), code)
		n += 1
	mm.visible_instance_count = n
	mesh.visible = n > 0
	return n


#False for a system over Cyfrolaef or its walled area, whose own mist and canopy stand in for the curtain: an upright
#curtain there would rise over the wall tops.
static func curtain_shown(e: Dictionary) -> bool:
	if int(e.get("nation", 0)) == MapCyfrolaefTable.NATION:
		return false
	return MapCyfrolaefTable.mask_at(e["pos"]).r <= 0.0


#Cloud colour of a mass: the kind tint moved toward the nation Cloud Tint, darkened by cover and strength.
static func mass_tint(look: Dictionary, nation: Dictionary, i: float) -> Color:
	var cover: float = float(look.get("cloud", 0.5))
	var tint: Vector3 = MapNationLookTable.tinted(look.get("cloud_tint", Vector3.ONE), nation["cloud"])
	tint *= lerpf(0.95, 0.5, cover * cover * i)
	return Color(tint.x, tint.y, tint.z)


#Curtain colour of a style; rain and storm curtains move toward the nation Rain Tint.
static func curtain_tint(style: int, look: Dictionary, nation: Dictionary) -> Color:
	var fog: Vector4 = look.get("fog", Vector4.ONE)
	var curtain: Color = CURTAIN_TINT.get(style, Color(fog.x, fog.y, fog.z))
	if style == RAIN or style == STORM:
		var wet: Vector3 = MapNationLookTable.tinted(Vector3(curtain.r, curtain.g, curtain.b), nation["rain"])
		curtain = Color(wet.x, wet.y, wet.z)
	return curtain


func set_focus(img: Vector2) -> void:
	_param(&"focus", img)


func set_flash_lit(v: float) -> void:
	_param(&"flash_lit", v)


#bolt: spot centre image px (x, y), spot radius px (z) and light 0..1 (w).
func set_bolt(bolt: Vector4, color: Vector3) -> void:
	_param(&"bolt", bolt)
	_param(&"bolt_color", color)


func param(key: StringName) -> Variant:
	return _mat.get_shader_parameter(key)


#Basis of a mass: stretched by aspect along its long axis and turned by turn radians in the image plane, as
#MapWeatherSim.reach_at reads the ellipse.
static func mass_basis(turn: float, aspect: float) -> Basis:
	var k: float = sqrt(maxf(aspect, 0.01))
	return Basis(Vector3.UP, -turn) * Basis.from_scale(Vector3(k, 1.0, 1.0 / k))


func _put(k: int, at: Vector3, custom: Vector4, tint: Color, fade_code: float, basis: Basis = Basis.IDENTITY) -> void:
	var mm: MultiMesh = mesh.multimesh
	mm.set_instance_transform(k, Transform3D(basis, at))
	mm.set_instance_custom_data(k, Color(custom.x, custom.y, custom.z, custom.w))
	mm.set_instance_color(k, Color(tint.r, tint.g, tint.b, fade_code))


func _param(key: StringName, v: Variant) -> void:
	if _mat.get_shader_parameter(key) != v:
		_mat.set_shader_parameter(key, v)
