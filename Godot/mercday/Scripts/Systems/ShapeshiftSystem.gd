class_name ShapeshiftSystem

#Shapeshift between a creature's primary row and its form row, and the disguise a harmless form or the Hidden
#state gives: a merc that does not recognize the creature cannot target it until a notice roll or an aggressive
#action reveals it.

#Rounds a disguise may hold the battle from a stalemate before the creature is revealed to all.
const STALEMATE_HOLD_ROUNDS := 6
#Flawed dice on the notice roll against a creature that began the encounter in its form, and after a shift.
const NOTICE_FLAWS_GENERATED := 2
const NOTICE_FLAWS_SHIFTED := 1

#Fields a form row writes over the creature; pools, states, position, gear and AP stay with the creature.
const FORM_FIELDS: Array[StringName] = [&"kind", &"merc_name", &"creature_types", &"description", &"trait_names",
	&"sleep", &"circumstance_flags", &"luck_roll", &"max_stats", &"stat_bonuses", &"stats", &"stats_baseline",
	&"stat_flat_bonuses", &"passive_effects", &"action_set", &"level_dice_shift", &"elemental_series",
	&"esoteric_series"]


#The sheet row the creature's current form shifts into, or null when it has none.
static func partner_def(m: Monster) -> MonsterDef:
	var def: MonsterDef = MonsterSheet.def_named(m.kind)
	if def == null or def.form_partner == "":
		return null
	return MonsterSheet.def_named(def.form_partner)


static func can_shift(m: Battler) -> bool:
	var monster := m as Monster
	return monster != null and not monster.is_dead and partner_def(monster) != null


#Swaps the creature into its partner row at its own level; the witnesses with line of sight recognize the new form.
static func shift(m: Monster, state: BattleState, lines: Array[String]) -> void:
	var into: MonsterDef = partner_def(m)
	if into == null:
		return
	var old_name: String = m.merc_name
	apply_form(m, into)
	m.shift_round = state.round_number if state != null else 0
	m.recognized_by.clear()
	var witnesses: PackedStringArray = []
	var missing: bool = false
	for opp: Battler in _opponents(m, state):
		if bool(LineOfSight.check(state, opp, m)["visible"]):
			m.recognized_by[opp] = true
			witnesses.append(opp.merc_name)
		else:
			missing = true
	m.disguised = into.form_harmless and missing
	lines.append("SHAPESHIFT: %s becomes %s (seen by %s)" % [old_name, m.merc_name,
		", ".join(witnesses) if not witnesses.is_empty() else "nobody"])


#Writes the form row over the creature at its level; damage taken carries over and a shift never heals.
static func apply_form(m: Monster, into: MonsterDef) -> void:
	if m.true_kind == "":
		m.true_kind = m.kind
	var level: int = int(m.stats.get("level", 1))
	var old_max: Array[int] = _pool_maxima(m)
	var old_now: Array[int] = [m.current_hp, m.current_ep, m.current_mp]
	var template: Monster = MonsterGenerator.generate(into, level, m.difficulty)
	for field: StringName in FORM_FIELDS:
		var value: Variant = template.get(field)
		m.set(field, value.duplicate(true) if value is Dictionary or value is Array else value)
	m.action_set = template.action_set
	m.stats["level"] = float(level)
	StatCalculator.refresh(m)
	var new_max: Array[int] = _pool_maxima(m)
	m.current_hp = maxi(new_max[0] - (old_max[0] - old_now[0]), 1)
	m.current_ep = maxi(new_max[1] - (old_max[1] - old_now[1]), 0)
	m.current_mp = maxi(new_max[2] - (old_max[2] - old_now[2]), 0)


static func _pool_maxima(m: Monster) -> Array[int]:
	return [int(m.stats.get("maximum_hit_points", 1)), int(m.stats.get("maximum_endurance_points", 0)),
		int(m.stats.get("maximum_magic_points", 0))]


#A creature generated in its form: nobody recognizes it, and only a harmless form disguises it. No MP is spent.
static func start_shifted(m: Monster, def: MonsterDef) -> void:
	apply_form(m, def)
	m.shift_round = 0
	m.recognized_by.clear()
	m.disguised = def.form_harmless


#Rolls the primary row's start chance; a hit begins the encounter in the form row.
static func roll_start(m: Monster) -> bool:
	var def: MonsterDef = MonsterSheet.def_named(m.kind)
	if def == null or def.form_kind != "alt" or def.form_start <= 0:
		return false
	var into: MonsterDef = MonsterSheet.def_named(def.form_partner)
	if into == null or Rng.rand_range_i(1, 100) > def.form_start:
		return false
	start_shifted(m, into)
	return true


