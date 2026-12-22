class_name AttackSystem

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")

static func execute_attack(
		attacker: Battler,
		extra_enhancements: int = 0,
		extra_flaws: int = 0,
		target: Battler = null,
		is_throw: bool = false,
		state: BattleState = null,
		melee_override: bool = false,
		success_penalty: int = 0) -> Dictionary:
	var weapon := attacker.equipped_weapon
	if attacker is MercenaryData:
		LevelUpSystem.note_weapon_use(attacker, weapon)
	var is_ranged := weapon != null and weapon.is_ranged and not melee_override
	var makeshift := melee_makeshift(attacker) if melee_override else {}

	if is_ranged:
		if attacker.ammo_loaded <= 0:
			return _empty_attack_result(_pick_damage_type(weapon.damage_types_1), true, false, is_throw)
		if attacker.weapon_misfired:
			return _empty_attack_result(_pick_damage_type(weapon.damage_types_1), false, true, is_throw)

	var total_enhancements := extra_enhancements

	var los_windows: Array[Vector3i] = []
	var blocked_result := _los_gate(attacker, target, state, is_throw, los_windows)
	if not blocked_result.is_empty():
		return blocked_result

	var total_flaws := extra_flaws
	var flat_threshold_bonus := 0.0
	#The defender's on_incoming_attack perks answer before the roll is made.
	if target != null and state != null:
		total_flaws += WeaponReactiveSystem.incoming_attack_flaws(attacker, target, state)

	var kind := "thrown" if is_throw else ("ranged" if is_ranged else "melee")
	var mods := state_mods(attacker, target, kind)
	total_flaws += mods.x
	total_enhancements += mods.y
	var bonus := attack_bonus(attacker, target, kind)
	total_enhancements += int(bonus["charge_dice"])

	#A weapon perk raises the threshold of every attack made with the weapon it belongs to.
	flat_threshold_bonus += WeaponArmorPerkLibrary.attack_threshold_bonus(attacker)
	flat_threshold_bonus += MonsterKnowledge.roll_bonus(attacker, target)

	var check_def := attack_check_def(weapon, is_throw, is_ranged, total_enhancements, total_flaws, flat_threshold_bonus)

	var check_result := CheckSystem.make_check(attacker, check_def)
	var core_successes := int(check_result["successes"])
	var critical := bool(check_result.get("critical", false))

	var dmg := _weapon_damage(attacker, weapon, is_ranged, is_throw, float(check_result["threshold"]),
		bonus["level_dice"] as Array, int(bonus["level_flat"]))
	var dmg_formula: String = dmg["formula"]
	var damage_type: String = dmg["type"]
	var weapon_die_successes: int = dmg["die_successes"]
	var flat_bonus: int = dmg["flat_bonus"]

	#A firearm swung as a club rolls melee accuracy and hits for a flat amount.
	if not makeshift.is_empty():
		weapon_die_successes = 0
		flat_bonus = 0
		damage_type = str(makeshift["type"])

	var ammo_name: String = attacker.ammo_loaded_type if is_ranged else ""

	var result := _empty_attack_result(damage_type, false, false, is_throw)
	result["dmg_formula"] = dmg_formula
	result["check_result"] = check_result
	result["check_def"] = check_def
	result["stat_used"] = check_result["stat_used"]
	result["threshold"] = check_result["threshold"]
	result["enhancements"] = total_enhancements
	result["flaws"] = total_flaws
	result["critical"] = critical
	result["ammo_name"] = ammo_name
	result["called_shot"] = success_penalty > 0

	if is_ranged and _spend_ammo_and_check_misfire(attacker, weapon, core_successes, critical):
		result["misfired"] = true
		return result

	var window_lines := _break_windows(state, los_windows)

	var weapon_broke := false
	if weapon != null and weapon.fragility > 0 and weapon.current_fragility > 0:
		weapon_broke = _roll_fragility(weapon)
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("FRAGILITY: %s cf=%d/%d -> %s" % [
				weapon.item_name, weapon.current_fragility, weapon.fragility,
				"BROKE" if weapon_broke else "survived"])

	#A called shot removes successes from the core roll only; the misfire check above read the unreduced value.
	var penalty_applied := 0
	if success_penalty > 0 and not critical:
		penalty_applied = mini(success_penalty, core_successes)
		core_successes -= penalty_applied
	core_successes += int(bonus["success"])
	_log_success_bonus(attacker, int(bonus["success"]))

	result["damage"] = core_successes + weapon_die_successes + flat_bonus
	if not makeshift.is_empty():
		result["damage"] = int(makeshift["amount"]) if core_successes > 0 else 0
	result["core_successes"] = core_successes
	result["weapon_die_successes"] = weapon_die_successes
	result["flat_bonus"] = flat_bonus
	result["weapon_broke"] = weapon_broke
	result["window_lines"] = window_lines
	result["success_penalty"] = penalty_applied
	result["success_bonus"] = int(bonus["success"])
	result["bonus"] = bonus
	return result


