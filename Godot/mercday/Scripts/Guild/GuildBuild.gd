class_name GuildBuild
extends RefCounted

#Build state of the guild hall and the rules on it: part levels, bedrooms, renovation stage, running jobs, nation
#bans, requirements and the features a part blocks. GuildConstruction moves jobs to completion.

const VERSION: int = 2
const PART_MAIN: StringName = &"main"
const PART_STABLES: StringName = &"stables"
const PART_STATION: StringName = &"station"
const PART_SKYDOCKS: StringName = &"skydocks"
const PART_TELEPORT: StringName = &"teleport"
const PART_BARRACKS: StringName = &"barracks"
const KEY_BEDS: StringName = &"beds"
const KEY_BED_QUALITY: StringName = &"bedq"
const KEY_RENOVATE: StringName = &"renovate"
const SECTION_TRAVEL: StringName = &"travel"
const STAGES: Array[String] = ["Poor", "Average", "Modern", "Gilded"]
const MAX_BEDS: int = 12
#Nations whose skies are closed to airships; a hall there gets no Sky-docks.
const NO_AIRSHIP_NATIONS: Array[String] = ["Vaernebo", "Buern", "Rossade", "Cyfrolaef", "Zukei"]
const FEATURE_CONTRACTS: StringName = &"contracts"
const FEATURE_TRAIN: StringName = &"train"
const FEATURE_CARAVAN: StringName = &"caravan"
const FEATURE_HORSE: StringName = &"horse"
const FEATURE_AIRSHIP: StringName = &"airship"
const FEATURE_TELEPORT: StringName = &"teleport"
const FEATURE_STORAGE: StringName = &"storage"
#Travel feature -> the part that opens it; level 0 or a running job closes the mode.
const TRAVEL_PARTS: Dictionary = {FEATURE_TRAIN: PART_STATION, FEATURE_CARAVAN: PART_STABLES,
	FEATURE_HORSE: PART_STABLES, FEATURE_AIRSHIP: PART_SKYDOCKS, FEATURE_TELEPORT: PART_TELEPORT}
const AIRSHIP_DOUBLE_LEVEL: int = 5
#Parts left out of the built count; bedrooms count one by one instead.
const UNCOUNTED: Array[StringName] = [KEY_BEDS, KEY_BED_QUALITY, KEY_RENOVATE]
#Parts that stand from founding: level 0 is the base building and level 1 the first upgrade.
const BASE_PARTS: Array[StringName] = [PART_MAIN, KEY_RENOVATE]

const WHY_MAXED: String = "Fully Upgraded"
const WHY_BUSY: String = "Under construction"
const WHY_RENOVATE_WAIT: String = "Finish all construction first"
const WHY_RENOVATING: String = "Wait for the renovation to finish"
const WHY_BED_BUSY: String = "Wait for the new bedroom to finish"
const WHY_REQUIRES: String = "Requires %s (Level %d)"
const WHY_NO_TRAINS: String = "Trains do not run in %s"
const WHY_NO_AIRSHIPS: String = "Airships may not fly over %s"
const WHY_NO_RAILWAY: String = "No railway can reach this site"
const WHY_UNKNOWN: String = "Unknown part"
const BLOCK_MAIN: String = "Main Hall is under construction: no new contracts or dispatches until it is finished"
const BLOCK_RENOVATE: String = "The guild is being renovated: no new contracts or dispatches until it is finished"
const BLOCK_BUSY: String = "%s is under construction"
const BLOCK_UNBUILT: String = "Build the %s first"
const BLOCK_FLEET_ONE: String = "All 1 airship is out"
const BLOCK_FLEET_MANY: String = "All %d airships are out"
#Run id of an airship record loaded from a save that kept only the out count; GameState pairs it with a run.
const RUN_UNKNOWN: int = -2
#Run id of an airship taken for a run with no entry id.
const RUN_UNNAMED: int = -3
const NO_DOCK: Vector2 = Vector2(-1, -1)

#Callables run after every level, job or fleet change, with no arguments.
static var changed_hooks: Array[Callable] = []

