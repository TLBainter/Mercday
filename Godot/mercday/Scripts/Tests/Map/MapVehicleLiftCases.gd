class_name MapVehicleLiftCases extends RefCounted
#Cases for MapVehicleTests: vehicles, smoke and camp flames carry the block lift byte.

const FLEET: int = 33

static func run_all(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "block_nation"):
		return
	var site: Vector2 = _site()
	var water: Vector2 = _water()
	var wet: bool = water != Vector2.INF
	_nation_bytes(res, site)
	if MapTestFixtures.require_baked(res, "vehicle_kits/hashes"):
		var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
		layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
		_coach_bytes(res, layer, site, water if wet else site, wet)
		_train_car_bytes(res, layer, site)
		_smoke_bytes(res, host, layer, site, water if wet else site, wet)
		_camp_flame_bytes(res, layer, site)
		MapTestFixtures.drop(layer)
	MapTestFixtures.shader_calls(res, "the vehicle shader lifts by v_inst", MapVehicleLayer.SHADER, ["lift_offset(v_inst)"])
static func _site() -> Vector2:
	var ms: MapSettlements = MapSettlements.load_default()
	var rec: Dictionary = ms.record(ms.index_of_key(&"kahfald"))
	return Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))

#First bridge mid cell (cx, cz) over a water-class block, whatever its nation byte; INF when there is none.
static func _water() -> Vector2:
	for b: Dictionary in MapTestFixtures.baked_json("bridge_list").get("bridges", []):
		var p: Vector2 = Vector2(float(b.get("cx", 0.0)), float(b.get("cz", 0.0)))
		if (MapData.level_at_img(p) & 63) < MapConst.LEVEL_SHORE:
			return p
	return Vector2.INF

static func _pose(img: Vector2, kind: StringName, id: int, entry: int) -> Dictionary:
	return {"entry_id": entry, "kind": kind, "img": img, "heading": 0.0, "moving": kind == &"train", "state": 0,
		"id": id, "livery": "merc", "km": 0.0}

#Custom r of instance k of a model in the last push, as a byte; -1 when the row is absent.
static func _r(layer: MapVehicleLayer, model: StringName, k: int = 0) -> int:
	var a: Array = layer._bufs.get(model, [])
	return roundi(float(a[16 * k + 12]) * 255.0) if a.size() >= 16 * (k + 1) else -1

static func _nation_bytes(res: Dictionary, site: Vector2) -> void:
	var b: int = MapData.nation_byte_at_img(site)
	TestFixtures.check(res, "Kahfald byte is nation 6 and equals nation_at_img", (b & MapData.NATION_MASK) == 6
		and (b & MapData.NATION_MASK) == MapData.nation_at_img(site), "byte %d" % b)
	var bad: String = ""
	for k: int in 64:
		var p: Vector2 = Vector2(float(MapConst.IMG_W) * ((k & 7) + 0.5) / 8.0, float(MapConst.IMG_H) * ((k >> 3) + 0.5) / 8.0)
		bad += "" if (MapData.nation_byte_at_img(p) & MapData.NATION_MASK) == MapData.nation_at_img(p) else " %d" % k
	var data: PackedByteArray = MapData.block_nation().get_data()
	var first: int = -1
	for id: int in 12:
		var j: int = data.find(128 + id)
		first = j if j >= 0 and (first < 0 or j < first) else first
	var w: int = MapData.block_nation().get_width()
	var at: Vector2 = Vector2((first % w + 0.5) * MapConst.BLOCK_PX, (floori(float(first) / float(w)) + 0.5) * MapConst.BLOCK_PX)
	TestFixtures.check(res, "64 grid samples mask to nation_at_img; an islet block reports bit 7", bad == ""
		and (first < 0 or (MapData.nation_byte_at_img(at) & 128) != 0), bad + (" no islet block" if first < 0 else " islet %s" % at))

