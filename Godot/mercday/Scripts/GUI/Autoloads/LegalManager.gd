extends Node

#Legal: the permits the guild holds, the fines it owes, the mercs sitting in custody and the odd
#jobs sent to fix either. Permits, counsel and Odd Job crew size all read
#SubscriptionManager.entitlements(); nothing here branches on a plan name.

signal permits_changed
signal permit_granted(loc_id: int, kind: StringName)
signal fines_changed
signal captures_changed
signal odd_jobs_changed
signal odd_job_resolved(target: Dictionary, success: bool)
#One line per item a released merc was paid or cleared of; emitted only when something was owed.
signal return_paid(merc_uid: int, merc_name: String, lines: Array[String])

const PERMIT_OPS := &"ops"
const PERMIT_TELE := &"tele"
const PERMIT_GATE := &"gate"
#The permits a row without its own kinds list sells.
const PERMIT_KINDS: Array[StringName] = [PERMIT_OPS, PERMIT_TELE]
const GATE_COST: int = 3400
#A wall gate permit needs this Operations Permits tier and an active Operations Permit on its row.
const GATE_TIER: int = 3

#scope is the permit tier a location needs: 1 most nations, 2 restricted, 3 another domain.
#The place name is not held here: CampaignTypeDefs.permit_places() is the one source of the names.
#A row with kinds sells only those permits.
const LOCATIONS: Array[Dictionary] = [
	{"id": 0, "nation": "Nation 1", "scope": 1, "ops_cost": 400,
		"tele_cost": 250, "avg_difficulty": 2.0, "relationship": 1},
	{"id": 1, "nation": "Nation 2", "scope": 1, "ops_cost": 650,
		"tele_cost": 400, "avg_difficulty": 2.5, "relationship": 3},
	{"id": 2, "nation": "Nation 5, Restricted", "scope": 2, "kinds": [PERMIT_OPS, PERMIT_TELE, PERMIT_GATE],
		"ops_cost": 2000, "tele_cost": 1200, "avg_difficulty": 4.0, "relationship": 1},
	{"id": 3, "nation": "Nation 2", "scope": 1, "ops_cost": 900,
		"tele_cost": 550, "avg_difficulty": 3.0, "relationship": -1},
	{"id": 4, "nation": "Domain 3, Nation 8", "scope": 3,
		"ops_cost": 4200, "tele_cost": 2400, "avg_difficulty": 5.0, "relationship": 0},
	{"id": 5, "nation": "Nation 4, Restricted", "scope": 2,
		"ops_cost": 1500, "tele_cost": 900, "avg_difficulty": 3.5, "relationship": -3},
	{"id": 6, "nation": "Domain 3, Nation 9", "scope": 3,
		"ops_cost": 5000, "tele_cost": 2800, "avg_difficulty": 5.0, "relationship": 0},
	{"id": 7, "nation": "Nation 3", "scope": 1, "ops_cost": 1200,
		"tele_cost": 700, "avg_difficulty": 3.0, "relationship": 0},
	{"id": 8, "nation": "Nation 1", "scope": 1, "kinds": [PERMIT_OPS, PERMIT_TELE, PERMIT_GATE],
		"ops_cost": 400, "tele_cost": 300, "avg_difficulty": 1.5, "relationship": 2},
	{"id": 9, "nation": "Domain 2, Nation 6", "scope": 3,
		"ops_cost": 2600, "tele_cost": 1600, "avg_difficulty": 4.5, "relationship": 0},
]
const LOCATION_RULES: Array[String] = ["Rule 1", "Rule 2", "Rule 3"]
const TARGET_FINE := &"fine"
const TARGET_CAPTURE := &"capture"
const JOB_RENEGOTIATE := &"renegotiate"
const JOB_BREAKOUT := &"breakout"
#The three states permit_state reports: not held, held and usable, held while the plan no
#longer reaches the location.
const STATE_NONE: int = 0
const STATE_ACTIVE: int = 1
const STATE_INACTIVE: int = 2
#The permit location of the guild hall, so its operating permit can never fall out of reach.
var home_location: int = -1
#The separator every ledger label of this manager uses.
const LABEL_JOIN: String = " - "
const RETURN_OCCASION: String = "released"
const REDUCED_NOTE: String = "Reduced by who you know."
#The whoKnows percentages by owned tier, 0 to 8; a tier past either end reads the nearest entry.
const WHO_KNOWS_MONEY_PCT: Array[int] = [0, 5, 5, 20, 20, 25, 25, 25, 25]
const WHO_KNOWS_PRISON_PCT: Array[int] = [0, 0, 5, 5, 15, 15, 20, 20, 20]
const WHO_KNOWS_FEE_PCT: Array[int] = [0, 0, 0, 0, 0, 0, 0, 50, 100]

