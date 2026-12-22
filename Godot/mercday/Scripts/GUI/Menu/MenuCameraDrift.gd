class_name MenuCameraDrift
extends RefCounted

#Drives the title camera along a MenuCameraPath and the dark cover over the map. A leg that ends dips the view to black,
#the camera jumps to the start of the next leg and the cover fades back; under the menu the cover keeps a light shade.
#DRIVE: the camera drives a leg. DARK: the view is dark before the next leg.
#WAIT: the short wait before the cover fades back.

enum DipStage { DRIVE, DARK, WAIT }

const FADE_S: float = 0.8
const BACK_S: float = 0.25
const MENU_SHADE: float = 0.12

var menu_open: bool = false

var _path: MenuCameraPath = null
var _map: MapView = null
var _cover: ColorRect = null
var _stage: DipStage = DipStage.DRIVE
var _leg: int = 0
var _dist: float = 0.0
var _left: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _tween: Tween = null


func setup(path: MenuCameraPath, map: MapView, cover: ColorRect) -> void:
	_path = path
	_map = map
	_cover = cover


#Places the camera on the path and fades the cover in from black over fade_s.
func begin(fade_s: float) -> void:
	_place_start()
	_cover.color.a = 1.0
	fade(fade_s)


#The alpha the cover fades toward: full while the camera jumps legs, a light shade under the menu, else clear.
func target() -> float:
	if _stage != DipStage.DRIVE:
		return 1.0
	return MENU_SHADE if menu_open else 0.0


func fade(seconds: float = FADE_S) -> void:
	if _tween != null:
		_tween.kill()
	_tween = _cover.create_tween()
	_tween.tween_property(_cover, ^"color:a", target(), seconds)


func step(dt: float) -> void:
	if _path == null or _path.legs.is_empty():
		return
	if _stage == DipStage.DRIVE:
		_dist = minf(_dist + _path.speed * dt, _path.length(_leg))
		_put_camera()
		if _dist >= _path.length(_leg):
			_stage = DipStage.DARK
			_left = _path.dip_s
			fade()
		return
	_left -= dt
	if _left > 0.0:
		return
	if _stage == DipStage.DARK:
		_leg = (_leg + 1) % _path.legs.size()
		_dist = 0.0
		_put_camera()
		_stage = DipStage.WAIT
		_left = BACK_S
		return
	_stage = DipStage.DRIVE
	fade()


#The newest save's camera moves the whole path, so the drift runs near that save; with no save it runs as authored.
func _place_start() -> void:
	if _path == null or _path.legs.is_empty():
		return
	var latest: Variant = SaveIndex.latest().get("camera")
	if latest is Vector2:
		_offset = _clamp_offset((latest as Vector2) - _path.point(0, 0.0))
	var cam: MapCamera = _map.camera()
	cam.start_zoom = _path.zoom
	_put_camera()
	cam.settle()


#Keeps every shifted leg inside the play area, so the camera never pins at the map edge mid leg.
func _clamp_offset(offset: Vector2) -> Vector2:
	var box: Rect2 = Rect2(_path.point(0, 0.0), Vector2.ZERO)
	for leg: PackedVector2Array in _path.legs:
		for p: Vector2 in leg:
			box = box.expand(p)
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var lo: Vector2 = play.position - box.position
	var hi: Vector2 = play.end - Vector2.ONE - box.end
	return Vector2(clampf(offset.x, lo.x, maxf(lo.x, hi.x)), clampf(offset.y, lo.y, maxf(lo.y, hi.y)))


func _put_camera() -> void:
	_map.camera().set_target(_path.point(_leg, _dist) + _offset)