static func is_disguised(b: Battler) -> bool:
	var m := b as Monster
	return m != null and (m.disguised or ConstStates.has_state(m, ConstStates.HIDDEN))


#True when the viewer knows the target for what it is. Each merc is tested alone; creatures always know each other.
static func recognizes(viewer: Battler, target: Battler) -> bool:
	var m := target as Monster
	if m == null or viewer is Monster or viewer == target:
		return true
	if not is_disguised(m):
		return true
	return m.recognized_by.has(viewer)


#An attack by a disguised creature reveals it before the roll; no target is surprised.
static func on_attack(attacker: Battler, _targets: Array, _state: BattleState, lines: Array[String]) -> void:
	var m := attacker as Monster
	if m != null and is_disguised(m):
		reveal(m, lines)


static func reveal(m: Monster, lines: Array[String]) -> void:
	var was: bool = is_disguised(m)
	m.disguised = false
	if ConstStates.has_state(m, ConstStates.HIDDEN):
		StateCascade.remove_state(m, ConstStates.HIDDEN)
	if was:
		lines.append("REVEAL: %s is %s" % [m.merc_name, _true_name(m)])


static func _true_name(m: Monster) -> String:
	var kind: String = m.true_kind if m.true_kind != "" else m.kind
	var def: MonsterDef = MonsterSheet.def_named(kind)
	if def != null and def.display_name != "":
		return def.display_name
	return kind


#Merc turn start: one contest per disguised creature in sight that the merc does not recognize, the better of Wile
#and Cognition less Flawed dice against the creature's Grace; a win or a tie reveals it to that merc alone.
static func notice_rolls(merc: Battler, state: BattleState, lines: Array[String]) -> void:
	if merc is Monster or state == null:
		return
	for b: Battler in state.get_enemies(merc):
		var m := b as Monster
		if m == null or m.is_dead or recognizes(merc, m):
			continue
		if not bool(LineOfSight.check(state, merc, m)["visible"]):
			continue
		var flaws: int = NOTICE_FLAWS_SHIFTED if m.shift_round > 0 else NOTICE_FLAWS_GENERATED
		var r: Dictionary = CheckSystem.opposed_check(merc, m, notice_def(flaws), grace_def())
		var seen: bool = bool(r["a_wins"]) or bool(r["tie"])
		lines.append("NOTICE: %s %s %s (%d vs %d, flawed %d)" % [merc.merc_name,
			"sees through" if seen else "misses", m.merc_name, int(r["a"]["successes"]), int(r["b"]["successes"]), flaws])
		if seen:
			m.recognized_by[merc] = true
			_settle(m, state)


#The merc's Intuition roll with the Flawed dice.
static func notice_def(flaws: int) -> Dictionary:
	return {"stat_keys": ["wile", "cognition"], "circumstances": [ConstCircumstances.INTUITION_COGNITION,
		"Intuition (Wile)"], "knowledges": [], "tools": [], "formula": RuleRows.resist_formula(), "flaws": flaws}


static func grace_def() -> Dictionary:
	return {"stat_keys": ["dexterity"], "circumstances": [ConstCircumstances.GRACE_DEXTERITY], "knowledges": [],
		"tools": [], "formula": RuleRows.resist_formula()}


#The disguise ends once every standing opponent recognizes the creature.
static func _settle(m: Monster, state: BattleState) -> void:
	for opp: Battler in _opponents(m, state):
		if not m.recognized_by.has(opp):
			return
	m.disguised = false
	if ConstStates.has_state(m, ConstStates.HIDDEN):
		StateCascade.remove_state(m, ConstStates.HIDDEN)


#True while a disguised creature stands inside its hold; a creature past the hold is revealed to all.
static func suspends_stalemate(state: BattleState) -> bool:
	var hold: bool = false
	for team: Variant in state.teams:
		for b: Variant in team:
			var m := b as Monster
			if m == null or m.is_dead or not is_disguised(m):
				continue
			if state.round_number - maxi(0, m.shift_round) < STALEMATE_HOLD_ROUNDS:
				hold = true
				continue
			var lines: Array[String] = []
			reveal(m, lines)
			if EncounterLogger.is_active():
				for line: String in lines:
					EncounterLogger.log_line(line)
	return hold


static func _opponents(m: Battler, state: BattleState) -> Array[Battler]:
	var out: Array[Battler] = []
	if state == null:
		return out
	for b: Battler in state.get_enemies(m):
		if b != null and not b.is_dead:
			out.append(b)
	return out