#Every figure below and the starting permit are untuned; no legal data table exists.
const MANAGER_SEED := 7
const JOB_DAYS := 12
const LATE_PCT := 2
const CUSTODY_FEE := 5
const ODDS_BASE := 30
const ODDS_PER_MERC := 20
const ODDS_CAP := 95
const RENEGOTIATE_WIN := 0.5
const RENEGOTIATE_LOSS := 1.25
const BREAKOUT_LOSS := 1.5
const START_PERMITS: Array[Dictionary] = [
	{"loc": -1, "ops": true, "tele": false},
]

#The location and gate tables are built at startup; the two flags guard re-entry.
const SAVE_SKIP: Array[StringName] = [&"_locations", &"_gate_places", &"_resetting", &"_restoring"]

var permits: Dictionary = {}
var fines: Array[FineData] = []
var captured: Array[CaptureData] = []
var odd_jobs: Array[OddJobData] = []
var next_fine_id: int = 1
var next_capture_id: int = 1
var next_job_id: int = 1

var _locations: Array[LegalLocationData] = []
var _rng := RandomNumberGenerator.new()
var _resetting: bool = false
var _restoring: bool = false
var _away_uids: Dictionary = {}
#wall gate id -> the country whose card sells its permit, read from the baked gate table
var _gate_places: Dictionary = {}


func _ready() -> void:
	_build_locations()
	GameState.game_started.connect(reset)
	GameState.roster_changed.connect(_restore_holds)
	GameState.day_changed.connect(_on_day_changed)
	GuildHallState.changed_hooks.append(_on_hall_changed)
	return_paid.connect(NotificationCenter.add_return)
	reset()
	_gate_places = _read_gate_places()
	MapWallGates.set_reader(gate_open)
	permits_changed.connect(MapWallGates.refresh)
	SubscriptionManager.changed.connect(MapWallGates.refresh)


#Grants the starting permit and drops every fine, capture and odd job.
func reset() -> void:
	if _locations.is_empty():
		_build_locations()
	_resetting = true
	home_location = home_location_id()
	_clear_away_rows()
	_rng = RandomNumberGenerator.new()
	_rng.seed = MANAGER_SEED
	permits.clear()
	for row: Dictionary in START_PERMITS:
		var loc: int = home_location if int(row["loc"]) < 0 else int(row["loc"])
		var held: Dictionary = {String(PERMIT_TELE): bool(row["tele"])}
		held[String(operating_kind(loc))] = bool(row["ops"])
		permits[loc] = held
	fines.clear()
	next_fine_id = 1
	captured.clear()
	next_capture_id = 1
	odd_jobs.clear()
	next_job_id = 1
	_resetting = false
	permits_changed.emit()
	fines_changed.emit()
	captures_changed.emit()
	odd_jobs_changed.emit()


#The permit location of the hall nation; -1 when it has none.
func home_location_id() -> int:
	return loc_id_of(GuildHallState.nation_name())


