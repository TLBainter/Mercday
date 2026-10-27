class_name DefenseSystem

static func resolve(
		merc: MercenaryData,
		raw_damage: int,
		damage_type: String,
		extra_enhancements: int = 0,
		free_defense: bool = false,
		skip_defense: bool = false,
		force_direct: bool = false,
		defense_flaws: int = 0) -> Dictionary:
	var type_data: Dictionary = ConstDamageTypes.get_type(damage_type)
	var type_lower: String = damage_type.to_lower()

	var out: Dictionary = {
		"raw_damage":       raw_damage,
		"modified_damage":  raw_damage,
		"modifier":         "none",
		"passive_modifier": "none",
		"direct_portion":   0,
		"reducible":        raw_damage,
		"defend_reduction": 0,
		"dodge_reduction":  0,
		"best_reduction":   0,
		"reduction_source": "none",
		"final_reducible":  raw_damage,
		"final_damage":     raw_damage,
		"min_1_only":       false,
		"ep_spent":         0,
		"excess_hp_absorbed": 0,
		"hp_absorbed":      0,
		"is_direct":        type_data.get("is_direct", false),
		"is_immune":        false,
		"defend_blocked":   type_data.get("defend_blocked", false),
		"dodge_blocked":    type_data.get("dodge_blocked", false),
		"defend_result":    {},
		"dodge_result":     {},
		"notes":            [],
	}

	raw_damage = _apply_damage_taken(merc, raw_damage, out)

	var passive := _passive_modifier(merc, type_lower)
	out["passive_modifier"] = passive
	var modifier := _merge_modifier(passive, StateEffects.damage_modifier(merc, damage_type))
	if modifier == "immune":
		_mark_immune(out)
		return out

	if damage_type == "Toxic" and ConstStates.has_state(merc, ConstStates.POISONED):
		raw_damage += 1
		out["raw_damage"] = raw_damage

	var modified_damage: int = raw_damage
	if modifier == "susceptible":
		modified_damage = raw_damage * 2
	elif modifier == "protected":
		modified_damage = floori(raw_damage / 2.0)
	out["modifier"] = modifier

	out["modified_damage"] = modified_damage

	#Vulnerable state may have set out["is_direct"] = true above; merge with type flags.
	#Electric is direct against metal armor.
	var on_metal: bool = damage_type == "Electric" and merc.equipped_armor != null and merc.equipped_armor.is_metal
	var is_direct: bool = force_direct or type_data.get("is_direct", false) or out.get("is_direct", false) or on_metal
	var fire_first: bool = type_data.get("fire_first_point", false)
	var direct_portion: int = 0
	var reducible: int = modified_damage

	if is_direct:
		direct_portion = modified_damage
		reducible = 0
	elif fire_first and modified_damage > 0:
		direct_portion = 1
		reducible = modified_damage - 1

	out["direct_portion"] = direct_portion
	out["reducible"] = reducible
	out["final_reducible"] = reducible

	var will_floor: bool = type_data.get("will_hp_floor", false)
	if is_direct or reducible == 0:
		out["final_damage"] = direct_portion
		if will_floor:
			out["final_damage"] = mini(direct_portion, ExcessPool.hp_cap_for_floor(merc))
		_record_take(out, ExcessPool.take_hp(merc, int(out["final_damage"]), 1 if will_floor else 0))
		return out

	var ep_cost := 1
	var ep_blocked := false
	if not free_defense:
		ep_cost = CombatApplicator.state_ep_cost(merc, 1, "defend")
		ep_blocked = ep_cost < 0
		if ep_blocked:
			ep_cost = 1

	if ep_blocked or (ExcessPool.available_ep(merc) < ep_cost and not free_defense) or skip_defense:
		out["final_damage"] = modified_damage
		_record_take(out, ExcessPool.take_hp(merc, modified_damage))
		return out

	if not free_defense:
		ExcessPool.pay_ep(merc, ep_cost)
		out["ep_spent"] = ep_cost

	_roll_reductions(merc, type_data, extra_enhancements, defense_flaws, out)
	var best: int = out["best_reduction"]
	var source: String = out["reduction_source"]

	var block_min_1: bool = type_data.get("block_min_1", false)
	var dodge_min_1: bool = type_data.get("dodge_min_1", false)
	var floor_1: bool = (source == "defend" and block_min_1) or (source == "dodge" and dodge_min_1)
	var final_reducible: int
	if floor_1 and reducible > 0:
		final_reducible = maxi(1, reducible - best)
		out["min_1_only"] = reducible - best <= 0 and direct_portion == 0
	else:
		final_reducible = maxi(0, reducible - best)
	out["final_reducible"] = final_reducible

	var final_dmg: int = direct_portion + final_reducible
	if will_floor:
		final_dmg = mini(final_dmg, ExcessPool.hp_cap_for_floor(merc))
	out["final_damage"] = final_dmg

	_record_take(out, ExcessPool.take_hp(merc, final_dmg, 1 if will_floor else 0))
	return out