#Part id -> level; beds holds the bedroom count, bedq the quality of every bedroom, renovate the stage.
static var _levels: Dictionary = {}
#Key -> {to, start_min, end_min}; the key is a part id, beds, bedq or renovate.
static var _jobs: Dictionary = {}
#One record per airship: {state (AirshipTimeline.State), run (entry id, -1 when free), dock (image px), since, free};
#free is the minute a run with no return flight lets the airship go, -1 otherwise.
static var _fleet: Array[Dictionary] = []
static var _bans: Dictionary = {}


static func parts() -> Dictionary:
	return DataManager.guild_parts


static func part(id: StringName) -> GuildPartData:
	return DataManager.guild_parts.get(id) as GuildPartData


static func level(id: StringName) -> int:
	if id == KEY_RENOVATE:
		return stage()
	return int(_levels.get(id, 0))


#True when the part stands: level 1 or more, or a base part at any level.
static func is_built(id: StringName) -> bool:
	return BASE_PARTS.has(id) or level(id) >= 1


static func max_level(id: StringName) -> int:
	var p: GuildPartData = part(id)
	return p.max_level if p != null else 0


static func beds() -> int:
	return level(KEY_BEDS)


static func bed_quality() -> int:
	return level(KEY_BED_QUALITY)


#Renovation index into STAGES: Poor, Average, Modern, Gilded.
static func stage() -> int:
	return clampi(int(_levels.get(KEY_RENOVATE, 0)), 0, STAGES.size() - 1)


static func jobs() -> Dictionary:
	return _jobs


#The running job of key, {to, start_min, end_min}; {} when idle.
static func job(key: StringName) -> Dictionary:
	return _jobs.get(key, {}) as Dictionary


static func is_busy(key: StringName) -> bool:
	return _jobs.has(key)


static func any_job() -> bool:
	return not _jobs.is_empty()


static func minutes_left(key: StringName, now: int = CampaignClock.now()) -> int:
	return maxi(0, int(job(key).get("end_min", now)) - now)


#Nation the rules read: the given id, or the hall nation when nation < 0.
static func nation_of(nation: int) -> int:
	return GuildHallState.nation_id() if nation < 0 else nation


#True when the hall nation removes the part from the tree: no Train Station without track, no Sky-docks under
#closed skies.
static func is_banned(id: StringName, nation: int = -1) -> bool:
	var n: int = nation_of(nation)
	var key: String = "%s:%d" % [id, n]
	if not _bans.has(key):
		var banned: bool = false
		if id == PART_STATION:
			banned = not GuildRailLink.eligible(n)
		elif id == PART_SKYDOCKS:
			banned = NO_AIRSHIP_NATIONS.has(MapNations.short_name_of(n))
		_bans[key] = banned
	return bool(_bans[key])


#Part ids shown in the build tree for the nation, in sheet order.
static func tree_parts(nation: int = -1) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in parts():
		if not is_banned(id, nation):
			out.append(id)
	return out


#Requirements with every banned part replaced by its own requirements, recursively; part id -> level.
static func effective_requirements(id: StringName, nation: int = -1) -> Dictionary:
	var out: Dictionary = {}
	var p: GuildPartData = part(id)
	if p == null:
		return out
	for req: StringName in p.requires:
		if is_banned(req, nation):
			var inner: Dictionary = effective_requirements(req, nation)
			for id_in: StringName in inner:
				out[id_in] = maxi(int(out.get(id_in, 0)), int(inner[id_in]))
		else:
			out[req] = maxi(int(out.get(req, 0)), int(p.requires[req]))
	return out