#The starting operating permit follows the hall to its new permit location; no other permit moves.
func _on_hall_changed() -> void:
	var moved_to: int = home_location_id()
	if moved_to == home_location:
		return
	var old_kind: String = String(operating_kind(home_location))
	var old: Dictionary = permits.get(home_location, {}) as Dictionary
	if bool(old.get(old_kind, false)):
		old[old_kind] = false
		if not old.values().has(true):
			permits.erase(home_location)
	home_location = moved_to
	if home_location >= 0:
		var held: Dictionary = permits.get_or_add(home_location, {}) as Dictionary
		held[String(operating_kind(home_location))] = true
	permits_changed.emit()


func _build_locations() -> void:
	_locations.clear()
	var names: Array[String] = CampaignTypeDefs.permit_places()
	for row: Dictionary in LOCATIONS:
		var made := LegalLocationData.new()
		made.id = int(row["id"])
		made.name = names[made.id] if made.id < names.size() else ""
		made.nation = str(row["nation"])
		made.scope = int(row["scope"])
		made.ops_cost = int(row.get("ops_cost", 0))
		made.tele_cost = int(row.get("tele_cost", 0))
		made.avg_difficulty = float(row["avg_difficulty"])
		made.relationship = int(row["relationship"])
		made.rules.assign(LOCATION_RULES)
		made.kinds.assign(row.get("kinds", PERMIT_KINDS))
		_locations.append(made)


func _on_day_changed(_day_index: int) -> void:
	_resolve_due_jobs()
	_restore_holds()


func locations() -> Array[LegalLocationData]:
	return _locations.duplicate()


func location(id: int) -> LegalLocationData:
	for row: LegalLocationData in _locations:
		if row.id == id:
			return row
	return null


func has_permit(loc_id: int, kind: StringName) -> bool:
	var held: Dictionary = permits.get(loc_id, {}) as Dictionary
	return bool(held.get(String(kind), false))


func permit_cost(loc_id: int, kind: StringName) -> int:
	var place: LegalLocationData = location(loc_id)
	if place == null:
		return 0
	if kind == PERMIT_GATE:
		return GATE_COST
	return place.tele_cost if kind == PERMIT_TELE else place.ops_cost


#The permit a location's postings and campaigns need: the Operations Permit on every row.
func operating_kind(_loc_id: int) -> StringName:
	return PERMIT_OPS


func kinds_at(loc_id: int) -> Array[StringName]:
	var place: LegalLocationData = location(loc_id)
	return place.kinds.duplicate() if place != null else ([] as Array[StringName])


func permit_title(loc_id: int, kind: StringName) -> String:
	if kind == PERMIT_TELE:
		return "Teleportation Permit"
	if kind == PERMIT_GATE:
		var place: LegalLocationData = location(loc_id)
		return (place.name + " Wall Gate Permit") if place != null else "Wall Gate Permit"
	return "Operations Permit"


#The permit tier the plan grants for this kind of permit.
func permit_tier(kind: StringName) -> int:
	var key: String = "teleport" if kind == PERMIT_TELE else "opsPermits"
	return int(SubscriptionManager.entitlements().get(key, 0))


#The tier a permit of this kind needs at a location of this scope.
func required_tier(kind: StringName, scope: int) -> int:
	return maxi(scope, GATE_TIER) if kind == PERMIT_GATE else scope


#True while the row's wall gate permit is held and active.
func gate_held(loc_id: int) -> bool:
	return permit_state(loc_id, PERMIT_GATE) == STATE_ACTIVE


#The open state of a wall gate: the gate permit of the country named for it in the gate table.
func gate_open(gate_id: String) -> bool:
	var loc_id: int = loc_id_of(String(_gate_places.get(gate_id, "")))
	return loc_id >= 0 and gate_held(loc_id)


