class_name DailyContractRound
#The 8:00 round: generate into the pool, sweep it, then provision the roster in priority order.


static func context(board: ContractBoard, now: int) -> Dictionary:
	var living: Array[MercenaryData] = []
	var available: Array[MercenaryData] = []
	var resting: Array[MercenaryData] = []
	for merc: MercenaryData in GameState.mercs:
		var status: int = int(GameState.merc_status(merc)["status"])
		if status != GuiTypes.MercStatus.DEAD:
			living.append(merc)
		if status == GuiTypes.MercStatus.AVAILABLE:
			available.append(merc)
		elif status == GuiTypes.MercStatus.RESTING:
			resting.append(merc)
	var rows_by_type: Dictionary = {}
	for type_name: String in ContractLibrary.contract_type_names():
		rows_by_type[type_name] = ContractLibrary.contracts_for_type(type_name)
	var rates: Dictionary = GenRecord.rates(GuildRecord.guild, now)
	var trains: Dictionary = {"runs": GameState.active_contracts.values(), "board": board}
	var access: Dictionary = GenAccess.today(GameState.bank_notes, LegalManager.tele_held_at, GenAccess.train_free.bind(trains))
	return {"roster_max": SubscriptionManager.max_contracts(), "living": living, "available": available,
		"resting": resting, "level_centre": GenLevel.centre(living, available, resting),
		"diff_centre": GenDifficulty.centre(float(rates["blended"])), "bank": GameState.bank_notes,
		"campaigns": PromotionsManager.contract_campaigns(), "rates": rates, "rows_by_type": rows_by_type,
		"places": GenAccess.stamp(GenLocation.places(LegalManager.ops_held_at, LegalManager.tele_held_at), access),
		"tele_fn": GameState.tele_permit_for, "access": access, "runs": trains["runs"], "board": board,
		"ramp": GenLikelihood.ramp(int(rates["streak"]), available.size(), IssuerOpinion.mean_satisfaction())}


static func run(board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Dictionary:
	return run_with(context(board, now), board, now, rng)


#Generate, sweep, provision; a round that posts nothing while a merc is free and room is left adds the floor posting.
static func run_with(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Dictionary:
	var room: int = GenRoom.room(board, int(ctx["roster_max"]))
	var out: Dictionary = {"room": room, "generated": 0, "promo": 0, "provisioned": 0, "expired": 0, "fallback": 0}
	var story: Array[BoardEntry] = GenStory.due(now)
	if room <= 0 and story.is_empty():
		out["stop"] = "no room"
		return out
	for entry: BoardEntry in story:
		board.pool.add(entry, now)
	var jobs: Array[Dictionary] = []
	for i: int in GenLikelihood.count(float(ctx["rates"]["blended"]), rng, float(ctx.get("ramp", 0.0))):
		jobs.append({})
	for campaign: Dictionary in ctx["campaigns"]:
		for hit: Dictionary in GenPromo.hits(campaign, rng):
			jobs.append({"hit": hit, "campaign": campaign})
	for job: Dictionary in jobs:
		var excluded: Array[int] = GenProvision.busy_issuers(board)
		excluded.append_array(board.pool.issuer_ids())
		var campaign: Dictionary = job.get("campaign", {})
		var applied: Array[String] = []
		if not campaign.is_empty():
			applied = GenPick.criteria(job["hit"], campaign, ctx, excluded)
			if not (job["hit"]["criteria"] as Array).is_empty() and applied.is_empty():
				continue
		var only: Array[int] = []
		if applied.has("issuers"):
			only.assign(campaign["issuers"])
		var issuer: int = GenIssuer.pick(excluded, now, rng, only)
		if issuer < 0 and only.is_empty():
			break
		if issuer < 0:
			continue
		var entry: BoardEntry = GenPosting.generate_one(ctx, board, now, rng, issuer, applied, campaign)
		if entry == null:
			continue
		board.pool.add(entry, now)
		out["generated"] += 1
		if not campaign.is_empty():
			out["promo"] += 1
			PromotionsManager.credit_contract(int(campaign["id"]))
	out["expired"] = board.pool.sweep(now, int(ctx["bank"]), ctx["tele_fn"]).size()
	out["provisioned"] = GenProvision.provision(ctx, board, now, room)
	var idle: bool = int(out["provisioned"]) == 0 and room > 0 and not (ctx["available"] as Array).is_empty()
	if idle and add_fallback(ctx, board, now, rng):
		var floor_posted: int = GenProvision.provision(ctx, board, now, room)
		out["provisioned"] = floor_posted
		out["fallback"] = 1 if floor_posted > 0 else 0
	return out


#The daily floor: one forced low-quality entry into the pool; false when no seat or row is left.
#The floor draws from a side stream seeded off the round rng so the round's later rolls stay where they would be without it.
static func add_fallback(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> bool:
	var side := RandomNumberGenerator.new()
	side.seed = rng.state
	var excluded: Array[int] = GenProvision.busy_issuers(board)
	excluded.append_array(board.pool.issuer_ids())
	var issuer: int = GenIssuer.pick(excluded, now, side)
	if issuer < 0:
		return false
	var entry: BoardEntry = GenPosting.generate_one(ctx, board, now, side, issuer, [], {}, true)
	if entry == null:
		return false
	board.pool.add(entry, now)
	return true


#Game start: the floor posting when the opening board left nothing open; the posted count.
static func opening_fallback(board: ContractBoard, now: int, rng: RandomNumberGenerator) -> int:
	var ctx: Dictionary = context(board, now)
	var room: int = GenRoom.room(board, int(ctx["roster_max"]))
	if room <= 0 or (ctx["available"] as Array).is_empty() or not add_fallback(ctx, board, now, rng):
		return 0
	return GenProvision.provision(ctx, board, now, room)
