class_name GenLocation
#Where a generated posting takes place: permitted, reachable places, the distance band and the jittered distance.

const CAPITALS: Dictionary = {"Aerdis": "Cathistii", "Aldurstein": "Austyg", "Miliim": "Makaliim", "Zukei": "Chein",
	"Kathaya": "Kahfald", "Copari": "Rausa", "Suorr": "Cidmolha", "Rossade": "Flykst", "Buern": "Beldapor",
	"Vaernebo": "Okun"}

#Country (or hall nation/shown place) -> measured caravan km from the guild hall to its capital label (or that place).
static var _km_cache: Dictionary = {}


#The first of countries_of(), or "".
static func country_of(place: String) -> String:
	var all: Array[String] = countries_of(place)
	return all[0] if not all.is_empty() else ""


#A DISTANCE_KM name gives itself, a settlement or area the DISTANCE_KM nations it lies in (else its parent country,
#or OPEN_WATER for a nationless water child), an unknown name none.
static func countries_of(place: String) -> Array[String]:
	var out: Array[String] = []
	if GenConstants.DISTANCE_KM.has(place) or place == GenConstants.OPEN_WATER:
		out.append(place)
		return out
	var loc: LocationData = DataManager.locations.get(place, null) as LocationData
	if loc == null:
		return out
	for nation: String in loc.nations:
		if GenConstants.DISTANCE_KM.has(nation) and not out.has(nation):
			out.append(nation)
	if not out.is_empty():
		return out
	while loc != null:
		if GenConstants.DISTANCE_KM.has(loc.location_name) or loc.location_type == "Country" \
				or loc.location_name == GenConstants.OPEN_WATER:
			out.append(loc.location_name)
			return out
		loc = loc.parent
	return out


#True for the walled nation's row and a place lying only in it: no posting is placed there.
static func is_closed_place(place: String) -> bool:
	var all: Array[String] = countries_of(place)
	var closed: String = MapNations.short_name_of(MapCyfrolaefTable.NATION)
	return not all.is_empty() and all.all(func(country: String) -> bool: return country == closed)


#Caravan route km from the guild hall to the capital label, or for the hall nation to the shown place;
#DISTANCE_KM (else FAR_KM) when a capital cannot be measured.
static func base_km(country: String, shown: String = "") -> int:
	if country == GenConstants.OPEN_WATER:
		return GenConstants.OPEN_WATER_KM
	if country == GuildHallState.place_name():
		return 0
	if country == GuildHallState.nation_name():
		return _home_nation_km(country, shown)
	if _km_cache.has(country):
		return int(_km_cache[country])
	if CAPITALS.has(country):
		var capital: ResolvedLocation = LocationPoint.resolve(str(CAPITALS[country]), RandomNumberGenerator.new())
		if capital != null:
			var route: Dictionary = RouteMeasure.measure(LocationPoint.trip_start(capital.img_px, "caravan"),
					capital.img_px, "caravan")
			if bool(route["ok"]):
				_km_cache[country] = roundi(float(route["km"]))
				return int(_km_cache[country])
	return int(GenConstants.DISTANCE_KM.get(country, GenConstants.FAR_KM))


#Caravan km from the hall to the shown place in its own nation; 0 for the hall place, the nation itself, or a place
#that cannot be resolved or routed. Region points draw from a per-name seed so the km stays fixed per hall.
static func _home_nation_km(nation: String, shown: String) -> int:
	if shown == "" or shown == nation or shown == GuildHallState.place_name():
		return 0
	var key: String = nation + "/" + shown
	if _km_cache.has(key):
		return int(_km_cache[key])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(shown)
	var point: ResolvedLocation = LocationPoint.resolve(shown, rng)
	var km: int = 0
	if point != null:
		var route: Dictionary = RouteMeasure.measure(LocationPoint.trip_start(point.img_px, "caravan"), point.img_px,
				"caravan")
		km = roundi(float(route["km"])) if bool(route["ok"]) else 0
	_km_cache[key] = km
	return km


static func reset_cache() -> void:
	_km_cache.clear()