static func _coach_bytes(res: Dictionary, layer: MapVehicleLayer, site: Vector2, water: Vector2, wet: bool) -> void:
	layer.push([_pose(site, &"coach", 1, -1)])
	var got: Array[int] = [_r(layer, &"vh_coach|merc"), _r(layer, &"vh_team_bar"), _r(layer, &"vh_horse#2"),
		_r(layer, &"vh_horse#2", 1)]
	var fleet: Array[Dictionary] = []
	for i: int in FLEET:
		fleet.append(_pose(site + Vector2(float(i), 0.0), &"coach", i + 1, -1))
	var t0: int = Time.get_ticks_usec()
	for i: int in 100:
		layer.push(fleet)
	var us: float = float(Time.get_ticks_usec() - t0) / 100.0
	TestFixtures.check(res, "coach, team bar and both horses: nation 6", got == [6, 6, 6, 6],
		"%s %d coaches %.0f us" % [got, FLEET, us])
	layer.push([_pose(water, &"coach", FLEET + 1, -2)])
	var coach: int = MapData.lift_byte_at_img(water - Vector2(MapVehicleLayer.COACH_BACK, 0.0))
	var team: int = MapData.lift_byte_at_img(water - Vector2(MapVehicleLayer.TEAM_BACK, 0.0))
	TestFixtures.check(res, "bridge water cell: coach and team bar carry the byte of their own img", wet and coach
		== _r(layer, &"vh_coach|merc") and team == _r(layer, &"vh_team_bar"), "water %s byte %d coach %d team %d%s" % [
		water, MapData.lift_byte_at_img(water), coach, team, "" if wet else " no water-class bridge cell"])

static func _train_car_bytes(res: Dictionary, layer: MapVehicleLayer, site: Vector2) -> void:
	var p: Dictionary = _pose(site, &"train", 900, 0)
	layer.push([p])
	var acc: float = 0.0
	var bad: String = ""
	for car: StringName in MapVehicleLayer.TRAIN:
		var at: Vector3 = layer._behind(p, (acc + float(MapVehicleLayer.LEN[car]) / 2.0) * MapVehicleLayer.KP)
		acc += float(MapVehicleLayer.LEN[car]) + MapVehicleLayer.GAP
		var want: int = MapData.lift_byte_at_img(Vector2(at.x, at.y))
		var got: int = _r(layer, StringName("vh_%s#0|merc" % car))
		bad += "" if got == want else " %s %d(want %d)" % [car, got, want]
	TestFixtures.check(res, "all 5 train cars carry the byte of their own img", bad == "", bad)

static func _smoke_bytes(res: Dictionary, host: Node, layer: MapVehicleLayer, site: Vector2, water: Vector2, wet: bool) -> void:
	var smoke: MapSmoke = MapTestFixtures.node(host, MapSmoke.new()) as MapSmoke
	smoke.setup(layer.mesh(&"vh_puff"), layer.material_for("", true), null)
	smoke.spawn(site, 0.0, 0.0)
	smoke.spawn(water, 0.0, 0.0)
	smoke._process(0.016)
	var a: int = roundi(smoke._buf[12] * 255.0)
	var b: int = roundi(smoke._buf[28] * 255.0)
	TestFixtures.check(res, "two puffs carry the bytes of their spawn points", wet and smoke.live() == 2
		and a == MapData.lift_byte_at_img(site) and b == MapData.lift_byte_at_img(water), "live %d bytes %d %d%s" % [
		smoke.live(), a, b, "" if wet else " no water-class bridge cell"])
	MapTestFixtures.drop(smoke)

static func _camp_flame_bytes(res: Dictionary, layer: MapVehicleLayer, site: Vector2) -> void:
	var rail: Image = layer.rail
	var river: Image = layer._river
	var trail: Image = layer.trail
	var pond: Image = layer.pond
	var decks: MapVehicleGround = layer.decks
	layer.level = func(_q: Vector2) -> int: return 10
	layer.rail = null
	layer._river = null
	layer.trail = null
	layer.pond = null
	layer.decks = null
	layer.clear_camp_cache()
	layer.push([_pose(site, &"coach", 4, 3).merged({"state": MapVehicleConst.State.OUT}, true)])
	var fire: Vector2 = layer.camps_all()[0] if layer.camps_all().size() == 1 else Vector2.INF
	var r: int = _r(layer, &"fire_brazier")
	TestFixtures.check(res, "camp flame card carries the byte of its own img", fire != Vector2.INF
		and r == MapData.lift_byte_at_img(fire) and (r & MapData.NATION_MASK) == 6, "byte %d" % r)
	layer.rail = rail
	layer._river = river
	layer.trail = trail
	layer.pond = pond
	layer.decks = decks
	layer.level = Callable()
	layer.clear_camp_cache()
