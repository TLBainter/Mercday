class_name LocationPointCases
#Cases of LocationPointTests; every case starts from reset_all().

static func reset_all() -> void:
	LocationPoint.reset()
	RouteMeasure.reset()
	GenLocation.reset_cache()


static func rng_of(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


#The baked label px of the guild home settlement row, Vector2(-1, -1) when the row is missing.
static func home_px() -> Vector2:
	var ms: MapSettlements = MapSettlements.load_default()
	var idx: int = ms.index_of_key(GenConstants.GUILD_HOME) if ms != null else -1
	if idx < 0:
		return Vector2(-1, -1)
	var rec: Dictionary = ms.record(idx)
	return Vector2(float(rec.get("label_x", -1)), float(rec.get("label_z", -1)))


#Caravan km from home_px() to the capital label of country, rounded; the guild home and its nation are 0, open
#water OPEN_WATER_KM, and DISTANCE_KM (else FAR_KM) when the route cannot be measured.
static func measured_km(country: String) -> int:
	if country == GenConstants.GUILD_HOME or country == GenConstants.GUILD_HOME_NATION:
		return 0
	if country == GenConstants.OPEN_WATER:
		return GenConstants.OPEN_WATER_KM
	if GenLocation.CAPITALS.has(country):
		var px: Vector2 = label_of(str(GenLocation.CAPITALS[country]))
		var m: Dictionary = RouteMeasure.measure(home_px(), px, "caravan") if px.x >= 0.0 else {"ok": false}
		if bool(m["ok"]):
			return roundi(float(m["km"]))
	return int(GenConstants.DISTANCE_KM.get(country, GenConstants.FAR_KM))


#The label px of place, Vector2(-1, -1) when it does not resolve.
static func label_of(place: String) -> Vector2:
	var loc: ResolvedLocation = LocationPoint.resolve(place, rng_of(1))
	return loc.img_px if loc != null else Vector2(-1, -1)


static func check(res: Dictionary, label: String, passed: bool, why: String) -> void:
	TestFixtures.check(res, "location point: " + label, passed, why)


static func brief(loc: ResolvedLocation) -> String:
	if loc == null:
		return "null"
	return "%s %s px %s idx %d region %d nation %d tier %d local %s" % [loc.kind, loc.name, str(loc.img_px),
			loc.settlement_index, loc.region_index, loc.nation, loc.tier, str(loc.local)]


static func same(a: ResolvedLocation, b: ResolvedLocation) -> bool:
	return a != null and b != null and a.kind == b.kind and a.name == b.name and a.loc_name == b.loc_name \
			and a.via_country == b.via_country and a.img_px == b.img_px and a.settlement_index == b.settlement_index \
			and a.region_index == b.region_index and a.nation == b.nation and a.tier == b.tier and a.local == b.local


#The wild_mask byte under image px p, -1 without the bake.
static func mask_bits(p: Vector2) -> int:
	var path: String = MapData.BAKED_DIR + "wild_mask.res"
	var img: Image = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image \
			if ResourceLoader.exists(path) else null
	var data: PackedByteArray = img.get_data() if img != null else PackedByteArray()
	var b: Vector2i = MapSpace.img_to_block(p)
	var size: Vector2i = Vector2i(LocationPoint.RW, LocationPoint.RH)
	if data.size() != size.x * size.y or b.x < 0 or b.y < 0 or b.x >= size.x or b.y >= size.y:
		return -1
	return int(data[b.y * LocationPoint.RW + b.x])


#Every place, with ops held in all of them and tele held in none.
static func _all_places() -> Array[Dictionary]:
	return GenLocation.places(func(_p: String) -> bool: return true, func(_p: String) -> bool: return false)

static func run(res: Dictionary) -> void:
	_home_and_named_settlements(res)
	_station_at_label(res)
	_region_points(res)
	_unresolved_and_country_picks(res)
	_sea_local_and_dungeon(res)
	_copy_fields(res)
	_base_km_route_and_fallback(res)
	_travel_hours_and_band_picks(res)
	_band_lists(res)


static func _home_and_named_settlements(res: Dictionary) -> void:
	reset_all()
	var home: ResolvedLocation = LocationPoint.home()
	check(res, "home() is Kahfald, index 32, local", home.kind == &"home" and home.name == "Kahfald"
			and home.settlement_index == 32 and home.img_px == home_px() and home.local, brief(home))
	reset_all()
	var named: ResolvedLocation = LocationPoint.resolve("Kahfald", rng_of(1))
	check(res, "resolve(Kahfald) equals home() field by field", same(named, LocationPoint.home()), brief(named))
	reset_all()
	var cath: ResolvedLocation = LocationPoint.resolve("Cathistii", rng_of(2))
	check(res, "Cathistii is settlement 34, nation 5, not local, tier 0", cath != null
			and cath.kind == &"settlement" and cath.settlement_index == 34 and cath.nation == 5 and not cath.local
			and cath.tier == 0, brief(cath))


static func _station_at_label(res: Dictionary) -> void:
	reset_all()
	var ms: MapSettlements = MapSettlements.load_default()
	var idx: int = -1
	for i: int in ms.count():
		if idx < 0 and String(ms.record(i).get("kind", "")) == "station" and DataManager.locations.has(ms.name_of(i)):
			idx = i
	var got: ResolvedLocation = LocationPoint.resolve(ms.name_of(idx), rng_of(3)) if idx >= 0 else null
	var rec: Dictionary = ms.record(idx) if idx >= 0 else {}
	var label: Vector2 = Vector2(float(rec.get("label_x", -1)), float(rec.get("label_z", -1)))
	check(res, "a station row with a Locations row resolves at its label", got != null and got.kind == &"station"
			and got.img_px == label, "row %d %s" % [idx, brief(got)])


static func _region_points(res: Dictionary) -> void:
	reset_all()
	var a: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(11))
	var b: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(11))
	var bits: int = mask_bits(a.img_px) if a != null else -1
	check(res, "Abmahr Desert: same point per seed, region 47, wild bit at tier 0", a != null and b != null
			and a.img_px == b.img_px and a.kind == &"region" and a.region_index == 47
			and (a.tier != 0 or (bits >= 0 and (bits & LocationPoint.BIT_WILD) != 0)), "%s bits %d" % [brief(a), bits])
	reset_all()
	var spots: Dictionary = {}
	for s: int in range(1, 9):
		var p: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(s))
		spots[p.img_px if p != null else Vector2.ZERO] = true
	check(res, "eight seeds on Abmahr Desert give 2 or more points", spots.size() >= 2, "%d distinct" % spots.size())


