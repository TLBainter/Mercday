class_name GenPosting
#One pool entry of the daily round: level, difficulty, place, quality, deadline and value.

const AREA_CATEGORY: Dictionary = {"Desert Plain": "desert", "Arctic Mountain": "mountain", "Forest": "forest",
	"Shore": "coast", "Hills": "hills", "Snowy Forest": "forest", "Rain Forest": "forest"}
const KEPT_OUT := "kept out"

#Why the last generate_one returned null: "level gate", "no <group> seat", "no free seat", KEPT_OUT, "no_point" or "".
static var null_reason: String = ""


#Null when no row can be drawn or the build fails; applied names the campaign criteria it must meet.
#force (the daily floor) skips the level gate, redraws the row until a seat is free and caps quality at FALLBACK_QUALITY.
#A ctx "level" or "difficulty" above 0 replaces the rolled one; the row and campaign clamps still apply. A ctx "keep"
#callable takes the built contract before its point is resolved and routed, and false drops it as KEPT_OUT.
static func generate_one(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator, issuer: int,
		applied: Array[String] = [], campaign: Dictionary = {}, force: bool = false) -> BoardEntry:
	var made: Dictionary = draft(ctx, board, now, rng, issuer, applied, campaign, force)
	if made.is_empty():
		return null
	route(made["entry"])
	return finish(made, now)


#The rng part of generate_one: the drawn entry with its point and what finish reads, as {entry, row, level, centre,
#applied, campaign, available, force}; empty with null_reason set when the draw fails.
static func draft(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator, issuer: int,
		applied: Array[String] = [], campaign: Dictionary = {}, force: bool = false) -> Dictionary:
	null_reason = ""
	var places: Array[Dictionary] = ctx["places"]
	if applied.has("places"):
		places = GenPick.only_places(places, campaign["places"])
	var centre: float = float(ctx["level_centre"])
	var shares: Dictionary = shares_of(board, float(ctx["diff_centre"]))
	var row: ContractData = GenPick.row(ctx, shares, rng, applied, campaign, places)
	if row == null:
		return {}
	var level: int = int(ctx.get("level", 0)) if int(ctx.get("level", 0)) > 0 else GenLevel.roll(centre, rng)
	if not force and not ContractGenerator.level_ok(row, level):
		row = GenPick.row(ctx, shares, rng, applied, campaign, places, level)
		if row == null:
			null_reason = "level gate"
			ContractGenerator.note_no_row(level)
			return {}
	var seat: int = GenIssuer.for_row(row, issuer, board, now, rng)
	var tries: int = GenConstants.FALLBACK_ROW_TRIES if force else 0
	while seat < 0 and tries > 0:
		tries -= 1
		var redraw: ContractData = GenPick.row(ctx, shares, rng, applied, campaign, places)
		if redraw != null:
			row = redraw
			seat = GenIssuer.for_row(row, issuer, board, now, rng)
	if seat < 0:
		null_reason = "no free seat" if force else "no %s seat" % ContractBoard.group_of_word(row.issuer_type)
		return {}
	var difficulty: float = float(ctx.get("difficulty", 0.0))
	if difficulty <= 0.0:
		var base: float = GenDifficulty.for_row(row, float(ctx["diff_centre"]), float(shares["diff_mean"]), rng)
		difficulty = base * ContractGenerator.difficulty_multiplier(float(level) / maxf(1.0, centre))
	difficulty = clampf(difficulty, GenConstants.DIFF_MIN, GenConstants.DIFF_MAX)
	if applied.has("difficulty"):
		difficulty = clampf(difficulty, float(campaign["diff_lo"]), float(campaign["diff_hi"]))
	var issuer_name: String = GenIssuer.choose_name(row.issuer, rng)
	var side := RandomNumberGenerator.new()
	side.seed = rng.state
	var contract: ContractData = ContractGenerator.generate_row(row, level, ContractGenerator.snap_half(difficulty),
		str(GenLocation.pick(row, places, shares["near"], shares["far"], side, issuer_name)["place"]), rng, issuer_name, side)
	if contract == null:
		return {}
	var keep: Callable = ctx.get("keep", Callable())
	if keep.is_valid() and not bool(keep.call(contract)):
		null_reason = KEPT_OUT
		return {}
	var point: ResolvedLocation = _point_for(contract, side, ctx)
	if point == null:
		null_reason = "no_point"
		return {}
	apply_point(contract, point)
	var entry := BoardEntry.new()
	entry.resolved_location = point
	entry.contract = contract
	entry.issuer_id = seat
	entry.issuer = ContractBoard.issuer_text(contract, seat)
	entry.issuer_type = ContractBoard.issuer_word(contract, seat)
	return {"entry": entry, "row": row, "level": level, "centre": centre, "applied": applied, "campaign": campaign,
		"available": ctx["available"], "force": force}


