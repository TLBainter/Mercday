class_name LocationPointCases
#Cases of LocationPointTests; every case starts from reset_all().

#Targets of the trip start case: the capital labels away from the guild home.
const START_PLACES: Array[String] = ["Cathistii", "Austyg", "Makaliim", "Chein", "Rausa", "Cidmolha", "Flykst",
	"Beldapor", "Okun"]
#Half width in blocks of the window the trip start case scans for home element blocks.
const SCAN_BLOCKS: int = 160
#Settlement index of Kahfald, the guild home.
const HOME_CITY_INDEX: int = 32
#Regions row of Abmahr Desert, the region the wild pool case draws from.
const WILD_REGION: int = 47
#Real map counts of the trip start case: capital starts away from the closest edge point and not at the hall point,
#capital starts at the hall point and home city element blocks.
const START_SNAPPED: int = 1
const START_HALL: int = 0
const HOME_BLOCKS: int = 2708
#Ring of targets round the hall: count, radius in px and the starts moved off an edge point that cannot be walked.
const RING_STEPS: int = 72
const RING_PX: float = 300.0
const RING_MOVED: int = 4
#Real map counts of the edge fallback case over the capital targets and the ring: closest edge points that snap, closest
#edge points with no walk block near them, and those that start from a next edge point.
const EDGE_KEPT: int = 71
const EDGE_FELL: int = 10
const EDGE_NEXT: int = 9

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


#Caravan km from the caravan trip start toward the capital label of country, rounded; the guild home and its nation are 0,
#open water OPEN_WATER_KM, and DISTANCE_KM (else FAR_KM) when the route cannot be measured.
static func measured_km(country: String) -> int:
	if country == GenConstants.GUILD_HOME or country == GenConstants.GUILD_HOME_NATION:
		return 0
	if country == GenConstants.OPEN_WATER:
		return GenConstants.OPEN_WATER_KM
	if GenLocation.CAPITALS.has(country):
		var px: Vector2 = label_of(str(GenLocation.CAPITALS[country]))
		var m: Dictionary = {"ok": false}
		if px.x >= 0.0:
			m = RouteMeasure.measure(LocationPoint.trip_start(px, "caravan"), px, "caravan")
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
	_wild_pool(res)
	_unresolved_and_country_picks(res)
	_sea_local_and_dungeon(res)
	_copy_fields(res)
	_base_km_route_and_fallback(res)
	_home_nation_km_is_posting_km(res)
	_travel_hours_and_band_picks(res)
	_band_lists(res)
	_trip_starts(res)
	_edge_fallback(res)


static func _home_and_named_settlements(res: Dictionary) -> void:
	reset_all()
	var home: ResolvedLocation = LocationPoint.home()
	check(res, "home() is Kahfald, index 32, local", home.kind == &"home" and home.name == "Kahfald"
			and home.settlement_index == HOME_CITY_INDEX and home.img_px == home_px() and home.local, brief(home))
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