static func _read_gate_places() -> Dictionary:
	var out: Dictionary = {}
	var data: Variant = MapData.read_json(MapData.BAKED_DIR + MapWallGates.FILE)
	var rows: Variant = (data as Dictionary).get("gates", []) if data is Dictionary else []
	if not (rows is Array):
		return out
	for row: Variant in rows as Array:
		if row is Dictionary:
			out[String((row as Dictionary).get("id", ""))] = String((row as Dictionary).get("nation", ""))
	return out


#Whether the permit may be bought right now, and the line the button prints when it may not. A
#bank that cannot cover the price closes the request without a line and reports the shortfall.
func can_request(loc_id: int, kind: StringName) -> Dictionary:
	var place: LegalLocationData = location(loc_id)
	if place == null or not place.kinds.has(kind):
		return {"ok": false, "reason": "No such permit."}
	if has_permit(loc_id, kind):
		return {"ok": false, "reason": "You already hold this permit."}
	if permit_tier(kind) < required_tier(kind, place.scope):
		return {"ok": false, "reason": "Your plan does not reach this location."}
	if kind == PERMIT_TELE and not has_permit(loc_id, PERMIT_OPS):
		return {"ok": false, "reason": "An operating permit comes first."}
	if kind == PERMIT_GATE and permit_state(loc_id, PERMIT_OPS) != STATE_ACTIVE:
		return {"ok": false, "reason": "Needs an active Operations Permit here."}
	var cost: int = permit_cost(loc_id, kind)
	if not GameState.can_afford(cost):
		return {"ok": false, "reason": "", "short": cost - GameState.bank_notes}
	return {"ok": true, "reason": ""}


func request_permit(loc_id: int, kind: StringName) -> bool:
	if not bool(can_request(loc_id, kind)["ok"]):
		return false
	if not GameState.spend(permit_cost(loc_id, kind), GameState.REASON_PERMIT,
			_ledger_label(loc_id, permit_title(loc_id, kind))):
		return false
	var held: Dictionary = permits.get(loc_id, {}) as Dictionary
	held[String(kind)] = true
	permits[loc_id] = held
	permits_changed.emit()
	permit_granted.emit(loc_id, kind)
	return true


#The percentage whoKnows takes off every new fine and bail; the highest owned tier applies.
func money_reduction() -> int:
	return _who_knows_pct(WHO_KNOWS_MONEY_PCT)


#The percentage whoKnows takes off a sentence; add_capture cuts each new sentence by it.
func prison_reduction() -> int:
	return _who_knows_pct(WHO_KNOWS_PRISON_PCT)


#The percentage whoKnows takes off the late fee: tier 7 halves it, tier 8 drops it.
func fee_reduction() -> int:
	return _who_knows_pct(WHO_KNOWS_FEE_PCT)


#The entry of a whoKnows table for the tier the guild owns.
func _who_knows_pct(table: Array[int]) -> int:
	var tier: int = int(SubscriptionManager.entitlements().get("whoKnows", 0))
	return table[clampi(tier, 0, table.size() - 1)]


func _less(amount: int, reduction_pct: int) -> int:
	return int(round(float(amount) * float(100 - reduction_pct) / 100.0))


#Files a new fine. whoKnows cuts new fines, so the reduction lands here.
func add_fine(loc_id: int, crime: String, mercs: Array[int], contract_id: int, amount: int,
		days_until_due: int) -> FineData:
	var made := FineData.new()
	made.id = next_fine_id
	next_fine_id += 1
	made.location_id = loc_id
	made.crime = crime
	made.mercs.assign(mercs)
	made.contract_id = contract_id
	made.day_issued = GameState.day()
	made.day_due = made.day_issued + maxi(0, days_until_due)
	made.amount = _less(amount, money_reduction())
	if made.amount != amount:
		made.previous_amount = amount
		made.note = REDUCED_NOTE
	made.unread = true
	fines.append(made)
	fines_changed.emit()
	return made