#The route part of generate_one: the caravan km and the minutes of every mode to the entry point.
static func route(entry: BoardEntry) -> void:
	var contract: ContractData = entry.contract
	entry.distance_km = 0 if contract.local else measured_km(entry.resolved_location)
	entry.mode_minutes = {} if contract.local else mode_minutes_of(entry.resolved_location)


#The rest of generate_one on a routed draft: null with null_reason "no_route" when no mode is offered, else the priced
#entry.
static func finish(made: Dictionary, now: int) -> BoardEntry:
	var entry: BoardEntry = made["entry"]
	var contract: ContractData = entry.contract
	var seat: int = entry.issuer_id
	var campaign: Dictionary = made["campaign"]
	var applied: Array[String] = made["applied"]
	var centre: float = float(made["centre"])
	if not has_route(entry):
		null_reason = "no_route"
		return null
	entry.completion_hours = ContractBoard.completion_hours(contract)
	entry.merc_min = ContractBoard.merc_min_for(contract)
	entry.campaign_id = int(campaign.get("id", 0))
	var active: int = GenPromo.active(campaign).size()
	entry.match_pct = float(applied.size()) / float(active) if active > 0 else 0.0
	var hours: float = GenType.row_hours(contract)
	var face: int = IssuerOpinion.face(seat)
	entry.quality = GenQuality.score(entry.distance_km, hours, IssuerOpinion.satisfaction(seat),
		GenMatch.matched_elements(made["row"], made["available"]))
	entry.quality = entry.quality if campaign.is_empty() else GenQuality.promo_lift(entry.quality, entry.match_pct)
	entry.quality = minf(entry.quality, GenConstants.FALLBACK_QUALITY) if bool(made["force"]) else entry.quality
	_price(entry, now, centre, int(made["level"]), hours, face)
	return entry


#Home for a local contract, else a point resolved near location_a; null when none resolves.
static func _point_for(contract: ContractData, side: RandomNumberGenerator, ctx: Dictionary) -> ResolvedLocation:
	if contract.local:
		return LocationPoint.home()
	return GenAccess.resolve(contract.location_a, side, pool_hint(contract), ctx.get("access", {}))


#Deadline, travel expense and value of a built entry; the value is also the contract's reward notes.
static func _price(entry: BoardEntry, now: int, centre: float, level: int, hours: float, face: int) -> void:
	var contract: ContractData = entry.contract
	var slack: int = slack_for(entry, centre, face)
	entry.deadline_minute = deadline_for(entry, now, centre, slack)
	var expense: int = GenExpense.expense(travel_mode(entry, centre), entry.distance_km, contract.max_mercs)
	var raw: float = GenValue.raw(face, level, contract.difficulty, expense, hours, float(GenDeadline.urgency(slack)))
	entry.value = GenValue.value(level, raw, entry.quality, GenExpense.travel_add(expense, entry.quality))
	contract.reward_notes = entry.value


#True for a local entry or one with at least one offered mode other than teleport.
static func has_route(entry: BoardEntry) -> bool:
	if entry.contract != null and entry.contract.local:
		return true
	return not Reachability.offered_modes(entry, 0, false).is_empty()


#The tier mode for the roster level; when its route failed, the next faster tier mode the distance and its route allow.
#Teleport is never chosen; foot when no mode has a route.
static func travel_mode(entry: BoardEntry, level_centre: float) -> String:
	var mode: String = GenExpense.mode_for(level_centre, entry.distance_km, entry)
	if Reachability.entry_minutes(entry, mode) >= 0:
		return mode
	var tier: String = GenExpense.tier_mode(level_centre)
	var start: int = GenConstants.EXPENSE_TIERS.find_custom(func(row: Dictionary) -> bool: return str(row["mode"]) == tier)
	for i: int in range(maxi(start, 0), GenConstants.EXPENSE_TIERS.size()):
		var key: String = str(GenConstants.EXPENSE_TIERS[i]["mode"])
		var usable: bool = key != Reachability.TELEPORT and Reachability.distance_ok(key, entry.distance_km)
		if usable and Reachability.entry_minutes(entry, key) >= 0:
			return key
	return mode


