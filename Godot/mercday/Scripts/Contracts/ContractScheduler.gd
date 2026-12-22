class_name ContractScheduler
extends RefCounted

#Drives one contract a game-clock step at a time: travel out, the event chain, the closing rest,
#travel back. Every phase calls a ContractManager half, so a scheduled run and ContractManager.run
#emit the same lines in the same order. The caller advances the clock to next_due() before step().
#At 22:00 whatever phase is running is suspended and the party camps. A camp that begins under two
#hours before 6:00 skips the roll and the rest and breaks at 6:00; a longer camp takes the one
#respite roll of the night and rests its full six hours, so a camp begun after midnight wakes past
#6:00. The suspended phase then resumes with the minutes it had left.

enum Phase {TRAVEL_OUT, EVENT, GAP, CLOSING_REST, NIGHT, TRAVEL_BACK, DONE}

const NIGHT_START_HOUR := 22
const NIGHT_END_HOUR := 6
#A camp with less than this left before 6:00 is too short to roll or rest; the party only waits.
const SHORT_NIGHT_MINUTES := 120

const SAVE_SKIP: Array[StringName] = []

var run: ContractRun = null
var phase: int = Phase.TRAVEL_OUT
var next_minute: int = 0
var travel_minutes: int = CampaignClock.TRAVEL_MINUTES
#Minutes of the leg to the site and of the leg home, each measured on its own; travel_minutes is the out leg.
var travel_out_minutes: int = CampaignClock.TRAVEL_MINUTES
var travel_back_minutes: int = CampaignClock.TRAVEL_MINUTES
var resume_phase: int = Phase.EVENT
var resume_minutes: int = 0
var mishap_index: int = 0
var events_run: int = 0
var gap_kind: String = ""

#Whether the camp now running takes its respite roll and its rest; false for a camp under two hours.
var night_rests: bool = true

#Minutes the phase now due was scheduled for; the CLOCK line it emits carries this delta.
var phase_minutes: int = 0

#Minutes the current camp runs, 22:00 to 6:00; kept apart so phase_minutes survives the night.
var night_minutes: int = 0

#The minute the party turned for home; -1 until then.
var back_start_minute: int = -1

#Packable inputs of both legs of the map trip (HaltPlan.trip_halts); empty for a run without one. Its start_img is the
#point the trip left from and the leg home ends at.
var trip_in: Dictionary = {}
#Per night of the leg out and of the leg home: {night (its 22:00 minute), town (settlement id, "" open ground), w}.
#Each list is built at the first night of its leg, before that night settles.
var out_halts: Array[Dictionary] = []
var back_halts: Array[Dictionary] = []
#Bits of the lists built: 1 the leg out, 2 the leg home.
var halts_built: int = 0
#Settlement id of the town the night now settling is spent in; "" otherwise.
var halt_town: String = ""


#The party leaves now: the boosts, penalties and log header land at once and travel is the first step.
#A Local run has no travel, so its first event is due at once. back_minutes -1 takes the out minutes.
static func create(contract_run: ContractRun, minutes: int, now: int, back_minutes: int = -1) -> ContractScheduler:
	var scheduler := ContractScheduler.new()
	scheduler.run = contract_run
	var local: bool = ContractManager.is_local(contract_run)
	scheduler.travel_minutes = 0 if local else maxi(0, minutes)
	scheduler.travel_out_minutes = scheduler.travel_minutes
	scheduler.travel_back_minutes = scheduler.travel_minutes if local or back_minutes < 0 else back_minutes
	ContractManager.depart(contract_run)
	scheduler.phase = Phase.EVENT if local else Phase.TRAVEL_OUT
	scheduler.phase_minutes = scheduler.travel_minutes
	scheduler.next_minute = now + scheduler.travel_minutes
	if local and contract_run.deadline_minute > 0 and now + contract_run.completion_minutes > contract_run.deadline_minute:
		ContractManager.fail_late(contract_run)
		scheduler._head_home()
		return scheduler
	if is_night_minute(now):
		scheduler._suspend()
	return scheduler


func next_due() -> int:
	if phase == Phase.NIGHT or phase == Phase.DONE:
		return next_minute
	if _should_camp():
		return CampaignClock.now()
	return mini(next_minute, _next_night_start(CampaignClock.now()))