#A creature's own attack with the Fight weapon, whatever it holds; kind is "melee" or "ranged".
#It spends no ammunition, never misfires and never breaks.
static func natural_attack(attacker: Battler, enhancements: int, target: Battler, state: BattleState,
		kind: String) -> Dictionary:
	var weapon: WeaponData = DataManager.fight_weapon
	var is_ranged: bool = kind == "ranged"
	var result: Dictionary = {"core_successes": 0, "threshold": 0.0, "weapon_die_successes": 0, "flat_bonus": 0,
		"critical": false, "no_los": false, "damage_type": damage_type_of(weapon), "stat_used": "",
		"window_lines": [] as Array[String], "bonus": {}}
	var los_windows: Array[Vector3i] = []
	if not _los_gate(attacker, target, state, false, los_windows).is_empty():
		result["no_los"] = true
		return result
	var mods := state_mods(attacker, target, kind)
	var bonus := attack_bonus(attacker, target, kind)
	var check_def := attack_check_def(weapon, false, is_ranged, enhancements + mods.y + int(bonus["charge_dice"]),
		mods.x, MonsterKnowledge.roll_bonus(attacker, target))
	var check_result := CheckSystem.make_check(attacker, check_def)
	var threshold := float(check_result["threshold"])
	var dmg := _weapon_damage(attacker, weapon, false, false, threshold, bonus["level_dice"] as Array,
		int(bonus["level_flat"]))
	result["core_successes"] = int(check_result["successes"]) + int(bonus["success"])
	result["success_bonus"] = int(bonus["success"])
	_log_success_bonus(attacker, int(bonus["success"]))
	result["threshold"] = threshold
	result["weapon_die_successes"] = int(dmg["die_successes"])
	result["flat_bonus"] = int(dmg["flat_bonus"])
	result["critical"] = bool(check_result.get("critical", false))
	result["damage_type"] = String(dmg["type"])
	result["stat_used"] = String(check_result.get("stat_used", ""))
	if is_ranged:
		result["window_lines"] = _break_windows(state, los_windows)
	result["bonus"] = bonus
	return result


#What the attacker brings to every attack roll: successes added after the roll, enhanced dice on the check,
#level dice and flat level damage rolled with the weapon dice, and whether the attack reveals a disguised attacker.
static func attack_bonus(attacker: Battler, target: Battler, kind: String) -> Dictionary:
	return {"success": success_bonus(attacker, kind), "charge_dice": charge_dice(attacker),
		"level_dice": level_dice(attacker, kind), "level_flat": MonsterDice.battler_flat(attacker),
		"revealed": reveal_on_attack(attacker, target)}


#Successes the attacker's states add to an attack of this kind: attack:<kinds>:success:+<n>, scaled by severity.
static func success_bonus(attacker: Battler, kind: String) -> int:
	return StateEffects.attack_success_bonus(attacker, kind)


#States that carry an attack success token, for the log line.
static func success_states(attacker: Battler) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in StateEffects.active_effects(attacker, "attack"):
		var p: PackedStringArray = e["parts"]
		if p.size() >= 4 and p[2] == "success" and not out.has(String(e["state"])):
			out.append(String(e["state"]))
	return out


#Enhanced dice a charge leaves on the attacker's next attack: one per Pace the charge moved.
static func charge_dice(attacker: Battler) -> int:
	if not ConstStates.has_state(attacker, ConstStates.CHARGING):
		return 0
	return maxi(1, int(attacker.state_severity.get(ConstStates.CHARGING, 1)))


