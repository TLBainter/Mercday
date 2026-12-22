class_name MapWeatherWorldCases extends RefCounted
#Weather sampled at world positions on a live MapView: a storm over half the frame gives half the precipitation mask
#and half the sound weight, a storm off screen gives nothing, a strike lights the world around its own position and
#centres its screen glow there, a far strike draws no whole frame flash, and field rain ramps across a zone edge.


static func run(res: Dictionary, view: MapView, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim) -> void:
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	var zones: PackedInt32Array = sim.zones.duplicate()
	var clear: int = sim.climate.table.kind_ids.find(MapAtmosphere.CLEAR)
	if clear < 0:
		TestFixtures.check(res, "the climate table lists the clear kind", false)
		return
	sim.zones.fill(clear)
	_case_half(res, sim, cam.target())
	_case_off_screen(res, weather, atm, sim, cam)
	_case_strike(res, atm, cam)
	_case_thunder(res)
	_case_zone_edge(res, sim, cam.target(), clear)
	sim.zones = zones


#A rainy zone beside a clear one, with no atmosphere patches: the field rain ramps from none at the clear zone's centre
#to full at the rainy zone's centre in small steps, with no jump at the shared edge.
static func _case_zone_edge(res: Dictionary, sim: MapWeatherSim, t: Vector2, clear: int) -> void:
	var ids: Array[StringName] = sim.climate.table.kind_ids
	var wet: int = -1
	var full: float = 0.0
	for i: int in ids.size():
		var r: float = MapWeatherField.kind_values(ids[i], 1.0)[0].x
		if r > full:
			full = r
			wet = i
	if wet < 0:
		TestFixtures.check(res, "the climate table lists a rainy kind", false)
		return
	sim.systems.clear()
	sim.zones.fill(clear)
	var col: int = clampi(floori(t.x / MapWeatherField.ZONE_PX), 1, sim.zw - 1)
	var row: int = clampi(floori(t.y / MapWeatherField.ZONE_PX), 0, sim.zh - 1)
	for zr: int in sim.zh:
		for zc: int in range(col, sim.zw):
			sim.zones[zr * sim.zw + zc] = wet
	var edge: float = col * MapWeatherField.ZONE_PX
	var mid: float = (row + 0.5) * MapWeatherField.ZONE_PX
	var box: Rect2 = Rect2(edge - MapWeatherField.ZONE_PX, mid - MapWeatherField.ZONE_PX,
		MapWeatherField.ZONE_PX * 2.0, MapWeatherField.ZONE_PX * 2.0)
	var kept: Dictionary = sim.atmo.to_dict() if sim.atmo != null else {}
	if sim.atmo != null:
		sim.atmo.reset()
	var cells: PackedVector4Array = MapWeatherField.grid_values(sim, box, CampaignClock.now(), 1.0)
	if sim.atmo != null:
		sim.atmo.from_dict(kept)
	var y: int = MapWeatherField.GRID / 2
	var step: float = 0.0
	for x: int in range(1, MapWeatherField.GRID):
		step = maxf(step, absf(cells[y * MapWeatherField.GRID + x].x - cells[y * MapWeatherField.GRID + x - 1].x))
	var left: float = cells[y * MapWeatherField.GRID].x
	var right: float = cells[y * MapWeatherField.GRID + MapWeatherField.GRID - 1].x
	TestFixtures.check(res, "field rain ramps across a zone edge with no jump",
		left < full * 0.01 and right > full * 0.99 and step < full * 0.2,
		"left %.3f right %.3f step %.3f full %.3f" % [left, right, step, full])


#A round heavy rain storm at img px at, its edge lobes off the east and west lines.
static func _round_storm(sim: MapWeatherSim, at: Vector2) -> Dictionary:
	var sys: Dictionary = sim.add_system(&"heavy_rain", at, 360.0, 1.0)
	sys["angle"] = 0.0
	sys["spin"] = 0.0
	sys["shape"] = Vector3(1.0, 0.0, 0.0)
	return sys


