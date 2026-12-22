class_name MoverRouting

#Per-mover routing state the step pricer reads: door, lock, water and climb surcharges, set once per mover.

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")


#Pace surcharge for routing through a closed door the mover would have to Interact
#with; -1 keeps closed doors impassable. Set per mover from door_penalty().
static var door_pace_penalty: int = -1

#How the mover gets through a locked door: not at all, by picking it, or with a key.
const LOCK_NONE := 0
const LOCK_PICK := 1
const LOCK_KEYS := 2

#Set per mover with the door penalty; the surcharge prices the picks a locked door is expected to cost.
static var lock_mode: int = LOCK_NONE
static var lock_pace_penalty: int = 0

#The locked doors this mover may route through; every other locked door is a wall to it.
static var wanted_locks: Array[Dictionary] = []
static var wanted_sig: String = ""


#Pace a cavern water cell costs the mover, and how deep below the surface a sunk mover stands.
static var water_cost: int = 2
static var sunk_depth: int = 0


#Climb routing of the mover: false keeps every climb link out of its graph.
static var link_climbs: bool = false
static var climb_pace: int = 1
static var climb_hp: int = 0


#Pace one cell of solid ground costs a burrower to dig through; 0 keeps every ground cell out of its graph.
const BURROW_PACE := 3
static var burrow_pace: int = 0


#Footprint diameter of the mover in cells: above 1 every cell of the body must fit each step and the mover never
#changes floor, so stairs, wells, ladders, climbs and drops stay out of its graph.
static var footprint: int = 1


#Roof jump routing of the mover: 0 keeps every cross level roof leap out of its graph.
static var jump_roofs: int = 0
static var jump_fall: float = 1.0


#Incorporeal routing: the mover passes through solid obstacles and their harm, never walls, doors or windows.
const PASS_THROUGH_TRAIT := "Incorporeal"
static var pass_through: bool = false


#Counts set_door_penalty calls, so a cache can tell the surcharges it was set up with still stand.
static var door_serial: int = 0


#The only writer of door_pace_penalty; 0 plans every openable door free.
static func set_door_penalty(value: int) -> void:
	door_serial += 1
	door_pace_penalty = value
	lock_mode = LOCK_NONE
	lock_pace_penalty = 0
	wanted_locks = []
	wanted_sig = ""
	burrow_pace = 0
	footprint = 1
	pass_through = false
	clear_climb()


#True for a creature with the Incorporeal trait.
static func passes_through(merc: Battler) -> bool:
	return merc is Monster and (merc as Monster).trait_names.has(PASS_THROUGH_TRAIT)


#Every per-mover routing surcharge at once: shut doors, locked doors, cavern water, climbs and digging.
#warm skips the lock plan: its expected-chance formula draws the RNG, and a spawn warm-up must not.
static func set_mover_doors(merc: Battler, state: BattleState, warm: bool = false) -> void:
	set_door_penalty(door_penalty(merc))
	footprint = 1 if merc == null else merc.footprint_paces()
	pass_through = passes_through(merc)
	set_water_cost(merc, state)
	set_climb(merc)
	set_burrow(merc)
	if warm or state == null or state.battlefield == null or not state.battlefield.is_dungeon:
		return
	if DungeonLocks.can_pick(merc, state):
		lock_mode = LOCK_PICK
		lock_pace_penalty = LockRoutes.plan_lock_penalty(merc, state.battlefield)
		_fill_wanted(merc, state)
	elif DungeonLocks.holds_keys(merc, state):
		lock_mode = LOCK_KEYS
		lock_pace_penalty = 0


