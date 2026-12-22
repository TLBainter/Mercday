class_name MapAirHeightCases extends RefCounted
#Airship flight heights: FlightProfile on synthetic ground, the baked airship profile, its poses and merc airship trips.

const STEP: float = 8.0
const GRID_W: int = 64
const CELL: float = 2.0


static func run_all(res: Dictionary, _host: Node) -> void:
	_disc_target(res)
	_water_surface(res)
	_floor_kept(res)
	_slope_kept(res)
	_look_ahead(res)
	_eased_ends(res)
	_stop_dip(res)
	_smoothstep_kernel(res)
	_clipped_leg(res)
	_value_at(res)
	_single_point(res)
	_cap_kept(res)
	_loop_join(res)
	_air_rules(res)
	var routes: bool = MapTestFixtures.require_baked(res, "vehicle_routes")
	var level: bool = MapTestFixtures.require_baked(res, "block_level")
	if not (routes and level):
		return
	var air: Dictionary = _baked_air()
	_baked_profile(res, air)
	_pose_profile(res, air)
	_merc_profile(res)
	_level_bytes_cache(res)


static func _rules() -> FlightProfile.Rules:
	return MapVehicleConst.air_rules()


static func _flat(n: int, top: float) -> PackedVector2Array:
	var g := PackedVector2Array()
	for _k in n:
		g.append(Vector2(top, top))
	return g


static func _at(alt: PackedFloat32Array, length: float, s: float) -> float:
	return FlightProfile.value_at(alt, length, s)


static func _lut() -> PackedFloat32Array:
	var lut := PackedFloat32Array()
	for c in 256:
		lut.append(float(c))
	return lut


#Largest |step| over the spacing, and the first index under the floor of its own top (or -1).
static func _bounds(alt: PackedFloat32Array, ground: PackedVector2Array, d: float) -> Vector2:
	var slope: float = 0.0
	var under: int = -1
	for k in alt.size():
		if under < 0 and alt[k] < ground[k].y + 40.0 - 1e-3:
			under = k
		if k > 0:
			slope = maxf(slope, absf(alt[k] - alt[k - 1]) / d)
	return Vector2(slope, under)


static func _disc_target(res: Dictionary) -> void:
	var grid := PackedByteArray()
	grid.resize(GRID_W * GRID_W)
	grid.fill(50)
	grid[16 * GRID_W + 16] = 130
	var lut: PackedFloat32Array = _lut()
	var g: Vector2 = FlightProfile.disc(Vector2(43.0, 33.0), grid, GRID_W, CELL, lut, 16.0)
	var alt: PackedFloat32Array = FlightProfile.plan(PackedVector2Array([g]), 0.0, PackedVector2Array(), _rules(),
		false)["alt"]
	var want: float = g.x + 0.5 * (g.y - g.x) + 120.0
	var edge: Vector2 = FlightProfile.disc(Vector2(49.0, 33.0), grid, GRID_W, CELL, lut, 16.0)
	var out: Vector2 = FlightProfile.disc(Vector2(49.5, 33.0), grid, GRID_W, CELL, lut, 16.0)
	var off: Vector2 = FlightProfile.disc(Vector2(-4.0, 8.0), grid, GRID_W, CELL, lut, 16.0)
	TestFixtures.check(res, "the target sits clear above the disc mean, pulled half way to its highest tile",
		alt.size() == 1 and absf(alt[0] - want) < 1e-4 and g.y == 130.0 and g.x > 50.0 and edge.y == 130.0
		and out.y == 50.0 and off.y == 50.0 and off.x < 50.0,
		"alt %s want %.4f disc %s edge %s out %s off %s" % [alt, want, g, edge, out, off])