static func _unresolved_and_country_picks(res: Dictionary) -> void:
	reset_all()
	var live: Array[String] = []
	for n: String in ["Umbra", "Hel", "Weird", "Nowhere"]:
		if LocationPoint.resolve(n, rng_of(4)) != null:
			live.append(n)
	check(res, "Umbra, Hel, Weird and Nowhere resolve to null", live.is_empty(), "resolved " + str(live))
	reset_all()
	var kat: ResolvedLocation = LocationPoint.resolve("Kathaya", rng_of(3), "Urban")
	var rec: Dictionary = MapSettlements.load_default().record(kat.settlement_index) if kat != null else {}
	check(res, "Kathaya Urban: plain settlement of nation 6 via country", kat != null and kat.kind == &"settlement"
			and kat.nation == 6 and not bool(rec.get("ruin", true)) and String(rec.get("kind", "")) != "station"
			and kat.via_country and kat.loc_name == "Kathaya", brief(kat))
	reset_all()
	var aer: ResolvedLocation = LocationPoint.resolve("Aerdis", rng_of(5), "")
	check(res, "Aerdis resolves in nation 5 via country", aer != null and aer.nation == 5 and aer.via_country,
			brief(aer))


static func _sea_local_and_dungeon(res: Dictionary) -> void:
	reset_all()
	var sea_a: ResolvedLocation = LocationPoint.resolve("Gledd Sea", rng_of(4))
	var sea_b: ResolvedLocation = LocationPoint.resolve("Gledd Sea", rng_of(9))
	var bits: int = mask_bits(sea_a.img_px) if sea_a != null else -1
	check(res, "Gledd Sea: sea kind, land bit under the point, same point per seed", sea_a != null
			and sea_b != null and sea_a.kind == &"sea" and bits >= 0 and (bits & LocationPoint.BIT_LAND) != 0
			and sea_a.img_px == sea_b.img_px, "%s bits %d" % [brief(sea_a), bits])
	reset_all()
	var almahr: ResolvedLocation = LocationPoint.resolve("Almahr", rng_of(6))
	var km: float = MapConst.km(home_px().distance_to(almahr.img_px)) if almahr != null else 0.0
	var kah: ResolvedLocation = LocationPoint.resolve("Kahfald", rng_of(6))
	check(res, "Kahfald is local, Almahr is not", kah != null and kah.local
			and almahr != null and not almahr.local and km > LocationPoint.LOCAL_KM, "Almahr straight %.1f km" % km)
	reset_all()
	var dungeon: ResolvedLocation = LocationPoint.resolve("Kahfald Dungeons", rng_of(7))
	check(res, "Kahfald Dungeons is a dungeon at the Kahfald label", dungeon != null and dungeon.kind == &"dungeon"
			and dungeon.img_px == home_px(), brief(dungeon))
	reset_all()
	var cyf: ResolvedLocation = LocationPoint.resolve("Cyfrolaef", rng_of(7), "")
	check(res, "Cyfrolaef resolves (no settlement in nation 3); kind and tier logged", cyf != null, brief(cyf))