#{ok, why, max, busy, to, minutes, cost, cost_text} for the next level of id; why is "" when ok.
static func can_upgrade(id: StringName, nation: int = -1) -> Dictionary:
	var p: GuildPartData = part(id)
	var to: int = level(id) + 1
	var out: Dictionary = {"ok": false, "why": "", "max": false, "busy": is_busy(id), "to": to, "minutes": 0,
		"cost": 0, "cost_text": GuildPartData.COST_FREE}
	if p == null:
		out["why"] = WHY_UNKNOWN
		return out
	out["minutes"] = minutes_to(id, to)
	out["cost"] = p.cost_to(to)
	out["cost_text"] = p.cost_text_to(to)
	var n: int = nation_of(nation)
	if is_banned(id, n):
		out["why"] = (WHY_NO_TRAINS if id == PART_STATION else WHY_NO_AIRSHIPS) % MapNations.short_name_of(n)
	elif level(id) >= p.max_level:
		out["max"] = true
		out["why"] = WHY_MAXED
	elif is_busy(id):
		out["why"] = WHY_BUSY
	elif is_busy(KEY_RENOVATE):
		out["why"] = WHY_RENOVATING
	elif id == KEY_RENOVATE and any_job():
		out["why"] = WHY_RENOVATE_WAIT
	elif id == KEY_BED_QUALITY and is_busy(KEY_BEDS):
		out["why"] = WHY_BED_BUSY
	elif id == PART_STATION and _railway_unreachable():
		out["why"] = WHY_NO_RAILWAY
	else:
		var reqs: Dictionary = effective_requirements(id, n)
		for req: StringName in reqs:
			if level(req) < int(reqs[req]):
				var rp: GuildPartData = part(req)
				out["why"] = WHY_REQUIRES % [rp.part_name if rp != null else String(req), int(reqs[req])]
				break
	out["ok"] = out["why"] == ""
	return out


#Minutes to reach level to: the sheet row, else a first build or new bedroom takes the build time.
static func minutes_to(id: StringName, to: int) -> int:
	var p: GuildPartData = part(id)
	var fallback: int = GuildConstruction.UPGRADE_MIN
	if id == KEY_BEDS or (to == 1 and not BASE_PARTS.has(id)):
		fallback = GuildConstruction.BUILD_MIN
	return p.minutes_to(to, fallback) if p != null else fallback


#Starts the job for the next level of id (a part, beds, bedq or renovate); false when can_upgrade refuses.
static func start_upgrade(id: StringName, now: int = CampaignClock.now(), nation: int = -1) -> bool:
	var check: Dictionary = can_upgrade(id, nation)
	if not bool(check["ok"]):
		return false
	_jobs[id] = {"to": int(check["to"]), "start_min": now, "end_min": now + int(check["minutes"])}
	_changed()
	return true


#Ends the job of key and stands the part at its target level; returns the level, or -1 when no job ran.
static func finish_job(key: StringName) -> int:
	if not _jobs.has(key):
		return -1
	var to: int = int((_jobs[key] as Dictionary)["to"])
	_jobs.erase(key)
	_set_level(key, to)
	_changed()
	return to


#Stands each part of loadout complete at its level with no job running; bedrooms take the first quality.
static func apply_loadout(loadout: Dictionary) -> void:
	for id: Variant in loadout:
		_set_level(StringName(id), int(loadout[id]))
	_changed()


#Raises a part to at least level without a job; lower levels change nothing.
static func raise_level(id: StringName, to: int) -> void:
	if to > level(id):
		_set_level(id, to)
		_changed()


#Reason the feature is closed, or "" when open. Contracts close while the Main Hall or a renovation is under
#construction; a travel mode closes when its part is banned, unbuilt or under construction, airships also when
#none is docked; storage closes while the Barracks is under construction.
static func blocked(feature: StringName, nation: int = -1) -> String:
	if feature == FEATURE_CONTRACTS:
		if is_busy(PART_MAIN):
			return BLOCK_MAIN
		return BLOCK_RENOVATE if is_busy(KEY_RENOVATE) else ""
	if feature == FEATURE_STORAGE:
		return BLOCK_BUSY % _part_name(PART_BARRACKS) if is_busy(PART_BARRACKS) else ""
	if not TRAVEL_PARTS.has(feature):
		return ""
	var id: StringName = TRAVEL_PARTS[feature]
	var n: int = nation_of(nation)
	if is_banned(id, n):
		return (WHY_NO_TRAINS if id == PART_STATION else WHY_NO_AIRSHIPS) % MapNations.short_name_of(n)
	if is_busy(id):
		return BLOCK_BUSY % _part_name(id)
	if level(id) < 1:
		return unbuilt_text(feature)
	if feature == FEATURE_AIRSHIP and docked() <= 0:
		return BLOCK_FLEET_ONE if fleet() == 1 else BLOCK_FLEET_MANY % fleet()
	return ""