static func _water_surface(res: Dictionary) -> void:
	var lut: PackedFloat32Array = MapSpace.ground_y_lut()
	var water: float = MapSpace.height_to_y(MapConst.WATER_H)
	var low: int = -1
	for c in 256:
		low = c if low < 0 and lut[c] < water - 1e-3 else low
	var land: int = 10
	TestFixtures.check(res, "water counts at its surface", lut.size() == 256 and absf(lut[MapConst.LEVEL_SEA] - water) < 1e-3
		and low < 0 and absf(lut[land] - maxf(MapSpace.level_to_y(land), water)) < 1e-3 and lut[land] > water + 1.0,
		"sea %.3f water %.3f low %d land %.3f" % [lut[MapConst.LEVEL_SEA], water, low, lut[land]])


static func _strip() -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var g := PackedVector2Array()
	for _k in 400:
		var top: float = float(rng.randi_range(0, 40))
		g.append(Vector2(maxf(0.0, top - rng.randf() * 10.0), top))
	g[97] = Vector2(40.0, 150.0)
	g[201] = Vector2(40.0, 150.0)
	return g


static func _strip_stops(g: PackedVector2Array) -> PackedVector2Array:
	return PackedVector2Array([Vector2(800.0, g[100].y), Vector2(1600.0, g[200].y), Vector2(2400.0, g[300].y)])


static func _floor_kept(res: Dictionary) -> void:
	var g: PackedVector2Array = _strip()
	var fp: Dictionary = FlightProfile.plan(g, 399.0 * STEP, _strip_stops(g), _rules(), false)
	var b: Vector2 = _bounds(fp["alt"], g, STEP)
	var rows: PackedVector4Array = fp["stops"]
	var sh: PackedFloat32Array = fp["stop_h"]
	TestFixtures.check(res, "the profile never drops below the floor of the highest tile", int(b.y) < 0
		and int(rows[0].w) & 4 != 0 and rows[0].z > 0.0 and absf(sh[1] - 190.0) < 1e-3 and int(rows[1].w) & 4 == 0
		and int(rows[2].w) & 4 == 0, "under %d rows %s stop_h %s" % [int(b.y), rows, sh])


static func _slope_kept(res: Dictionary) -> void:
	var g: PackedVector2Array = _strip()
	for k in range(340, 400):
		g[k] = Vector2(110.0, 110.0)
	var fp: Dictionary = FlightProfile.plan(g, 399.0 * STEP, _strip_stops(g), _rules(), false)
	var b: Vector2 = _bounds(fp["alt"], g, STEP)
	TestFixtures.check(res, "climbs and descents stay within the slope limit", b.x <= 0.5 + 1e-3 / STEP and int(b.y) < 0,
		"slope %.4f under %d" % [b.x, int(b.y)])


static func _look_ahead(res: Dictionary) -> void:
	var g: PackedVector2Array = _flat(201, 20.0)
	for k in range(100, 113):
		g[k] = Vector2(40.0, 40.0)
	var alt: PackedFloat32Array = FlightProfile.plan(g, 1600.0, PackedVector2Array(), _rules(), false)["alt"]
	var v: Array = [740.0, 960.0, 560.0, 1140.0, 1080.0].map(func(s: float) -> float: return _at(alt, 1600.0, s))
	TestFixtures.check(res, "a rise starts before the ground rises and eases down after it", absf(v[0] - 160.0) < 1e-3
		and absf(v[1] - 160.0) < 1e-3 and absf(v[2] - 140.0) < 1e-3 and absf(v[3] - 140.0) < 1e-3 and v[4] > 141.0,
		str(v))


static func _eased_ends(res: Dictionary) -> void:
	var g: PackedVector2Array = _flat(201, 20.0)
	for k in range(98, 103):
		g[k] = Vector2(70.0, 70.0)
	var alt: PackedFloat32Array = FlightProfile.plan(g, 1600.0, PackedVector2Array(), _rules(), false)["alt"]
	var bad: String = ""
	var ramps: int = 0
	var k: int = 1
	while k < alt.size():
		var sgn: float = signf(alt[k] - alt[k - 1]) if absf(alt[k] - alt[k - 1]) > 0.01 else 0.0
		if sgn == 0.0:
			k += 1
			continue
		var steps := PackedFloat32Array()
		while k < alt.size() and absf(alt[k] - alt[k - 1]) > 0.01 and signf(alt[k] - alt[k - 1]) == sgn:
			steps.append(absf(alt[k] - alt[k - 1]))
			k += 1
		ramps += 1
		var top: float = 0.0
		for st in steps:
			top = maxf(top, st)
		if steps[0] >= 0.25 * top or steps[steps.size() - 1] >= 0.25 * top:
			bad += " ramp %d first %.3f last %.3f top %.3f" % [ramps, steps[0], steps[steps.size() - 1], top]
	TestFixtures.check(res, "each rise and fall eases at both ends", ramps >= 2 and bad == "",
		"%d ramps%s" % [ramps, bad])


