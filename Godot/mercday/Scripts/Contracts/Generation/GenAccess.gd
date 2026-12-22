class_name GenAccess
#How easily the guild reaches a place today: the offer weight of a country or a point.

const ACCESS_EASY_KM: float = 50.0
const ACCESS_POWER: float = 2.0
const ACCESS_MAX_DAYS: float = 20.0
const ACCESS_SAMPLES: int = 4
const OPEN_MODES: Array[String] = ["foot", "caravan", "train", "teleport"]

static var last_reason: String = ""


static func today(bank: int, tele_fn: Callable, train_free_fn: Callable) -> Dictionary:
	return {"bank": bank, "tele_fn": tele_fn, "train_free_fn": train_free_fn}


static func easy_days() -> float:
	return ACCESS_EASY_KM / float(GuiTypes.travel_mode("caravan")["km_per_day"])


#Foot always; else out of the red, past the distance gate, and the permit (teleport) or the fare (and train slot).
static func open(key: String, km: int, country: String, tele: bool, access: Dictionary) -> bool:
	if key == Reachability.FOOT or not OPEN_MODES.has(key):
		return key == Reachability.FOOT
	if int(access["bank"]) < 0 or not Reachability.distance_ok(key, km):
		return false
	if key == Reachability.TELEPORT:
		return tele
	if Reachability.outbound_cost(key, km, 1) > int(access["bank"]):
		return false
	return key != TrainSlots.TRAIN or bool((access["train_free_fn"] as Callable).call(country))


#1 within easy_days by the fastest open mode, (easy_days / days) ^ ACCESS_POWER to ACCESS_MAX_DAYS, else 0.
static func weight(minutes: Dictionary, km: int, country: String, tele: bool, access: Dictionary) -> float:
	var best: float = -1.0
	for key: String in OPEN_MODES:
		if not open(key, km, country, tele, access):
			continue
		var days: float = float(int(minutes.get(key, Reachability.base_minutes(key, km)))) \
			/ float(CampaignClock.MINUTES_PER_DAY)
		if days >= 0.0 and (best < 0.0 or days < best):
			best = days
	if best < 0.0 or best > ACCESS_MAX_DAYS:
		return 0.0
	return 1.0 if best <= easy_days() else pow(easy_days() / best, ACCESS_POWER)


static func stamp(places: Array[Dictionary], access: Dictionary) -> Array[Dictionary]:
	for place: Dictionary in places:
		place["w"] = weight({}, int(place["km"]), str(place["name"]), bool(place["tele"]), access)
	return places


static func draw(pool: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var weights: Array[float] = []
	for member: Dictionary in pool:
		if not member.has("w"):
			return pool[rng.randi_range(0, pool.size() - 1)]
		weights.append(float(member["w"]))
	return pool[GenType.pick_index(weights, rng)]


#LocationPoint.resolve without access; else up to ACCESS_SAMPLES points, one kept by weight; all 0 sets "no_access".
static func resolve(loc_name: String, rng: RandomNumberGenerator, hint: String, access: Dictionary) -> ResolvedLocation:
	last_reason = ""
	if access.is_empty():
		return LocationPoint.resolve(loc_name, rng, hint)
	var country: String = GenLocation.country_of(loc_name)
	var kept: Array[Dictionary] = []
	var total: float = 0.0
	for _i: int in ACCESS_SAMPLES:
		var p: ResolvedLocation = LocationPoint.resolve(loc_name, rng, hint)
		if p == null:
			return null
		kept.append({"p": p, "w": _point_weight(p, bool((access["tele_fn"] as Callable).call(country)), access)})
		total += float(kept[-1]["w"])
		if not (p.via_country or p.kind == &"region"):
			break
	if total <= 0.0:
		last_reason = "no_access"
		return null
	return (kept[0] if kept.size() == 1 else draw(kept, rng))["p"] as ResolvedLocation


#True unless a run in ctx "runs" holds the train to that nation (the hall place as the hall nation); true without runs
#or board.
static func train_free(country: String, ctx: Dictionary) -> bool:
	var nation: String = GuildHallState.nation_name() if country == GuildHallState.place_name() else country
	var board: ContractBoard = ctx.get("board", null) as ContractBoard
	return board == null or not TrainSlots.nation_held(nation, ctx.get("runs", []), board)


#weight() on trip start routes: foot at the caravan km, teleport 0, train as hall to station (access "rail") + straight
#out.
static func _point_weight(p: ResolvedLocation, tele: bool, access: Dictionary) -> float:
	var from: Vector2 = LocationPoint.trip_start(p.img_px, TrainSlots.TRAIN)
	var route: Dictionary = RouteMeasure.measure(LocationPoint.trip_start(p.img_px, "caravan"), p.img_px, "caravan")
	if not bool(route["ok"]):
		return 0.0
	var km: int = roundi(float(route["km"]))
	var net: RouteNetwork = MapData.routes()
	var sb: int = net.nearest_node(MapSpace.img_to_map(p.img_px), RouteEdge.MODE_TRAIN, RouteNode.Kind.STATION)
	var at: Vector2 = MapSpace.map_to_img(Vector2(net.node(sb).pos.x, net.node(sb).pos.z)) if sb >= 0 else p.img_px
	var nation: String = MapNations.short_name_of(MapData.nation_at_img(at))
	var minutes: Dictionary = {"teleport": 0, "caravan": int(route["minutes"]), "train": -1}
	if sb >= 0 and TrainSlots.NATIONS.has(nation) and open(TrainSlots.TRAIN, km, nation, tele, access):
		var memo: Dictionary = access.get_or_add("rail", {})
		if not memo.has(sb):
			memo[sb] = RouteMeasure.measure(from, at, TrainSlots.TRAIN)
		minutes["train"] = int(memo[sb]["minutes"]) + RouteMeasure.minutes_for(MapConst.km(at.distance_to(p.img_px))
			* RouteMeasure.OFF_NET_MULT, RouteMeasure.CONNECTOR_KEY) if bool(memo[sb]["ok"]) else -1
	return weight(minutes, km, nation, tele, access)