#Files a new capture. whoKnows cuts new bail the same way it cuts a new fine.
func add_capture(merc_uid: int, loc_id: int, crime: String, contract_id: int, sentence_days: int,
		bail: int) -> CaptureData:
	var made := CaptureData.new()
	made.id = next_capture_id
	next_capture_id += 1
	made.merc_uid = merc_uid
	made.location_id = loc_id
	made.crime = crime
	made.contract_id = contract_id
	made.day_captured = GameState.day()
	made.sentence_days = _less(sentence_days, prison_reduction())
	made.bail = _less(bail, money_reduction())
	if made.bail != bail:
		made.previous_bail = bail
		made.note = REDUCED_NOTE
	made.unread = true
	captured.append(made)
	_hold_merc(made.merc_uid, GuiTypes.MercStatus.CAPTURED, -1)
	captures_changed.emit()
	return made


func fine(id: int) -> FineData:
	for row: FineData in fines:
		if row.id == id:
			return row
	return null


func capture(id: int) -> CaptureData:
	for row: CaptureData in captured:
		if row.id == id:
			return row
	return null


#The fee for running late, charged per overdue day and frozen on the day the fine was paid.
func late_fee(f: FineData) -> int:
	if f == null:
		return 0
	var upto: int = f.day_paid if f.is_paid() and f.day_paid >= 0 else GameState.day()
	var late_days: int = maxi(0, upto - f.day_due)
	var per_day: int = int(ceil(float(f.amount * LATE_PCT) / 100.0))
	return _less(late_days * per_day, fee_reduction())


func fine_due(f: FineData) -> int:
	if f == null:
		return 0
	if f.is_paid():
		return f.paid
	return f.amount + late_fee(f)


func custody_fee(c: CaptureData) -> int:
	if c == null:
		return 0
	return maxi(0, GameState.day() - c.day_captured) * CUSTODY_FEE


func bail_due(c: CaptureData) -> int:
	if c == null:
		return 0
	return c.bail + custody_fee(c)


func unpaid_fines(loc_id: int = -1) -> Array[FineData]:
	var out: Array[FineData] = []
	for row: FineData in fines:
		if row.is_paid() or (loc_id >= 0 and row.location_id != loc_id):
			continue
		out.append(row)
	return out


func captures_at(loc_id: int) -> Array[CaptureData]:
	var out: Array[CaptureData] = []
	for row: CaptureData in captured:
		if row.location_id == loc_id:
			out.append(row)
	return out


#Good standing at a location: nothing owed there and no guild merc held there.
func good_standing(loc_id: int) -> bool:
	return unpaid_fines(loc_id).is_empty() and captures_at(loc_id).is_empty()


func total_owed() -> int:
	var total: int = 0
	for row: FineData in unpaid_fines():
		total += fine_due(row)
	for row: CaptureData in captured:
		total += bail_due(row)
	return total


func pay_fine(id: int) -> bool:
	var f: FineData = fine(id)
	if f == null or f.is_paid():
		return false
	var total: int = fine_due(f)
	if not GameState.spend(total, GameState.REASON_FINE, _ledger_label(f.location_id, "Fine")):
		return false
	f.paid = total
	f.day_paid = GameState.day()
	f.unread = false
	fines_changed.emit()
	return true


func pay_bail(id: int) -> bool:
	var c: CaptureData = capture(id)
	if c == null:
		return false
	if not GameState.spend(bail_due(c), GameState.REASON_BAIL,
			_ledger_label(c.location_id, "Bail")):
		return false
	_release(c)
	return true


#Hands the merc back when MercPool is holding one and pays what was withheld while held. For a
#capture MercPool never took, the roster merc is the one handed back.
func _release(c: CaptureData) -> void:
	var back: MercenaryData = MercPool.take_captive(c.merc_uid)
	_free_merc(c.merc_uid)
	if back == null:
		back = GameState.merc_by_uid(c.merc_uid)
	RestSystem.idle_restart(back, CampaignClock.now())
	var paid: Array[String] = ReturnPay.settle(back, RETURN_OCCASION)
	if not paid.is_empty():
		return_paid.emit(c.merc_uid, back.merc_name, paid)
	captured.erase(c)
	captures_changed.emit()


