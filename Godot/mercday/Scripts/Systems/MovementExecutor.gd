class_name MovementExecutor

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")


#State one Move carries from its goal through the plan and the walk to its close.
class WalkContext extends RefCounted:
	var merc: Battler
	var state: BattleState
	var field: BattlefieldArea
	var action_name: String = ""
	var move_target: Battler
	var seeking: bool = false
	var old_pos: Vector3i
	var altitude: int = 0
	var flying: bool = false
	var known_enemies: Dictionary = {}
	var goal: Vector3i
	var ally_passable: Dictionary = {}
	var fall_tolerance: float = 1.0
	var can_climb: bool = true
	var merc_size: int = 1
	var path: Array[Vector3i] = []
	var path_start_idx: int = 0
	var pool_start: int = 0
	var buy: Dictionary = {}
	var traversed: Array[Vector3i] = []
	#Which traversed cell produced each harm and each narration line, so both
	#can be dropped when the mover is pushed back off a cell it cannot stand on.
	var harm_at: Array[int] = []
	var body_at: Array[int] = []
	#Pace charged to enter each traversed cell; a push-back never gives it back.
	var cost_at: Array[int] = []
	var path_harms: Array[Dictionary] = []
	var body_traverse_lines: Array[String] = []
	#A drop resolved early so the drop re-plan can read the landing state.
	var drop_lines: Array[String] = []
	#Paces of every same-floor step down of a pace or more, resolved as falls after the walk.
	var step_falls: Array[int] = []
	var new_pos: Vector3i
	#Why the mover ended where it started, for the MOVE STALLED line.
	var stall_why: String = "no_path"
	var stall_path: String = ""
	#Pace not spent on the traversal; a flyer may spend it on an altitude change.
	var pace_left: int = 0
	#Altitude a flyer holds when its paces ran out over a flyover cell; -1 when it landed.
	var hover_alt: int = -1
	var drop_taken: Dictionary = {}
	var floor_change: Vector3i = PathTargeter.NO_CELL
	#Highest absolute obstacle top the mover flew over on this move.
	var fly_top: float = -1.0e9
	#Cell a kidnapped captive is pulled into: the last cell the captor leaves on this move.
	var drag_from: Vector3i
	var move_lines: Array[String] = []


static func clear_caches() -> void:
	MovePathSelect._turn_path_cache.clear()
	MoveBlocks._blocked_path_goals.clear()
	ReachCache.clear_caches()


