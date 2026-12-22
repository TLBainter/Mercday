class_name DailyContractRound
#The 8:00 round: generate into the pool, sweep it, then provision the roster in priority order.


#rows_by_type, when given, stands in for the per-type library rows the context would otherwise load.
static func context(board: ContractBoard, now: int, rows_by_type: Variant = null) -> Dictionary:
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
	if rows_by_type == null:
		rows_by_type = {}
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


#One round taken a piece at a time: a begun round loads one contract type per step() and then builds its
#context; after that each step() runs one generation job, and the call after the last job sweeps,
#provisions and returns false. out holds the round's counts once step() has returned false.
#A sliced round claims the parked walk search on every step(). A posting is drawn and routed by one pass in one step;
#a pass that parks a walk search past the frame budget leaves it to the next steps, which continue it and pass again,
#and the step whose pass is not dropped posts it.
class Steps:
	var out: Dictionary = {}
	var sliced: bool = false
	#Pop limit of every route pass and parked search advance (-1: the frame budget alone).
	var pops: int = -1
	var _draft: Dictionary = {}
	var _floor: bool = false
	var _ctx: Dictionary = {}
	var _board: ContractBoard = null
	var _now: int = 0
	var _rng: RandomNumberGenerator = null
	var _room: int = 0
	var _jobs: Array[Dictionary] = []
	var _next: int = 0
	var _done: bool = false
	var _types: Array[String] = []
	var _rows: Dictionary = {}
	var _loading: bool = false
	var _frame: int = -1
	var _frame_start: int = 0

	func load_then_start(board: ContractBoard, now: int, rng: RandomNumberGenerator) -> void:
		_board = board
		_now = now
		_rng = rng
		_types = ContractLibrary.contract_type_names()
		_loading = true

	func start(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> void:
		_ctx = ctx
		_board = board
		_now = now
		_rng = rng
		_room = GenRoom.room(board, int(ctx["roster_max"]))
		out = {"room": _room, "generated": 0, "promo": 0, "provisioned": 0, "expired": 0, "fallback": 0}
		var story: Array[BoardEntry] = GenStory.due(now)
		if _room <= 0 and story.is_empty():
			out["stop"] = "no room"
			_done = true
			return
		for entry: BoardEntry in story:
			board.pool.add(entry, now)
		for i: int in GenLikelihood.count(float(ctx["rates"]["blended"]), rng, float(ctx.get("ramp", 0.0))):
			_jobs.append({})
		for campaign: Dictionary in ctx["campaigns"]:
			for hit: Dictionary in GenPromo.hits(campaign, rng):
				_jobs.append({"hit": hit, "campaign": campaign})

	#A round that stops before its context is built.
	func stop(result: Dictionary) -> void:
		out = result
		_done = true

	func step() -> bool:
		if sliced:
			RouteMeasure.round_claim()
			if Engine.get_process_frames() != _frame:
				_frame = Engine.get_process_frames()
				_frame_start = Time.get_ticks_usec()
		if _loading:
			if _rows.size() < _types.size():
				var type_name: String = _types[_rows.size()]
				_rows[type_name] = ContractLibrary.contracts_for_type(type_name)
				return true
			_loading = false
			start(DailyContractRound.context(_board, _now, _rows), _board, _now, _rng)
			return not _done
		if _done:
			return false
		if not _draft.is_empty():
			return _work_draft()
		if _next < _jobs.size():
			var job: Dictionary = _jobs[_next]
			_next += 1
			if not _run_job(job):
				_next = _jobs.size()
			return true
		_finish()
		if not _draft.is_empty():
			return _work_draft()
		_done = true
		return false

	#Routes the drafted posting by one pass or advance and posts it once a pass finished it; the value of step().
	func _work_draft() -> bool:
		if not _draft.has("done"):
			_route_step()
			if not _draft.has("done"):
				return true
		var made: Dictionary = _draft
		_draft = {}
		if _floor:
			_post_floor(made["done"])
			_done = true
			return false
		_post(made["done"], made["campaign"])
		return true

	#One route pass of the drafted posting, or one advance of the parked walk. A pass that is not dropped finishes the
	#posting into the draft's "done", so the searches of its offered modes are paced as well.
	#An advance gets the frame budget less the round's work since its first step in this frame; a pass gets half of
	#that, which leaves the rest of the frame for the pass work outside the walk searches.
	func _route_step() -> void:
		var left: int = maxi(0, FrameSlicer.BUDGET_USEC - (Time.get_ticks_usec() - _frame_start))
		if RouteMeasure.parked():
			RouteMeasure.defer_advance(left, pops)
			return
		RouteMeasure.defer_begin(left / 2, pops)
		GenPosting.route(_draft["entry"])
		var done: BoardEntry = GenPosting.finish(_draft, _now)
		if not RouteMeasure.defer_end():
			_draft["done"] = done
		else:
			GenPosting.null_reason = ""

	#False when no issuer is left for an open job, which ends the job list.
	func _run_job(job: Dictionary) -> bool:
		var excluded: Array[int] = GenProvision.busy_issuers(_board)
		excluded.append_array(_board.pool.issuer_ids())
		var campaign: Dictionary = job.get("campaign", {})
		var applied: Array[String] = []
		if not campaign.is_empty():
			applied = GenPick.criteria(job["hit"], campaign, _ctx, excluded)
			if not (job["hit"]["criteria"] as Array).is_empty() and applied.is_empty():
				return true
		var only: Array[int] = []
		if applied.has("issuers"):
			only.assign(campaign["issuers"])
		var issuer: int = GenIssuer.pick(excluded, _now, _rng, only)
		if issuer < 0:
			return not only.is_empty()
		if sliced:
			_draft = GenPosting.draft(_ctx, _board, _now, _rng, issuer, applied, campaign)
			if not _draft.is_empty():
				_work_draft()
			return true
		_post(GenPosting.generate_one(_ctx, _board, _now, _rng, issuer, applied, campaign), campaign)
		return true

	func _post(entry: BoardEntry, campaign: Dictionary) -> void:
		if entry == null:
			return
		_board.pool.add(entry, _now)
		out["generated"] += 1
		if not campaign.is_empty():
			out["promo"] += 1
			PromotionsManager.credit_contract(int(campaign["id"]))

	func _finish() -> void:
		out["expired"] = _board.pool.sweep(_now, int(_ctx["bank"]), _ctx["tele_fn"]).size()
		out["provisioned"] = GenProvision.provision(_ctx, _board, _now, _room)
		var idle: bool = int(out["provisioned"]) == 0 and _room > 0 and not (_ctx["available"] as Array).is_empty()
		if not idle:
			return
		if sliced:
			_draft = DailyContractRound.fallback_draft(_ctx, _board, _now, _rng)
			_floor = true
			return
		if DailyContractRound.add_fallback(_ctx, _board, _now, _rng):
			_count_floor()

	func _post_floor(entry: BoardEntry) -> void:
		if entry == null:
			return
		_board.pool.add(entry, _now)
		_count_floor()

	func _count_floor() -> void:
		var floor_posted: int = GenProvision.provision(_ctx, _board, _now, _room)
		out["provisioned"] = floor_posted
		out["fallback"] = 1 if floor_posted > 0 else 0


#A round with no room and no story due stops before the context is built.
static func begin(board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Steps:
	var steps := Steps.new()
	steps.sliced = true
	var room: int = GenRoom.room(board, SubscriptionManager.max_contracts())
	if room <= 0 and GenStory.due(now).is_empty():
		steps.stop({"room": room, "generated": 0, "promo": 0, "provisioned": 0, "expired": 0, "fallback": 0,
			"stop": "no room"})
	else:
		steps.load_then_start(board, now, rng)
	return steps


#Generate, sweep, provision; a round that posts nothing while a merc is free and room is left adds the floor posting.
static func run_with(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Dictionary:
	var steps := Steps.new()
	steps.start(ctx, board, now, rng)
	while steps.step():
		pass
	return steps.out


#The daily floor: one forced low-quality entry into the pool; false when no seat or row is left.
#The floor draws from a side stream seeded off the round rng so the round's later rolls stay where they would be without it.
static func add_fallback(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> bool:
	var made: Dictionary = fallback_draft(ctx, board, now, rng)
	if made.is_empty():
		return false
	GenPosting.route(made["entry"])
	var entry: BoardEntry = GenPosting.finish(made, now)
	if entry == null:
		return false
	board.pool.add(entry, now)
	return true


#The draw of the floor posting (GenPosting.draft); empty when no seat or row is left.
static func fallback_draft(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Dictionary:
	var side := RandomNumberGenerator.new()
	side.seed = rng.state
	var excluded: Array[int] = GenProvision.busy_issuers(board)
	excluded.append_array(board.pool.issuer_ids())
	var issuer: int = GenIssuer.pick(excluded, now, side)
	if issuer < 0:
		return {}
	return GenPosting.draft(ctx, board, now, side, issuer, [], {}, true)


#Game start: the floor posting when the opening board left nothing open; the posted count.
static func opening_fallback(board: ContractBoard, now: int, rng: RandomNumberGenerator) -> int:
	var ctx: Dictionary = context(board, now)
	var room: int = GenRoom.room(board, int(ctx["roster_max"]))
	if room <= 0 or (ctx["available"] as Array).is_empty() or not add_fallback(ctx, board, now, rng):
		return 0
	return GenProvision.provision(ctx, board, now, room)