#One {"name", "km", "ops", "tele"} per DISTANCE_KM row, the callables taking the country name, then OPEN_WATER,
#held when any country is.
static func places(ops_held: Callable, tele_held: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var any_ops: bool = false
	var any_tele: bool = false
	var home_nation: String = GuildHallState.nation_name()
	for place: String in GenConstants.DISTANCE_KM:
		var ops: bool = place == home_nation or bool(ops_held.call(place))
		var tele: bool = bool(tele_held.call(place))
		any_ops = any_ops or ops
		any_tele = any_tele or tele
		out.append({"name": place, "km": base_km(place), "ops": ops, "tele": tele})
	out.append({"name": GenConstants.OPEN_WATER, "km": GenConstants.OPEN_WATER_KM, "ops": any_ops, "tele": any_tele})
	return out


static func issuer_place(issuer_type: String, issuer: String) -> String:
	if issuer_type == "place":
		return issuer.strip_edges()
	#An organization issuer has no place.
	return ""


#names in order with each ISSUER_LOCATION entry replaced by the issuers' places; an unresolvable token adds nothing.
static func expand(names: Array[String], issuer_type: String, issuers: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for entry: String in names:
		if entry != GenConstants.ISSUER_LOCATION:
			out.append(entry)
			continue
		for issuer: String in issuers:
			var place: String = issuer_place(issuer_type, issuer)
			if place != "" and not out.has(place):
				out.append(place)
	return out


#Permitted, reachable places the row allows, one per nation a shown place lies in; "shown" is the name the posting shows.
#A blank row draws every country but never OPEN_WATER; a closed country, or a place whose fixed point lies in it,
#is never a candidate.
static func candidates(row: ContractData, place_list: Array[Dictionary], issuer: String = "") -> Array[Dictionary]:
	var by_name: Dictionary = {}
	for place: Dictionary in place_list:
		by_name[str(place["name"])] = place
	var wanted: Array[String] = []
	if row != null and not row.possible_locations.is_empty():
		var issuers: Array[String] = TsvReader.split_field(row.issuer)
		if issuer != "":
			issuers = [issuer]
		wanted = expand(row.possible_locations, row.issuer_type, issuers)
	if wanted.is_empty():
		for key: String in by_name:
			if key != GenConstants.OPEN_WATER:
				wanted.append(key)
	var home_nation: String = GuildHallState.nation_name()
	var out: Array[Dictionary] = []
	for shown: String in wanted:
		if LocationPoint.shut_out_fixed(shown):
			continue
		for country: String in countries_of(shown):
			var place: Dictionary = by_name.get(country, {})
			if place.is_empty() or not bool(place["ops"]) or float(place.get("w", 1.0)) <= 0.0 or is_closed_place(country):
				continue
			var km: int = base_km(country, shown) if country == home_nation and shown != country else int(place["km"])
			if not _reachable(km, bool(place["tele"])):
				continue
			var cand: Dictionary = place.duplicate()
			cand["shown"] = shown
			cand["km"] = km
			out.append(cand)
	return out


static func band(near_share: float, far_share: float) -> String:
	if far_share > GenConstants.BALANCE_SHARE:
		return "near"
	if near_share > GenConstants.BALANCE_SHARE:
		return "far"
	return "any"


static func pick(row: ContractData, place_list: Array[Dictionary], near_share: float, far_share: float,
		rng: RandomNumberGenerator, issuer: String = "") -> Dictionary:
	var home: String = GuildHallState.place_name()
	if row != null and row.local:
		return {"place": home, "country": home, "km": 0}
	var all: Array[Dictionary] = candidates(row, place_list, issuer)
	var want: String = band(near_share, far_share)
	var pool: Array[Dictionary] = []
	for cand: Dictionary in all:
		var km: int = int(cand["km"])
		if want == "any" or (want == "near" and km < GenConstants.NEAR_KM) \
				or (want == "far" and km > GenConstants.FAR_KM):
			pool.append(cand)
	if pool.is_empty():
		pool = all
	var shown: String = home
	var country: String = home
	if not pool.is_empty():
		var cand: Dictionary = GenAccess.draw(pool, rng)
		shown = str(cand["shown"])
		country = str(cand["name"])
	var base: float = float(base_km(country, shown))
	var jitter: float = rng.randf_range(-GenConstants.DISTANCE_JITTER, GenConstants.DISTANCE_JITTER)
	return {"place": shown, "country": country, "km": maxi(1, roundi(base * (1.0 + jitter)))}


static func _reachable(km: int, tele: bool) -> bool:
	if tele:
		return true
	for key: String in Reachability.MODES:
		if key != Reachability.TELEPORT and Reachability.distance_ok(key, km):
			return true
	return false