#The lock line of a travel mode whose part is not built; "" for a feature no part opens.
static func unbuilt_text(feature: StringName) -> String:
	if not TRAVEL_PARTS.has(feature):
		return ""
	return BLOCK_UNBUILT % _part_name(TRAVEL_PARTS[feature])


#Airships the Sky-docks moor: one from level 1, two at the second mast.
static func fleet() -> int:
	var lv: int = level(PART_SKYDOCKS)
	if lv < 1:
		return 0
	return 2 if lv >= AIRSHIP_DOUBLE_LEVEL else 1


static func docked() -> int:
	var count: int = 0
	for rec: Dictionary in fleet_records():
		if _is_free(rec):
			count += 1
	return mini(count, fleet())


#The airship records, padded with free ones up to fleet() and trimmed of free ones above it. A free record has no run;
#a run holds its airship from take_airship until return_airship, home or away.
static func fleet_records() -> Array[Dictionary]:
	var want: int = fleet()
	while _fleet.size() < want:
		_fleet.append(_record(AirshipTimeline.State.HOME, -1, NO_DOCK, -1, -1))
	for i: int in range(_fleet.size() - 1, -1, -1):
		if _fleet.size() > want and _is_free(_fleet[i]):
			_fleet.remove_at(i)
	return _fleet


#A party leaving by airship takes one from the docks for run_id; false when none is docked.
static func take_airship(run_id: int = -1) -> bool:
	for rec: Dictionary in fleet_records():
		if _is_free(rec):
			rec.merge(_record(AirshipTimeline.State.OUT, run_id if run_id >= 0 else RUN_UNNAMED, NO_DOCK, -1, -1), true)
			_changed()
			return true
	return false


#Frees the airship run_id holds, else one loaded with an unknown run; a run holding neither frees none. With no run id
#it frees an airship taken with no entry id, else the last airship held.
static func return_airship(run_id: int = -1) -> void:
	var i: int = _held_index(run_id if run_id >= 0 else RUN_UNNAMED, false)
	if i < 0:
		i = _held_index(RUN_UNKNOWN, run_id < 0)
	if i < 0:
		return
	_fleet[i].merge(_record(AirshipTimeline.State.HOME, -1, NO_DOCK, -1, -1), true)
	_changed()


#Moves the airship run_id holds to state at dock from the minute since; free as in the record. A run holding none
#claims an airship loaded with an unknown run. A state change runs the changed hooks; false for a run with no entry id
#and when no airship is found.
static func set_airship(run_id: int, state: int, dock: Vector2, since: int, free: int) -> bool:
	if run_id < 0:
		return false
	var i: int = _held_index(run_id, false)
	if i < 0:
		i = _held_index(RUN_UNKNOWN, false)
	if i < 0:
		return false
	var moved: bool = int(_fleet[i]["state"]) != state
	_fleet[i].merge(_record(state, run_id, dock, since, free), true)
	if moved:
		_changed()
	return true


#Frees every airship still loaded with an unknown run.
static func free_unknown() -> void:
	var i: int = _held_index(RUN_UNKNOWN, false)
	while i >= 0:
		_fleet[i].merge(_record(AirshipTimeline.State.HOME, -1, NO_DOCK, -1, -1), true)
		_changed()
		i = _held_index(RUN_UNKNOWN, false)


#Levels built over levels available in a section, banned parts left out; Vector2i(have, total).
static func section_levels(section: StringName, nation: int = -1) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for id: StringName in tree_parts(nation):
		var p: GuildPartData = part(id)
		if p.section == section:
			out += Vector2i(mini(level(id), p.max_level), p.max_level)
	return out


static func reset() -> void:
	_levels = {}
	_jobs = {}
	_fleet = []
	_bans = {}
	_changed()


static func to_dict() -> Dictionary:
	var lv: Dictionary = {}
	for id: StringName in _levels:
		lv[String(id)] = int(_levels[id])
	var jb: Dictionary = {}
	for key: StringName in _jobs:
		jb[String(key)] = (_jobs[key] as Dictionary).duplicate()
	var ships: Array[Dictionary] = []
	for rec: Dictionary in fleet_records():
		var d: Vector2 = rec["dock"]
		ships.append({"state": int(rec["state"]), "run": int(rec["run"]), "dock": [d.x, d.y],
			"since": int(rec["since"]), "free": int(rec["free"])})
	return {"version": VERSION, "levels": lv, "jobs": jb, "fleet": ships}