#One-way travel in the posting travel mode plus the work; a mode with no route adds no travel.
static func expected_minutes(entry: BoardEntry, level_centre: float) -> int:
	var mode: String = travel_mode(entry, level_centre)
	return maxi(0, Reachability.entry_minutes(entry, mode)) + Reachability.completion_minutes(entry)


static func slack_for(entry: BoardEntry, level_centre: float, face: int) -> int:
	var local: bool = entry.contract != null and entry.contract.local
	return GenDeadline.slack_minutes(expected_minutes(entry, level_centre), entry.quality, face, local)


static func deadline_for(entry: BoardEntry, now: int, level_centre: float, slack: int) -> int:
	var travel: int = maxi(0, Reachability.entry_minutes(entry, travel_mode(entry, level_centre)))
	return GenDeadline.deadline_from(now, travel, Reachability.completion_minutes(entry), slack)


#A fresh deadline from now, as at generation (story entries at provision).
static func fresh_deadline(entry: BoardEntry, now: int, level_centre: float) -> int:
	return deadline_for(entry, now, level_centre, slack_for(entry, level_centre, IssuerOpinion.face(entry.issuer_id)))


#Least slack minutes a posted entry keeps; local rows use the local floor.
static func slack_floor_minutes(entry: BoardEntry) -> int:
	var local: bool = entry.contract != null and entry.contract.local
	return (GenConstants.LOCAL_DEADLINE_MIN_H if local else GenConstants.DEADLINE_MIN_H) * CampaignClock.MINUTES_PER_HOUR


#Minutes until the tier mode can no longer leave in time; -1 once it cannot.
static func slack_left(entry: BoardEntry, now: int, level_centre: float) -> int:
	var last: int = Reachability.last_reach_minute(entry, travel_mode(entry, level_centre), now)
	return last - now if last >= 0 else -1


#Open postings plus the pool: long, near and far shares, mean difficulty and the open types.
static func shares_of(board: ContractBoard, diff_centre: float) -> Dictionary:
	var held: Array[BoardEntry] = board.available()
	held.append_array(board.pool.entries)
	var out: Dictionary = {"long": 0.0, "near": 0.0, "far": 0.0, "diff_mean": diff_centre, "types": [],
			"cooldown": board.type_cooldown.duplicate()}
	var diff_sum: float = 0.0
	for entry: BoardEntry in held:
		out["long"] += 1.0 if entry.contract != null and GenType.is_long(entry.contract) else 0.0
		out["near"] += 1.0 if entry.distance_km < GenConstants.NEAR_KM else 0.0
		out["far"] += 1.0 if entry.distance_km > GenConstants.FAR_KM else 0.0
		diff_sum += entry.contract.difficulty if entry.contract != null else diff_centre
		(out["types"] as Array).append(entry.contract_type())
	for key: String in ["long", "near", "far"]:
		out[key] = float(out[key]) / float(maxi(1, held.size()))
	out["diff_mean"] = diff_sum / float(held.size()) if not held.is_empty() else diff_centre
	return out


static func measured_km(point: ResolvedLocation) -> int:
	return roundi(float(RouteMeasure.measure(LocationPoint.trip_start(point.img_px, "caravan"), point.img_px, "caravan")["km"]))


#Every mode travels with every gate closed, from its LocationPoint.trip_start. Chained modes store the minutes of their
#RouteMeasure.trip, the same trip settle_trip stores at dispatch while the gates stay closed; the other modes store their
#measure. Foot stores its legs out and home, plus the same legs with the gates open now and those gate bits.
static func mode_minutes_of(point: ResolvedLocation) -> Dictionary:
	var from: Vector2 = LocationPoint.trip_start(point.img_px, Reachability.FOOT)
	var routes: Dictionary = {}
	for key: String in Reachability.MODES:
		var start: Vector2 = LocationPoint.trip_start(point.img_px, key)
		if TripPlanner.has_mode(key):
			routes[key] = RouteMeasure.trip(key, start, point.img_px, false, -1, 0)
		else:
			routes[key] = RouteMeasure.measure(start, point.img_px, key, false, 0)
	var back: Dictionary = {}
	if bool((routes[Reachability.FOOT] as Dictionary)["ok"]):
		back = RouteMeasure.measure(point.img_px, from, Reachability.FOOT, false, 0)
	var out: Dictionary = minutes_from(routes, back)
	out.merge(gated_minutes(from, point.img_px, MapWallGates.bits(), out))
	if not train_pays(routes["train"], routes["caravan"]):
		out["train"] = -1
	return out


