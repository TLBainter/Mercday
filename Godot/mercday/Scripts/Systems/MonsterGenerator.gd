class_name MonsterGenerator

#Builds one Monster from a MonsterDef at a level: weighted core stats, Size, movement, bonuses, resistances,
#actions, circumstances, full pools and the rolled gear equipped, bare hands when no melee weapon is held.
#difficulty is the contract stars the monster faces; 0 reads as 2 stars.


#Trait that grants Blindsight of BLINDSIGHT_PER_LEVEL Paces per level.
const BLINDSIGHT_TRAIT := "Monstrous - Blindsight"
const BLINDSIGHT_PER_LEVEL := 2


static func generate(def: MonsterDef, level: int, difficulty: float = 0.0) -> Monster:
	var m := Monster.new()
	m.kind = def.kind
	m.difficulty = difficulty
	var lvl: int = def.clamp_level(level)
	apply_def(m, def, lvl)
	CreatureGear.roll(m, def, lvl, difficulty)
	CreatureGear.equip(m)
	StatCalculator.refresh(m)
	m.current_hp = int(m.stats.get("maximum_hit_points", 1))
	m.current_ep = int(m.stats.get("maximum_endurance_points", 0))
	m.current_mp = int(m.stats.get("maximum_magic_points", 0))
	m.true_kind = def.kind
	Monster.apply_spawn_states(m, def)
	return m


#Everything a def gives a Monster at a level: name, types, traits, core stats, movement, bonuses, actions,
#passive tokens and the drawn fight weapon. Pools and gear are left to the caller.
static func apply_def(m: Monster, def: MonsterDef, level: int) -> void:
	m.merc_name = def.display_name if def.display_name != "" else def.kind
	m.creature_types.assign(def.creature_types)
	m.description = def.description
	m.trait_names.assign(def.trait_names)
	m.sleep = def.sleep
	m.elemental_series.assign(def.elemental_series)
	m.esoteric_series.assign(def.esoteric_series)
	for circumstance: String in def.circumstances:
		m.circumstance_flags[circumstance] = true
	var lvl: int = def.clamp_level(level)
	_write_core_stats(m, def, MonsterStats.distribute(def.stat_weights, lvl))
	m.luck_roll = def.luck_roll
	m.stats = {"level": float(lvl)}
	m.stats = StatCalculator.calculate_all(m)
	StatCalculator.prime(m)
	_add_movement(m, def)
	for bonus: Dictionary in def.bonuses:
		if String(bonus["store"]) == "flat" and not StatCalculator.CORE_STATS.has(String(bonus["key"])):
			StatCalculator.add_flat(m, String(bonus["key"]), float(bonus["amount"]))
	if def.trait_names.has(BLINDSIGHT_TRAIT):
		StatCalculator.add_flat(m, "blindsight", float(BLINDSIGHT_PER_LEVEL * lvl))
		if not m.passive_effects.has(StateEffects.BLINDSIGHT_TOKEN):
			m.passive_effects.append(StateEffects.BLINDSIGHT_TOKEN)
	StatCalculator.refresh(m)
	m.action_set = def.action_set()
	for token: String in def.passive_tokens():
		if not m.passive_effects.has(token) and StateEffects.immune_token_allowed(token, "Monsters.tsv " + def.kind):
			m.passive_effects.append(token)
	if DataManager.fight_weapon != null:
		m.equipped_weapon = DataManager.fight_weapon
		m.weapon_drawn = true
	m.level_dice_shift = def.level_dice_shift


#Each core stat's target is its points plus any flat bonus on it, its ceiling is the target plus any max bonus,
#and its stat bonus lifts floor(ceiling / 2) to the target, so the Stats.tsv core formula yields the target;
#Size seeds the size stat.
static func _write_core_stats(m: Monster, def: MonsterDef, points: Dictionary) -> void:
	var ceiling_bonus: Dictionary = {}
	var flat_bonus: Dictionary = {}
	for bonus: Dictionary in def.bonuses:
		var key: String = String(bonus["key"])
		if String(bonus["store"]) == "max":
			ceiling_bonus[key] = int(ceiling_bonus.get(key, 0)) + int(bonus["amount"])
		elif String(bonus["store"]) == "flat" and StatCalculator.CORE_STATS.has(key):
			flat_bonus[key] = int(flat_bonus.get(key, 0)) + int(bonus["amount"])
	var maxes: Dictionary = {"size": def.size}
	var lifts: Dictionary = {}
	for core: String in MonsterDef.WEIGHT_KEYS:
		var target: int = maxi(0, int(points.get(core, 0)) + int(flat_bonus.get(core, 0)))
		var ceiling: int = maxi(0, target + int(ceiling_bonus.get("max_" + core, 0)))
		maxes["max_" + core] = ceiling
		lifts[core] = target - floori(ceiling / 2.0)
	m.max_stats = maxes
	m.stat_bonuses = lifts


#Walk is on by default in Stats.tsv and every other movement off; flat bonuses turn them to the def's flags.
static func _add_movement(m: Monster, def: MonsterDef) -> void:
	for key: String in MonsterDef.MOVEMENT_KEYS:
		var want: int = 1 if bool(def.movement.get(key, false)) else 0
		var have: int = int(m.stats.get(key, 0))
		if want != have:
			StatCalculator.add_flat(m, key, float(want - have))