#A strip frame whose left half lies inside a heavy rain storm: with its cloud skirt ending at the frame centre the
#storm's frame share and rain weight are half those of its own half alone; with its radius past the centre the drop
#mask covers the left half only.
static func _case_half(res: Dictionary, sim: MapWeatherSim, t: Vector2) -> void:
	var now: int = CampaignClock.now()
	var rect: Rect2 = Rect2(t - Vector2(600.0, 6.0), Vector2(1200.0, 12.0))
	sim.systems.clear()
	var sys: Dictionary = _round_storm(sim, rect.position + Vector2(600.0 - 360.0 * MapWeatherSim.SKIRT, 6.0))
	var fg: Array = MapWeatherField.frame_grid(rect)
	var pts: PackedVector2Array = fg[0]
	var ws: PackedFloat32Array = fg[1]
	var fl: Dictionary = MapWeatherField.frame_look(sim, pts, ws, now)
	var left_pts: PackedVector2Array = PackedVector2Array()
	var left_ws: PackedFloat32Array = PackedFloat32Array()
	for i: int in pts.size():
		if pts[i].x < rect.get_center().x:
			left_pts.append(pts[i])
			left_ws.append(ws[i])
	var own_fl: Dictionary = MapWeatherField.frame_look(sim, left_pts, left_ws, now)
	var own: Dictionary = MapWeather.frame_look_for(own_fl, 1.0)
	var share: float = float((fl["share"] as Dictionary).get(int(sys["id"]), 0.0))
	var own_share: float = float((own_fl["share"] as Dictionary).get(int(sys["id"]), 0.0))
	var look: Dictionary = MapWeather.frame_look_for(fl, 1.0)
	TestFixtures.check(res, "a storm over half the frame holds half its share and half the sound weight",
		own_share > 0.25 and is_equal_approx(share, own_share * 0.5) and float(own["rain_raw"]) > 0.0
		and is_equal_approx(float(look["rain_raw"]), float(own["rain_raw"]) * 0.5),
		"share %s own share %s rain %s own %s" % [share, own_share, look["rain_raw"], own["rain_raw"]])
	sim.systems.clear()
	_round_storm(sim, rect.position + Vector2(300.0, 6.0))
	look = MapWeather.frame_look_for(MapWeatherField.frame_look(sim, pts, ws, now), 1.0)
	var peak: float = (look["field_peak"] as Vector3).x
	var box: Rect2 = rect.grow_individual(0.0, 594.0, 0.0, 594.0)
	var cells: PackedVector4Array = MapWeatherField.grid_values(sim, box, now, 1.0)
	var wet: float = 0.0
	var total: float = 0.0
	for i: int in pts.size():
		var amount: float = MapWeatherField.read_cells(cells, box, pts[i])[0]
		if smoothstep(0.0, 1.0, clampf(amount / maxf(peak, 0.001), 0.0, 1.0)) > 0.05:
			wet += ws[i]
		total += ws[i]
	TestFixtures.check(res, "a storm over half the frame wets half the precipitation mask",
		peak > 0.0 and is_equal_approx(wet / total, 0.5), "mask %.3f peak %.3f" % [wet / total, peak])


#A thunderstorm well past the frame: no share, no rain, no strikes, no field rain anywhere on screen.
static func _case_off_screen(res: Dictionary, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim,
		cam: MapCamera) -> void:
	MapShot._pose(cam, cam.target(), MapConst.ZOOM_MAX)
	var t: Vector2 = cam.target()
	var rect: Rect2 = MapAtmosphere.framed_ground(cam, cam.ground_y(t))
	sim.systems.clear()
	sim.add_system(&"thunderstorm", t + Vector2(rect.size.x + 2000.0, 0.0), 300.0, 1.0)
	atm.release()
	weather.snap()
	var look: Dictionary = atm.current_look()
	var fs: Array = MapWeatherField.frame_samples(cam)
	var field_rain: float = 0.0
	for p: Vector2 in fs[0] as PackedVector2Array:
		var v: PackedFloat32Array = weather.field.values_at(p)
		field_rain = maxf(field_rain, v[0] if v.size() > 0 else 0.0)
	TestFixtures.check(res, "a storm off screen gives no rain, flashes, strikes, share or field rain",
		float(look["rain"]) == 0.0 and float(look["flash_rate"]) == 0.0 and atm.lightning.sources().is_empty()
		and (weather.last_sample()["share"] as Dictionary).is_empty() and field_rain == 0.0
		and not atm.lightning.is_scheduled(), "look %s/%s field %s" % [look["rain"], look["flash_rate"], field_rain])