static func _log_success_bonus(attacker: Battler, bonus: int) -> void:
	if bonus != 0 and EncounterLogger.is_active():
		EncounterLogger.log_line("SUCCESS BONUS: %s +%d (%s)" % [attacker.merc_name, bonus,
			", ".join(PackedStringArray(success_states(attacker)))])


#Die sides of the creature level dice an attack of this kind adds to its weapon dice.
static func level_dice(attacker: Battler, _kind: String) -> Array[int]:
	return MonsterDice.battler_dice(attacker)


#True when the attack ends the attacker's disguise.
static func reveal_on_attack(attacker: Battler, _target: Battler) -> bool:
	var m := attacker as Monster
	if m == null or not ShapeshiftSystem.is_disguised(m):
		return false
	var lines: Array[String] = []
	ShapeshiftSystem.reveal(m, lines)
	if EncounterLogger.is_active():
		for line: String in lines:
			EncounterLogger.log_line(line)
	return true


#Fills los_windows from the line of sight; returns the no_los result when the target cannot be seen, else {}.
static func _los_gate(attacker: Battler, target: Battler, state: BattleState, is_throw: bool,
		los_windows: Array[Vector3i]) -> Dictionary:
	if state == null or target == null or state.battlefield == null:
		return {}
	var weapon := attacker.equipped_weapon
	var los := LineOfSight.check(state, attacker, target)
	los_windows.assign(los["windows"] as Array)
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("LOS: %s->%s visible=%s cover=%s via=%s blocker=%s" % [
			attacker.merc_name, target.merc_name, str(los["visible"]),
			str(los["cover"]), str(los["via"]), str(los["blocker"])])
	if los["visible"] as bool:
		return {}
	if EncounterLogger.is_active():
		EncounterLogger.log_line("LOS: %s cannot see %s (%s)" % [
			attacker.merc_name, target.merc_name, str(los["blocker"])])
	var dt_blocked := "Strike"
	if weapon != null:
		dt_blocked = _pick_damage_type(weapon.damage_types_1)
	var blocked_result := _empty_attack_result(dt_blocked, false, false, is_throw)
	blocked_result["no_los"] = true
	return blocked_result


#Attacker and target state modifiers for this attack kind as (flaws, enhancements).
static func state_mods(attacker: Battler, target: Battler, kind: String) -> Vector2i:
	var total_flaws := 0
	var total_enhancements := 0
	var atk_mod := StateEffects.attack_modifier(attacker, kind)
	var atk_states: Array = atk_mod["states"]
	#A weapon perk exempts its wielder from the Threatened flaw.
	if atk_states.has(ConstStates.THREATENED) \
			and WeaponArmorPerkLibrary.has_weapon_passive(attacker, "weapon_passive:ignore_threatened"):
		atk_mod["flaws"] = maxi(0, int(atk_mod["flaws"]) - 1)
		atk_states.erase(ConstStates.THREATENED)
	total_flaws += int(atk_mod["flaws"])
	total_enhancements += int(atk_mod["enhancements"])
	var atk_states_text := CheckSystem.states_text(atk_states)
	if EncounterLogger.is_active() and atk_states_text != "":
		EncounterLogger.log_verbose("ATTACK STATE MOD: %s %s flaws=%d enh=%d states=%s" % [
			attacker.merc_name, kind, int(atk_mod["flaws"]), int(atk_mod["enhancements"]), atk_states_text])

	if target != null:
		var tgt_mod := StateEffects.attack_vs_modifier(target, kind)
		total_flaws += int(tgt_mod["flaws"])
		total_enhancements += int(tgt_mod["enhancements"])
		var tgt_states_text := CheckSystem.states_text(tgt_mod["states"])
		if EncounterLogger.is_active() and tgt_states_text != "":
			EncounterLogger.log_verbose("TARGET STATE MOD: %s %s flaws=%d enh=%d states=%s" % [
				target.merc_name, kind, int(tgt_mod["flaws"]), int(tgt_mod["enhancements"]), tgt_states_text])
	return Vector2i(total_flaws, total_enhancements)


