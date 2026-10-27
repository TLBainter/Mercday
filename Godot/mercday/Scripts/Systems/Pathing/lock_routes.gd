class_name LockRoutes

#Which locked doors a party merc means to pick, and what the router charges it for one.

#Reasons a party merc may pick a locked door; every other locked door is a wall to it.
const REASON_WAY_OUT := "way_out"
const REASON_ENEMY_INSIDE := "enemy_inside"
const REASON_UNKNOWN_ROOM := "unknown_room"

#[field id, path_version, door_version] and the locked door rows built for it; one field at a time.
static var _door_key: Array = []
static var _door_rows: Array[Dictionary] = []
#MercenaryData -> the wanted signature last written to the log, and the log file it went to.
static var _wanted_log: Dictionary = {}
static var _log_stem: String = ""


#Cell the door was stored at; NO_CELL when the obstacle carries no Vector3i position.
static func door_cell(obs: Dictionary) -> Vector3i:
	var raw: Variant = obs.get("pos")
	if raw is Vector3i:
		return raw as Vector3i
	return PathTargeter.NO_CELL


#The room this locked door guards as {rect, floor, name}; {} when no room can be named.
static func room_of(field: BattlefieldArea, obs: Dictionary,
		cell: Vector3i = PathTargeter.NO_CELL) -> Dictionary:
	var stored: Dictionary = obs.get(DungeonLocks.ROOM_KEY, {}) as Dictionary
	if not stored.is_empty():
		return stored
	if field == null:
		return {}
	var at: Vector3i = cell if cell != PathTargeter.NO_CELL else door_cell(obs)
	if at == PathTargeter.NO_CELL:
		return {}
	var fallback: Dictionary = {}
	for entry: Dictionary in field.interior_rooms:
		var f: int = int(entry.get("floor", 0))
		if f != at.z:
			continue
		var rect: Rect2i = entry.get("rect", Rect2i()) as Rect2i
		if not rect.grow(1).has_point(Vector2i(at.x, at.y)):
			continue
		var row: Dictionary = {"rect": rect, "floor": f, "name": String(entry.get("name", ""))}
		if DungeonGenerator.locked_room(field, rect, f):
			return row
		if fallback.is_empty():
			fallback = row
	return fallback


#Every locked door on the field as {"obs", "cell"} rows; a pick bumps door_version and drops it.
static func locked_doors(field: BattlefieldArea) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if field == null:
		return out
	var key: Array = [field.get_instance_id(), field.path_version, field.door_version]
	if _door_key == key:
		return _door_rows
	for raw: Variant in field._obs_map.keys():
		if not (raw is Vector3i):
			continue
		var obs: Dictionary = field._obs_map[raw] as Dictionary
		if obs.get("cell_type", "") != "door" or not DungeonLocks.is_locked(obs):
			continue
		out.append({"obs": obs, "cell": raw as Vector3i})
	_door_key = key
	_door_rows = out
	return out


#True when the merc stands inside the room rect on the room floor.
static func _stands_in(state: BattleState, merc: MercenaryData, rect: Rect2i, f: int) -> bool:
	if merc == null or not state.positions.has(merc):
		return false
	var p: Vector3i = state.pos3(merc)
	return p.z == f and rect.has_point(Vector2i(p.x, p.y))


#Why this party merc may pick the locked door; "" leaves the door a wall for it.
static func wanted_reason(merc: MercenaryData, obs: Dictionary, cell: Vector3i,
		state: BattleState) -> String:
	if merc == null or state == null or not DungeonLocks.is_locked(obs) or not DungeonLocks.can_pick(merc, state):
		return ""
	var rescue: String = RescueDoors.reason(merc, obs, state)
	if rescue == RescueDoors.BLOCKED_GATE:
		return ""
	if rescue != "":
		return rescue
	var room: Dictionary = room_of(state.battlefield, obs, cell)
	if room.is_empty():
		return REASON_UNKNOWN_ROOM
	var rect: Rect2i = room.get("rect", Rect2i()) as Rect2i
	var f: int = int(room.get("floor", 0))
	if _stands_in(state, merc, rect, f):
		return REASON_WAY_OUT
	for enemy: MercenaryData in state.get_enemies(merc):
		if _stands_in(state, enemy, rect, f):
			return REASON_ENEMY_INSIDE
	return ""


#One verbose line per merc whenever its wanted set changes; a new log file starts a new battle.
static func log_wanted(merc: MercenaryData, reasons: PackedStringArray) -> void:
	if merc == null or not EncounterLogger.is_active():
		return
	var stem := EncounterLogger.current_log_path()
	if stem != _log_stem:
		_log_stem = stem
		_wanted_log.clear()
	var sig := "; ".join(reasons)
	if _wanted_log.has(merc) and String(_wanted_log[merc]) == sig:
		return
	_wanted_log[merc] = sig
	EncounterLogger.log_verbose("LOCKS: %s wants %s" % [merc.merc_name, "none" if sig == "" else sig])


#Pace a router adds to a locked door: the extra Interacts this merc expects to spend on the pick.
static func plan_lock_penalty(merc: MercenaryData, field: BattlefieldArea) -> int:
	if merc == null or field == null:
		return 0
	var difficulty: int = DungeonLocks.lock_difficulty_for(field.dungeon_difficulty)
	var p: float = maxf(0.05, DungeonLocks.pick_chance_at(merc, difficulty))
	var extra: int = clampi(int(ceil(1.0 / p)) - 1, 0, 4)
	return extra * MoverRouting.door_penalty(merc)
