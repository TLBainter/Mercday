class_name ContractRun extends RefCounted

#Mutable state of one contract playthrough: the team, its dead, per-event outcomes and the narration log.

const SAVE_SKIP: Array[StringName] = [&"line_fn"]
#Types.tsv vehicle class of each travel mode key that rides a vehicle; foot and teleport belong to none.
const VEHICLE_CLASSES: Dictionary = {"caravan": "Land", "horse": "Land", "train": "Land", "airship": "Air"}
#The dispatch role whose holder drives the vehicle of a leg.
const DRIVER_ROLE: String = "Driver"

var contract: ContractData = null
var team: Array[MercenaryData] = []
var line_fn: Callable = Callable()
var casualties: Array[MercenaryData] = []
var outcomes: Array[Dictionary] = []
var verdict: String = ""
var reward_paid: int = 0
var failed_event: String = ""
#A rolled mishap ran or a timeline mishap step occurred.
var mishap_fired: bool = false
#Complete-by minute copied from the entry at dispatch (0 = unbounded); the scheduler fails a late arrival from it.
var deadline_minute: int = 0
#Minutes the job takes after arrival, copied from the entry at dispatch; arrival plus these must land by the deadline.
var completion_minutes: int = 0
var modifier_record: Dictionary = {}
var penalties_by_merc: Dictionary = {}
var encounter_logs: Array[String] = []
var location: LocationData = null
#Locations row of the town the night now settling is spent in; null on open ground and outside a night.
var halt_place: LocationData = null
var log_lines: Array[String] = []
#Facts about the assigned primary event's enemies: tags, count, speed, max_hp, failed.
var target_record: Dictionary = {}
#Event names already fired through EventTrigger this run; one firing per event.
var triggered_events: Array[String] = []
#Living betrayers that left the party.
var defectors: Array[MercenaryData] = []
#Every merc that switched sides this contract, alive or dead.
var betrayers: Array[MercenaryData] = []
#Mercs that fled and abandoned the party.
var departed: Array[MercenaryData] = []
#Mercs carried off by kidnappers.
var kidnapped: Array[MercenaryData] = []
#Captives a Rescue contract brought home, and the missing-pool record its battle uses.
var rescued: Array[MercenaryData] = []
var rescue_record: Dictionary = {}
#Team-wide event names that happened without an outcome of their own; never appended to outcomes.
var event_marks: Array[String] = []
#MercenaryData to Array[String]: marks that belong to one merc.
var merc_marks: Dictionary = {}
#Uids of the mercs who lost HP in an event since GameState last read them; one entry per merc per event.
var hurt_uids: PackedInt32Array = PackedInt32Array()
#The dispatch Leader slot's merc uid; -1 = no leader.
var leader_uid: int = -1
#The dispatch travel mode key (GuiTypes); a vehicle chase reads its speed.
var travel_mode: String = "foot"
#The dispatch travel mode key (GuiTypes) of the leg home.
var return_mode: String = "foot"
#Dispatch roles, merc_uid to role label.
var roles: Dictionary = {}
#The running timeline step's normalized Event Config cell; "" outside a timeline event step.
var step_config: String = ""
#The running timeline step's Unsavory percent; 0 outside a timeline step.
var step_unsavory: int = 0
#Timeline carried dice, one signed tally (flaws negative): forward lasts the contract, next feeds the next check only.
var carry_forward: int = 0
var carry_next: int = 0
#The merc_uid of the contract's MVP, set when experience is awarded; -1 = none.
var mvp_uid: int = -1
#The odds the Dispatch window showed; -1 = none.
var shown_odds: int = -1
#The odds re-priced at departure; -1 = not priced.
var depart_odds: int = -1
#The Dispatch window's prepared model; null outside a GUI dispatch.
var odds_model: OddsModel = null


#A fresh run for this contract and team, with the contract's start location looked up.
static func make(source: ContractData, party: Array[MercenaryData], narrate: Callable,
		leader_id: int = -1) -> ContractRun:
	var fresh := ContractRun.new()
	fresh.contract = source
	fresh.team.assign(party)
	fresh.narrate_to(narrate)
	fresh.leader_uid = leader_id
	if source != null and source.location_a != "":
		fresh.location = DataManager.locations.get(source.location_a, null) as LocationData
	return fresh


#Where the party is for rules that read place: the halt town while a night in one settles, else the contract site.
func here() -> LocationData:
	return halt_place if halt_place != null else location


#Where emitted lines go besides log_lines; set at make and again on a restored run.
func narrate_to(narrate: Callable) -> void:
	line_fn = narrate


func living_team() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for merc: MercenaryData in team:
		if merc != null and not merc.is_dead:
			out.append(merc)
	return out


#Every merc who started the contract: the team and those it lost to death, flight, kidnapping or defection.
func took_part() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for pool: Array in [team, casualties, departed, kidnapped, defectors]:
		for merc: MercenaryData in pool:
			if merc != null and not out.has(merc):
				out.append(merc)
	return out


