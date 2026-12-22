class_name MapVehicleDeckCases extends RefCounted
#Trains on the rail profile by bogies, coaches on road bridge decks, the E03 2/7 seam.
const LINE: String = "E03"
const TOL: float = 0.05
const FLAT_Y: float = 87.5 / 255.0 * 160.0
const KEYS: Array = ["rail_profile", "bridge_list", "rail_lines", "vehicle_routes", "vehicle_kits/hashes", "block_nation"]
static func run_all(res: Dictionary, host: Node) -> void:
	if not KEYS.all(func(key: String) -> bool: return MapTestFixtures.require_baked(res, key)): return
	var e: Dictionary = _line(); var pk: MapPicker = MapPicker.new(); pk.levels = MapData.block_level()
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/"); layer.ground = pk.surface_y; layer.decks = MapVehicleGround.load_default()
	var tt: MapVehicleTimetable = MapVehicleTimetable.load_default(); var sp: Vector2i = e["span"]
	var r: int = _route(tt, (e["pts"] as PackedVector2Array)[(sp.x + sp.y) >> 1]) if tt != null and sp.y > 0 else -1
	TestFixtures.check(res, "deck ground, the E03 deck span and its train route load", layer.decks != null and r >= 0,
		"span %s route %d" % [sp, r])
	if layer.decks != null and r >= 0:
		var a: Dictionary = _run(layer, pk, tt._paths[r], tt._cums[r], e, sp.x, sp.y)
		TestFixtures.check(res,
			"deck sag, relief on: bogies on the profile y, car between them, path within 1.5 px of the rail",
			a["bog"] <= TOL and a["rng"] <= TOL and a["off"] <= 1.5, "max path-to-rail %.3f px bogie %.3f range %.3f" % [a["off"],
			a["bog"], a["rng"]] + "; relief off: bogie vs car centre block drop max %.3f (reported)" % a["flat"])
		var b: Dictionary = _run(layer, pk, tt._paths[r], tt._cums[r], e, 250, 299)
		TestFixtures.check(res, "E03 i250-299: bogies on the profile, car in range, front and rear bytes match the pieces",
			b["bog"] <= TOL
			and b["rng"] <= TOL and b["nat"] == "", "bogie %.3f range %.3f bad%s" % [b["bog"], b["rng"], b["nat"]])
		var c: Dictionary = _run(layer, pk, tt._paths[r], tt._cums[r], e, 395, 409)
		var d: Dictionary = _run(layer, pk, tt._paths[r], tt._cums[r], e, 170, 190)
		TestFixtures.check(res, "E03 off the deck: car y is the profile y and surface_y",
			maxf(c["bog"], d["bog"]) <= TOL and maxf(c["surf"],
			d["surf"]) <= TOL, "bogie %.3f %.3f surface %.3f %.3f" % [c["bog"], d["bog"], c["surf"], d["surf"]])
		var cls: String = str(a["cls"]) + str(b["cls"]) + str(c["cls"]) + str(d["cls"]) + _train_pitch_ramp(res, layer)
		cls += _coach_on_decks(res, layer, pk, e); var seen: PackedByteArray = PackedByteArray(); seen.resize(256); seen.fill(0)
		for v: int in MapData.block_nation().get_data() + MapData.block_lift().get_data(): seen[v] = 1
		for v: int in 256: cls += "" if seen[v] == 0 or _rear(((v & 15) << 3) | ((v >> 7) << 7)) == v else " b%d" % v
		TestFixtures.check(res,
			"custom a: wf 0/1, class, rear; unbogied rear = front, pitch 0; coach/bar 0; bytes round-trip", cls == "", cls)
		TestFixtures.check(res, "engine basis x toward the front bogie", maxf(a["fwd"], b["fwd"]) <= 1e-3,
			"%.5f %.5f" % [a["fwd"], b["fwd"]])
	var mt: ShaderMaterial = layer._mats.get("merc|train") as ShaderMaterial; var mm: Variant = layer._mats.get("merc")
	var text: String = FileAccess.get_file_as_string(MapVehicleLayer.SHADER)
	TestFixtures.check(res,
		"shader mixes the rear and front lifts in world y; the train flag is on car materials only;"
		+ " the pivot leans about the water surface",
		text.contains(
		"uniform bool train") and text.contains("mix(lift_offset(rear), lift_offset(v_inst), t)") and text.contains(
		"to_model(planet_tilt(o, v_xz) - o + vec3(0.0, d, 0.0), m0, m1, m2)")
		and text.contains("to_model(planet_lean_y(MODEL_MATRIX[3].y + dl, v_xz), m0, m1, m2)")
		and mt != null and mm is ShaderMaterial and mt.get_shader_parameter(&"train") == true
		and (mm as ShaderMaterial).get_shader_parameter(&"train") == false, "materials %s" % [layer._mats.keys()])
	var runs: Array = BakeRailBridges.nation_runs(e["flat"], sp.x, sp.y, MapData.block_nation()) if sp.y > 0 else []
	var want: Array = (e["deck"] as Array).map(func(pc: Dictionary) -> Dictionary: return {"i0": int(pc["i0"]),
		"i1": int(pc["i1"]), "nation": int(pc["nation"])})
	TestFixtures.check(res, "nation_runs over the E03 span equals the rail_lines deck pieces",
		not want.is_empty() and str(runs) == str(want),
		"%s want %s" % [runs, want])
	MapTestFixtures.drop(layer); pk.free()
