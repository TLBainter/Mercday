class_name MapRenderScale extends RefCounted
#Map render resolution per quality: the SubViewport size and the container scale that fills the band with it.

const Settings := preload("res://Scripts/Autoloads/GameSettings.gd")


#Render px per band px; MAX follows the window so the map draws at native pixels, never below the band.
static func factor(q: int, win_scale: float) -> float:
	var s: float = Settings.QUALITY_SCALE[clampi(q, 0, Settings.QUALITY_SCALE.size() - 1)]
	return maxf(1.0, win_scale) if s <= 0.0 else s


static func viewport_size(band: Vector2, f: float) -> Vector2i:
	return Vector2i((band * f).round()).maxi(1)


static func container_scale(band: Vector2, vp: Vector2i) -> Vector2:
	return band / Vector2(vp)


#Native px per viewport px; nearest filtering stays even only when this is a whole number.
static func ratio(ws: float, f: float) -> float:
	return ws / f


static func is_integer_ratio(r: float) -> bool:
	return absf(r - roundf(r)) <= 0.01


#Window px per canvas px under the canvas_items stretch (aspect keep takes the smaller axis); 1 with no screen.
static func window_scale(win: Window) -> float:
	if win == null or DisplayServer.get_name() == "headless" or DisplayServer.get_screen_count() <= 0:
		return 1.0
	if win.content_scale_size.x <= 0 or win.content_scale_size.y <= 0:
		return 1.0
	var sx: float = float(win.size.x) / float(win.content_scale_size.x)
	var sy: float = float(win.size.y) / float(win.content_scale_size.y)
	return minf(sx, sy)