func is_done() -> bool:
	return phase == Phase.DONE


#Settles the phase that just came due and schedules the next one; the clock is already at next_due().
func step() -> void:
	if run == null:
		phase = Phase.DONE
		return
	if _should_camp():
		_suspend()
		return
	match phase:
		Phase.TRAVEL_OUT:
			_arrive()
		Phase.EVENT:
			await _event_step()
		Phase.GAP:
			await _gap_step()
		Phase.CLOSING_REST:
			await _closing_step()
		Phase.NIGHT:
			await _wake_step()
		Phase.TRAVEL_BACK:
			_home_step()


#Night has fallen on a phase that still has minutes to run, so the party makes camp instead.
func _should_camp() -> bool:
	if phase == Phase.NIGHT or phase == Phase.DONE:
		return false
	return is_night_minute(CampaignClock.now()) and next_minute > CampaignClock.now()


func _arrive() -> void:
	run.emit(CampaignClock.line("travel out", travel_minutes))
	if run.deadline_minute > 0 and CampaignClock.now() + run.completion_minutes > run.deadline_minute:
		ContractManager.fail_late(run)
		_head_home()
		return
	_queue(Phase.EVENT, 0)


func _event_step() -> void:
	var due: Dictionary = ContractManager.next_event(run, mishap_index)
	var name: String = String(due["name"])
	var is_primary: bool = bool(due["is_primary"])
	if bool(due["missing"]):
		ContractManager.emit_missing(run, name, is_primary)
		if is_primary:
			_head_home()
			return
		mishap_index += 1
		_queue(Phase.EVENT, 0)
		return
	await ContractManager.run_one_event(run, due["event"] as EventData, name, is_primary)
	events_run += 1
	if not is_primary:
		mishap_index += 1
	if run.living_team().is_empty():
		_died()
		return
	if is_primary or run.failed_event != "":
		if ContractManager.is_local(run):
			_head_home()
			return
		var rest: int = ContractManager.rest_minutes(run, RestSystem.KIND_RESPITE)
		if rest <= 0:
			_head_home()
			return
		_queue(Phase.CLOSING_REST, rest)
		return
	var gap: Dictionary = ContractManager.gap_minutes(run)
	gap_kind = String(gap["kind"])
	_queue(Phase.GAP, int(gap["minutes"]))


func _gap_step() -> void:
	run.emit(CampaignClock.line(ContractManager.gap_tag(gap_kind), phase_minutes))
	await ContractManager.settle_gap(run, gap_kind)
	if run.living_team().is_empty():
		_died()
		return
	_queue(Phase.EVENT, 0)


func _closing_step() -> void:
	run.emit(CampaignClock.line("respite", phase_minutes))
	await ContractManager.settle_rest(run, RestSystem.KIND_RESPITE, RestSystem.RESPITE_MINUTES)
	if run.living_team().is_empty():
		_died()
		return
	_head_home()


func _home_step() -> void:
	if not ContractManager.is_local(run):
		run.emit(CampaignClock.line("travel back", travel_back_minutes))
	ContractManager.arrive_home(run)
	phase = Phase.DONE
	next_minute = CampaignClock.now()


#The field camps from 22:00; the suspended phase keeps whatever minutes it had left.
func _suspend() -> void:
	var now: int = CampaignClock.now()
	resume_phase = phase
	resume_minutes = maxi(0, next_minute - now)
	var wake6: int = next_wake_minute(now)
	night_rests = (wake6 - now) >= SHORT_NIGHT_MINUTES
	var wake: int = wake6
	if night_rests:
		wake = maxi(wake6, now + RestSystem.RESPITE_MINUTES)
	phase = Phase.NIGHT
	night_minutes = wake - now
	next_minute = wake