static func _copy_fields(res: Dictionary) -> void:
	reset_all()
	var src: ResolvedLocation = LocationPoint.resolve("Cathistii", rng_of(2))
	var dup: ResolvedLocation = src.copy() if src != null else null
	check(res, "copy() is a distinct object with equal fields", dup != null and dup != src and same(src, dup),
			brief(dup))


static func _base_km_route_and_fallback(res: Dictionary) -> void:
	reset_all()
	var cap: ResolvedLocation = LocationPoint.resolve("Cathistii", rng_of(5))
	var home: Vector2 = home_px()
	var m: Dictionary = RouteMeasure.measure(home, cap.img_px if cap != null else home, "caravan")
	var got: int = GenLocation.base_km("Aerdis")
	check(res, "base_km(Aerdis) is the measured caravan km to Cathistii, base_km(Kathaya) is 0", bool(m["ok"])
			and got == roundi(float(m["km"])) and GenLocation.base_km("Kathaya") == 0,
			"base %d measured %s" % [got, str(m["km"])])
	reset_all()
	MapData._cache[&"routes"] = null
	var fallback: int = GenLocation.base_km("Aerdis")
	MapData.reset()
	reset_all()
	check(res, "without a route network base_km(Aerdis) falls back to DISTANCE_KM",
			fallback == int(GenConstants.DISTANCE_KM["Aerdis"]), "got %d" % fallback)


static func _travel_hours_and_band_picks(res: Dictionary) -> void:
	reset_all()
	var entry: BoardEntry = BoardEntry.new()
	entry.distance_km = 40
	for key: String in Reachability.MODES:
		entry.mode_minutes[key] = 600
	check(res, "travel_hours reads mode_minutes 600 as 10.0 hours", is_equal_approx(entry.travel_hours(), 10.0),
			str(entry.travel_hours()))
	reset_all()
	var places: Array[Dictionary] = _all_places()
	var rng: RandomNumberGenerator = rng_of(6)
	var bad: Array[String] = []
	for i: int in 100:
		var near: String = str(GenLocation.pick(null, places, 0.0, 1.0, rng)["country"])
		var far: String = str(GenLocation.pick(null, places, 1.0, 0.0, rng)["country"])
		if GenLocation.base_km(near) >= GenConstants.NEAR_KM:
			bad.append("near " + near)
		if GenLocation.base_km(far) <= GenConstants.FAR_KM:
			bad.append("far " + far)
	check(res, "near band picks base_km under NEAR_KM, far band over FAR_KM over 100 draws", bad.is_empty(),
			str(bad.slice(0, 5)))


static func _band_lists(res: Dictionary) -> void:
	reset_all()
	var places: Array[Dictionary] = _all_places()
	var near: Array[String] = []
	var far: Array[String] = []
	var want_near: Array[String] = []
	var want_far: Array[String] = []
	for place: Dictionary in places:
		var place_name: String = str(place["name"])
		_band_into(int(place["km"]), place_name, near, far)
		_band_into(measured_km(place_name), place_name, want_near, want_far)
	check(res, "bands: near and far lists match the caravan km measured from the home label",
			MapData.routes() != null and near.has(GenConstants.GUILD_HOME) and near == want_near and far == want_far
			and not far.is_empty(), "near %s far %s want near %s far %s" % [str(near), str(far), str(want_near),
			str(want_far)])


static func _band_into(km: int, place_name: String, near: Array[String], far: Array[String]) -> void:
	if km < GenConstants.NEAR_KM:
		near.append(place_name)
	elif km > GenConstants.FAR_KM:
		far.append(place_name)