#The weapon's damage formula and type, and the weapon, perk and level dice rolled against the threshold.
static func _weapon_damage(attacker: Battler, weapon: WeaponData, is_ranged: bool, is_throw: bool,
		threshold: float, level_dice: Array = [], level_flat: int = 0) -> Dictionary:
	var dmg_formula := ""
	var damage_type := "Strike"
	var weapon_die_successes := 0
	var flat_bonus := 0

	if weapon != null:
		dmg_formula = weapon.damage_formula_1
		damage_type = _pick_damage_type(weapon.damage_types_1)
		if is_ranged and damage_type == "Varies" and attacker.ammo_loaded_type != "":
			var ammo_data: AmmoData = DataManager.ammo.get(attacker.ammo_loaded_type)
			if ammo_data != null and not ammo_data.damage_types_1.is_empty():
				damage_type = _pick_damage_type(ammo_data.damage_types_1)
		var parsed := parse_damage_formula(dmg_formula)
		flat_bonus = parsed["flat_bonus"]
		if not parsed["is_todo"]:
			var num_dice: int = parsed["num_dice"]
			#Both hands on a flexible melee weapon add one damage die.
			if not is_ranged and not is_throw and WeaponArmorPerkLibrary.is_flex_grip(weapon, attacker) \
					and WeaponArmorPerkLibrary.is_wielding_two_handed(attacker):
				num_dice += 1
				if EncounterLogger.is_active():
					EncounterLogger.log_verbose("TWO_HANDED: %s rolls %dd%d (+1 die)" % [
						attacker.merc_name, num_dice, int(parsed["die_sides"])])
			for _d: int in range(num_dice):
				if die_hits(int(parsed["die_sides"]), threshold):
					weapon_die_successes += 1
		#Perk dice granted before the swing are spent by this attack.
		var extra_dice: Array = attacker.active_states.get("extra_weapon_dice", []) as Array
		if not extra_dice.is_empty():
			attacker.active_states.erase("extra_weapon_dice")
			var extra_hits := 0
			for sides: int in extra_dice:
				if sides > 0 and die_hits(sides, threshold):
					extra_hits += 1
			weapon_die_successes += extra_hits
			if EncounterLogger.is_active():
				EncounterLogger.log_verbose("EXTRA DICE: %s rolls %d extra dice for %d successes" % [
					attacker.merc_name, extra_dice.size(), extra_hits])
	if not level_dice.is_empty() or level_flat > 0:
		var level_hits: int = MonsterDice.hits(level_dice, threshold)
		weapon_die_successes += level_hits
		flat_bonus += level_flat
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("LEVEL DICE: %s level %d rolls %s for %d successes" % [attacker.merc_name,
				int(attacker.stats.get("level", 0)), MonsterDice.dice_text(level_dice, level_flat), level_hits])
	return {"formula": dmg_formula, "type": damage_type, "die_successes": weapon_die_successes, "flat_bonus": flat_bonus}


static func _break_windows(state: BattleState, los_windows: Array[Vector3i]) -> Array[String]:
	var window_lines: Array[String] = []
	for wp: Vector3i in los_windows:
		if state.battlefield.break_window(Vector2i(wp.x, wp.y), wp.z):
			var wl := "  The shot shatters a window at (%d,%d) F%d." % [wp.x, wp.y, wp.z]
			window_lines.append(wl)
			if EncounterLogger.is_active():
				EncounterLogger.log_line(wl)
	return window_lines


#One weapon die rolls a success at or under the check threshold scaled to its sides.
static func die_hits(sides: int, threshold: float) -> bool:
	return randi_range(1, sides) <= floori(threshold / 100.0 * float(sides))


#The accuracy check an attack rolls; the formula follows the throw, the shot or the swing being made.
static func attack_check_def(weapon: WeaponData, is_throw: bool, is_ranged: bool, enhancements: int, flaws: int,
		flat_threshold_bonus: float) -> Dictionary:
	var stat_keys: Array[String] = attack_stat_keys(weapon)
	var circumstances: Array[String] = []
	for key: String in stat_keys:
		circumstances.append(attack_circumstance(key))
	var accuracy_formula: String
	if is_throw:
		accuracy_formula = "thrown_accuracy"
	elif is_ranged:
		accuracy_formula = "ranged_accuracy"
	else:
		accuracy_formula = "melee_accuracy"
	var d := CheckSystem.check_def(stat_keys, circumstances, accuracy_formula, enhancements, flaws)
	d["flat_threshold_bonus"] = flat_threshold_bonus
	d["weapon"] = weapon
	return d


