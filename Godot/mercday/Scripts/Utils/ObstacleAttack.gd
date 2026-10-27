class_name ObstacleAttack

#Picks the obstacle beside a merc and swings at it with the damage type it takes most from.


#Rubble holding a buried ally comes first; otherwise the first adjacent obstacle a weapon can hurt.
static func pick_obstacle(merc: MercenaryData, state: BattleState) -> Dictionary:
	if state.battlefield == null:
		return {}
	var dig := CaveInSystem.dig_target(merc, state)
	if not dig.is_empty():
		return dig
	var pos := state.get_position(merc)
	var target_obs: Dictionary = {}
	for obs: Dictionary in state.battlefield.get_adjacent_obstacles(pos, state.get_floor(merc)):
		var ct: String = obs.get("cell_type", "")
		if ct == "wall":
			continue
		var d: ObstacleData = obs.get("data") as ObstacleData
		if d == null or d.passthrough or d.ramp or d.health == 0:
			continue
		if PathCost.is_interactable_door(obs) and not OpenCloseState.is_open(obs):
			continue
		#A locked door is a wall to the mover: it is picked or left alone, never smashed.
		if DungeonLocks.is_locked(obs):
			continue
		target_obs = obs
		break
	return target_obs


static func attack_obstacle_at(merc: MercenaryData, state: BattleState, target_obs: Dictionary,
		enhancements: int) -> Array[String]:
	var lines: Array[String] = []
	if state.battlefield == null or target_obs.is_empty():
		return lines
	var obs_data: ObstacleData = target_obs.get("data") as ObstacleData
	var held: WeaponData = merc.equipped_weapon
	var was_drawn: bool = merc.weapon_drawn
	var fists: bool = _harmless_against(merc, held, obs_data)
	if fists:
		merc.equipped_weapon = DataManager.fight_weapon
		merc.weapon_drawn = true
		lines.append("  %s uses bare hands against %s." % [BattleState.colored_name(merc, state),
			obs_data.obstacle_name])
	var types: Array[String] = _weapon_types(merc, merc.equipped_weapon)
	var atk_result := AttackSystem.execute_attack(merc, enhancements, 0, null, false, state)
	var dtype: String = _best_type(obs_data, types, str(atk_result.get("damage_type", "Strike")))
	if fists:
		merc.equipped_weapon = held
		merc.weapon_drawn = was_drawn
	if atk_result.get("weapon_broke", false):
		var _bn: String = merc.equipped_weapon.item_name if merc.equipped_weapon != null else "weapon"
		lines.append("  %s's %s breaks apart!" % [BattleState.colored_name(merc, state), _bn])
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("FRAGILITY: %s destroyed" % _bn)
		lines.append_array(WeaponActionExecutor.empty_main_hand(merc, state))
	var damage: int = atk_result.get("damage", 0)
	var result := ObstacleUtils.apply_damage(target_obs, damage, state, BattleState.colored_name(merc, state),
		dtype)
	lines.append_array(result["lines"] as Array)
	var drop_pos: Vector2i = result.get("drop_pos", Vector2i(-1, -1)) as Vector2i
	if drop_pos != Vector2i(-1, -1):
		merc.active_states["bfw_drop_pos"] = drop_pos
	return lines


#The held weapon's damage types, a ranged Varies entry resolved through the loaded ammo.
static func _weapon_types(merc: MercenaryData, weapon: WeaponData) -> Array[String]:
	var types: Array[String] = []
	if weapon == null:
		return types
	for dt: String in weapon.damage_types_1:
		if dt == "Varies" and weapon.is_ranged and merc.ammo_loaded_type != "":
			var ammo: AmmoData = DataManager.ammo.get(merc.ammo_loaded_type)
			if ammo != null:
				types.append_array(ammo.damage_types_1)
			continue
		types.append(dt)
	return types


#Every type the held weapon can deal is on the obstacle's Immune To list while bare hands would hurt it.
static func _harmless_against(merc: MercenaryData, weapon: WeaponData, obs_data: ObstacleData) -> bool:
	if weapon == null or obs_data == null or weapon == DataManager.fight_weapon:
		return false
	var types := _weapon_types(merc, weapon)
	if types.is_empty():
		return false
	for dt: String in types:
		if ObstacleUtils.damage_modifier(obs_data, dt) > 0.0:
			return false
	return ObstacleUtils.damage_modifier(obs_data, "Strike") > 0.0


#A weapon with more than one type swings the one the obstacle takes the most from.
static func _best_type(obs_data: ObstacleData, types: Array[String], picked: String) -> String:
	if obs_data == null:
		return picked
	var best := picked
	var best_mod := ObstacleUtils.damage_modifier(obs_data, picked)
	for dt: String in types:
		var mod := ObstacleUtils.damage_modifier(obs_data, dt)
		if mod > best_mod:
			best = dt
			best_mod = mod
	return best
