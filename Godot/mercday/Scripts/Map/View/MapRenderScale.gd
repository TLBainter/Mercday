class_name MapRenderScale extends RefCounted
#Map render resolution per quality: the SubViewport size and the container scale that fills the band with it.

const Settings := preload("res://Scripts/Autoloads/GameSettings.gd")


#Render px per band px; a scale s of 0 or less runs 1 + s of the way from 1 to the window scale, so ULTRA draws at native
#pixels and HIGH halfway there, never below the band.
static func factor(q: int, win_scale: float) -> float:
	var s: float = Settings.QUALITY_SCALE[clampi(q, 0, Settings.QUALITY_SCALE.size() - 1)]
	return lerpf(1.0, maxf(1.0, win_scale), 1.0 + s) if s <= 0.0 else s


static func viewport_size(band: Vector2, f: float) -> Vector2i:
	return Vector2i((band * f).round()).maxi(1)


static func container_scale(band: Vector2, vp: Vector2i) -> Vector2:
	return band / Vector2(vp)


#r is native px per viewport px (window scale / factor); nearest filtering stays even only when it is a whole number.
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
