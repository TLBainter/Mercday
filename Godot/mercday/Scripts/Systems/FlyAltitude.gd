class_name FlyAltitude

#A flyer's altitude on a Move: band crossings, the replayed height, line of sight climbs and descents.


#Paces a flyer needs to cross the flyover band it enters at path[idx] and land on the first
#standable free cell beyond it, altitude running along the way. -1 when no such cell exists.
static func fly_band_paces(path: Array[Vector3i], idx: int, entry_cost: int,
		field: BattlefieldArea, passable: Dictionary, fall_tolerance: float,
		can_climb: bool, merc_size: int, altitude: int, is_free: Callable) -> int:
	var need := entry_cost
	var prev: Vector3i = path[idx]
	var alt := PathCost.fly_arrival_altitude(path[idx - 1], path[idx], field, altitude, merc_size)
	for j: int in range(idx + 1, path.size()):
		var step := PathCost.cell_pace_cost(prev, path[j], field, passable, fall_tolerance, true, can_climb, merc_size, alt)
		if step < 0:
			return -1
		need += step
		alt = PathCost.fly_arrival_altitude(prev, path[j], field, alt, merc_size)
		prev = path[j]
		if PathHelper.is_standable(path[j], field, merc_size) and (is_free.call(path[j]) as bool):
			return need
	return -1


#Altitude a flyer holds after flying the traversed cells from `alt`.
static func _replay_altitude(traversed: Array[Vector3i], field: BattlefieldArea, alt: int, merc_size: int) -> int:
	for i: int in range(1, traversed.size()):
		alt = PathCost.fly_arrival_altitude(traversed[i - 1], traversed[i], field, alt, merc_size)
	return alt


#Smallest altitude change within budget that opens line of sight to target; -1 when none does.
static func _los_altitude(merc: Battler, state: BattleState, field: BattlefieldArea,
		pos: Vector3i, cur_h: int, budget: int, target: Battler) -> int:
	if field == null or target == null or budget <= 0:
		return -1
	var fly_size := merc.unit_size()
	var pos2d := Vector2i(pos.x, pos.y)
	var max_h := 9999
	var ceil_e := PathCost.slab_above(pos2d, pos.z, field)
	if ceil_e < PathCost.NO_CEILING:
		max_h = int(floor(ceil_e - field.cell_base_elevation(pos2d, pos.z))) - fly_size
	for step: int in range(1, budget + 1):
		var up := cur_h + step
		if up <= max_h and (LineOfSight.check_from(state, pos, up, fly_size, target)["visible"] as bool):
			return up
		var down := cur_h - step
		if down >= 0 and (LineOfSight.check_from(state, pos, down, fly_size, target)["visible"] as bool):
			return down
	return -1


#Height a melee flyer on pos needs to strike a target above its reach, the ceiling allowing; -1 when none is needed.
static func reach_goal(merc: Battler, state: BattleState, field: BattlefieldArea, pos: Vector3i,
		cur_h: int, target: Battler) -> int:
	if field == null or target == null or target.is_dead or not MoveBlocks._melee_only(merc) \
			or state.get_allies(merc).has(target):
		return -1
	var pos2d := Vector2i(pos.x, pos.y)
	var base := field.cell_base_elevation(pos2d, pos.z)
	var tc := BattleFootprint.nearest_cell(state, target, pos2d)
	var level := int(round(field.cell_base_elevation(tc, state.get_floor(target)) + float(state.get_height(target)) - base))
	var reach := WeaponArmorPerkLibrary.melee_reach(merc)
	if level - cur_h <= reach:
		return -1
	var want := mini(PathTargeter._fly_alt(pos, field, state, target, merc.unit_size()), maxi(0, level - reach))
	return want if want > cur_h else -1


#Height a melee flyer climbs toward a target above its reach with budget paces; -1 when it does not climb.
static func _reach_altitude(merc: Battler, state: BattleState, field: BattlefieldArea, pos: Vector3i,
		cur_h: int, budget: int, target: Battler) -> int:
	var want := reach_goal(merc, state, field, pos, cur_h, target)
	if want < 0 or budget <= 0:
		return -1
	return mini(want, cur_h + budget)