#Adds the damage-taken state bonus to raw damage and marks the hit direct when a state forces it.
static func _apply_damage_taken(merc: MercenaryData, raw_damage: int, out: Dictionary) -> int:
	var taken := StateEffects.damage_taken(merc)
	if int(taken["bonus"]) > 0:
		raw_damage += int(taken["bonus"])
		out["raw_damage"] = raw_damage
	if bool(taken["direct"]):
		#Force direct (overrides type_data below)
		out["is_direct"] = true
	if (int(taken["bonus"]) > 0 or bool(taken["direct"])) and EncounterLogger.is_active():
		EncounterLogger.log_verbose("DAMAGE TAKEN MOD: %s direct=%s bonus=%d raw=%d" % [
			merc.merc_name, str(bool(taken["direct"])), int(taken["bonus"]), raw_damage])
	return raw_damage


static func _mark_immune(out: Dictionary) -> void:
	out["modifier"] = "immune"
	out["is_immune"] = true
	out["modified_damage"] = 0
	out["reducible"] = 0
	out["final_reducible"] = 0
	out["final_damage"] = 0


#Rolls Defend and Dodge unless the type blocks them and records the better one as the reduction.
static func _roll_reductions(merc: MercenaryData, type_data: Dictionary, extra_enhancements: int,
		defense_flaws: int, out: Dictionary) -> void:
	var defend_successes: int = 0
	var dodge_successes: int = 0
	if not type_data.get("defend_blocked", false):
		var def_result: Dictionary = _roll_defend(merc, extra_enhancements, defense_flaws)
		out["defend_result"] = def_result
		defend_successes = int(def_result["successes"])
		if type_data.get("defend_halved", false):
			defend_successes = floori(defend_successes / 2.0)
	if not type_data.get("dodge_blocked", false):
		var dodge_result: Dictionary = _roll_dodge(merc, extra_enhancements, defense_flaws)
		out["dodge_result"] = dodge_result
		dodge_successes = int(dodge_result["successes"])
	out["defend_reduction"] = defend_successes
	out["dodge_reduction"] = dodge_successes
	#CalledShotOdds._reduction_distribution mirrors the tie and the floors in resolve; change the pair together.
	if defend_successes >= dodge_successes:
		out["best_reduction"] = defend_successes
		out["reduction_source"] = "defend"
	else:
		out["best_reduction"] = dodge_successes
		out["reduction_source"] = "dodge"


#The Defend roll, armor dice and their log line included.
static func _roll_defend(merc: MercenaryData, extra_enhancements: int, defense_flaws: int) -> Dictionary:
	var armor_dice: int = WeaponArmorPerkLibrary.effective_armor_bonus(merc)
	if armor_dice > 0 and EncounterLogger.is_active():
		EncounterLogger.log_verbose("ARMOR BONUS: %s +%d defend dice" % [merc.merc_name, armor_dice])
	return CheckSystem.make_check(merc, PerkValuation.defend_check_def(merc, defense_flaws, extra_enhancements))


#The Dodge roll made beside the Defend roll.
static func _roll_dodge(merc: MercenaryData, extra_enhancements: int, defense_flaws: int) -> Dictionary:
	return CheckSystem.make_check(merc, PerkValuation.dodge_check_def(defense_flaws, extra_enhancements))


static func _record_take(out: Dictionary, taken: Dictionary) -> void:
	out["excess_hp_absorbed"] = int(taken["from_excess"])
	out["hp_absorbed"] = int(taken["from_hp"])


#"immune", "susceptible" or "protected" for a damage type from the passive effect strings.
static func _passive_modifier(merc: MercenaryData, type_lower: String) -> String:
	var found := "none"
	for effect: String in merc.passive_effects:
		if effect == "immune:" + type_lower:
			return "immune"
		elif effect == "susceptible:" + type_lower:
			found = "susceptible"
		elif effect == "protected:" + type_lower and found == "none":
			found = "protected"
	return found


#Immune beats susceptible beats protected when a passive and a state both apply.
static func _merge_modifier(a: String, b: String) -> String:
	for rank: String in ["immune", "susceptible", "protected"]:
		if a == rank or b == rank:
			return rank
	return "none"


#The modifier resolve() would apply to this damage type: immune, susceptible, protected or none.
static func damage_modifier_for(merc: MercenaryData, damage_type: String) -> String:
	if merc == null:
		return "none"
	return _merge_modifier(_passive_modifier(merc, damage_type.to_lower()),
		StateEffects.damage_modifier(merc, damage_type))