func has_unread_fine() -> bool:
	return _any_unread(fines)


func has_unread_capture() -> bool:
	return _any_unread(captured)


#Emits once when a row really turned read, so a listening screen or dot clears on the signal
#and a second call from that same handler ends the chain.
func mark_fines_seen() -> void:
	_clear_unread(fines, fines_changed)


func mark_captures_seen() -> void:
	_clear_unread(captured, captures_changed)


static func _any_unread(rows: Array) -> bool:
	for row: Variant in rows:
		if row.unread:
			return true
	return false


func _clear_unread(rows: Array, changed: Signal) -> void:
	var touched: bool = false
	for row: Variant in rows:
		if row.unread:
			row.unread = false
			touched = true
	if touched:
		changed.emit()


#The percentage counsel adds per merc on a Renegotiate. The entitlement carries the percentage
#itself, taken from the SubscriptionManager.COUNSEL_PCT tier table.
func counsel_pct() -> int:
	return maxi(0, int(SubscriptionManager.entitlements().get("counselPct", 0)))


#How many mercs the plan lets an odd job carry.
func odd_job_slots() -> int:
	return maxi(0, int(SubscriptionManager.entitlements().get("oddJobs", 0)))


func odd_job_odds(team_size: int, kind: StringName) -> int:
	if team_size <= 0:
		return 0
	var odds: int = ODDS_BASE + ODDS_PER_MERC * team_size
	if kind == JOB_RENEGOTIATE:
		odds += counsel_pct() * team_size
	return mini(ODDS_CAP, odds)


func active_odd_job(target_kind: StringName, target_id: int) -> OddJobData:
	for job: OddJobData in odd_jobs:
		if job.target_kind == target_kind and job.target_id == target_id:
			return job
	return null


func odd_job_days_left(job: OddJobData) -> int:
	if job == null:
		return 0
	return job.day_started + job.days - GameState.day()


#Whether a crew can be sent at this target right now, and the line the dialog prints otherwise.
func can_start_odd_job(target_kind: StringName, target_id: int, team: Array[int],
		pay_per: int) -> Dictionary:
	if not _target_exists(target_kind, target_id):
		return {"ok": false, "reason": "No such case."}
	var slots: int = odd_job_slots()
	if slots <= 0:
		return {"ok": false, "reason": "Odd Jobs are not part of your plan."}
	if team.is_empty():
		return {"ok": false, "reason": "Pick at least one merc."}
	if team.size() > slots:
		var word: String = "merc" if slots == 1 else "mercs"
		return {"ok": false, "reason": "Your plan allows %d %s." % [slots, word]}
	#The case comes before the crew: a job already on this case is the plainer answer, and its own
	#crew counts as busy the moment it leaves.
	if active_odd_job(target_kind, target_id) != null:
		return {"ok": false, "reason": "A job is already running on this case."}
	var seen: Dictionary = {}
	var busy: Array[int] = GameState.busy_uids()
	for uid: int in team:
		if seen.has(uid):
			return {"ok": false, "reason": "That merc is already on the crew."}
		seen[uid] = true
		if busy.has(uid):
			return {"ok": false, "reason": "One of those mercs is already busy."}
	if pay_per < 0:
		return {"ok": false, "reason": "Pay cannot be negative."}
	var cost: int = pay_per * team.size()
	if not GameState.can_afford(cost):
		return {"ok": false, "reason": "", "short": cost - GameState.bank_notes}
	return {"ok": true, "reason": ""}


func _target_exists(target_kind: StringName, target_id: int) -> bool:
	if target_kind == TARGET_FINE:
		var f: FineData = fine(target_id)
		return f != null and not f.is_paid()
	if target_kind == TARGET_CAPTURE:
		return capture(target_id) != null
	return false