static func _stop_dip(res: Dictionary) -> void:
	var g: PackedVector2Array = _flat(201, 20.0)
	var stops := PackedVector2Array([Vector2(1000.0, 20.0)])
	var fp: Dictionary = FlightProfile.plan(g, 1600.0, stops, _rules(), false)
	var alt: PackedFloat32Array = fp["alt"]
	var row: Vector4 = (fp["stops"] as PackedVector4Array)[0]
	var why: String = "row %s at 1000 %.4f 992 %.4f 1008 %.4f 744 %.4f 872 %.4f" % [row, _at(alt, 1600.0, 1000.0),
		_at(alt, 1600.0, 992.0), _at(alt, 1600.0, 1008.0), _at(alt, 1600.0, 744.0), _at(alt, 1600.0, 872.0)]
	var ok: bool = absf(_at(alt, 1600.0, 1000.0) - 60.0) < 1e-4 and absf(_at(alt, 1600.0, 992.0) - 60.0) < 1e-4 \
		and absf(_at(alt, 1600.0, 1008.0) - 60.0) < 1e-4 and absf(row.x - 248.0) < 1e-3 and row.y == row.x \
		and int(row.w) & 1 != 0 and absf(_at(alt, 1600.0, 744.0) - 140.0) < 1e-3 \
		and absf(_at(alt, 1600.0, 872.0) - 100.0) < 1e-3 and _bounds(alt, g, STEP).x <= 0.5 + 1e-3 / STEP
	var low: FlightProfile.Rules = _rules()
	low.clear = 50.0
	var lp: PackedFloat32Array = FlightProfile.plan(g, 1600.0, stops, low, false)["alt"]
	ok = ok and absf(_at(lp, 1600.0, 936.0) - 70.0) < 1e-3 and _at(lp, 1600.0, 968.0) < 70.0 - 1e-3
	TestFixtures.check(res, "the ship lands at its stop floor, holds there and leaves the same way", ok,
		why + " low 936 %.4f 968 %.4f" % [_at(lp, 1600.0, 936.0), _at(lp, 1600.0, 968.0)])


static func _smoothstep_kernel(res: Dictionary) -> void:
	var g: PackedVector2Array = _flat(201, 20.0)
	for k in range(100, 201):
		g[k] = Vector2(60.0, 60.0)
	var r: FlightProfile.Rules = _rules()
	r.slope = 1000.0
	r.look = 60.0
	var alt: PackedFloat32Array = FlightProfile.plan(g, 1600.0, PackedVector2Array(), r, false)["alt"]
	var bad: String = ""
	for x: float in [-48.0, -24.0, 0.0, 24.0, 48.0]:
		var got: float = _at(alt, 1600.0, 740.0 + x)
		var want: float = 140.0 + 40.0 * smoothstep(0.0, 1.0, (x + 64.0) / 128.0)
		bad += "" if absf(got - want) <= 0.4 else " x %.0f got %.3f want %.3f" % [x, got, want]
	TestFixtures.check(res, "a ground step becomes a smoothstep", bad == "", bad)