#The gated foot keys of a posting at to measured from the trip start at from under gates: gate bits, the leg out and, while
#it is ok, the leg home (the out minutes when the measure home fails). closed holds the keys of minutes_from, copied
#when gates is 0.
static func gated_minutes(from: Vector2, to: Vector2, gates: int, closed: Dictionary) -> Dictionary:
	var out: Dictionary = {Reachability.GATE_BITS: gates}
	if gates == 0:
		out[Reachability.FOOT_GATED] = int(closed.get(Reachability.FOOT, -1))
		if closed.has(Reachability.FOOT_BACK):
			out[Reachability.FOOT_BACK_GATED] = int(closed[Reachability.FOOT_BACK])
		return out
	var route: Dictionary = RouteMeasure.measure(from, to, Reachability.FOOT, false, gates)
	if not bool(route.get("ok", false)):
		out[Reachability.FOOT_GATED] = -1
		return out
	var back: Dictionary = RouteMeasure.measure(to, from, Reachability.FOOT, false, gates)
	out[Reachability.FOOT_GATED] = int(route["minutes"])
	out[Reachability.FOOT_BACK_GATED] = int(back["minutes"]) if bool(back.get("ok", false)) else int(route["minutes"])
	return out


#False when both routes are ok and the train takes strictly more minutes than the caravan; the posting then offers no
#train.
static func train_pays(train: Dictionary, caravan: Dictionary) -> bool:
	if not bool(train.get("ok", false)) or not bool(caravan.get("ok", false)):
		return true
	return int(train["minutes"]) <= int(caravan["minutes"])


#The exact chained trip of mode_key to the entry point and its trip home, searched once at dispatch: stores the trip
#minutes on the entry (-1 when the trip fails) and the trip home under Reachability.back_key (the trip minutes when no
#walk leads home), and returns chain_trip. Empty for a mode without a chain or an entry without travel.
static func settle_trip(entry: BoardEntry, mode_key: String, exempt: bool = false) -> Dictionary:
	var trip: Dictionary = chain_trip(entry, mode_key, exempt)
	if trip.is_empty():
		return {}
	var out: Dictionary = trip["out"]
	var home: Dictionary = trip["back"]
	var minutes: int = int(out["minutes"]) if bool(out["ok"]) else -1
	entry.mode_minutes[mode_key] = minutes
	if minutes >= 0:
		entry.mode_minutes[Reachability.back_key(mode_key)] = int(home["minutes"]) if bool(home["ok"]) else minutes
	else:
		entry.mode_minutes.erase(Reachability.back_key(mode_key))
	return trip


#The chained trip of mode_key to the entry point and its trip home as {out, back}, read from the trip memo and stored
#nowhere; exempt prices the walk legs for an exempt party. Empty for a mode without a chain or an entry without travel.
static func chain_trip(entry: BoardEntry, mode_key: String, exempt: bool = false) -> Dictionary:
	if entry == null or entry.resolved_location == null or entry.distance_km <= 0 or not TripPlanner.has_mode(mode_key):
		return {}
	var out: Dictionary = RouteMeasure.trip(mode_key, LocationPoint.trip_start(entry.resolved_location.img_px, mode_key),
		entry.resolved_location.img_px, exempt)
	return {"out": out, "back": TripPlanner.back(out, exempt)}


#Mode key to minutes from measured routes (key to route result); a failed route is -1. The foot leg home is kept
#only when the foot route out is ok, falling back to the out minutes when the measure home failed.
static func minutes_from(routes: Dictionary, back: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in Reachability.MODES:
		var route: Dictionary = routes.get(key, {})
		out[key] = int(route["minutes"]) if bool(route.get("ok", false)) else -1
	if int(out[Reachability.FOOT]) < 0:
		return out
	out[Reachability.FOOT_BACK] = int(back["minutes"]) if bool(back.get("ok", false)) else int(out[Reachability.FOOT])
	return out


static func pool_hint(contract: ContractData) -> String:
	var top: Dictionary = {"area": "", "percent": 0}
	for odds: Dictionary in contract.terrain_odds:
		top = odds if int(odds["percent"]) > int(top["percent"]) else top
	var city: bool = String(DataManager.get_area_by_name(String(top["area"])).get("type", "")) == "City"
	return ContractTerrain.URBAN if city else String(AREA_CATEGORY.get(String(top["area"]), ""))


static func apply_point(contract: ContractData, point: ResolvedLocation) -> void:
	contract.local = contract.local or point.local and (point.kind == &"settlement" or point.name == contract.location_a)
	contract.location_a = point.name