static func _rear(w: int) -> int: return ((w >> 3) & 15) | ((w >> 7) << 7)
static func _ramp(x: float) -> float: return clampf(50.0 + 2.5 * (x - 116.0), 50.0, 70.0)
static func _line() -> Dictionary:
	var out: Dictionary = {"flat": PackedFloat32Array(), "ys": PackedFloat32Array(), "pieces": []}
	for ld: Dictionary in (MapData.read_json(MapData.BAKED_DIR + "rail_profile.json") as Dictionary).get("lines", []):
		if str(ld.get("id", "")) == LINE:
			out.merge({"flat": PackedFloat32Array(ld["pts"] as Array), "ys": PackedFloat32Array(ld["y"] as Array)}, true)
	for ld: Dictionary in (MapData.read_json(MapData.BAKED_DIR + "rail_lines.json") as Dictionary).get("lines", []):
		out["pieces"] = ld["pieces"] if str(ld.get("id", "")) == LINE else out["pieces"]
	var f: PackedFloat32Array = out["flat"]
	var deck: Array = (out["pieces"] as Array).filter(func(pc: Dictionary) -> bool: return bool(pc.get("deck", false)))
	return out.merged({"deck": deck, "span": Vector2i(int(deck[0]["i0"]), int(deck[-1]["i1"])) if not deck.is_empty() else
		Vector2i(-1, -1), "pts": PackedVector2Array(range(f.size() >> 1).map(func(j: int) -> Vector2: return Vector2(f[j * 2],
		f[j * 2 + 1])))})
static func _route(tt: MapVehicleTimetable, q: Vector2) -> int:
	var out: Vector2 = Vector2(INF, -1.0); var m: Vector2 = MapSpace.img_to_map(q)
	for i: int in tt.count():
		var d: float = m.distance_to(MapTrainConsist._point(tt._paths[i], tt._cums[i], MapTrainConsist.near(tt._paths[i],
			tt._cums[i], m)))
		out = Vector2(d, float(i)) if str(tt._rows[i].get("kind", "")) == "train" and d < out.x else out
	return int(out.y)
static func _pose(id: int, kind: StringName, img: Vector2, h: float, cars: PackedVector3Array = PackedVector3Array(),
		bog: PackedVector4Array = PackedVector4Array()) -> Dictionary:
	return {"id": id, "kind": kind, "img": img, "heading": h, "moving": false, "state": 0, "entry_id": -1, "livery": "merc",
		"cars": cars, "bogies": bog}
static func _row(layer: MapVehicleLayer, model: StringName, k: int = 0) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array((layer._bufs.get(model, []) as Array).slice(16 * k, 16 * k + 16))
	return out if out.size() == 16 else PackedFloat32Array(range(16).map(func(_i: int) -> float: return NAN))
static func _proj(e: Dictionary, q: Vector2) -> Vector3:
	var pts: PackedVector2Array = e["pts"]; var ys: PackedFloat32Array = e["ys"]; var best: Vector3 = Vector3(INF, NAN, 0.0)
	for j: int in pts.size() - 1:
		var at: Vector2 = Geometry2D.get_closest_point_to_segment(q, pts[j], pts[j + 1])
		var t: float = pts[j].distance_to(at) / maxf(pts[j].distance_to(pts[j + 1]), 1e-6)
		best = Vector3(q.distance_to(at), lerpf(ys[j], ys[j + 1], t), j + t) if q.distance_to(at) < best.x else best
	return best
static func _flat(img: Vector2) -> float:
	var lv: int = MapData.level_at_img(img) & 63
	return 0.0 if lv < 2 else FLAT_Y - (84.0 if lv == 2 else (87.5 if lv == 3 else (lv + 5) * 10.5)) / 255.0 * 160.0