#The locked doors this mover has a reason to pick, and a signature the reach cache keys on.
static func _fill_wanted(merc: Battler, state: BattleState) -> void:
	var parts := PackedStringArray()
	var reasons := PackedStringArray()
	for row: Dictionary in LockRoutes.locked_doors(state.battlefield):
		var obs: Dictionary = row["obs"] as Dictionary
		var cell: Vector3i = row["cell"] as Vector3i
		var why: String = LockRoutes.wanted_reason(merc, obs, cell, state)
		if why == "":
			continue
		wanted_locks.append(obs)
		parts.append("%d,%d,%d" % [cell.x, cell.y, cell.z])
		reasons.append("(%d,%d) F%d %s" % [cell.x, cell.y, cell.z, why])
	wanted_sig = "|".join(parts)
	LockRoutes.log_wanted(merc, reasons)


#The only writer of water_cost and sunk_depth; both are read at cost time, never cached.
static func set_water_cost(merc: Battler, state: BattleState) -> void:
	if merc == null:
		water_cost = 2
		sunk_depth = 0
		return
	water_cost = CavernRules.water_pace_cost(merc)
	sunk_depth = 0
	if state != null and state.is_sunk(merc):
		water_cost = 2
		sunk_depth = state.sunk_depth(merc)


#Unset: no climb link or cross level roof leap is a route edge for the mover.
static func clear_climb() -> void:
	link_climbs = false
	climb_pace = 1
	climb_hp = 0
	jump_roofs = 0
	jump_fall = 1.0


#The only writer of the climb routing values; every walker the Climb action would take routes over
#climb links, at the pace its own climb stat, Deposed and Athletics Vigor buy. Call after
#set_water_cost, which is what tells a sunk mover apart from a dry one.
static func set_climb(merc: Battler) -> void:
	clear_climb()
	if merc == null or sunk_depth > 0 or footprint > 1:
		return
	#The gates ClimbAction and execute_climb refuse on: no body to grab with, and no Move to spend.
	if int(merc.stats.get("size", 0)) <= 0:
		return
	if PaceBudget.pace_per_move(merc) <= 0 or StateEffects.is_blocked(merc, "action:move"):
		return
	link_climbs = true
	climb_pace = maxi(1, ClimbExecutor.climb_pace_cost(merc))
	climb_hp = maxi(1, merc.current_hp)
	jump_roofs = maxi(0, int(merc.stats.get("jump", 0)))
	jump_fall = merc.fall_tolerance()


#The only writer of burrow_pace past the door reset: a mover with the burrow stat that can Move digs. A mover
#sunk to a pool floor leaves the water by climbing out, so it never digs. Call after set_water_cost.
static func set_burrow(merc: Battler) -> void:
	burrow_pace = burrow_pace_for(merc, sunk_depth > 0)


#Dig pace of the mover: BURROW_PACE for a dry mover with the burrow stat that can Move, else 0.
static func burrow_pace_for(merc: Battler, sunk: bool) -> int:
	if merc == null or sunk or int(merc.stats.get("burrow", 0)) <= 0:
		return 0
	if StateEffects.is_blocked(merc, "ability:burrow"):
		return 0
	if PaceBudget.pace_per_move(merc) <= 0 or StateEffects.is_blocked(merc, "action:move"):
		return 0
	return BURROW_PACE


#The five values set_climb and clear_climb write, so a probe can borrow them and hand them back.
static func climb_snapshot() -> Array:
	return [link_climbs, climb_pace, climb_hp, jump_roofs, jump_fall]


static func restore_climb(snap: Array) -> void:
	link_climbs = bool(snap[0])
	climb_pace = int(snap[1])
	climb_hp = int(snap[2])
	jump_roofs = int(snap[3])
	jump_fall = float(snap[4])


#Pace the mover trades for the AP an Interact would cost on the way through: one Move of
#paces per door. A mover that cannot pay the Interact when it gets there halts at the door.
static func door_penalty(merc: Battler) -> int:
	if merc == null:
		return 0
	var move_ap: int = maxi(1, _CONFIG.move_base_ap)
	var pace: int = maxi(1, int(merc.stats.get("pace", 1)))
	var cap: int = StateEffects.max_paces(merc)
	if cap >= 0:
		pace = mini(pace, cap)
	return int(ceil(2.0 / float(move_ap))) * pace