static func _clipped_leg(res: Dictionary) -> void:
	var g: PackedVector2Array = _flat(101, 20.0)
	var fp: Dictionary = FlightProfile.plan(g, 800.0, PackedVector2Array([Vector2(300.0, 20.0), Vector2(500.0, 80.0)]),
		_rules(), false)
	var alt: PackedFloat32Array = fp["alt"]
	var rows: PackedVector4Array = fp["stops"]
	var b: Vector2 = _bounds(alt, g, STEP)
	TestFixtures.check(res, "a short hop climbs only as far as it can come back down",
		absf(_at(alt, 800.0, 300.0) - 60.0) < 1e-3 and absf(_at(alt, 800.0, 500.0) - 120.0) < 1e-3
		and int(rows[0].w) & 2 != 0 and int(rows[1].w) & 2 != 0 and absf(_at(alt, 800.0, 400.0) - 90.667) < 1e-3
		and int(b.y) < 0 and b.x <= 0.5 + 1e-3 / STEP,
		"300 %.4f 500 %.4f 400 %.4f rows %s slope %.4f under %d" % [_at(alt, 800.0, 300.0), _at(alt, 800.0, 500.0),
		_at(alt, 800.0, 400.0), rows, b.x, int(b.y)])


static func _value_at(res: Dictionary) -> void:
	var a := PackedFloat32Array([0.0, 10.0, 20.0])
	TestFixtures.check(res, "value_at interpolates by path fraction", _at(a, 100.0, 25.0) == 5.0
		and _at(a, 100.0, -5.0) == 0.0 and _at(a, 100.0, 200.0) == 20.0
		and _at(PackedFloat32Array([7.0]), 100.0, 50.0) == 7.0 and is_nan(_at(PackedFloat32Array(), 100.0, 50.0)), "")


static func _single_point(res: Dictionary) -> void:
	var one: PackedVector2Array = FlightProfile.samples(PackedVector2Array([Vector2(5.0, 5.0), Vector2(5.0, 5.0)]), 8.0)
	var fp: Dictionary = FlightProfile.plan(PackedVector2Array([Vector2(20.0, 30.0)]), 0.0,
		PackedVector2Array([Vector2(0.0, 30.0)]), _rules(), false)
	var alt: PackedFloat32Array = fp["alt"]
	var rows: PackedVector4Array = fp["stops"]
	var want: float = minf(maxf(20.0 + 0.5 * 10.0 + 120.0, 30.0 + 40.0), 400.0)
	TestFixtures.check(res, "a zero length path gives one sample", one.size() == 1 and alt.size() == 1
		and absf(alt[0] - want) < 1e-4 and rows.size() == 1 and rows[0] == Vector4.ZERO,
		"samples %d alt %s rows %s" % [one.size(), alt, rows])


static func _cap_kept(res: Dictionary) -> void:
	var r: FlightProfile.Rules = _rules()
	r.cap = 100.0
	var fp: Dictionary = FlightProfile.plan(_flat(201, 20.0), 1600.0, PackedVector2Array([Vector2(800.0, 20.0)]), r,
		false)
	var alt: PackedFloat32Array = fp["alt"]
	var top: float = 0.0
	for v in alt:
		top = maxf(top, v)
	TestFixtures.check(res, "no value exceeds the cap", top <= 100.0 and _at(alt, 1600.0, 800.0) <= 100.0,
		"top %.3f stop %.3f" % [top, _at(alt, 1600.0, 800.0)])


static func _loop_join(res: Dictionary) -> void:
	var g := PackedVector2Array([Vector2(108.0, 108.0), Vector2(130.0, 130.0), Vector2(155.0, 155.0),
		Vector2(108.0, 108.0)])
	var fp: Dictionary = FlightProfile.plan(g, 24.0, PackedVector2Array([Vector2(0.0, 108.0), Vector2(24.0, 108.0)]),
		_rules(), true)
	var alt: PackedFloat32Array = fp["alt"]
	TestFixtures.check(res, "a closed route joins without a jump", absf(alt[0] - alt[3]) < 1e-4
		and absf(_at(alt, 24.0, 0.0) - _at(alt, 24.0, 24.0)) < 1e-4, str(alt))


static func _air_rules(res: Dictionary) -> void:
	var r: FlightProfile.Rules = _rules()
	var got: Array = [r.clear, r.skew, r.floor_clear, r.radius, r.step, r.slope, r.look, r.ease, r.stop_ease, r.cap]
	TestFixtures.check(res, "the map rules hold the policy numbers",
		got == [120.0, 0.5, 40.0, 16.0, 8.0, 0.5, 120.0, 120.0, 60.0, 400.0] and r.ease <= 2.0 * r.look, str(got))