static func _nat_ok(e: Dictionary, s: float, byte: int) -> bool:
	return (e["pieces"] as Array).any(func(pc: Dictionary) -> bool: return (floori(s) + 1 >= int(pc["i0"])
		and floori(s) - 1 < int(pc["i1"]) and int(pc["nation"]) == byte))
static func _run(layer: MapVehicleLayer, pk: MapPicker, path: PackedVector2Array, cum: PackedFloat32Array, e: Dictionary,
		k0: int, k1: int) -> Dictionary:
	var o: Dictionary = {"off": 0.0, "bog": 0.0, "rng": 0.0, "surf": 0.0, "flat": 0.0, "nat": "", "cls": "", "fwd": 0.0}
	var shift: Vector2 = MapSpace.map_to_img(Vector2.ZERO)
	for k: int in range(k0, k1 + 1):
		var front: float = MapTrainConsist.near(path, cum, e["pts"][k] - shift) + MapTrainConsist.offset_px(0) * MapConst.KM_PER_PX
		var cars: PackedVector3Array = MapTrainConsist.place(path, cum, front, MapConst.KM_PER_PX, shift)
		var bog: PackedVector4Array = MapTrainConsist.bogies(path, cum, front, MapConst.KM_PER_PX, shift)
		layer.push([_pose(2000 + k, &"train", Vector2(cars[0].x, cars[0].y), cars[0].z, cars, bog)])
		var row: PackedFloat32Array = _row(layer, &"vh_engine#0|merc")
		var f: Vector2 = Vector2(bog[0].x, bog[0].y); var b: Vector2 = Vector2(bog[0].z, bog[0].w); var m: Vector2 = (f + b) * 0.5
		var pf: Vector3 = _proj(e, f); var pb: Vector3 = _proj(e, b); var h: float = 0.5 * tan(asin(row[4])) * f.distance_to(b)
		var span: Array = Array((e["ys"] as PackedFloat32Array).slice(floori(minf(pf.z, pb.z)), ceili(maxf(pf.z, pb.z)) + 1))
		var w: int = roundi(row[15] * 255.0) if not is_nan(row[7]) and not span.is_empty() else -1
		o["cls"] += "" if w >= 0 and (w & 7) == 2 and _rear(w) == MapData.lift_byte_at_img(b) else " %d:%d" % [k, w]
		if w >= 0:
			o["fwd"] = maxf(o["fwd"], 1.0 - Vector2(row[0], row[8]).normalized().dot((f - b).normalized()))
			o["off"] = maxf(o["off"], maxf(pf.x, pb.x))
			o["bog"] = maxf(o["bog"], maxf(absf(row[7] + h - pf.y), absf(row[7] - h - pb.y)))
			o["rng"] = maxf(o["rng"], maxf(float(span.min()) - row[7], row[7] - float(span.max())))
			o["surf"] = maxf(o["surf"], absf(row[7] - pk.surface_y(m)))
			o["flat"] = maxf(o["flat"], maxf(absf(_flat(m) - _flat(f)), absf(_flat(m) - _flat(b))))
			o["nat"] += "" if _nat_ok(e, pf.z, roundi(row[12] * 255.0)) and _nat_ok(e, pb.z, _rear(w)) else " %d" % k
	return o
static func _coach_on_decks(res: Dictionary, layer: MapVehicleLayer, pk: MapPicker, e: Dictionary) -> String:
	var bad: String = ""
	var list: Array = (MapData.read_json(MapData.BAKED_DIR + "bridge_list.json") as Dictionary).get("bridges", [])
	for j: int in list.size():
		var u: Vector2 = Vector2(float(list[j]["ux"]), float(list[j]["uz"])).normalized()
		var c: Vector2 = Vector2(float(list[j]["cx"]), float(list[j]["cz"]))
		layer.push([_pose(4000 + j, &"coach", c + u * MapVehicleLayer.COACH_BACK, atan2(u.y, u.x)).merged({"moving": true}, true)])
		var top: float = float(list[j]["deck_y"]) + float(list[j]["hump_max"]) - TOL
		bad += "" if _row(layer, &"vh_coach|merc")[7] >= top else " %d body" % j
		for model: StringName in layer._bufs:
			var buf: Array = layer._bufs[model]
			for k: int in buf.size() >> 4:
				var at: Vector2 = MapSpace.world_to_img(Vector3(float(buf[16 * k + 3]), 0.0, float(buf[16 * k + 11])))
				bad += " %d%s" % [j, model] if float(buf[16 * k + 7]) < layer.decks.deck_y(at) - TOL else ""
		var side: Vector2 = c + Vector2(-u.y, u.x) * 10.0
		bad += "" if layer.decks.y_at(side, &"coach", pk.surface_y(side)) == pk.surface_y(side) else " %d side" % j
	var p: Vector2 = (e["pts"] as PackedVector2Array)[255]
	layer.push([_pose(4999, &"coach", p + Vector2(MapVehicleLayer.COACH_BACK, 0.0), 0.0)])
	TestFixtures.check(res,
		"%d road bridges: coach, team bar and horses on the deck; beside it and on E03 i255: ground" % list.size(),
		bad == "" and absf(_row(layer, &"vh_coach|merc")[7] - pk.surface_y(p)) <= 0.01, bad.left(200))
	return "" if _row(layer, &"vh_coach|merc")[15] == 0.0 and _row(layer, &"vh_team_bar")[15] == 0.0 else " coach a"