#Draws of Abmahr Desert against the baked pool of its region, a table holding a copy of that pool and an empty table.
static func _wild_pool(res: Dictionary) -> void:
	reset_all()
	LocationPoint.use_pool(null)
	var t: TripAccess = TripAccess.load_index()
	var loads: int = TripAccess.shard_loads()
	var pts: PackedVector2Array = t.pool_points(WILD_REGION) if t != null else PackedVector2Array()
	var tiers: PackedInt32Array = t.pool_tiers(WILD_REGION) if t != null else PackedInt32Array()
	var off: Array[String] = []
	for s: int in range(1, 9):
		var p: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(s))
		var k: int = pts.find(p.img_px) if p != null else -1
		if k < 0 or p.tier != tiers[k] or p.region_index != WILD_REGION:
			off.append(brief(p) if p != null else "null")
	check(res, "wild: a region draw returns one of its %d pool points" % TripAccess.POOL_SIZE,
			pts.size() == TripAccess.POOL_SIZE and off.is_empty(), "pool %d off %s" % [pts.size(), str(off)])
	check(res, "shards: a pool draw loads no shard", t != null and TripAccess.shard_loads() == loads,
			"%d shard loads" % (TripAccess.shard_loads() - loads))
	var copy: TripAccess = TripAccess.new()
	for k: int in pts.size():
		copy.add_pool_point(WILD_REGION, pts[k], tiers[k])
	LocationPoint.use_pool(copy)
	var a: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(21))
	var b: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(21))
	var spots: Dictionary = {}
	for s: int in range(1, 9):
		var p: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(s))
		spots[p.img_px if p != null else Vector2.ZERO] = true
	check(res, "wild: the same seed gives the same point", a != null and b != null and a.img_px == b.img_px
			and pts.has(a.img_px) and spots.size() >= 2, "%s; %d distinct" % [brief(a), spots.size()])
	LocationPoint.use_pool(TripAccess.new())
	var rec: Dictionary = MapRegion.load_default().record(WILD_REGION)
	var anchor: Vector2 = Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))
	var c: ResolvedLocation = LocationPoint.resolve("Abmahr Desert", rng_of(11))
	check(res, "wild: an empty pool falls to the region anchor", c != null and c.tier == 2 and c.img_px == anchor
			and c.region_index == WILD_REGION, "%s anchor %s" % [brief(c), str(anchor)])
	LocationPoint.use_pool(null)
	reset_all()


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
	var target: Vector2 = cap.img_px if cap != null else home_px()
	var start: Vector2 = LocationPoint.trip_start(target, "caravan")
	var m: Dictionary = RouteMeasure.measure(start, target, "caravan")
	var got: int = GenLocation.base_km("Aerdis")
	check(res, "country km: measured from the caravan trip start; base_km(Kathaya) is 0", bool(m["ok"])
			and start != home_px() and got == roundi(float(m["km"])) and GenLocation.base_km("Kathaya") == 0,
			"base %d measured %s start %s" % [got, str(m["km"]), str(start)])
	reset_all()
	MapData._cache[&"routes"] = null
	var fallback: int = GenLocation.base_km("Aerdis")
	MapData.reset()
	reset_all()
	check(res, "without a route network base_km(Aerdis) falls back to DISTANCE_KM",
			fallback == int(GenConstants.DISTANCE_KM["Aerdis"]), "got %d" % fallback)


static func _home_nation_km_is_posting_km(res: Dictionary) -> void:
	reset_all()
	var nation: String = GuildHallState.nation_name()
	var shown: String = ""
	var point: ResolvedLocation = null
	var want: int = -1
	for key: String in DataManager.locations.keys():
		if key == nation or key == GuildHallState.place_name() or GenLocation.countries_of(key) != [nation]:
			continue
		var candidate: ResolvedLocation = LocationPoint.resolve(key, rng_of(hash(key)))
		if candidate != null and GenPosting.measured_km(candidate) > 0:
			shown = key
			point = candidate
			want = GenPosting.measured_km(candidate)
			break
	var got: int = GenLocation.base_km(nation, shown)
	check(res, "home nation km: equals GenPosting.measured_km of the same point", point != null and want > 0 and got == want,
			"shown %s got %d want %d" % [shown, got, want])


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
			MapData.routes() != null and near.has(GenConstants.GUILD_HOME_NATION) and near == want_near and far == want_far
			and not far.is_empty(), "near %s far %s want near %s far %s" % [str(near), str(far), str(want_near),
			str(want_far)])


static func _band_into(km: int, place_name: String, near: Array[String], far: Array[String]) -> void:
	if km < GenConstants.NEAR_KM:
		near.append(place_name)
	elif km > GenConstants.FAR_KM:
		far.append(place_name)