#The baked airship row with its timetable index, profile, image px path, stop px and a fresh profile over level_bytes.
static func _baked_air() -> Dictionary:
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data(MapTestFixtures.baked_json("vehicle_routes"))
	var out: Dictionary = {"t": t, "i": -1}
	if t == null:
		return out
	for i: int in t.count():
		if str(t.row(i).get("kind", "")) == "airship":
			out["i"] = i
	if int(out["i"]) < 0:
		return out
	var r: Dictionary = t.row(int(out["i"]))
	var pts := PackedVector2Array()
	for p: Vector2 in MapSpace.pairs(PackedFloat32Array(r.get("path", []) as Array)):
		pts.append(MapSpace.map_to_img(p))
	var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
	var seg: PackedFloat32Array = PackedFloat32Array(r.get("seg", []) as Array)
	var kms: Array[float] = [0.0, cum[cum.size() - 1]]
	for q: int in seg.size() >> 2:
		if seg[q * 4 + 2] == seg[q * 4 + 3]:
			kms.append(seg[q * 4 + 2])
	kms.sort()
	var stop_px := PackedFloat32Array()
	for km: float in kms:
		var px: float = km / MapConst.KM_PER_PX
		if stop_px.is_empty() or px - stop_px[stop_px.size() - 1] > 0.01:
			stop_px.append(px)
	out["row"] = r
	out["alt"] = PackedFloat32Array(r.get("alt_profile", []) as Array)
	out["cum"] = cum
	out["seg"] = seg
	out["pts"] = pts
	out["stop_px"] = stop_px
	out["length"] = float(cum[cum.size() - 1]) / MapConst.KM_PER_PX
	out["fresh"] = FlightProfile.profile(pts, stop_px, MapData.level_bytes(), MapConst.BLOCKS_X, float(MapConst.BLOCK_PX),
		MapSpace.ground_y_lut(), MapVehicleConst.air_rules(), true)
	return out


#The stop rule at a stop: the fresh stop height within 0.11 when the stop was not raised, else at least it.
static func stop_rule(fresh: Dictionary, m: int, v: float) -> bool:
	var h: float = (fresh["stop_h"] as PackedFloat32Array)[m]
	var raised: bool = int((fresh["stops"] as PackedVector4Array)[m].w) & 4 != 0
	return v >= h - 0.01 if raised else absf(v - h) <= 0.11


#The baked airship row checked against the stop rule for its first stop at its first pose.
static func baked_stop_ok(v: float) -> bool:
	var air: Dictionary = _baked_air()
	return air.has("fresh") and stop_rule(air["fresh"], 0, v)


static func _baked_profile(res: Dictionary, air: Dictionary) -> void:
	if not air.has("row"):
		TestFixtures.check(res, "the baked airship profile covers the loop, stays in range and matches a fresh plan",
			false, "no airship row")
		return
	var alt: PackedFloat32Array = air["alt"]
	var length: float = air["length"]
	var fresh: Dictionary = air["fresh"]
	var ground: PackedVector2Array = fresh["ground"]
	var n: int = ceili(length / 8.0) + 1
	var spacing: float = length / float(maxi(n - 1, 1))
	var bad: String = "" if alt.size() == n and ground.size() == n else "size %d want %d" % [alt.size(), n]
	var slope: float = 0.0
	var diff: float = 0.0
	var fa: PackedFloat32Array = fresh["alt"]
	var patched: bool = MapTerrainPatch.patched_level() != null
	for k: int in mini(alt.size(), ground.size()):
		if alt[k] < ground[k].y + 40.0 - 0.01 or alt[k] > 400.0:
			bad += " k%d %.2f top %.2f" % [k, alt[k], ground[k].y] if bad.length() < 200 else ""
		if k > 0:
			slope = maxf(slope, absf(alt[k] - alt[k - 1]) / spacing)
		if not patched and k < fa.size():
			diff = maxf(diff, absf(alt[k] - fa[k]))
	var ends: bool = alt.size() > 1 and absf(alt[0] - alt[alt.size() - 1]) <= 0.01
	TestFixtures.check(res, "the baked airship profile covers the loop, stays in range and matches a fresh plan",
		bad == "" and ends and slope <= 0.5 + 0.101 / spacing and diff <= 0.11,
		"%s ends %s slope %.4f diff %.4f stops %d" % [bad, ends, slope, diff, (air["stop_px"] as PackedFloat32Array).size()])