#Advantage Attacks the movers leaving melee range trigger, with their narration lines.
static func advantage_attacks(merc: Battler, state: BattleState, from2d: Vector2i,
		to2d: Vector2i, enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	if merc.advantage_immune:
		return lines
	var triggered: Array = ReactiveActionSystem.get_triggered_reactions(
		"enemy_leaves_melee_range", merc, from2d, to2d, state)
	for entry: Dictionary in triggered:
		var reactor: Battler = entry["reactor"]
		if not ReactionHooks.can_react(reactor) or not ShapeshiftSystem.recognizes(reactor, merc):
			continue
		var action: ActionData = entry["reaction"]
		var ran: Array[String] = []
		if action is EffectAction:
			ran = EffectExecutor.react(reactor, action as EffectAction, merc, state, enhancements)
		else:
			if AutoBattle.is_creature(reactor):
				ran = ReactionScorer.react(reactor, merc, state, enhancements, action.ep_cost)
			if ran.is_empty():
				ran = CombatApplicator.reaction_attack(reactor, merc, state, enhancements, 0)
			ran = ReactionHooks.revealed(reactor, ran)
		if not ran.is_empty() and AutoBattle.use_listener.is_valid():
			AutoBattle.use_listener.call(reactor, action.action_name)
		lines.append_array(ran)
	return lines


#Cell a flank step around an oscillation block reaches, or NO_CELL when none is affordable.
static func _oscillation_flank(merc: Battler, state: BattleState, field: BattlefieldArea,
		move_target: Battler, old_pos: Vector3i, altitude: int, flying: bool,
		hist: Array) -> Vector3i:
	if field != null:
		var _enemy_pos := state.pos3(move_target)
		var _delta := Vector2i(_enemy_pos.x - old_pos.x, _enemy_pos.y - old_pos.y)
		var _len_f := maxf(1.0, Vector2(float(_delta.x), float(_delta.y)).length())
		var _perp := Vector2i(roundi(-float(_delta.y) / _len_f * 4.0), roundi(float(_delta.x) / _len_f * 4.0))
		var _ally_pass: Dictionary = state.ally_passable_3d(merc)
		var _fall_tol := merc.fall_tolerance()
		var _jmp: int = int(merc.stats.get("jump", 0))
		var _osc_size: int = int(merc.stats.get("size", 1))
		for _side: int in [1, -1]:
			var _fg2 := field.clamp_position(Vector2i(_enemy_pos.x, _enemy_pos.y) + _perp * _side)
			var _fg := Vector3i(_fg2.x, _fg2.y, _enemy_pos.z)
			var _fp := PathHelper.find_path_toward(old_pos, _fg, field, _ally_pass, _fall_tol, flying, true, _jmp, _osc_size, altitude)
			if _fp.is_empty():
				continue
			var _fb := PaceBudget.pace_per_move(merc)
			var _fn := old_pos
			for _fi: int in range(1, _fp.size()):
				var _fc := PathCost.cell_pace_cost(_fp[_fi - 1], _fp[_fi], field, {}, _fall_tol, flying, true, _osc_size, altitude)
				if _fc < 0 or _fb - _fc < 0:
					break
				_fb -= _fc
				_fn = _fp[_fi]
			if _fn == old_pos or hist.has(Vector2i(_fn.x, _fn.y)):
				continue
			if not PathHelper.is_standable(_fn, field, _osc_size):
				continue
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("OSCILLATION FLANK: %s flanking to (%d,%d)" % [merc.merc_name, _fn.x, _fn.y])
			return _fn
	return PathTargeter.NO_CELL


static func execute_move(
		merc: Battler,
		action_name: String,
		move_target: Battler,
		state: BattleState,
		flank_ally: Battler = null,
		enhancements: int = 0,
		stop_dist_override: int = -1,
		seeking: bool = false,
		enemies: Array[Battler] = [],
		goal_cell: Vector3i = PathTargeter.NO_CELL) -> Array[String]:
	if move_target == null:
		return []
	if ConstStates.has_state(merc, ConstStates.CLIMBING):
		return []
	#A walker below a hovering flyer cannot close the height gap; mark the target blocked instead of a ring scan.
	if goal_cell == PathTargeter.NO_CELL and not seeking and not merc.is_flying() \
			and move_target.is_flying() and state.get_height(move_target) >= 1 \
			and MoveBlocks._melee_only(merc):
		var reach := WeaponArmorPerkLibrary.melee_reach(merc)
		var mp := state.get_position(merc)
		var tp := state.get_position(move_target)
		var gap := state.distance_to(merc, move_target)
		if maxi(absi(mp.x - tp.x), absi(mp.y - tp.y)) <= reach and gap > reach:
			MoveBlocks._mark_unreachable(merc, move_target, state, reach, gap)
			return []

	var ctx := WalkContext.new()
	ctx.merc = merc
	ctx.state = state
	ctx.action_name = action_name
	ctx.move_target = move_target
	ctx.seeking = seeking
	if not MoveGoal._move_goal(ctx, flank_ally, stop_dist_override, enemies, goal_cell):
		return ctx.move_lines
	ctx.field = state.battlefield
	if ctx.field != null:
		if not MovePathSelect._move_plan(ctx):
			return []
		if not ctx.path.is_empty() and ctx.path.size() > ctx.path_start_idx + 1:
			if not MoveWalk._move_walk(ctx):
				return []
		else:
			ctx.new_pos = ctx.old_pos
	return _move_finish(ctx, enhancements)


#Applies the Move from ctx: the stall and oscillation checks, the step itself, falls, harms and altitude.
static func _move_finish(ctx: WalkContext, enhancements: int) -> Array[String]:
	var old_2d := Vector2i(ctx.old_pos.x, ctx.old_pos.y)
	var new_pos := ctx.new_pos
	var drag_from := ctx.drag_from
	if new_pos == ctx.old_pos:
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("MOVE STALLED: %s goal=(%d,%d) no viable path reason=%s fly=%d path=%s" % [
				ctx.merc.merc_name, ctx.goal.x, ctx.goal.y, ctx.stall_why, 1 if ctx.flying else 0, ctx.stall_path])
		var _stall_pace := PaceBudget.pace_per_move(ctx.merc)
		var perm_block := false
		if ctx.field != null:
			var stall_ft := ctx.merc.fall_tolerance()
			var stall_ap: Dictionary = ctx.state.ally_passable_3d(ctx.merc)
			var any_affordable := false
			for snb: Vector3i in PathCost.neighbors(ctx.old_pos, ctx.field):
				if not ctx.field.in_bounds_xy(snb.x, snb.y):
					continue
				var sc := PathCost.cell_pace_cost(ctx.old_pos, snb, ctx.field, stall_ap, stall_ft, ctx.flying, true,
					int(ctx.merc.stats.get("size", 1)), ctx.altitude)
				if sc >= 0:
					any_affordable = true
					break
			if not any_affordable:
				perm_block = true
		if perm_block:
			MoveBlocks._mark_blocked(ctx.merc, ctx.move_target, ctx.state)
			MoveBlocks._blocked_path_goals[ctx.goal] = ctx.state.round_number + 1000
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("MOVE BLOCKED: %s no affordable step from (%d,%d)" % [ctx.merc.merc_name,
					ctx.old_pos.x, ctx.old_pos.y])
		else:
			MoveBlocks._raise_blocked(ctx.goal, ctx.state.round_number + 3)
			if ctx.field != null and ctx.move_target != null:
				var target_pos := ctx.state.pos3(ctx.move_target)
				if Vector2i(target_pos.x, target_pos.y) != Vector2i(-1, -1):
					var cands := MoveBlocks._ring8(target_pos, ctx.field)
					var mt_reach: Dictionary = ReachCache.reachable_far_for(ctx.merc, ctx.state, cands)
					for mc: Vector3i in cands:
						#A jump-only node is not a walkable approach cell, so it stays blacklisted.
						if mt_reach.has(mc) and (mt_reach[mc] as int) < PathTargeter.JUMP_COST_OFFSET:
							continue
						MoveBlocks._raise_blocked(mc, ctx.state.round_number + 3)
		return []

	if not ctx.seeking:
		var hist: Array = ctx.state.position_history.get(ctx.merc, []) as Array
		if hist.has(Vector2i(new_pos.x, new_pos.y)):
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("OSCILLATION BLOCKED: %s would return to recently visited (%d,%d)" % [
					ctx.merc.merc_name, new_pos.x, new_pos.y])
			var flank_cell := _oscillation_flank(ctx.merc, ctx.state, ctx.field, ctx.move_target, ctx.old_pos,
				ctx.altitude, ctx.flying, hist)
			var flank_ok := flank_cell != PathTargeter.NO_CELL
			if flank_ok:
				new_pos = flank_cell
				drag_from = ctx.old_pos
				ctx.body_traverse_lines.clear()
			if not flank_ok:
				MoveBlocks._blocked_path_goals[ctx.goal] = ctx.state.round_number
				return []
			MoveBlocks._blocked_path_goals[ctx.goal] = ctx.state.round_number + 3


	var new_2d := Vector2i(new_pos.x, new_pos.y)
	ctx.move_lines.append_array(advantage_attacks(ctx.merc, ctx.state, old_2d, new_2d, enhancements))

	ctx.state.escalation[ctx.merc]["last_move_from"] = ctx.old_pos
	ctx.state.set_pos3(ctx.merc, new_pos)
	KidnapSystem.drag(ctx.merc, ctx.state, drag_from)
	if new_pos.z != ctx.old_pos.z and EncounterLogger.is_active():
		var fc: Vector3i = ctx.floor_change if ctx.floor_change != PathTargeter.NO_CELL else new_pos
		EncounterLogger.log_verbose("FLOOR: %s %d->%d at (%d,%d)" % [
			ctx.merc.merc_name, ctx.old_pos.z, new_pos.z, fc.x, fc.y])
	ctx.merc.aim_active = false

	var goal_after_move: Vector3i = ctx.state.move_goals.get(ctx.merc, PathTargeter.NO_CELL) as Vector3i
	if goal_after_move != PathTargeter.NO_CELL and new_pos == goal_after_move:
		ctx.state.move_goals.erase(ctx.merc)

	ctx.move_lines.append_array(ctx.drop_lines)
	if not ctx.drop_taken.is_empty():
		MoveWalk._log_ledge_drop(ctx.merc, ctx.drop_taken, ctx.old_pos.z, new_pos)
		MovePathSelect._turn_path_cache.erase(ctx.merc)
		if ctx.flying:
			ctx.move_lines.append(FlyAltitude._descent_line(ctx.merc, int(ctx.drop_taken["paces"]), ctx.state))
		else:
			ctx.move_lines.append_array(FallResolver.resolve_fall(ctx.merc, int(ctx.drop_taken["paces"]), ctx.state))
		ctx.state.set_height(ctx.merc, 0)

	#A walker falls on each step down of a pace or more; a flyer on the ground descends and lands without harm.
	if ctx.field != null and not (ctx.flying and ctx.altitude >= 1):
		for sf_paces: int in ctx.step_falls:
			if ctx.flying:
				ctx.move_lines.append(FlyAltitude._descent_line(ctx.merc, sf_paces, ctx.state))
			else:
				ctx.move_lines.append_array(FallResolver.resolve_fall(ctx.merc, sf_paces, ctx.state))
			ctx.state.set_height(ctx.merc, 0)

	#A walker standing on an obstacle top steps off it and falls that height.
	if ctx.field != null and not ctx.flying and ctx.altitude >= 1 and new_pos != ctx.old_pos:
		ctx.move_lines.append_array(FallResolver.resolve_fall(ctx.merc, ctx.altitude, ctx.state))
		ctx.state.set_height(ctx.merc, 0)

	ctx.move_lines.append_array(ctx.body_traverse_lines)
	for harm: Dictionary in ctx.path_harms:
		ctx.move_lines.append("  %s moves through %s." % [BattleState.colored_name(ctx.merc, ctx.state), harm["name"]])
		ctx.move_lines.append_array(CombatApplicator.apply_damage(ctx.merc, ctx.merc, harm["damage"], harm["type"],
			ctx.state))

	var arrow := "<-" if ctx.action_name == "Move Far" else "->"
	ctx.move_lines.append("  %s %s %s ([color=orange]%d,%d -> %d,%d[/color])" % [
		BattleState.colored_name(ctx.merc, ctx.state), arrow, BattleState.colored_name(ctx.move_target, ctx.state),
		ctx.old_pos.x, ctx.old_pos.y, new_pos.x, new_pos.y])

	FlyAltitude.settle_after_move(ctx, new_pos)
	ctx.move_lines.append_array(ReactionHooks.enemy_enters_reach(ctx.merc, ctx.old_pos, ctx.altitude, ctx.state,
		enhancements))

	return ctx.move_lines


#Why a straight walk halts before the step from `from` to `to`: "floor", "door", "climb" (a climb or roof leap),
#"drop" (a step down of a pace or more), or "" when the step is open.
static func step_block_reason(mover: Battler, from: Vector3i, to: Vector3i, state: BattleState) -> String:
	var field := state.battlefield
	if to.z != from.z:
		return "floor"
	if PathCost.is_shut_door(field, to):
		return "door"
	var flying := mover.is_flying()
	var merc_size := int(mover.stats.get("size", 1))
	if not PathCost.climb_step(from, to, field, flying, mover.fall_tolerance(), merc_size).is_empty() \
			or not PathJump.roof_jump_step(from, to, field, flying, merc_size).is_empty():
		return "climb"
	if not flying and PathCost.walk_h_diff(from, to, field) <= -1.0:
		return "drop"
	return ""


#Walks toward target_pos on the mover's floor along an A* route priced per step. It halts before a shut door,
#a floor change, a climb or roof leap and a step down of a pace or more, and ends on the last free cell paid for.
static func execute_move_to_pos(
		merc: Battler,
		target_pos: Vector2i,
		state: BattleState,
		enhancements: int = 0) -> Array[String]:
	if state.battlefield == null:
		return []
	var old_pos := state.get_position(merc)
	if old_pos == target_pos:
		return []
	#An empty pool has to buy a Move, but only once a step is known to be possible.
	var buy_first := state.get_pace_pool(merc) <= 0
	if buy_first and not state.can_afford(merc, state.get_cost(merc, "Move Close", _CONFIG.move_base_ap)):
		return []
	var budget: int = PaceBudget.pace_per_move(merc) if buy_first else state.get_pace_pool(merc)
	var field := state.battlefield
	var start := state.pos3(merc)
	var flying := merc.is_flying()
	var tolerance := merc.fall_tolerance()
	var merc_size := int(merc.stats.get("size", 1))
	var start_height := state.get_height(merc)
	var alt := start_height
	var passable := state.ally_passable_3d(merc)
	MoverRouting.set_mover_doors(merc, state)
	var path := Pathfinder.find_path(start, Vector3i(target_pos.x, target_pos.y, start.z), field, passable,
		tolerance, flying, true, merc_size, alt)
	var spent := 0
	var end := start
	var end_spent := 0
	var end_alt := alt
	for i: int in range(1, path.size()):
		var from_cell: Vector3i = path[i - 1]
		var cell: Vector3i = path[i]
		if step_block_reason(merc, from_cell, cell, state) != "":
			break
		var cost := int(MoveWalk._step_price(state, field, path, i, alt, passable, tolerance, flying, true, merc_size, merc)["cost"])
		if cost < 0 or spent + cost > budget:
			break
		spent += cost
		if flying:
			alt = PathCost.fly_arrival_altitude(from_cell, cell, field, alt, merc_size)
		if MoveWalk.can_end_on(cell, field, merc_size, flying) \
				and not state.is_position_occupied(Vector2i(cell.x, cell.y), merc, cell.z):
			end = cell
			end_spent = spent
			end_alt = alt
	if end == start:
		return []
	var new_pos := Vector2i(end.x, end.y)
	if buy_first:
		PaceBudget.buy_move(merc, state, "Move Close")
	state.set_pace_pool(merc, maxi(0, state.get_pace_pool(merc) - end_spent))
	var move_lines: Array[String] = []
	move_lines.append_array(advantage_attacks(merc, state, old_pos, new_pos, enhancements))
	state.set_position(merc, new_pos)
	if flying:
		state.set_height(merc, end_alt)
	merc.aim_active = false
	move_lines.append("  %s -> weapon ([color=orange]%d,%d -> %d,%d[/color])" % [
		BattleState.colored_name(merc, state), old_pos.x, old_pos.y, new_pos.x, new_pos.y])
	move_lines.append_array(ReactionHooks.enemy_enters_reach(merc, start, start_height, state, enhancements))
	return move_lines