static func _train_pitch_ramp(res: Dictionary, layer: MapVehicleLayer) -> String:
	var path: PackedVector2Array = PackedVector2Array(range(160).map(func(k: int) -> Vector2: return Vector2(100.0 + k, 100.0)))
	var cum: PackedFloat32Array = PackedFloat32Array(range(160)); var keep: MapVehicleGround = layer.decks
	layer.decks = MapVehicleGround.from_docs({"lines": [{"pts": Array(path).reduce(func(acc: Array, v: Vector2) -> Array: return (
		acc + [v.x, v.y]), []), "y": Array(path).map(func(v: Vector2) -> float: return _ramp(v.x))}]}, {})
	var bad: String = ""
	var cls: String = ""
	var top: float = 0.0
	var prev: PackedFloat32Array = PackedFloat32Array()
	for n: int in range(ceili(MapTrainConsist.length_px() * 2.0), 316):
		var bog: PackedVector4Array = MapTrainConsist.bogies(path, cum, n * 0.5, 1.0, Vector2.ZERO)
		var cars: PackedVector3Array = MapTrainConsist.place(path, cum, n * 0.5, 1.0, Vector2.ZERO)
		layer.push([_pose(6000, &"train", path[0] + Vector2(0.5 * n, 0.0), 0.0, cars, PackedVector4Array() if n == 200 else bog)])
		var now: PackedFloat32Array = PackedFloat32Array()
		var wf: int = ((n - ceili(MapTrainConsist.length_px() * 2.0)) >> 2) & 1
		for i: int in 5:
			var row: PackedFloat32Array = _row(layer, StringName("vh_%s#%d|merc" % [MapTrainConsist.CARS[i], wf]))
			var y: Vector2 = Vector2(minf(_ramp(bog[i].x), _ramp(bog[i].z)), maxf(_ramp(bog[i].x), _ramp(bog[i].z)))
			var w: int = roundi(row[15] * 255.0) if not is_nan(row[15]) else -1
			var cls_ok: bool = w >= 0 and (w & 7) == (MapVehicleLayer.CLASS[i] << 1 | wf)
			if not cls_ok or (n == 200 and not (_rear(w) == roundi(row[12] * 255.0) and row[4] == 0.0)):
				cls += " %d/%d:%d" % [n, i, w]
			top = maxf(top, asin(row[4]) if n != 200 else 0.0)
			now.append_array([row[3], row[7]])
			var pitch: bool = absf(asin(row[4])) <= MapTrainConsist.MAX_PITCH + 0.001 and (y.x != y.y or absf(row[4]) <= 0.001)
			var on_y: bool = row[7] >= y.x - TOL and row[7] <= y.y + TOL
			var slope: bool = prev.size() < 10 or absf(row[7] - prev[i * 2 + 1]) <= 1.275
			var gap: float = 0.0
			if i > 0:
				gap = now[i * 2 - 2] - row[3] - MapTrainConsist.offset_px(i) + MapTrainConsist.offset_px(i - 1)
			if n != 200 and not (pitch and on_y and slope and absf(gap) <= TOL):
				bad += " %d/%d" % [n, i]
		prev = now if n != 200 else PackedFloat32Array()
	layer.decks = keep
	TestFixtures.check(res,
		"pitch within 0.6 and clamps there, 0 when flat, y between the bogies, dy <= 2.55 per px, even spacing", bad
		== "" and absf(top - MapTrainConsist.MAX_PITCH) <= 0.001, "max pitch %.3f bad%s" % [top, bad.left(160)])
	return cls