#The living team member holding the leader uid; null once the leader is dead, taken, fled or defected.
func leader() -> MercenaryData:
	if leader_uid < 0:
		return null
	for merc: MercenaryData in living_team():
		if merc.merc_uid == leader_uid:
			return merc
	return null


#Living members holding a role, team order; "Leader" is the living leader alone.
func holders(role: String) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	if role == "Leader":
		var head: MercenaryData = leader()
		if head != null:
			out.append(head)
		return out
	for merc: MercenaryData in living_team():
		if String(roles.get(merc.merc_uid, "")) == role:
			out.append(merc)
	return out


#Types.tsv vehicle classes of the leg out and the leg home, each once; a walked or teleported leg adds none.
func vehicle_classes() -> PackedStringArray:
	var out := PackedStringArray()
	for mode: String in [travel_mode, return_mode]:
		var vehicle: String = String(VEHICLE_CLASSES.get(mode, ""))
		if vehicle != "" and not out.has(vehicle):
			out.append(vehicle)
	return out


#The Types.tsv DRIVER word on the row of a VEHICLE class (Air Pilot, Land Driver, Water Captain); "" for none.
static func driver_word(vehicle: String) -> String:
	var vehicles: Array = DataManager.type_columns.get("VEHICLE", []) as Array
	var drivers: Array = DataManager.type_columns.get("DRIVER", []) as Array
	var at: int = vehicles.find(vehicle)
	if vehicles.size() != drivers.size() or at < 0:
		return ""
	return String(drivers[at])


#The Travel Type words this merc holds on the run: the vehicle class of each leg, and for the living Driver the
#driver word of each of those classes.
func travel_types(merc: MercenaryData) -> PackedStringArray:
	var out: PackedStringArray = vehicle_classes()
	if merc == null or not holders(DRIVER_ROLE).has(merc):
		return out
	for vehicle: String in vehicle_classes():
		var word: String = driver_word(vehicle)
		if word != "" and not out.has(word):
			out.append(word)
	return out


#The Event Config cell events read: the running step's cell, else the contract's own.
func event_config() -> String:
	if step_config != "":
		return step_config
	return contract.event_config if contract != null else ""


func carry_bonus() -> int:
	return carry_forward + carry_next


func add_carry(scope: String, amount: int) -> void:
	if scope == "next":
		carry_next += amount
	else:
		carry_forward += amount


func consume_next() -> void:
	carry_next = 0


func difficulty() -> float:
	return contract.difficulty if contract != null else 0.0


func remove_dead(dead: Array[MercenaryData]) -> Array[MercenaryData]:
	return _move_out(dead, casualties)


func remove_departed(mercs: Array[MercenaryData]) -> Array[MercenaryData]:
	return _move_out(mercs, departed)


func remove_kidnapped(mercs: Array[MercenaryData]) -> Array[MercenaryData]:
	return _move_out(mercs, kidnapped)


#Takes one merc off the team into a roster list and returns the campaign state expiry lines.
func depart(merc: MercenaryData, into: Array[MercenaryData]) -> Array[String]:
	var gone: Array[MercenaryData] = [merc]
	_move_out(gone, into)
	var lines: Array[String] = StateCampaign.expire_campaign_states(merc, CampaignClock.now())
	TraitRuntime.revert_scope(merc, TraitRuntime.SCOPE_CONTRACT)
	BeauSystem.roster.erase(merc)
	return lines


func _move_out(mercs: Array[MercenaryData], into: Array[MercenaryData]) -> Array[MercenaryData]:
	var moved: Array[MercenaryData] = []
	for merc: MercenaryData in mercs:
		if merc == null or not team.has(merc):
			continue
		team.erase(merc)
		if not into.has(merc):
			into.append(merc)
		moved.append(merc)
	return moved


func add_event_mark(mark: String) -> void:
	if not event_marks.has(mark):
		event_marks.append(mark)


func add_merc_mark(merc: MercenaryData, mark: String) -> void:
	if merc == null:
		return
	if not merc_marks.has(merc):
		var fresh: Array[String] = []
		merc_marks[merc] = fresh
	var marks: Array = merc_marks[merc]
	if not marks.has(mark):
		marks.append(mark)


func emit(line: String) -> void:
	log_lines.append(line)
	if line_fn.is_valid():
		line_fn.call(line)


func emit_all(lines: Array[String]) -> void:
	for line: String in lines:
		emit(line)


#Campaign states whose end time has passed, one merc at a time, in list order.
func expire_states(mercs: Array[MercenaryData]) -> void:
	for merc: MercenaryData in mercs:
		emit_all(StateCampaign.expire_campaign_states(merc, CampaignClock.now()))


func merc_names(mercs: Array) -> Array[String]:
	var out: Array[String] = []
	for merc: Battler in mercs:
		if merc != null:
			out.append(merc.merc_name)
	return out