static func _pose_profile(res: Dictionary, air: Dictionary) -> void:
	var label: String = "pose alt_y follows the profile and holds the stop height through each dwell"
	if not air.has("row"):
		TestFixtures.check(res, label, false, "no airship row")
		return
	var t: MapVehicleTimetable = air["t"]
	var i: int = air["i"]
	var alt: PackedFloat32Array = air["alt"]
	var cum: PackedFloat32Array = air["cum"]
	var seg: PackedFloat32Array = air["seg"]
	var stop_px: PackedFloat32Array = air["stop_px"]
	var km_end: float = cum[cum.size() - 1]
	var off: float = float((air["row"] as Dictionary).get("offset_min", 0))
	var bad: String = ""
	var holds: int = 0
	for q: int in seg.size() >> 2:
		var t0: float = seg[q * 4]
		var t1: float = seg[q * 4 + 1]
		var hold: bool = seg[q * 4 + 2] == seg[q * 4 + 3]
		var minutes: Array[float] = []
		if hold:
			minutes.append_array([t0 + off, t1 + off])
		else:
			minutes.append((t0 + t1) * 0.5 + off)
		var ys: Array[float] = []
		for mn: float in minutes:
			var p: Dictionary = t.pose_at(i, mn)
			var y: float = float(p.get("alt_y", NAN))
			ys.append(y)
			if not (absf(y - _at(alt, km_end, float(p.get("km", -1.0)))) <= 0.01):
				bad += " q%d m%.1f y %.3f" % [q, mn, y] if bad.length() < 200 else ""
		if not hold:
			continue
		holds += 1
		var px: float = seg[q * 4 + 2] / MapConst.KM_PER_PX
		var m: int = 0
		for j: int in stop_px.size():
			m = j if absf(stop_px[j] - px) < absf(stop_px[m] - px) else m
		if not stop_rule(air["fresh"], m, ys[0]) or absf(ys[0] - ys[1]) > 1e-4:
			bad += " hold q%d stop %d y %.3f/%.3f" % [q, m, ys[0], ys[1]] if bad.length() < 200 else ""
	var flat: MapVehicleTimetable = MapVehicleTimetable.from_data({"vehicles": [{"kind": "airship",
		"path": [0.0, 0.0, 100.0, 0.0], "cum_km": [0.0, MapConst.km(100.0)],
		"seg": [0.0, 10.0, 0.0, 0.0, 10.0, 110.0, 0.0, MapConst.km(100.0)], "cycle_min": 0, "offset_min": 0}]})
	var fy: float = float(flat.pose_at(0, 60.0).get("alt_y", -1.0))
	TestFixtures.check(res, label, holds > 0 and bad == "" and fy == 240.0, "%d holds%s synthetic %.1f" % [holds, bad, fy])


