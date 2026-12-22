class_name MapCityVolume extends RefCounted
#Volume share (linear amplitude, 0..1 of the loop's full volume) of a settlement ambience loop from its size, the
#camera zoom, the camera distance and the cursor. Zoom runs 0 at MapConst.ZOOM_MIN (far) to 1 at MapConst.ZOOM_MAX
#(close); distances are in view widths from the settlement rect. Values in Title Case come from MapAmbienceTuning.
#  zoom = clamp((zoom_t - City Quiet Zoom) / (1 - City Quiet Zoom), 0, 1)
#  centre = 1 - clamp(camera distance / City Centre Views, 0, 1)
#  mouse = 1 when hovered, else 1 - clamp(cursor distance / City Mouse Views, 0, 1)
#  near = City Centre Weight * centre + (1 - City Centre Weight) * mouse
#  gain = size_gain(buildings) * zoom ^ City Curve Power * lerp(City Floor, 1, near ^ City Near Power)
#Past City Quiet Zoom a settlement is silent; closer in, an off-centre unhovered settlement plays at City Floor of its
#zoom share, and only a close, centred and hovered one plays full. size_gain rises from City Size Floor at no buildings
#to 1 at City Full Buildings and over.


static func gain(buildings: int, zoom_t: float, camera_views: float, mouse_views: float, hovered: bool) -> float:
	return size_gain(buildings) * shape(zoom_t, camera_views, mouse_views, hovered)


#Zoom, centring and cursor part of the gain, 0..1.
static func shape(zoom_t: float, camera_views: float, mouse_views: float, hovered: bool) -> float:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var quiet: float = t.city_quiet_zoom
	var zoom: float = clampf((zoom_t - quiet) / (1.0 - quiet), 0.0, 1.0)
	var centre: float = 1.0 - clampf(camera_views / t.city_centre_views, 0.0, 1.0)
	var mouse: float = 1.0 if hovered else 1.0 - clampf(mouse_views / t.city_mouse_views, 0.0, 1.0)
	var near: float = t.city_centre_weight * centre + (1.0 - t.city_centre_weight) * mouse
	return pow(zoom, t.city_curve_power) * lerpf(t.city_floor, 1.0, pow(near, t.city_near_power))


static func size_gain(buildings: int) -> float:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return lerpf(t.city_size_floor, 1.0, sqrt(clampf(float(buildings) / t.city_full_buildings, 0.0, 1.0)))


#Camera zoom as 0 at ZOOM_MIN to 1 at ZOOM_MAX.
static func zoom_t(zoom: float) -> float:
	return clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, zoom), 0.0, 1.0)
