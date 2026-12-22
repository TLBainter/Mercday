class_name LocationPointTests
#LocationPoint, RouteMeasure, GenLocation.base_km on the baked map; more cases in LocationPointCases and TrainSlotCases.

#The nine country capitals: Kathaya and Kahfald map to home; Cipex is the largest city of Suorr, not a capital.
const COUNTRIES: Array[String] = ["Aerdis", "Aldurstein", "Miliim", "Zukei", "Copari", "Suorr", "Rossade", "Buern",
	"Vaernebo"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	LocationPointCases.run(res)
	_zero_and_day_minutes(res)
	_capitals_by_caravan(res)
	_train_legs(res)
	_air_teleport_repeat(res)
	_far_settlement_train(res)
	_walk_shapes(res)
	_walled_areas(res)
	TrainSlotCases.run(res)
	return TestFixtures.summarize(res, "LOCATION POINT")


static func _check(res: Dictionary, label: String, passed: bool, why: String) -> void:
	LocationPointCases.check(res, label, passed, why)


static func _zero_and_day_minutes(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var same: Dictionary = RouteMeasure.measure(home, home, "caravan")
	_check(res, "a point to itself is ok, 0 km, 0 minutes, no legs", bool(same["ok"]) and float(same["km"]) == 0.0
			and int(same["minutes"]) == 0 and (same["legs"] as Array).is_empty(), str(same))
	LocationPointCases.reset_all()
	var got: Array[int] = [RouteMeasure.minutes_for(45.0, "caravan"), RouteMeasure.minutes_for(30.0, "foot"),
			RouteMeasure.minutes_for(250.0, "train"), RouteMeasure.minutes_for(900.0, "teleport")]
	_check(res, "minutes_for: one day of km is 1440 minutes, teleport 0", got == [1440, 1440, 1440, 0], str(got))


#Caravan and train legs carry no walk shape; rerated keeps a walk leg's pts, w and parts and prices minutes from w.
static func _walk_shapes(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var cath: Vector2 = LocationPointCases.label_of("Cathistii")
	var shaped: Array[String] = []
	for mode: String in ["caravan", "horse", "train"]:
		for leg: Dictionary in (RouteMeasure.measure(home, cath, mode)["legs"] as Array):
			if leg.has("pts") or leg.has("w") or leg.has("parts"):
				shaped.append(mode)
	_check(res, "caravan, horse and train legs carry no walk pts, w or parts", shaped.is_empty(), str(shaped))
	var pts: PackedVector2Array = PackedVector2Array([home, home + Vector2(4.0, 0.0), home + Vector2(4.0, 6.0)])
	var w: PackedFloat32Array = PackedFloat32Array([0.0, 30.0, 75.0])
	var walk: Dictionary = {"mode": &"off", "rate_key": "foot", "km": 10.0, "minutes": 3600, "from_node": -1,
		"to_node": -1, "from_img": pts[0], "to_img": pts[2], "pts": pts, "w": w, "parts": {FootCost.FLAT: 10.0}}
	var base: Dictionary = {"ok": true, "reason": "", "legs": [walk]}
	var out: Dictionary = RouteMeasure.rerated(base, "horse")
	var leg: Dictionary = (out["legs"] as Array)[0]
	_check(res, "rerated keeps a walk leg's pts, w and parts and prices minutes from its weighted km",
		leg.get("pts") == pts and leg.get("w") == w and leg.get("parts") == walk["parts"]
		and int(leg["minutes"]) == RouteMeasure.minutes_for(75.0, "horse") and int(out["minutes"]) == int(leg["minutes"]),
		str(leg))


#Areas that lie in the walled nation and another one resolve to no point inside it (or to null) over 200 seeded draws
#each, cache no point inside it and repeat a seed exactly; a null one is flagged by shut_out_fixed(); the walled nation
#by name still resolves inside it.
static func _walled_areas(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var closed: String = MapNations.short_name_of(MapCyfrolaefTable.NATION)
	var areas: Array[String] = []
	for key: String in DataManager.locations.keys():
		var loc: LocationData = DataManager.locations[key] as LocationData
		var countries: Array[String] = GenLocation.countries_of(key)
		if loc != null and loc.location_type == "Area" and countries.has(closed) and countries.size() > 1:
			areas.append(key)
	var inside: Array[String] = []
	var kept: Array[String] = []
	var unflagged: Array[String] = []
	var flagged: int = 0
	for area: String in areas:
		for seed_value: int in range(1, 201):
			var p: ResolvedLocation = LocationPoint.resolve(area, LocationPointCases.rng_of(seed_value), "")
			if p != null and MapData.nation_at_img(p.img_px) == MapCyfrolaefTable.NATION:
				inside.append("%s seed %d" % [area, seed_value])
		var again: Array[ResolvedLocation] = [LocationPoint.resolve(area, LocationPointCases.rng_of(7), ""),
			LocationPoint.resolve(area, LocationPointCases.rng_of(7), "")]
		var same: bool = (again[0] == null and again[1] == null) or (again[0] != null and again[1] != null
			and again[0].img_px == again[1].img_px)
		var cached: ResolvedLocation = LocationPoint._cache.get(area, null) as ResolvedLocation
		if (cached != null and MapData.nation_at_img(cached.img_px) == MapCyfrolaefTable.NATION) or not same:
			kept.append(area)
		if again[0] == null:
			if LocationPoint.shut_out_fixed(area):
				flagged += 1
			elif LocationPoint._region_index(area) < LocationPoint.WATER_REGIONS:
				unflagged.append(area)
	_check(res, "areas shared with the walled nation never resolve inside it (%d areas)" % areas.size(),
		not areas.is_empty() and inside.is_empty(), ", ".join(PackedStringArray(inside.slice(0, 8))))
	_check(res, "a shared area caches no point inside the walled nation and repeats a seed exactly",
		not areas.is_empty() and kept.is_empty(), str(kept))
	_check(res, "a shared fixed area that resolves to null is one whose fixed point lies in the walled nation (%d)"
		% flagged, flagged > 0 and unflagged.is_empty(), str(unflagged))
	var cyf: ResolvedLocation = LocationPoint.resolve(closed, LocationPointCases.rng_of(7), "")
	_check(res, "the walled nation by name resolves inside it", cyf != null
		and MapData.nation_at_img(cyf.img_px) == MapCyfrolaefTable.NATION, LocationPointCases.brief(cyf))


static func _capitals_by_caravan(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var short: Array[String] = []
	var sums: Array[String] = []
	for country: String in COUNTRIES:
		var px: Vector2 = LocationPointCases.label_of(str(GenLocation.CAPITALS[country]))
		var m: Dictionary = RouteMeasure.measure(home, px, "caravan")
		var km: float = float(m["km"])
		print("location-point %s km %.1f caravan_days %.1f min %d" % [country, km, km / MapVehicleConst.COACH_KM_PER_DAY,
				int(m["minutes"])])
		if px.x < 0.0 or not bool(m["ok"]) or km < 0.8 * MapConst.km(home.distance_to(px)):
			short.append("%s px %s ok %s km %.1f" % [country, str(px), str(m["ok"]), km])
		var leg_km: float = 0.0
		var leg_min: int = 0
		for leg: Dictionary in (m["legs"] as Array):
			leg_km += float(leg["km"])
			leg_min += int(leg["minutes"])
		if not is_equal_approx(leg_km, km) or leg_min != int(m["minutes"]):
			sums.append("%s %.3f/%.3f %d/%d" % [country, leg_km, km, leg_min, int(m["minutes"])])
	_check(res, "caravan home to each of nine capitals is ok and at least 0.8 of the straight km", short.is_empty(),
			str(short))
	_check(res, "leg km and minutes sum to the result for each capital", sums.is_empty(), str(sums))


static func _train_legs(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var m: Dictionary = RouteMeasure.measure(home, Vector2(2854, 1547), "train")
	var head: float = 0.0
	var rail_km: float = 0.0
	var rails: int = 0
	for leg: Dictionary in (m["legs"] as Array):
		rails += 1 if leg["mode"] == &"rail" else 0
		rail_km += float(leg["km"]) if leg["mode"] == &"rail" else 0.0
		head += float(leg["km"]) if rails == 0 else 0.0
	print("location-point train Sierra head km %.1f rail km %.1f" % [head, rail_km])
	_check(res, "train home to Sierra Station is ok with one rail leg", bool(m["ok"]) and rails == 1,
			"ok %s rails %d legs %d" % [str(m["ok"]), rails, (m["legs"] as Array).size()])
	LocationPointCases.reset_all()
	var kahf: Dictionary = RouteMeasure.measure(home, Vector2(3054, 1390), "train")
	_check(res, "train from home to a point without a station nearby is not ok with reason no_rail",
			not bool(kahf["ok"]) and str(kahf["reason"]) == "no_rail", "ok %s %s" % [str(kahf["ok"]), kahf["reason"]])


static func _far_settlement_train(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var net: RouteNetwork = MapData.routes()
	var ms: MapSettlements = MapSettlements.load_default()
	var far: int = _far_from_station(net, ms)
	var frec: Dictionary = ms.record(far) if far >= 0 else {}
	var out: Dictionary = {} if far < 0 else RouteMeasure.measure(home, Vector2(float(frec["label_x"]),
			float(frec["label_z"])), "train")
	var rail: bool = (out.get("legs", []) as Array).any(func(leg: Dictionary) -> bool: return leg["mode"] == &"rail")
	var why: String = "settlement %d ok %s reason %s rail %s km %.1f" % [far, str(out.get("ok", false)),
			str(out.get("reason", "")), str(rail), float(out.get("km", 0.0))]
	print("location-point train far " + why)
	_check(res, "train to a settlement over 50 km from any station: ok has a rail leg, else no_rail or no_station",
			far >= 0 and (rail if bool(out.get("ok", false)) else str(out.get("reason", "")) in ["no_rail", "no_station"]),
			why)



#The first settlement that is no station and lies over 50 km from every station; -1 when none does.
static func _far_from_station(net: RouteNetwork, ms: MapSettlements) -> int:
	if net == null or ms == null:
		return -1
	for i: int in ms.count():
		var rec: Dictionary = ms.record(i)
		var px: Vector2 = Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0)))
		var st: int = net.nearest_node(MapSpace.img_to_map(px), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
		var node: RouteNode = net.node(st) if st >= 0 else null
		var gap: float = INF if node == null else MapSpace.map_to_img(Vector2(node.pos.x, node.pos.z)).distance_to(px)
		if String(rec.get("kind", "")) != "station" and gap > MapConst.px_of_km(50.0):
			return i
	return -1

static func _air_teleport_repeat(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = LocationPointCases.home_px()
	var cath: Vector2 = LocationPointCases.label_of("Cathistii")
	var air: Dictionary = RouteMeasure.measure(home, cath, "airship")
	var legs: Array = air["legs"]
	var want: float = MapConst.km(home.distance_to(cath)) * RouteMeasure.OFF_NET_MULT
	var tele: Dictionary = RouteMeasure.measure(home, cath, "teleport")
	_check(res, "airship home to Cathistii is one air leg at the straight km, teleport takes 0 minutes",
			cath.x >= 0.0 and bool(air["ok"]) and legs.size() == 1 and (legs[0] as Dictionary)["mode"] == &"air"
			and is_equal_approx(float(air["km"]), want) and int(tele["minutes"]) == 0,
			"km %s want %.1f" % [str(air["km"]), want])
	LocationPointCases.reset_all()
	var a: Dictionary = RouteMeasure.measure(home, cath, "caravan")
	var b: Dictionary = RouteMeasure.measure(home, cath, "caravan")
	RouteMeasure.reset()
	var c: Dictionary = RouteMeasure.measure(home, cath, "caravan")
	_check(res, "repeat and post-reset measures are equal", bool(a["ok"]) and a["km"] == b["km"] and a["km"] == c["km"]
			and a["minutes"] == c["minutes"], "%s %s %s" % [str(a["km"]), str(b["km"]), str(c["km"])])
	LocationPointCases.reset_all()
	var boat: Dictionary = RouteMeasure.measure(home, cath, "boat")
	_check(res, "an unknown mode is not ok with reason mode", not bool(boat["ok"]) and str(boat["reason"]) == "mode",
			str(boat["reason"]))
	LocationPointCases.reset_all()
	var alc: Dictionary = RouteMeasure.measure(home, Vector2(3096, 1341), "caravan")
	print("location-point Alcazar Central Station caravan km %.1f" % float(alc["km"]))
	_check(res, "caravan home to Alcazar Central Station measures", bool(alc["ok"]),
			"km %.1f" % float(alc["km"]))