#Foot, caravan and horse trips start on the home zone edge closest to the target by straight distance (a full scan
#of the home element blocks round the hall), snapped to a walk block; when no walk block lies near that edge point the
#next closest edge point starts the trip, the hall point when none has a walk block near it; the airship starts at the
#home city label and the train at the hall point.
static func _trip_starts(res: Dictionary) -> void:
	reset_all()
	var zone: MapTownZone = MapTownZone.load_default()
	var hall: Vector2 = LocationPoint.home().img_px
	if zone == null or not MapData.has_bake():
		TestFixtures.skip(res, "location point: trip starts", "no town zone bake")
		return
	var idx: int = LocationPoint.home_city()
	var blocks: Array[Vector2i] = _scanned_blocks(zone, hall, idx)
	check(res, "the home city is Kahfald and its flood finds every scanned element block",
		idx == HOME_CITY_INDEX and blocks.size() == HOME_BLOCKS and LocationPoint.home_blocks() == blocks,
		"idx %d scanned %d flood %d" % [idx, blocks.size(), LocationPoint.home_blocks().size()])
	var bad: Array[String] = []
	var snapped: int = 0
	var unwalked: int = 0
	var targets: Array[Vector2] = []
	for place: String in START_PLACES:
		targets.append(label_of(place))
	for t: Vector2 in targets:
		var want: float = INF
		for b: Vector2i in blocks:
			want = minf(want, _block_dist(b, t))
		var edge: Vector2 = LocationPoint.zone_edge(t)
		var start: Vector2 = LocationPoint.trip_start(t, "foot")
		var on_edge: bool = absf(zone.dist_px(edge) - MapTownZone.ZONE_PX) < 0.01
		var closest: bool = absf(edge.distance_to(t) - (want - MapTownZone.ZONE_PX)) < 0.01
		var snap: Vector2i = RouteMeasure.snap_block(edge)
		var moved: bool = snap == MapSpace.img_to_block(start) and snap != MapSpace.img_to_block(edge)
		var walk: bool = start == edge or moved or snap.x < 0
		snapped += 0 if start == edge or start == hall else 1
		unwalked += 1 if start == hall else 0
		var same: bool = LocationPoint.trip_start(t, "caravan") == start and LocationPoint.trip_start(t, "horse") == start
		if not (on_edge and closest and walk and same):
			bad.append("%s edge %s want %.2f got %.2f start %s" % [str(t), str(edge), want - MapTownZone.ZONE_PX,
				edge.distance_to(t), str(start)])
	print("TRIP START: targets %d snapped %d hall starts %d home blocks %d" % [targets.size(), snapped, unwalked,
		blocks.size()])
	check(res, "foot, caravan and horse start on the home zone edge closest to the target, on a walk block",
		bad.is_empty() and snapped == START_SNAPPED and unwalked == START_HALL, str(bad))
	var moved_ring: int = 0
	var off_ring: Array[String] = []
	for i: int in RING_STEPS:
		var t: Vector2 = hall + Vector2.from_angle(TAU * float(i) / float(RING_STEPS)) * RING_PX
		var edge: Vector2 = LocationPoint.zone_edge(t)
		var snap: Vector2i = RouteMeasure.snap_block(edge)
		if edge == hall or snap.x < 0 or snap == MapSpace.img_to_block(edge):
			continue
		moved_ring += 1
		var start: Vector2 = LocationPoint.trip_start(t, "foot")
		if start != (Vector2(snap) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX):
			off_ring.append("%s edge %s start %s" % [str(t), str(edge), str(start)])
	print("TRIP START RING: targets %d moved %d" % [RING_STEPS, moved_ring])
	check(res, "an edge point that cannot be walked moves the start to the center of the snapped walk block",
		moved_ring == RING_MOVED and moved_ring > 0 and off_ring.is_empty(), "moved %d %s" % [moved_ring, str(off_ring)])
	var label: Vector2 = LocationPoint.label_px(MapSettlements.load_default().record(idx))
	var air: Vector2 = LocationPoint.trip_start(targets[0], "airship")
	check(res, "an airship trip starts at the home city label and a train trip at the hall point",
		air == label and LocationPoint.trip_start(targets[0], "train") == hall, "air %s label %s" % [air, label])
	var inner: Vector2 = hall + Vector2(1.0, 0.0)
	check(res, "a target inside the home zone starts at the hall point",
		LocationPoint.trip_start(inner, "foot") == hall, str(LocationPoint.trip_start(inner, "foot")))


