class_name MapSway extends Node

#Foliage sway rides GameSettings.map_particles: minimal off, low gust noise, average and up add the near bend from
#SWAY_NEAR_ZOOM, high and ultra with larger radii. Writes map_sway on camera moves above tier 0 (unchanged values skip) and
#holds the "sway" token from average up while resident foliage lies within the radius of a visible map.

const TOKEN: StringName = &"sway"
#Loading.tsv row a loading screen shows while the sway builds.
const ROW: StringName = &"ld_shaders_terrain"

var level: int = GameSettings.PARTICLES_DEFAULT
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _foliage: MapLayer = null
var _holding: bool = false
#map_sway holds tier 0; camera moves skip the write until the tier rises.
var _off_written: bool = false


func _init() -> void:
	name = "Sway"


func setup(view: Control, camera: MapCamera, gate: MapRenderGate, foliage: MapLayer) -> void:
	_view = view
	_camera = camera
	_gate = gate
	_foliage = foliage
	camera.moved.connect(_refresh)
	view.visibility_changed.connect(_refresh)
	GameSettings.map_particles_changed.connect(set_level)
	set_level(GameSettings.map_particles)


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


func set_level(q: int) -> void:
	level = clampi(q, GameSettings.MapQuality.MINIMAL, GameSettings.MapQuality.ULTRA)
	_refresh()


static func tier_for(q: int, zoom: float) -> int:
	var t: int = MapConst.SWAY_TIER[clampi(q, 0, 4)]
	return mini(t, 1) if zoom < MapConst.SWAY_NEAR_ZOOM else t


static func uniform_for(q: int, zoom: float, target: Vector2) -> Vector4:
	return Vector4(target.x, target.y, MapConst.SWAY_RADIUS_PX[clampi(q, 0, 4)], float(tier_for(q, zoom)))


func is_holding() -> bool:
	return _holding


func _refresh() -> void:
	var zoom: float = _camera.zoom() if _camera != null else MapConst.ZOOM_MIN
	var target: Vector2 = _camera.target() if _camera != null else Vector2.ZERO
	var u: Vector4 = uniform_for(level, zoom, target)
	if u.w > 0.0 or not _off_written:
		MapUniforms.set_sway(u)
	_off_written = u.w <= 0.0
	var want: bool = level >= MapConst.SWAY_TOKEN_FROM and _view != null and _view.is_visible_in_tree()
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, want and _foliage_near(target, u.z))


func _foliage_near(target: Vector2, radius: float) -> bool:
	if _foliage == null or radius <= 0.0:
		return false
	var r: Rect2 = Rect2(target - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	for c: Vector2i in MapSpace.chunks_in_rect(r):
		if _foliage.fade_of(c) > 0.0:
			return true
	return false