#Replaces the state with a to_dict() result; JSON floats come back as ints. A save holding only an airships_out count
#loads that many airships away with an unknown run and dock. A level, job or fleet entry of the wrong shape is left
#out, and an airship record with a field of the wrong shape loads free.
static func from_dict(data: Dictionary) -> void:
	_levels = {}
	_jobs = {}
	var lv: Dictionary = _dict_of(data.get("levels", {}))
	for id: Variant in lv:
		if _is_num(lv[id]):
			_levels[StringName(str(id))] = int(lv[id])
	var jb: Dictionary = _dict_of(data.get("jobs", {}))
	for key: Variant in jb:
		var j: Dictionary = _dict_of(jb[key])
		var times: Array = [j.get("to", 0), j.get("start_min", 0), j.get("end_min", 0)]
		if not j.is_empty() and times.all(_is_num):
			_jobs[StringName(str(key))] = {"to": int(times[0]), "start_min": int(times[1]), "end_min": int(times[2])}
	_fleet = []
	if data.has("fleet"):
		var ships: Array = data["fleet"] if data["fleet"] is Array else []
		for v: Variant in ships:
			if v is Dictionary:
				_fleet.append(_record_from(v))
	elif _is_num(data.get("airships_out", 0)):
		for i: int in int(data.get("airships_out", 0)):
			_fleet.append(_record(AirshipTimeline.State.OUT, RUN_UNKNOWN, NO_DOCK, -1, -1))
	_bans = {}
	_changed()


#A saved airship record, or a free one when a field is not a number, the state is unknown or the dock is not two numbers.
static func _record_from(rec: Dictionary) -> Dictionary:
	var free_rec: Dictionary = _record(AirshipTimeline.State.HOME, -1, NO_DOCK, -1, -1)
	var d: Array = rec["dock"] if rec.get("dock") is Array else []
	var nums: Array = [rec.get("state", AirshipTimeline.State.HOME), rec.get("run", -1), rec.get("since", -1),
		rec.get("free", -1)]
	if d.size() != 2 or not d.all(_is_num) or not nums.all(_is_num):
		return free_rec
	if not AirshipTimeline.State.values().has(int(nums[0])):
		return free_rec
	return _record(int(nums[0]), int(nums[1]), Vector2(float(d[0]), float(d[1])), int(nums[2]), int(nums[3]))


static func _is_num(v: Variant) -> bool:
	return v is int or v is float


static func _dict_of(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _record(state: int, run_id: int, dock: Vector2, since: int, free: int) -> Dictionary:
	return {"state": state, "run": run_id, "dock": dock, "since": since, "free": free}


static func _is_free(rec: Dictionary) -> bool:
	return int(rec["run"]) == -1


#Index of the airship run_id holds, else the last one held when any_held is set, else -1.
static func _held_index(run_id: int, any_held: bool = true) -> int:
	var found: int = -1
	for i: int in _fleet.size():
		if _is_free(_fleet[i]):
			continue
		if int(_fleet[i]["run"]) == run_id:
			return i
		if any_held:
			found = i
	return found


static func _set_level(id: StringName, to: int) -> void:
	_levels[id] = to
	if id == KEY_BEDS and to >= 1 and level(KEY_BED_QUALITY) < 1:
		_levels[KEY_BED_QUALITY] = 1


#True when the placed hall has a rail plan that failed; an unplanned hall is not judged.
static func _railway_unreachable() -> bool:
	var link: Dictionary = GuildHallState.link()
	return GuildHallState.is_placed() and not link.is_empty() and not bool(link.get("ok", false))


static func _part_name(id: StringName) -> String:
	var p: GuildPartData = part(id)
	return p.part_name if p != null else String(id)


static func _changed() -> void:
	for hook: Callable in changed_hooks.duplicate():
		if hook.is_valid():
			hook.call()