#The edge point of the closest home block that a foot trip starts from when it snaps, else the next closest edge points,
#and the hall point when none has a walk block in reach.
static func _edge_fallback(res: Dictionary) -> void:
	reset_all()
	var zone: MapTownZone = MapTownZone.load_default()
	var hall: Vector2 = LocationPoint.home().img_px
	if zone == null or not MapData.has_bake():
		TestFixtures.skip(res, "location point: edge fallback", "no town zone bake")
		return
	var blocks: Array[Vector2i] = _scanned_blocks(zone, hall, LocationPoint.home_city())
	var kept: int = 0
	var fell: int = 0
	var next: int = 0
	var off_kept: Array[String] = []
	var off_next: Array[String] = []
	var off_ring: Array[String] = []
	var targets: Array[Vector2] = _start_targets()
	var deepest: int = 0
	for n: int in targets.size():
		var t: Vector2 = targets[n]
		var edge: Vector2 = LocationPoint.zone_edge(t)
		var want: Dictionary = _reference_start(blocks, t, hall)
		var start: Vector2 = LocationPoint.trip_start(t, "foot")
		if start != want["start"]:
			off_next.append("%s start %s want %s" % [str(t), str(start), str(want["start"])])
		if edge == hall:
			continue
		if RouteMeasure.snap_block(edge).x >= 0:
			kept += 1
			if int(want["tried"]) != 0 or start != want["start"]:
				off_kept.append("%s start %s edge %s" % [str(t), str(start), str(edge)])
		else:
			fell += 1
			next += 1 if start != hall else 0
			deepest = maxi(deepest, int(want["tried"]))
		if start != hall and not bool(want["moved"]) and not _on_ring(zone, start):
			off_ring.append("%s start %s ring %.3f" % [str(t), str(start), zone.dist_px(start)])
	print("TRIP START FALLBACK: closest edge kept %d, closest edge unwalkable %d, next edge starts %d, deepest %d" % [kept,
		fell, next, deepest])
	check(res, "trip start: the closest edge point is kept when it snaps",
		off_kept.is_empty() and kept == EDGE_KEPT, "kept %d %s" % [kept, str(off_kept)])
	check(res, "trip start: with no walk block near the closest edge point the next closest edge point starts the trip",
		off_next.is_empty() and fell == EDGE_FELL and next == EDGE_NEXT and next > 0, "fell %d next %d %s" % [fell,
		next, str(off_next)])
	check(res, "trip start: the start lies ZONE_PX from the home zone and no nearer", off_ring.is_empty()
		and not blocks.is_empty(), str(off_ring))
	_edge_fallback_stub(res, hall)


#Without any walkable block every foot, caravan and horse trip starts at the hall point.
static func _edge_fallback_stub(res: Dictionary, hall: Vector2) -> void:
	var real: WalkGround = RouteMeasure.walk_ground()
	if real == null:
		TestFixtures.skip(res, "trip start: the hall when no candidate snaps", "no walk ground")
		return
	RouteMeasure._ground = WalkGround.new({}, real.w, real.h)
	var far: Vector2 = label_of(START_PLACES[0])
	var starts: Array[Vector2] = []
	for mode: String in LocationPoint.EDGE_MODES:
		starts.append(LocationPoint.trip_start(far, mode))
	check(res, "trip start: the hall when no candidate snaps", RouteMeasure.snap_block(LocationPoint.zone_edge(far)).x < 0
		and starts.count(hall) == LocationPoint.EDGE_MODES.size(), str(starts))
	reset_all()