#A strike sets the world light centre and radius, centres the screen glow on its projection, and a far one draws none.
static func _case_strike(res: Dictionary, atm: MapAtmosphere, cam: MapCamera) -> void:
	var l: MapLightning = atm.lightning
	var t: Vector2 = cam.target()
	var rect: Rect2 = MapAtmosphere.framed_ground(cam, cam.ground_y(t))
	var at: Vector2 = t + Vector2(rect.size.x * 0.2, 0.0)
	l.strike_at(at, 300.0)
	var st: Vector4 = MapUniforms.last(&"map_strike")
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var px: Vector2 = cam.unproject_position(MapCurve.bend(MapSpace.img_to_world(at, cam.ground_y(at))))
	var g: Vector4 = l.glow()
	TestFixtures.check(res, "a strike lights the world at its own position and radius",
		Vector2(st.x, st.y).is_equal_approx(at) and is_equal_approx(st.z, 300.0) and st.w > 0.0, str(st))
	TestFixtures.check(res, "an on screen strike centres the glow on its screen position right of the target",
		Vector2(g.x, g.y).distance_to(px / size) < 0.001 and g.x > 0.55 and is_equal_approx(g.w, 1.0), str(g))
	var src: Array = [{"pos": at, "rate": 1.0, "r": 300.0}]
	l.set_sources(src, t)
	var near: bool = true
	for k: int in 8:
		l.strike()
		near = near and l.strike_pos().distance_to(at) <= 300.0 * MapLightning.JITTER + 0.01
	TestFixtures.check(res, "a picked strike lands within its jitter of the stormy point", near)
	l.strike_at(t + Vector2(rect.size.x * 4.0, 0.0), 300.0)
	st = MapUniforms.last(&"map_strike")
	var quad: bool = l.screen != null and l.screen.visible
	TestFixtures.check(res, "a far strike draws no screen glow, no sky flash and no frame quad",
		l.glow().w == 0.0 and st.w == 0.0 and not quad, "glow %s strike %s quad %s" % [l.glow(), st, quad])
	var edge: Vector4 = MapLightning.glow_for(Vector2(1.05, 0.5), 0.2, 16.0 / 9.0)
	var off: Vector4 = MapLightning.glow_for(Vector2(3.0, 0.5), 0.2, 16.0 / 9.0)
	TestFixtures.check(res, "a strike just off screen glows at the near edge below full weight, a far one not at all",
		is_equal_approx(edge.x, 1.0) and edge.w > 0.0 and edge.w < MapLightning.EDGE_GLOW and off.w == 0.0,
		"%s %s" % [edge, off])
	l.set_shown(false)
	l.set_shown(true)


#Thunder delay grows and its volume falls with distance; past its reach it is silent.
static func _case_thunder(res: Dictionary) -> void:
	var near: Vector2 = MapWeatherSound.thunder_for(100.0, 300.0)
	var far: Vector2 = MapWeatherSound.thunder_for(1200.0, 300.0)
	var gone: Vector2 = MapWeatherSound.thunder_for(300.0 * MapWeatherSoundTuning.shared().thunder_reach, 300.0)
	TestFixtures.check(res, "thunder delay grows and its volume falls with distance from the camera centre",
		far.x > near.x and far.y < near.y and near.y > 0.9 and gone.y == 0.0, "%s %s %s" % [near, far, gone])