#Camp breaks: a camp long enough takes the night's respite roll and rest, then the phase picks up again.
#A night spent in a town takes no respite roll.
func _wake_step() -> void:
	await _build_halts()
	_halt_at(CampaignClock.now() - night_minutes)
	run.emit(CampaignClock.line("night", night_minutes))
	if night_rests:
		await ContractManager.settle_rest(run, RestSystem.KIND_RESPITE, RestSystem.RESPITE_MINUTES,
			not ContractManager.is_local(run) and halt_town == "")
		if run.living_team().is_empty():
			_halt_clear()
			_died()
			return
	_halt_clear()
	phase = resume_phase
	next_minute = CampaignClock.now() + resume_minutes


func _head_home() -> void:
	if ContractManager.is_local(run):
		_home_step()
		return
	back_start_minute = CampaignClock.now()
	back_halts = []
	halts_built &= ~2
	_queue(Phase.TRAVEL_BACK, travel_back_minutes)


#Builds the halt list of the travel leg the camp suspended, spread over frames by FrameSlicer, unless it is built; a
#list a run already holds counts as built.
func _build_halts() -> void:
	var side: int = 0 if resume_phase == Phase.TRAVEL_OUT else 1 if resume_phase == Phase.TRAVEL_BACK else -1
	if side < 0 or (halts_built & (1 << side)) != 0:
		return
	if not (back_halts if side == 1 else out_halts).is_empty() or trip_in.is_empty():
		halts_built |= 1 << side
		return
	var list: Array[Dictionary] = await HaltPlan.trip_halts_sliced(trip_in, side, back_start_minute)
	if side == 0:
		out_halts = list
	else:
		back_halts = list
	halts_built |= 1 << side


#Sets halt_town and the run's halt place from the halt list of the leg the camp begun at minute camp suspended; a night
#of any other phase, or one the list does not hold, is open ground.
func _halt_at(camp: int) -> void:
	halt_town = ""
	var list: Array[Dictionary] = []
	if resume_phase == Phase.TRAVEL_OUT:
		list = out_halts
	elif resume_phase == Phase.TRAVEL_BACK:
		list = back_halts
	var night: int = camp - posmod(camp - NIGHT_START_HOUR * CampaignClock.MINUTES_PER_HOUR, CampaignClock.MINUTES_PER_DAY)
	for h: Dictionary in list:
		if int(h.get("night", -1)) == night:
			halt_town = String(h.get("town", ""))
			break
	if run != null:
		run.halt_place = place_of(halt_town)


func _halt_clear() -> void:
	halt_town = ""
	if run != null:
		run.halt_place = null


#Locations row of the settlement with id town, by its name; null for "" or a town no row names.
static func place_of(town: String) -> LocationData:
	if town == "":
		return null
	var ms: MapSettlements = MapSettlements.load_default()
	var i: int = ms.index_of_id(town) if ms != null else -1
	if i < 0:
		return null
	return DataManager.locations.get(ms.name_of(i), null) as LocationData


#Nobody left standing: the survivors never march back, so the return settles on the spot.
func _died() -> void:
	ContractManager.arrive_home(run)
	phase = Phase.DONE
	next_minute = CampaignClock.now()


func _queue(next_phase: int, minutes: int) -> void:
	phase = next_phase
	phase_minutes = maxi(0, minutes)
	next_minute = CampaignClock.now() + phase_minutes
	if is_night_minute(CampaignClock.now()):
		_suspend()


#Shared with GameState: 22:00 to 6:00 is night, when nothing in the field moves.
static func is_night_minute(minute: int) -> bool:
	var hour: int = int((minute % CampaignClock.MINUTES_PER_DAY) / float(CampaignClock.MINUTES_PER_HOUR))
	return hour >= NIGHT_START_HOUR or hour < NIGHT_END_HOUR


#The next time the clock reads this hour:00 strictly after this minute.
static func next_hour_after(minute: int, hour: int) -> int:
	var day_start: int = minute - (minute % CampaignClock.MINUTES_PER_DAY)
	var at: int = day_start + hour * CampaignClock.MINUTES_PER_HOUR
	if at <= minute:
		at += CampaignClock.MINUTES_PER_DAY
	return at


#The next 6:00 strictly after this minute.
static func next_wake_minute(minute: int) -> int:
	return next_hour_after(minute, NIGHT_END_HOUR)


#The next 22:00 strictly after this minute.
func _next_night_start(minute: int) -> int:
	return next_hour_after(minute, NIGHT_START_HOUR)