#Targets of the edge start cases: the capital labels of START_PLACES, then the ring round the hall.
static func _start_targets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for place: String in START_PLACES:
		out.append(label_of(place))
	var hall: Vector2 = LocationPoint.home().img_px
	for i: int in RING_STEPS:
		out.append(hall + Vector2.from_angle(TAU * float(i) / float(RING_STEPS)) * RING_PX)
	return out


#Name of target n of _start_targets().
static func _target_name(n: int) -> String:
	return START_PLACES[n] if n < START_PLACES.size() else "ring %d" % (n - START_PLACES.size())


#True when p lies on the home zone ring: ZONE_PX from the nearest element block of any city.
static func _on_ring(zone: MapTownZone, p: Vector2) -> bool:
	return absf(zone.dist_px(p) - MapTownZone.ZONE_PX) < 0.01


#The foot start of a trip to t worked out from the scanned home blocks sorted by distance to t: {start, moved, tried}
#with start the hall point when t lies inside the zone or no edge point has a walk block near it, moved true when the
#start is the center of a snapped walk block, tried the index of the edge point that gave the start.
static func _reference_start(blocks: Array[Vector2i], t: Vector2, hall: Vector2) -> Dictionary:
	var out: Dictionary = {"start": hall, "moved": false, "tried": -1}
	var order: Array[Vector2i] = blocks.duplicate()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = _block_dist(a, t)
		var db: float = _block_dist(b, t)
		return da < db or (da == db and a < b))
	if order.is_empty() or _block_dist(order[0], t) <= MapTownZone.ZONE_PX:
		return out
	var zone: MapTownZone = MapTownZone.load_default()
	var s: float = float(MapConst.BLOCK_PX)
	for k: int in mini(order.size(), LocationPoint.EDGE_TRIES):
		var b: Vector2i = order[k]
		var near: Vector2 = Vector2(clampf(t.x, float(b.x) * s, float(b.x + 1) * s),
			clampf(t.y, float(b.y) * s, float(b.y + 1) * s))
		var p: Vector2 = near + (t - near).normalized() * MapTownZone.ZONE_PX
		if k > 0 and zone.dist_px(p) < MapTownZone.ZONE_PX - LocationPoint.EDGE_SLACK:
			continue
		var snap: Vector2i = RouteMeasure.snap_block(p)
		if snap.x < 0:
			continue
		out["moved"] = snap != MapSpace.img_to_block(p)
		out["start"] = (Vector2(snap) + Vector2(0.5, 0.5)) * s if bool(out["moved"]) else p
		out["tried"] = k
		return out
	return out


#Element blocks owned by settlement idx in a window of SCAN_BLOCKS round the hall.
static func _scanned_blocks(zone: MapTownZone, hall: Vector2, idx: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c: Vector2i = MapSpace.img_to_block(hall)
	var s: float = float(MapConst.BLOCK_PX)
	for y: int in range(c.y - SCAN_BLOCKS, c.y + SCAN_BLOCKS + 1):
		for x: int in range(c.x - SCAN_BLOCKS, c.x + SCAN_BLOCKS + 1):
			if zone.gap_blocks(x, y) == 0 and zone.owner_at((Vector2(x, y) + Vector2(0.5, 0.5)) * s) == idx:
				out.append(Vector2i(x, y))
	out.sort()
	return out


static func _block_dist(b: Vector2i, p: Vector2) -> float:
	var s: float = float(MapConst.BLOCK_PX)
	var dx: float = maxf(maxf(float(b.x) * s - p.x, 0.0), p.x - float(b.x + 1) * s)
	var dy: float = maxf(maxf(float(b.y) * s - p.y, 0.0), p.y - float(b.y + 1) * s)
	return sqrt(dx * dx + dy * dy)