#Pays the crew up front and files the job; null when it cannot be sent.
func start_odd_job(target_kind: StringName, target_id: int, kind: StringName, team: Array[int],
		pay_per: int) -> OddJobData:
	if not bool(can_start_odd_job(target_kind, target_id, team, pay_per)["ok"]):
		return null
	var tail: String = "Renegotiate" if kind == JOB_RENEGOTIATE else "Break Out"
	var loc_id: int = _target_location(target_kind, target_id)
	if not GameState.spend(pay_per * team.size(), GameState.REASON_ODD_JOB,
			_ledger_label(loc_id, tail)):
		return null
	var job := OddJobData.new()
	job.id = next_job_id
	next_job_id += 1
	job.target_kind = target_kind
	job.target_id = target_id
	job.kind = kind
	job.team.assign(team)
	job.pay_per = pay_per
	job.day_started = GameState.day()
	job.days = JOB_DAYS
	job.odds = odd_job_odds(team.size(), kind)
	odd_jobs.append(job)
	for uid: int in job.team:
		_hold_merc(uid, GuiTypes.MercStatus.ODD_JOB, _job_end_minute(job))
	odd_jobs_changed.emit()
	return job


func _resolve_due_jobs() -> void:
	var due: Array[OddJobData] = []
	for job: OddJobData in odd_jobs:
		if odd_job_days_left(job) <= 0:
			due.append(job)
	if due.is_empty():
		return
	for job: OddJobData in due:
		for uid: int in job.team:
			_free_merc(uid)
		var success: bool = _rng.randi_range(1, 100) <= job.odds
		_apply_odd_job(job, success)
		odd_jobs.erase(job)
		odd_job_resolved.emit({"kind": job.target_kind, "id": job.target_id}, success)
	odd_jobs_changed.emit()


#A won Renegotiate halves the fine and a lost one raises it; a won Break Out frees the merc with
#no bail and a lost one raises the bail.
func _apply_odd_job(job: OddJobData, success: bool) -> void:
	if job.target_kind == TARGET_FINE:
		var f: FineData = fine(job.target_id)
		if f == null or f.is_paid():
			return
		f.previous_amount = f.amount
		f.amount = maxi(1, int(round(float(f.amount)
			* (RENEGOTIATE_WIN if success else RENEGOTIATE_LOSS))))
		f.note = "Renegotiated." if success else "Renegotiation failed."
		f.unread = true
		fines_changed.emit()
		return
	var c: CaptureData = capture(job.target_id)
	if c == null:
		return
	if success:
		_release(c)
		return
	c.previous_bail = c.bail
	c.bail = maxi(1, int(round(float(c.bail) * BREAKOUT_LOSS)))
	c.note = "Break out failed."
	c.unread = true
	captures_changed.emit()


func _ledger_label(loc_id: int, tail_text: String) -> String:
	var place: LegalLocationData = location(loc_id)
	var head: String = place.name if place != null else "Legal"
	return head + LABEL_JOIN + tail_text


func _target_location(target_kind: StringName, target_id: int) -> int:
	if target_kind == TARGET_FINE:
		var f: FineData = fine(target_id)
		return f.location_id if f != null else -1
	var c: CaptureData = capture(target_id)
	return c.location_id if c != null else -1


#The minute the crew is due back: midnight of the day the job resolves on.
func _job_end_minute(job: OddJobData) -> int:
	return (job.day_started + job.days) * CampaignClock.MINUTES_PER_DAY


#The away registry is shared, so the manager tracks only the rows it wrote itself.
func _hold_merc(uid: int, status: int, until_minute: int) -> void:
	if GameState.set_away(uid, status, until_minute):
		_away_uids[uid] = true


