class_name GenPosting
#One pool entry of the daily round: level, difficulty, place, quality, deadline and value.

const AREA_CATEGORY: Dictionary = {"Desert Plain": "desert", "Arctic Mountain": "mountain", "Forest": "forest",
	"Shore": "coast", "Hills": "hills", "Snowy Forest": "forest", "Rain Forest": "forest"}
#Why the last generate_one returned null: "level gate", "no <group> seat", "no free seat", "no_point" or "".
static var null_reason: String = ""


#Null when no row can be drawn or the build fails; applied names the campaign criteria it must meet.
#force (the daily floor) skips the level gate, redraws the row until a seat is free and caps quality at FALLBACK_QUALITY.
static func generate_one(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator, issuer: int,
		applied: Array[String] = [], campaign: Dictionary = {}, force: bool = false) -> BoardEntry:
	null_reason = ""
	var places: Array[Dictionary] = ctx["places"]
	if applied.has("places"):
		places = GenPick.only_places(places, campaign["places"])
	var centre: float = float(ctx["level_centre"])
	var shares: Dictionary = shares_of(board, float(ctx["diff_centre"]))
	var row: ContractData = GenPick.row(ctx, shares, rng, applied, campaign, places)
	if row == null:
		return null
	var level: int = int(ctx.get("level", 0)) if int(ctx.get("level", 0)) > 0 else GenLevel.roll(centre, rng)
	if not force and not ContractGenerator.level_ok(row, level):
		row = GenPick.row(ctx, shares, rng, applied, campaign, places, level)
		if row == null:
			null_reason = "level gate"
			ContractGenerator.note_no_row(level)
			return null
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
		return null
	var base: float = GenDifficulty.for_row(row, float(ctx["diff_centre"]), float(shares["diff_mean"]), rng)
	var scaled: float = base * ContractGenerator.difficulty_multiplier(float(level) / maxf(1.0, centre))
	var difficulty: float = clampf(scaled, GenConstants.DIFF_MIN, GenConstants.DIFF_MAX)
	if applied.has("difficulty"):
		difficulty = clampf(difficulty, float(campaign["diff_lo"]), float(campaign["diff_hi"]))
	var issuer_name: String = GenIssuer.choose_name(row.issuer, rng)
	var side := RandomNumberGenerator.new()
	side.seed = rng.state
	var contract: ContractData = ContractGenerator.generate_row(row, level, ContractGenerator.snap_half(difficulty),
		str(GenLocation.pick(row, places, shares["near"], shares["far"], side, issuer_name)["place"]), rng, issuer_name, side)
	if contract == null:
		return null
	var point: ResolvedLocation = _point_for(contract, side, ctx)
	if point == null:
		null_reason = "no_point"
		return null
	apply_point(contract, point)
	var entry := BoardEntry.new()
	entry.resolved_location = point
	entry.contract = contract
	entry.issuer_id = seat
	entry.issuer = ContractBoard.issuer_text(contract, seat)
	entry.issuer_type = ContractBoard.issuer_word(contract, seat)
	entry.distance_km = 0 if contract.local else measured_km(point)
	entry.mode_minutes = {} if contract.local else mode_minutes_of(point)
	entry.completion_hours = ContractBoard.completion_hours(contract)
	entry.merc_min = ContractBoard.merc_min_for(contract)
	entry.campaign_id = int(campaign.get("id", 0))
	var active: int = GenPromo.active(campaign).size()
	entry.match_pct = float(applied.size()) / float(active) if active > 0 else 0.0
	var hours: float = GenType.row_hours(contract)
	var face: int = IssuerOpinion.face(seat)
	entry.quality = GenQuality.score(entry.distance_km, hours, IssuerOpinion.satisfaction(seat),
		GenMatch.matched_elements(row, ctx["available"]))
	entry.quality = entry.quality if campaign.is_empty() else GenQuality.promo_lift(entry.quality, entry.match_pct)
	entry.quality = minf(entry.quality, GenConstants.FALLBACK_QUALITY) if force else entry.quality
	_price(entry, now, centre, level, hours, face)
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
	var expense: int = GenExpense.expense(GenExpense.mode_for(centre, entry.distance_km, entry), entry.distance_km,
		contract.max_mercs)
	var raw: float = GenValue.raw(face, level, contract.difficulty, expense, hours, float(GenDeadline.urgency(slack)))
	entry.value = GenValue.value(level, raw, entry.quality, GenExpense.travel_add(expense, entry.quality))
	contract.reward_notes = entry.value


#One-way travel in the tier mode for the roster level plus the work.
static func expected_minutes(entry: BoardEntry, level_centre: float) -> int:
	var mode: String = GenExpense.mode_for(level_centre, entry.distance_km, entry)
	return Reachability.entry_minutes(entry, mode) + Reachability.completion_minutes(entry)


static func slack_for(entry: BoardEntry, level_centre: float, face: int) -> int:
	var local: bool = entry.contract != null and entry.contract.local
	return GenDeadline.slack_minutes(expected_minutes(entry, level_centre), entry.quality, face, local)


static func deadline_for(entry: BoardEntry, now: int, level_centre: float, slack: int) -> int:
	var travel: int = Reachability.entry_minutes(entry, GenExpense.mode_for(level_centre, entry.distance_km, entry))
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
	var last: int = Reachability.last_reach_minute(entry, GenExpense.mode_for(level_centre, entry.distance_km, entry), now)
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
	return roundi(float(RouteMeasure.measure(LocationPoint.home().img_px, point.img_px, "caravan")["km"]))


static func mode_minutes_of(point: ResolvedLocation) -> Dictionary:
	var out: Dictionary = {}
	for key: String in Reachability.MODES:
		var route: Dictionary = RouteMeasure.measure(LocationPoint.home().img_px, point.img_px, key)
		out[key] = int(route["minutes"]) if bool(route["ok"]) else -1
	return out if int(out[Reachability.FOOT]) >= 0 else {}


static func pool_hint(contract: ContractData) -> String:
	var top: Dictionary = {"area": "", "percent": 0}
	for odds: Dictionary in contract.terrain_odds:
		top = odds if int(odds["percent"]) > int(top["percent"]) else top
	var city: bool = String(DataManager.get_area_by_name(String(top["area"])).get("type", "")) == "City"
	return ContractTerrain.URBAN if city else String(AREA_CATEGORY.get(String(top["area"]), ""))


static func apply_point(contract: ContractData, point: ResolvedLocation) -> void:
	contract.local = contract.local or point.local and (point.kind == &"settlement" or point.name == contract.location_a)
	contract.location_a = point.name