static func _merc_profile(res: Dictionary) -> void:
	var label: String = "a merc airship rises from home and lands at its target"
	var m: MapMercVehicles = MapMercVehicles.new()
	var home: Vector2 = MapPartyLinks.home_img()
	var link: Dictionary = {"target_img": home + Vector2(600.0, 0.0), "mode": "airship", "return_mode": "airship",
		"placed": true}
	var trip: Dictionary = m._make_trip(link, "air")
	var out_path: Dictionary = trip["out"]
	var back_path: Dictionary = trip["back"]
	if not out_path.has("alt_profile") or not back_path.has("alt_profile"):
		TestFixtures.check(res, label, false, "ok %s/%s, no alt_profile" % [out_path.get("ok"), back_path.get("ok")])
		return
	var bad: String = ""
	var fresh: Array[Dictionary] = []
	for p: Dictionary in [out_path, back_path]:
		var pts: PackedVector2Array = p["pts"]
		var length: float = 0.0
		for j: int in range(1, pts.size()):
			length += pts[j - 1].distance_to(pts[j])
		var fp: Dictionary = FlightProfile.profile(pts, PackedFloat32Array([0.0, length]), MapData.level_bytes(),
			MapConst.BLOCKS_X, float(MapConst.BLOCK_PX), MapSpace.ground_y_lut(), MapVehicleConst.air_rules(), false)
		fresh.append(fp)
		bad += "" if fp["alt"] == p["alt_profile"] else " profile differs"
	var run: ActiveRun = ActiveRun.new()
	run.depart_minute = 1000
	m._links[3] = {"entry_id": 3, "run": run}
	m._trips[3] = trip
	var legs: Vector4i = m._legs(3)
	m._links[3]["back_start"] = legs.y + 30
	legs = m._legs(3)
	var hy: float = float(m._pose(3, legs.x - 1).get("alt_y", NAN))
	var ty: float = float(m._pose(3, legs.y).get("alt_y", NAN))
	var my: float = float(m._pose(3, (legs.x + legs.y) >> 1).get("alt_y", NAN))
	var by: float = float(m._pose(3, legs.z).get("alt_y", NAN))
	bad += "" if stop_rule(fresh[0], 0, hy) else " home %.3f" % hy
	bad += "" if stop_rule(fresh[0], 1, ty) else " target %.3f" % ty
	bad += "" if my > hy and my > ty else " mid %.3f" % my
	bad += "" if stop_rule(fresh[1], 0, by) else " back start %.3f" % by
	var coach: Dictionary = m._make_trip({"target_img": home + Vector2(600.0, 0.0), "mode": "caravan",
		"return_mode": "caravan", "placed": true}, "coach")
	m._trips[3] = coach
	var cp: Dictionary = m._pose(3, (legs.x + legs.y) >> 1)
	bad += "" if not (coach["out"] as Dictionary).has("alt_profile") and not cp.has("alt_y") else " coach has alt"
	m = null
	TestFixtures.check(res, label, bad == "", "legs %s home %.3f target %.3f mid %.3f back %.3f%s" % [legs, hy, ty, my,
		by, bad])


static func _level_bytes_cache(res: Dictionary) -> void:
	var label: String = "level bytes follow the guild patch"
	var site: Dictionary = GuildTerrainPatchCases.find_site()
	if site.is_empty():
		TestFixtures.check(res, label, false, "no patch site")
		return
	var o: Vector2 = Vector2(site["origin"])
	var span: Vector2 = Vector2(MapTerrainPatch.RESERVE_PX)
	var pts: Array[Vector2] = [o + span * 0.5, o + span * 0.25, o + span * 0.75, o + Vector2(1.0, 1.0), o + span - Vector2.ONE]
	var bad: String = ""
	MapTerrainPatch.clear()
	bad += _bytes_match(pts, "before")
	MapTerrainPatch.level_site(site["origin"], int(site["lo"]), int(site["hi"]))
	bad += "" if MapTerrainPatch.active() else " patch inactive"
	bad += _bytes_match(pts, "patched")
	MapTerrainPatch.clear()
	bad += _bytes_match(pts, "cleared")
	MapData.reset()
	bad += _bytes_match(pts, "reset")
	TestFixtures.check(res, label, bad == "", bad)


static func _bytes_match(pts: Array[Vector2], tag: String) -> String:
	var bytes: PackedByteArray = MapData.level_bytes()
	var out: String = ""
	for p: Vector2 in pts:
		var b: Vector2i = MapSpace.img_to_block(p)
		var j: int = b.y * MapConst.BLOCKS_X + b.x
		var got: int = bytes[j] if j >= 0 and j < bytes.size() else -1
		out += "" if got == MapData.level_at_img(p) else " %s %s %d/%d" % [tag, p, got, MapData.level_at_img(p)]
	return out