#A new game wipes the shared away registry while the rows here live on, so every signal the
#manager hears writes its own holds back.
func _restore_holds() -> void:
	if _resetting or _restoring:
		return
	_restoring = true
	for row: CaptureData in captured:
		_restore_one(row.merc_uid, GuiTypes.MercStatus.CAPTURED, -1)
	for job: OddJobData in odd_jobs:
		for uid: int in job.team:
			_restore_one(uid, GuiTypes.MercStatus.ODD_JOB, _job_end_minute(job))
	_restoring = false


#Only a hold this manager wrote and the registry lost is written again.
func _restore_one(uid: int, status: int, until_minute: int) -> void:
	if not _away_uids.has(uid):
		return
	if GameState.away_status(uid) != -1:
		return
	_hold_merc(uid, status, until_minute)


func _free_merc(uid: int) -> void:
	if not _away_uids.has(uid):
		return
	_away_uids.erase(uid)
	GameState.clear_away(uid)


func _clear_away_rows() -> void:
	var held: Array[int] = []
	held.assign(_away_uids.keys())
	_away_uids.clear()
	for uid: int in held:
		GameState.clear_away(uid)


#What the Permits card prints for one permit: nothing, a live permit, or one kept on file while
#the plan no longer reaches this location.
func permit_state(loc_id: int, kind: StringName) -> int:
	if not has_permit(loc_id, kind):
		return STATE_NONE
	if loc_id == home_location and kind == operating_kind(loc_id):
		return STATE_ACTIVE
	var place: LegalLocationData = location(loc_id)
	if place == null:
		return STATE_ACTIVE
	if kind == PERMIT_GATE and permit_state(loc_id, PERMIT_OPS) != STATE_ACTIVE:
		return STATE_INACTIVE
	return STATE_ACTIVE if permit_tier(kind) >= required_tier(kind, place.scope) else STATE_INACTIVE


#The permit location id of a country name, or -1 for any other name.
func loc_id_of(place: String) -> int:
	return CampaignTypeDefs.permit_places().find(place)


#True when the country's operating permit (see operating_kind) is active.
func ops_held_at(place: String) -> bool:
	return _held_at(place, operating_kind(loc_id_of(place)))


func tele_held_at(place: String) -> bool:
	return _held_at(place, PERMIT_TELE)


func _held_at(place: String, kind: StringName) -> bool:
	var loc_id: int = loc_id_of(place)
	return loc_id >= 0 and permit_state(loc_id, kind) == STATE_ACTIVE


#Every open case at one location: the unpaid fines first, then the mercs held there. days counts
#the days past due on a fine and the days of sentence left on a capture.
func violations(loc_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var today: int = GameState.day()
	for row: FineData in unpaid_fines(loc_id):
		out.append({"kind": TARGET_FINE, "id": row.id, "crime": row.crime,
			"amount": fine_due(row), "days": today - row.day_due})
	for row: CaptureData in captures_at(loc_id):
		out.append({"kind": TARGET_CAPTURE, "id": row.id, "crime": row.crime,
			"amount": bail_due(row), "days": row.remaining(today)})
	return out


#One row turns read when its Review opens; the tab that lists it never clears the whole list.
func mark_fine_read(id: int) -> void:
	_mark_read(fine(id), fines_changed)


func mark_capture_read(id: int) -> void:
	_mark_read(capture(id), captures_changed)


func _mark_read(row: Variant, changed: Signal) -> void:
	if row == null or not row.unread:
		return
	row.unread = false
	changed.emit()


func paid_fines() -> Array[FineData]:
	var out: Array[FineData] = []
	for row: FineData in fines:
		if row.is_paid():
			out.append(row)
	return out


#How many cells of a progress bar one running job has filled.
func job_cells(job: OddJobData, cells: int = 20) -> int:
	if job == null or cells <= 0:
		return 0
	var span: int = maxi(1, job.days)
	var elapsed: int = clampi(GameState.day() - job.day_started, 0, span)
	return clampi(int(floor(float(elapsed) / float(span) * float(cells))), 0, cells)