#The shot spends its round and rolls for a jam; true when it misfired and the attack ends there.
static func _spend_ammo_and_check_misfire(attacker: Battler, weapon: WeaponData,
		core_successes: int, critical: bool) -> bool:
	attacker.ammo_loaded -= 1
	if weapon.chamber <= 0 and attacker.ammo_loaded_type != "":
		var _inv: int = attacker.ammo_inventory.get(attacker.ammo_loaded_type, 0)
		if _inv > 0:
			attacker.ammo_inventory[attacker.ammo_loaded_type] = _inv - 1
			if attacker.ammo_inventory[attacker.ammo_loaded_type] <= 0:
				attacker.ammo_inventory.erase(attacker.ammo_loaded_type)
	if weapon.misfire <= 0:
		return false
	if core_successes < weapon.misfire and not critical:
		EncounterLogger.log_misfire_check(attacker.merc_name, weapon.item_name, weapon.misfire, core_successes, true)
		attacker.weapon_misfired = true
		return true
	var crit_saved := critical and core_successes < weapon.misfire
	EncounterLogger.log_misfire_check(attacker.merc_name, weapon.item_name, weapon.misfire, core_successes, false, crit_saved)
	if crit_saved and EncounterLogger.is_active():
		EncounterLogger.log_verbose("MISFIRE SAVED: %s %s crit successes=%d need=%d" % [
			attacker.merc_name, weapon.item_name, core_successes, weapon.misfire])
	return false


static func _roll_fragility(weapon: WeaponData) -> bool:
	var threshold: int = _CONFIG.fragility_success_threshold
	var successes := 0
	for _i: int in range(weapon.current_fragility):
		if randi_range(1, 6) >= threshold:
			successes += 1
	if successes > 0:
		weapon.current_fragility -= 1
		return false
	return true


static func _empty_attack_result(damage_type: String, no_ammo: bool, misfired: bool,
		is_throw: bool = false) -> Dictionary:
	return {
		"damage": 0,
		"damage_type": damage_type,
		"core_successes": 0,
		"weapon_die_successes": 0,
		"flat_bonus": 0,
		"dmg_formula": "",
		"check_result": {},
		"check_def": {},
		"stat_used": "",
		"threshold": 0.0,
		"misfired": misfired,
		"no_ammo": no_ammo,
		"weapon_broke": false,
		"no_los": false,
		"window_lines": [] as Array[String],
		"enhancements": 0,
		"flaws": 0,
		"is_throw": is_throw,
		"critical": false,
		"ammo_name": "",
		"success_penalty": 0,
		"called_shot": false,
	}


#Shotgun Bludgeon: the flat damage a firearm deals when it is swung instead of fired.
static func melee_makeshift(merc: Battler) -> Dictionary:
	for perk: TraitData in WeaponArmorPerkLibrary.get_weapon_passive_perks(merc):
		if not perk.effect_dsl.begins_with("weapon_passive:melee_makeshift:"):
			continue
		var parts := perk.effect_dsl.split(":")
		if parts.size() >= 4:
			return {"type": str(parts[2]).capitalize(), "amount": maxi(1, int(parts[3]))}
	return {}


#Damage type a weapon deals outside an attack roll, for callers that only hold the weapon.
static func damage_type_of(weapon: WeaponData) -> String:
	if weapon == null:
		return "Strike"
	return _pick_damage_type(weapon.damage_types_1)


static func _pick_damage_type(types: Array[String]) -> String:
	if types.is_empty():
		return "Strike"
	if types.size() == 1:
		return types[0]
	return types[randi() % types.size()]


#Core dice of an attack check: the stat the weapon's Heavy or Light property selects, else the larger of the two.
static func attack_pool_size(attacker: Battler, weapon: WeaponData) -> int:
	var pool := 0
	for key: String in attack_stat_keys(weapon):
		pool = maxi(pool, int(attacker.stats.get(key, 0)))
	return maxi(1, pool)