#A flyer stepping down a pace or more chose the descent; it is narrated without a fall.
static func _descent_line(merc: Battler, paces: int, state: BattleState) -> String:
	return "  %s descends %d Pace%s." % [BattleState.colored_name(merc, state), paces, "s" if paces != 1 else ""]


#The altitude a flyer holds once the Move has placed it on new_pos: hover, fly-over and line of sight.
static func settle_after_move(ctx: MovementExecutor.WalkContext, new_pos: Vector3i) -> void:
	var new_2d := Vector2i(new_pos.x, new_pos.y)
	#A flyer left mid-band holds the altitude the crossing gave it.
	if ctx.hover_alt >= 0 and ctx.hover_alt != ctx.state.get_height(ctx.merc):
		var hvabs := ctx.state.absolute_height(ctx.merc)
		ctx.state.set_height(ctx.merc, ctx.hover_alt)
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=hover" % [
				ctx.merc.merc_name, hvabs, ctx.state.absolute_height(ctx.merc)])

	#The flyer ends the move above the tallest thing it flew over.
	if ctx.flying and ctx.field != null and ctx.fly_top > -1.0e8:
		var fly_size := ctx.merc.unit_size()
		var oa := ctx.state.get_height(ctx.merc)
		var na := maxi(oa, int(ceil(ctx.fly_top - ctx.field.cell_base_elevation(new_2d, new_pos.z))))
		var ce := PathCost.slab_above(new_2d, new_pos.z, ctx.field)
		if ce < PathCost.NO_CEILING:
			na = mini(na, maxi(0, int(floor(ce - ctx.field.cell_base_elevation(new_2d, new_pos.z))) - fly_size))
		if na != oa:
			var oabs := ctx.state.absolute_height(ctx.merc)
			ctx.state.set_height(ctx.merc, na)
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=fly_over" % [
					ctx.merc.merc_name, oabs, ctx.state.absolute_height(ctx.merc)])

	#Leftover pace lifts a melee flyer toward a target above its reach; a retreat does not rise toward the enemy it flees.
	if ctx.flying and ctx.field != null and ctx.pace_left > 0 and ctx.action_name != "Move Far":
		var rh := ctx.state.get_height(ctx.merc)
		var risen := _reach_altitude(ctx.merc, ctx.state, ctx.field, new_pos, rh, ctx.pace_left, ctx.move_target)
		if risen >= 0:
			var rabs := ctx.state.absolute_height(ctx.merc)
			ctx.state.set_height(ctx.merc, risen)
			ctx.state.set_pace_pool(ctx.merc, maxi(0, ctx.state.get_pace_pool(ctx.merc) - (risen - rh)))
			ctx.pace_left = maxi(0, ctx.pace_left - (risen - rh))
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=reach" % [
					ctx.merc.merc_name, rabs, ctx.state.absolute_height(ctx.merc)])

	#Leftover pace buys the smallest altitude change that opens line of sight.
	if ctx.flying and ctx.field != null:
		var remaining_pace := ctx.pace_left
		var cur_h := ctx.state.get_height(ctx.merc)
		var fly_size := ctx.merc.unit_size()
		var seen := (LineOfSight.check_from(ctx.state, new_pos, cur_h, fly_size, ctx.move_target)["visible"] as bool)
		if remaining_pace > 0 and not seen:
			var found := _los_altitude(ctx.merc, ctx.state, ctx.field, new_pos, cur_h, remaining_pace, ctx.move_target)
			if found >= 0:
				var labs := ctx.state.absolute_height(ctx.merc)
				ctx.state.set_height(ctx.merc, found)
				ctx.state.set_pace_pool(ctx.merc, maxi(0, ctx.state.get_pace_pool(ctx.merc) - absi(found - cur_h)))
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=los" % [
						ctx.merc.merc_name, labs, ctx.state.absolute_height(ctx.merc)])