#Stat keys an attack rolls: Heavy alone picks vigor, Light alone dexterity, otherwise both.
static func attack_stat_keys(weapon: WeaponData) -> Array[String]:
	if weapon != null and weapon.has_heavy and not weapon.has_light:
		return ["vigor"]
	if weapon != null and weapon.has_light and not weapon.has_heavy:
		return ["dexterity"]
	return ["dexterity", "vigor"]


#Attack circumstance name for one stat key.
static func attack_circumstance(stat_key: String) -> String:
	if stat_key == "vigor":
		return ConstCircumstances.ATTACK_VIGOR
	return ConstCircumstances.ATTACK_DEXTERITY


static func parse_damage_formula(formula: String) -> Dictionary:
	var result := {"num_dice": 0, "die_sides": 0, "flat_bonus": 0, "is_todo": false}
	var f: String = formula.strip_edges()
	if f == "0" or f == "Varies" or f == "":
		result["is_todo"] = true
		return result
	var flat: int = 0
	var plus_idx: int = f.find(" + ")
	if plus_idx != -1:
		flat = int(f.substr(plus_idx + 3).strip_edges())
		f = f.left(plus_idx).strip_edges()
	result["flat_bonus"] = flat
	var d_idx: int = f.find("d")
	if d_idx == -1:
		result["is_todo"] = true
		return result
	var num_str: String = f.left(d_idx)
	var sides_str: String = f.substr(d_idx + 1)
	if not num_str.is_valid_int() or not sides_str.is_valid_int():
		result["is_todo"] = true
		return result
	result["num_dice"] = int(num_str)
	result["die_sides"] = int(sides_str)
	return result


#Total weapon_enhance value carried by the attacker's weapon passive perks.
static func get_weapon_enhance_bonus(merc: Battler) -> int:
	var total: int = 0
	for perk: TraitData in WeaponArmorPerkLibrary.get_weapon_passive_perks(merc):
		if perk.effect_dsl.begins_with("weapon_enhance:"):
			var value_str: String = perk.effect_dsl.substr(len("weapon_enhance:"))
			total += value_str.to_int()
	return total


#Flaws the shot takes from cover and from firing beyond the weapon's designed range.
static func compute_attack_flaws(
		attacker: Battler,
		target: Battler,
		state: BattleState) -> int:
	if state.battlefield == null:
		return 0
	var flaws := 0
	var los := LineOfSight.check(state, attacker, target)
	if str(los["cover"]) == "partial":
		flaws += 1
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("COVER FLAW: %s partial cover from %s (%s)" % [
				target.merc_name, attacker.merc_name, str(los["via"])])
	var weapon := attacker.equipped_weapon
	if weapon == null:
		return flaws
	#A two-handed weapon held in one hand by perk shoots worse.
	if WeaponArmorPerkLibrary.held_one_handed_by_perk(attacker, weapon):
		flaws += 1
	var dist := state.distance_to(attacker, target)
	var ignore_ext_range: bool = WeaponArmorPerkLibrary.has_weapon_passive(attacker, "weapon_passive:ignore_flaw_extended_range")
	if weapon.is_ranged and weapon.ranged_intended_range > 0:
		var r_ranges := WeaponArmorPerkLibrary.ranged_ranges(attacker, weapon)
		if dist > int(r_ranges["intended"]) and not ignore_ext_range:
			return flaws + 1
	elif weapon.is_throwable:
		var t_ranges := ThrownWeaponRules.thrown_ranges(attacker, weapon)
		var effective_max: int = int(t_ranges["extended"])
		if dist > effective_max:
			return flaws + 10
		if weapon.thrown_intended_range > 0 and not ignore_ext_range \
				and dist > weapon.thrown_intended_range:
			return flaws + 1
	elif dist > WeaponArmorPerkLibrary.get_effective_melee_range(attacker):
		#An object throw has no designed range: the halved thrown_range is the only limit.
		if dist > int(ThrownWeaponRules.compute_thrown_range(attacker, weapon) / 2.0):
			return flaws + 10
		return flaws + 1
	return flaws
