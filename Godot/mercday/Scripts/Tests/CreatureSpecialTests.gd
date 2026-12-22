class_name CreatureSpecialTests

#Covers creature special ability rows. Run: godot --headless --path . -- --creature-special-tests

const PRIMARY := "Probe Shifter"
const FORM := "Probe Shifter Form"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-special-tests", "res://Scripts/Tests/CreatureSpecialTests.gd"), "--creature-special-tests")
	_case_state_rows(res)
	_case_success_bonus(res)
	_case_success_bonus_attack(res)
	_case_merc_unchanged(res)
	_case_respite_uses(res)
	_case_monster_pools(res)
	_case_damage_words(res)
	_case_charge_plan(res)
	_case_charge_execute(res)
	_case_rampage(res)
	_case_regeneration(res)
	_case_loop_regen(res)
	_case_loop_charge(res)
	_case_loop_rampage(res)
	_case_flag_rows(res)
	_case_generator_hooks(res)
	_case_pool_warnings(res)
	_case_death_burst_clause(res)
	_case_death_burst_area(res)
	_case_death_burst_timing(res)
	_case_swallow_gates(res)
	_case_swallow_release(res)
	_case_swallow_row(res)
	_case_swallow_arm(res)
	_case_swallow_last_cell(res)
	_case_swallow_finalize(res)
	await _case_swallow_round(res)
	var defs: Array[MonsterDef] = _add_form_defs()
	_case_shapeshift(res)
	_case_disguise(res)
	_case_notice(res)
	_case_stalemate(res)
	_case_shift_row(res)
	_case_recognition(res)
	_case_zone_release(res)
	_case_start_form(res)
	_case_loop_recognition(res)
	await _case_loop_notice(res)
	await _case_loop_stalemate(res)
	_case_no_target_withdrawal(res)
	_case_dying_withdrawal(res)
	_case_merc_no_target_draw(res)
	await _case_loop_no_target_withdrawal(res)
	for def: MonsterDef in defs:
		MonsterSheet._defs.erase(def)
	CheckSystem.forced_rolls.clear()
	return TestFixtures.summarize(res, "CREATURE_SPECIAL")


static func _creature(creature_name: String, pace: int = 8) -> Monster:
	var m: Monster = TestFixtures.monster(creature_name, 5)
	m.stats["pace"] = float(pace)
	return m


static func _field(creature: Monster, merc: MercenaryData, merc_pos: Vector2i = Vector2i(12, 5)) -> BattleState:
	var team_b: Array[Monster] = [creature]
	var state: BattleState = BattleState.create([merc] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, creature, Vector2i(2, 5))
	TestFixtures.place(state, merc, merc_pos)
	return state


#An effect row costing 1 AP with the Target cell given.
static func _row(row_name: String, target_cell: String) -> EffectAction:
	var row := EffectAction.new()
	row.action_name = row_name
	row.ap_cost = 1
	row.target_spec = ActionTokens.parse_target(target_cell)
	return row


static func _ready(b: Battler) -> void:
	b.current_ap = 5
	b.excess_ap = 0


static func _run_row(b: Battler, row: EffectAction, state: BattleState) -> Array[String]:
	return EffectExecutor.run(b, row.to_decision_dict(b, {"state": state}), state, 0, {})


static func _hold(b: Battler, state_name: String, severity: int = 1) -> void:
	StateCascade.apply_state(b, state_name, null, "", "engine:test")
	StateInfliction.set_severity(b, state_name, severity)


static func _case_state_rows(res: Dictionary) -> void:
	var missing: Array[String] = []
	for s: String in [ConstStates.CHARGING, ConstStates.RAMPAGING, ConstStates.ROOTED, ConstStates.REGENERATING,
			ConstStates.REGENERATING_GREATER]:
		if not ConstStates.DATA.has(s):
			missing.append(s)
	TestFixtures.check(res, "the five creature state rows load", missing.is_empty(), str(missing))
	TestFixtures.check(res, "Charging carries no dice token", (ConstStates.DATA[ConstStates.CHARGING]["effects"] as Array).is_empty(),
		str(ConstStates.DATA[ConstStates.CHARGING]["effects"]))
	TestFixtures.check(res, "Rampaging carries the success and pace tokens",
		TestFixtures.same_text(ConstStates.DATA[ConstStates.RAMPAGING]["effects"], ["attack:all:success:+1", "move:pace:+1"]),
		str(ConstStates.DATA[ConstStates.RAMPAGING]["effects"]))
	TestFixtures.check(res, "Regenerating ends on Fire or Acid",
		TestFixtures.same_text(ConstStates.removal_methods(ConstStates.REGENERATING), ["effect:tag:fire", "effect:tag:acid"]),
		str(ConstStates.removal_methods(ConstStates.REGENERATING)))
	var burning: Dictionary = ConstStates.inflict_default(ConstStates.BURNING)
	TestFixtures.check(res, "Burning resists like Poisoned",
		String(burning.get("inflict", "")) == "Resist:Vigor:2" and String(burning.get("duration", "")) == "1 Minute"
		and String(burning.get("remove", "")) == "Resist:Vigor:2:End Turn", str(burning))


static func _case_success_bonus(res: Dictionary) -> void:
	var m: Monster = _creature("Brute")
	TestFixtures.check(res, "no state gives no success bonus", AttackSystem.success_bonus(m, "melee") == 0,
		str(AttackSystem.success_bonus(m, "melee")))
	_hold(m, ConstStates.RAMPAGING)
	TestFixtures.check(res, "Rampaging adds one success to a melee attack", AttackSystem.success_bonus(m, "melee") == 1,
		str(AttackSystem.success_bonus(m, "melee")))
	TestFixtures.check(res, "Rampaging adds one success to a ranged attack", AttackSystem.success_bonus(m, "ranged") == 1,
		str(AttackSystem.success_bonus(m, "ranged")))
	StateInfliction.set_severity(m, ConstStates.RAMPAGING, 2)
	TestFixtures.check(res, "severity 2 gives two successes", AttackSystem.success_bonus(m, "melee") == 2,
		str(AttackSystem.success_bonus(m, "melee")))
	TestFixtures.check(res, "no charge leaves no dice", AttackSystem.charge_dice(m) == 0, str(AttackSystem.charge_dice(m)))
	_hold(m, ConstStates.CHARGING, 3)
	TestFixtures.check(res, "a 3 Pace charge leaves 3 dice", AttackSystem.charge_dice(m) == 3, str(AttackSystem.charge_dice(m)))


#Every die fails, so the bonus alone turns the attack into a one success hit.
static func _case_success_bonus_attack(res: Dictionary) -> void:
	var dice_on: bool = MonsterDice.enabled
	MonsterDice.enabled = false
	var m: Monster = _creature("Brute")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(3, 5))
	_hold(m, ConstStates.RAMPAGING)
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 200)
	var r: Dictionary = AttackSystem.natural_attack(m, 0, merc, state, "melee")
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a failed roll with the bonus lands one success", int(r["core_successes"]) == 1, str(r))
	TestFixtures.check(res, "the bonus leaves the critical flag alone", not bool(r["critical"]), str(r))
	MonsterDice.enabled = dice_on


static func _case_merc_unchanged(res: Dictionary) -> void:
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var b: Dictionary = AttackSystem.attack_bonus(merc, null, "melee")
	TestFixtures.check(res, "a merc gains no success, no charge dice and no reveal",
		int(b["success"]) == 0 and int(b["charge_dice"]) == 0 and not bool(b["revealed"]), str(b))
	TestFixtures.check(res, "a merc word packet list is empty", merc.damage_word_packets("elemental", {"type": "Strike"}).is_empty(), "")


static func _case_respite_uses(res: Dictionary) -> void:
	var fresh: Monster = _creature("Fresh")
	TestFixtures.check(res, "a fresh creature has used nothing", fresh.respite_uses.is_empty(), str(fresh.respite_uses))
	TestFixtures.check(res, "respite uses are saved", not Battler.SAVE_SKIP.has(&"respite_uses"), str(Battler.SAVE_SKIP))
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	merc.respite_uses["Rampage"] = true
	var lines: Array[String] = []
	RestSystem._respite_recover(merc, lines)
	TestFixtures.check(res, "a completed Respite clears the once marks", merc.respite_uses.is_empty(), str(merc.respite_uses))


static func _pool_def(weights: Dictionary) -> MonsterDef:
	var def := MonsterDef.new()
	def.kind = "Pool Probe"
	for key: String in weights:
		def.stat_weights[key] = weights[key]
	return def


static func _case_monster_pools(res: Dictionary) -> void:
	var def: MonsterDef = _pool_def({"vigor": 1})
	var base: Vector2i = Monster.pool_ceiling(def, 1)
	TestFixtures.check(res, "a level 1 creature has positive pools", base.x > 0 and base.y > 0, str(base))
	def.bonuses.append({"store": "flat", "key": "maximum_magic_points", "amount": 1})
	def.bonuses.append({"store": "flat", "key": "maximum_endurance_points", "amount": 2})
	var raised: Vector2i = Monster.pool_ceiling(def, 1)
	TestFixtures.check(res, "pool bonuses raise both maxima", raised == base + Vector2i(2, 1), "%s -> %s" % [base, raised])
	var row := ActionData.new()
	row.action_name = "Two MP Probe"
	row.mp_cost = 2
	var rows: Array[ActionData] = [row]
	TestFixtures.check(res, "a 2 MP row is flagged at MP 1", Monster.over_pool(rows, 5, 1) == ["Two MP Probe"],
		str(Monster.over_pool(rows, 5, 1)))
	TestFixtures.check(res, "a 2 MP row passes at MP 2", Monster.over_pool(rows, 5, 2).is_empty(), str(Monster.over_pool(rows, 5, 2)))
	var poor: MonsterDef = _pool_def({"vigor": 1})
	poor.action_keys.assign(["Break Fall"])
	var held: Array[String] = []
	for a: ActionData in poor.action_set().actions:
		held.append(a.action_name)
	TestFixtures.check(res, "a def with EP holds its EP row and flags none",
		held.has("break_fall") and not Monster.unaffordable(poor, 1).has("break_fall"), "%s %s" % [held, Monster.unaffordable(poor, 1)])
	poor.bonuses.append({"store": "flat", "key": "max_ep", "amount": -Monster.pool_ceiling(poor, 1).x})
	TestFixtures.check(res, "a def with no EP flags its EP row", Monster.unaffordable(poor, 1).has("break_fall"),
		str(Monster.unaffordable(poor, 1)))


static func _case_damage_words(res: Dictionary) -> void:
	var m: Monster = _creature("Drake")
	m.elemental_series.assign(["Fire", "Frost"])
	var packets: Array[Dictionary] = m.damage_word_packets("elemental", {"expr": "3", "terms": [], "type": "elemental"})
	var types: Array[String] = []
	for p: Dictionary in packets:
		types.append(String(p["type"]))
	TestFixtures.check(res, "elemental expands to one packet per series entry", types == ["Fire", "Frost"], str(packets))
	TestFixtures.check(res, "an empty esoteric series gives no packets", m.damage_word_packets("esoteric", {}).is_empty(), "")


static func _case_charge_plan(res: Dictionary) -> void:
	var expect: Dictionary = {1: 1, 4: 2, 5: 2, 12: 6, 41: 20}
	var got: Dictionary = {}
	for pace: int in expect:
		got[pace] = ChargeMover.max_paces(_creature("Runner", pace))
	TestFixtures.check(res, "charge length is half the Pace, at least 1", got == expect, str(got))
	var hobbled: Monster = _creature("Runner", 8)
	_hold(hobbled, ConstStates.HOBBLED)
	TestFixtures.check(res, "a hobbled mover charges half its reduced Pace", ChargeMover.max_paces(hobbled) == 3,
		str(ChargeMover.max_paces(hobbled)))
	var m: Monster = _creature("Runner", 8)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc)
	var p: Dictionary = ChargeMover.plan(m, merc, state)
	TestFixtures.check(res, "an open line runs the full 4 Paces", int(p["paces"]) == 4 and String(p["stop"]) == "pace", str(p))
	TestFixtures.place(state, merc, Vector2i(4, 5))
	p = ChargeMover.plan(m, merc, state)
	TestFixtures.check(res, "the line stops before the target", int(p["paces"]) == 1 and String(p["stop"]) == "target", str(p))
	var blocker: MercenaryData = TestFixtures.fixed_merc("Wall", {}, true)
	state.teams[0].append(blocker)
	TestFixtures.place(state, merc, Vector2i(12, 5))
	TestFixtures.place(state, blocker, Vector2i(5, 5))
	p = ChargeMover.plan(m, merc, state)
	TestFixtures.check(res, "the line stops before an occupied cell", int(p["paces"]) == 2 and String(p["stop"]) == "occupied", str(p))


static func _case_charge_execute(res: Dictionary) -> void:
	var m: Monster = _creature("Runner", 8)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc)
	var lines: Array[String] = []
	var moved: int = ChargeMover.execute(m, merc, state, lines)
	TestFixtures.check(res, "the charge moves 4 Paces", moved == 4 and state.get_position(m) == Vector2i(6, 5),
		"%d %s" % [moved, state.get_position(m)])
	TestFixtures.check(res, "Charging severity equals the Paces", AttackSystem.charge_dice(m) == 4, str(AttackSystem.charge_dice(m)))
	TestFixtures.check(res, "the charge logs its line", TestFixtures.count_hits(lines, "CHARGE: Runner 4 paces toward Mark") == 1,
		str(lines))
	TestFixtures.check(res, "the next attack pool gains one die per Pace",
		int(AttackSystem.attack_bonus(m, merc, "melee")["charge_dice"]) == 4, str(AttackSystem.attack_bonus(m, merc, "melee")))
	TestFixtures.place(state, merc, Vector2i(9, 5))
	moved = ChargeMover.execute(m, merc, state, lines)
	TestFixtures.check(res, "a second charge replaces the severity", moved == 2 and AttackSystem.charge_dice(m) == 2,
		"%d %d" % [moved, AttackSystem.charge_dice(m)])
	var charge_row := ActionData.new()
	charge_row.charge = true
	ChargeMover.after_action(m, charge_row)
	TestFixtures.check(res, "the charge itself keeps Charging", ConstStates.has_state(m, ConstStates.CHARGING), "")
	ChargeMover.after_action(m, ActionData.new())
	TestFixtures.check(res, "the next action ends Charging", not ConstStates.has_state(m, ConstStates.CHARGING), "")
	_hold(m, ConstStates.ROOTED)
	lines.clear()
	TestFixtures.check(res, "a creature that cannot move charges 0 Paces and gains no state",
		ChargeMover.execute(m, merc, state, lines) == 0 and not ConstStates.has_state(m, ConstStates.CHARGING), str(lines))


static func _case_rampage(res: Dictionary) -> void:
	var m: Monster = _creature("Brute", 4)
	var before: int = PaceBudget.pace_per_move(m)
	_hold(m, ConstStates.RAMPAGING)
	TestFixtures.check(res, "Rampaging adds one Pace", PaceBudget.pace_per_move(m) == before + 1,
		"%d -> %d" % [before, PaceBudget.pace_per_move(m)])
	TestFixtures.check(res, "Rampaging leaves the Great Axe keys alone",
		not m.active_states.has("rampage_bonus") and not m.active_states.has("rampage_until_round"), str(m.active_states.keys()))
	TestFixtures.check(res, "Rampaging holds the success and Pace effects together",
		AttackSystem.success_bonus(m, "melee") == 1 and PaceBudget.pace_per_move(m) == before + 1, "")
	_hold(m, ConstStates.HOBBLED)
	TestFixtures.check(res, "Hobbled plus Rampaging nets one Pace less", PaceBudget.pace_per_move(m) == before - 1,
		"%d -> %d" % [before, PaceBudget.pace_per_move(m)])
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	TestFixtures.check(res, "a merc without the state gains no Pace and no success",
		AttackSystem.success_bonus(merc, "melee") == 0 and not ConstStates.has_state(merc, ConstStates.RAMPAGING), "")


static func _case_regeneration(res: Dictionary) -> void:
	var m: Monster = _creature("Troll")
	var top: int = int(m.stats.get("maximum_hit_points", m.current_hp))
	m.current_hp = top - 5
	_hold(m, ConstStates.REGENERATING)
	var lines: Array[String] = []
	TestFixtures.check(res, "Regenerating returns 2 HP", ConstStates.apply_regen(m, lines) == 2 and m.current_hp == top - 3,
		"%d of %d" % [m.current_hp, top])
	TestFixtures.check(res, "regeneration logs its line", TestFixtures.count_hits(lines, "REGEN:") == 1, str(lines))
	CombatApplicator.remove_on_damage(m, "Strike", null)
	TestFixtures.check(res, "a Strike hit leaves Regenerating", ConstStates.has_state(m, ConstStates.REGENERATING), "")
	CombatApplicator.remove_on_damage(m, "Fire", null)
	TestFixtures.check(res, "a Fire hit ends Regenerating", not ConstStates.has_state(m, ConstStates.REGENERATING), "")
	_hold(m, ConstStates.REGENERATING_GREATER)
	TestFixtures.check(res, "Regenerating Greater stops at the maximum", ConstStates.apply_regen(m, lines) == 3 and m.current_hp == top,
		"%d of %d" % [m.current_hp, top])
	CombatApplicator.remove_on_damage(m, "Acid", null)
	TestFixtures.check(res, "an Acid hit ends Regenerating Greater", not ConstStates.has_state(m, ConstStates.REGENERATING_GREATER), "")
	var burner: Monster = _creature("Troll")
	var state: BattleState = _field(burner, TestFixtures.fixed_merc("Mark", {}, true))
	_hold(burner, ConstStates.REGENERATING)
	_hold(burner, ConstStates.BURNING)
	BattleStateUpdater.apply_dot_effects(burner, state)
	TestFixtures.check(res, "a Burning tick does not stop regeneration", ConstStates.has_state(burner, ConstStates.REGENERATING), "")
	burner.is_dead = true
	TestFixtures.check(res, "a dead holder regains nothing", ConstStates.apply_regen(burner, lines) == 0, "")


static func _add_form_defs() -> Array[MonsterDef]:
	MonsterSheet.defs()
	var primary := MonsterDef.new()
	primary.kind = PRIMARY
	primary.stat_weights = {"cognition": 1, "dexterity": 2, "vigor": 3, "wile": 1}
	primary.form_kind = "alt"
	primary.form_partner = FORM
	primary.form_start = 100
	var form := MonsterDef.new()
	form.kind = FORM
	form.display_name = "Wanderer"
	form.stat_weights = {"cognition": 3, "dexterity": 1, "vigor": 1, "wile": 2}
	form.form_kind = "of"
	form.form_partner = PRIMARY
	form.form_harmless = true
	var out: Array[MonsterDef] = [primary, form]
	MonsterSheet._defs.append_array(out)
	return out


static func _shifter() -> Monster:
	var m: Monster = MonsterGenerator.generate(MonsterSheet.def_named(PRIMARY), 4)
	m.kind = PRIMARY
	m.true_kind = PRIMARY
	return m


static func _case_shapeshift(res: Dictionary) -> void:
	TestFixtures.check(res, "a creature without a form cannot shift", not ShapeshiftSystem.can_shift(_creature("Plain")), "")
	var m: Monster = _shifter()
	TestFixtures.check(res, "a creature with a form can shift", ShapeshiftSystem.can_shift(m), m.kind)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(4, 5))
	m.current_hp -= 2
	_hold(m, ConstStates.HOBBLED)
	var lines: Array[String] = []
	ShapeshiftSystem.shift(m, state, lines)
	var form_max: int = int(m.stats.get("maximum_hit_points", 1))
	TestFixtures.check(res, "the shift takes the form row", m.kind == FORM and m.true_kind == PRIMARY,
		"%s %s %s" % [m.kind, m.true_kind, m.merc_name])
	TestFixtures.check(res, "damage carries over the shift", m.current_hp == maxi(1, form_max - 2), "%d of %d" % [m.current_hp, form_max])
	TestFixtures.check(res, "states stay through the shift", ConstStates.has_state(m, ConstStates.HOBBLED), "")
	TestFixtures.check(res, "a witness recognizes the new form", m.recognized_by.has(merc) and not m.disguised, str(m.recognized_by))
	TestFixtures.check(res, "the shift logs its witnesses", TestFixtures.count_hits(lines, "seen by Mark") == 1, str(lines))
	var form_cognition: float = float(m.stats.get("cognition", 0.0))
	ShapeshiftSystem.shift(m, state, lines)
	TestFixtures.check(res, "a second shift returns to the primary row", m.kind == PRIMARY and m.true_kind == PRIMARY, m.kind)
	TestFixtures.check(res, "each form carries its own stats", form_cognition > float(m.stats.get("cognition", 0.0)),
		"%s vs %s" % [form_cognition, m.stats.get("cognition", 0.0)])
	m.current_hp = 1
	ShapeshiftSystem.shift(m, state, lines)
	TestFixtures.check(res, "a shift never drops HP below 1", m.current_hp == 1 and not m.is_dead, str(m.current_hp))
	var primary: MonsterDef = MonsterSheet.def_named(PRIMARY)
	var starter: Monster = _shifter()
	TestFixtures.check(res, "a full start chance begins in the form", ShapeshiftSystem.roll_start(starter)
		and starter.kind == FORM and starter.shift_round == 0 and starter.disguised, starter.kind)
	var keep: int = primary.form_start
	primary.form_start = 0
	var stayer: Monster = _shifter()
	TestFixtures.check(res, "no start chance keeps the primary form", not ShapeshiftSystem.roll_start(stayer)
		and stayer.kind == PRIMARY and not stayer.disguised, stayer.kind)
	primary.form_start = keep


static func _case_disguise(res: Dictionary) -> void:
	var m: Monster = _shifter()
	ShapeshiftSystem.start_shifted(m, MonsterSheet.def_named(FORM))
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(4, 5))
	TestFixtures.check(res, "a creature generated in a harmless form is disguised", m.disguised and m.shift_round == 0
		and m.recognized_by.is_empty(), "")
	TestFixtures.check(res, "a merc does not recognize it", not ShapeshiftSystem.recognizes(merc, m), "")
	TestFixtures.check(res, "another creature always does", ShapeshiftSystem.recognizes(_creature("Kin"), m), "")
	var plain: Monster = _shifter()
	ShapeshiftSystem.start_shifted(plain, MonsterSheet.def_named(PRIMARY))
	TestFixtures.check(res, "a form that is not harmless gives no disguise", not plain.disguised, "")
	TestFixtures.check(res, "an attack reveals the creature", AttackSystem.reveal_on_attack(m, merc) and not m.disguised
		and ShapeshiftSystem.recognizes(merc, m), "")
	TestFixtures.check(res, "a second attack reveals nothing new", not AttackSystem.reveal_on_attack(m, merc), "")
	TestFixtures.check(res, "no target is surprised", not ConstStates.has_state(merc, ConstStates.SURPRISED), "")
	var lines: Array[String] = []
	var runner: Monster = _shifter()
	ShapeshiftSystem.start_shifted(runner, MonsterSheet.def_named(FORM))
	ChargeMover.execute(runner, merc, state, lines)
	TestFixtures.check(res, "a charge reveals at declaration", not runner.disguised and TestFixtures.count_hits(lines, "REVEAL:") == 1,
		str(lines))
	var hider: Monster = _creature("Lurker")
	_hold(hider, ConstStates.HIDDEN)
	TestFixtures.check(res, "the Hidden state disguises a creature", not ShapeshiftSystem.recognizes(merc, hider), "")
	ShapeshiftSystem.on_attack(hider, [merc], state, lines)
	TestFixtures.check(res, "an attack ends Hidden for all", not ConstStates.has_state(hider, ConstStates.HIDDEN)
		and ShapeshiftSystem.recognizes(merc, hider), "")
	var camo_def := MonsterDef.new()
	camo_def.spawn_states.assign([ConstStates.HIDDEN])
	var camo: Monster = _creature("Lurker")
	Monster.apply_spawn_states(camo, camo_def)
	TestFixtures.check(res, "a camouflaged creature starts hidden from every merc", ConstStates.has_state(camo, ConstStates.HIDDEN)
		and not ShapeshiftSystem.recognizes(merc, camo), "")
	ShapeshiftSystem.reveal(camo, lines)
	TestFixtures.check(res, "a reveal ends camouflage for all", not ConstStates.has_state(camo, ConstStates.HIDDEN)
		and ShapeshiftSystem.recognizes(merc, camo), "")
	var saved: Monster = _shifter()
	ShapeshiftSystem.start_shifted(saved, MonsterSheet.def_named(FORM))
	saved._after_restore()
	TestFixtures.check(res, "a restored creature counts as recognized by all", ShapeshiftSystem.recognizes(merc, saved), "")


#Every die fails on both sides, so the contest ties and the tie reveals.
static func _case_notice(res: Dictionary) -> void:
	var m: Monster = _shifter()
	ShapeshiftSystem.start_shifted(m, MonsterSheet.def_named(FORM))
	var a: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var b: MercenaryData = TestFixtures.fixed_merc("Nell", {}, true)
	var team_b: Array[Monster] = [m]
	var state: BattleState = BattleState.create([a, b] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, m, Vector2i(2, 5))
	TestFixtures.place(state, a, Vector2i(4, 5))
	TestFixtures.place(state, b, Vector2i(4, 8))
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 400)
	var lines: Array[String] = []
	ShapeshiftSystem.notice_rolls(a, state, lines)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a tie on the notice roll reveals", ShapeshiftSystem.recognizes(a, m), str(lines))
	TestFixtures.check(res, "the reveal reaches that merc alone", not ShapeshiftSystem.recognizes(b, m) and m.disguised, "")
	TestFixtures.check(res, "a generated disguise rolls with 2 Flawed dice", TestFixtures.count_hits(lines, "flawed 2") == 1, str(lines))
	lines.clear()
	ShapeshiftSystem.notice_rolls(a, state, lines)
	TestFixtures.check(res, "a merc that recognizes rolls no more", lines.is_empty(), str(lines))
	m.shift_round = 2
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 400)
	ShapeshiftSystem.notice_rolls(b, state, lines)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a mid-fight shift rolls with 1 Flawed die", TestFixtures.count_hits(lines, "flawed 1") == 1, str(lines))
	TestFixtures.check(res, "the last opponent to notice ends the disguise", ShapeshiftSystem.recognizes(b, m) and not m.disguised, "")
	TestFixtures.check(res, "the notice uses the better of Wile and Cognition against Grace",
		ShapeshiftSystem.notice_def(1)["stat_keys"] == ["wile", "cognition"]
		and ShapeshiftSystem.grace_def()["stat_keys"] == ["dexterity"], "")


static func _case_stalemate(res: Dictionary) -> void:
	var m: Monster = _shifter()
	ShapeshiftSystem.start_shifted(m, MonsterSheet.def_named(FORM))
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc)
	state.round_number = 3
	TestFixtures.check(res, "a disguise holds the stalemate inside the hold", ShapeshiftSystem.suspends_stalemate(state), "")
	state.round_number = ShapeshiftSystem.STALEMATE_HOLD_ROUNDS
	TestFixtures.check(res, "the hold ends and reveals the creature", not ShapeshiftSystem.suspends_stalemate(state)
		and not m.disguised, "")


static func _case_flag_rows(res: Dictionary) -> void:
	var m: Monster = _creature("Runner", 8)
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc)
	_ready(m)
	var ctx: Dictionary = {"state": state}
	var once: EffectAction = _row("Once Probe", "self")
	once.once_per_respite = true
	TestFixtures.check(res, "a once per Respite row is ready before use", once.can_execute(m, ctx), "")
	_run_row(m, once, state)
	TestFixtures.check(res, "a used once per Respite row is marked", m.respite_uses.has("Once Probe"), str(m.respite_uses))
	TestFixtures.check(res, "a marked once per Respite row cannot run again", not once.can_execute(m, ctx), "")
	_run_row(m, _row("Plain Probe", "self"), state)
	TestFixtures.check(res, "a row without the flag leaves no mark", m.respite_uses.size() == 1, str(m.respite_uses))
	var shift: EffectAction = _row("Shift Probe", "self")
	shift.shapeshift = true
	TestFixtures.check(res, "a creature without a form cannot use a shapeshift row", not shift.can_execute(m, ctx), "")
	var charge: EffectAction = _row("Charge Probe", "enemy:1|seen")
	charge.charge = true
	TestFixtures.check(res, "a charge row with an open line can run", charge.can_execute(m, ctx), "")
	var lines: Array[String] = _run_row(m, charge, state)
	TestFixtures.check(res, "a charge row moves the creature its charge length", state.get_position(m) == Vector2i(6, 5)
		and AttackSystem.charge_dice(m) == 4, "%s %d" % [state.get_position(m), AttackSystem.charge_dice(m)])
	TestFixtures.check(res, "a charge row logs the charge", TestFixtures.count_hits(lines, "CHARGE: Runner 4 paces toward Mark") == 1,
		str(lines))
	TestFixtures.place(state, merc, Vector2i(7, 5))
	TestFixtures.check(res, "a charge row with no room to move cannot run", not charge.can_execute(m, ctx), "")


static func _case_generator_hooks(res: Dictionary) -> void:
	var def := MonsterDef.new()
	def.kind = "Probe Bloom"
	def.spawn_states.assign([ConstStates.ROOTED])
	def.elemental_series.assign(["Fire", "Frost"])
	var g: Monster = MonsterGenerator.generate(def, 3)
	TestFixtures.check(res, "a generated creature records its true kind", g.true_kind == "Probe Bloom", g.true_kind)
	TestFixtures.check(res, "a generated creature holds its spawn states", ConstStates.has_state(g, ConstStates.ROOTED), _states(g))
	var row: EffectAction = _row("Crush", "enemy:1")
	row.damage_packets = [{"expr": "3", "terms": [], "type": "Elemental"}]
	var types: Array[String] = []
	for p: Dictionary in EffectExecutor.packets_for(g, row):
		types.append(String(p["type"]))
	TestFixtures.check(res, "a generated creature breathes its own series", types == ["Fire", "Frost"], str(types))
	var plain: Monster = MonsterGenerator.generate(MonsterDef.new(), 3)
	TestFixtures.check(res, "a def without spawn states generates a free creature", plain.active_states.is_empty(), _states(plain))


static func _states(b: Battler) -> String:
	return str(b.active_states.keys())


static func _case_pool_warnings(res: Dictionary) -> void:
	var poor: MonsterDef = _pool_def({"vigor": 1})
	poor.action_keys.assign(["Break Fall"])
	poor.level_min = 1
	poor.level_max = 1
	TestFixtures.check(res, "an affordable def gives no pool warning", DataValidator.monster_pool_warnings([poor]).is_empty(),
		str(DataValidator.monster_pool_warnings([poor])))
	poor.bonuses.append({"store": "flat", "key": "max_ep", "amount": -Monster.pool_ceiling(poor, 1).x})
	var warned: Array[String] = DataValidator.monster_pool_warnings([poor])
	var fall_lines: int = 0
	var advantage_lines: int = 0
	for line: String in warned:
		if not line.contains("level 1"):
			continue
		if line.contains("break_fall"):
			fall_lines += 1
		elif line.contains("Advantage Attack"):
			advantage_lines += 1
	TestFixtures.check(res, "each unpayable row gives one warning per level band", warned.size() == 2
		and fall_lines == 1 and advantage_lines == 1, str(warned))


static func _case_shift_row(res: Dictionary) -> void:
	var m: Monster = _shifter()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(4, 5))
	_ready(m)
	var shift: EffectAction = _row("Shift Probe", "self")
	shift.shapeshift = true
	TestFixtures.check(res, "a creature with a form can use a shapeshift row", shift.can_execute(m, {"state": state}), "")
	var lines: Array[String] = _run_row(m, shift, state)
	TestFixtures.check(res, "a shapeshift row swaps the form", m.kind == FORM and TestFixtures.count_hits(lines, "SHAPESHIFT:") == 1,
		"%s %s" % [m.kind, lines])


static func _disguised() -> Monster:
	var m: Monster = _shifter()
	ShapeshiftSystem.start_shifted(m, MonsterSheet.def_named(FORM))
	return m


static func _case_recognition(res: Dictionary) -> void:
	var m: Monster = _disguised()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(4, 5))
	var spec: Dictionary = ActionTokens.parse_target("enemy:1")
	TestFixtures.check(res, "a merc cannot target a disguised creature it does not recognize",
		not TargetSpec.can_target(merc, m, spec, state), "")
	TestFixtures.check(res, "the disguised creature can target the merc", TargetSpec.can_target(m, merc, spec, state), "")
	m.recognized_by[merc] = true
	TestFixtures.check(res, "a merc that recognizes the creature can target it", TargetSpec.can_target(merc, m, spec, state), "")
	var idle: Monster = _disguised()
	TestFixtures.check(res, "a reaction that did not run keeps the disguise",
		ReactionHooks.revealed(idle, [] as Array[String]).is_empty() and idle.disguised, "")
	var out: Array[String] = ReactionHooks.revealed(idle, ["  strike"] as Array[String])
	TestFixtures.check(res, "a reaction from a disguised creature reveals it first",
		out.size() == 2 and out[0].begins_with("REVEAL:") and not idle.disguised, str(out))
	var biter: Monster = _disguised()
	var state_b: BattleState = _field(biter, merc, Vector2i(3, 5))
	var bite: EffectAction = _row("Bite Probe", "enemy:1")
	bite.roll_spec = {"mode": "natural", "kind": "melee"}
	var hits: Array[Battler] = [merc]
	TestFixtures.check(res, "a natural row on an opponent counts as an attack", EffectExecutor.attacks(biter, bite, hits, state_b), "")
	TestFixtures.check(res, "a self row does not count as an attack",
		not EffectExecutor.attacks(biter, _row("Self Probe", "self"), [biter] as Array[Battler], state_b), "")
	var lines: Array[String] = EffectExecutor.resolve(biter, bite, hits, state_b, 0, {})
	TestFixtures.check(res, "an attack row reveals the disguised user", not biter.disguised
		and TestFixtures.count_hits(lines, "REVEAL:") == 1, str(lines))


static func _case_zone_release(res: Dictionary) -> void:
	var m: Monster = _disguised()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(12, 5))
	var cloud: EffectAction = _row("Cloud Probe", "self")
	cloud.zones = ActionTokens.parse_inflict("zone:noxious:5:turn_start")["zones"]
	var lines: Array[String] = EffectExecutor.resolve(m, cloud, [m] as Array[Battler], state, 0, {})
	TestFixtures.check(res, "a zone row releases its cloud", state.zones.size() == 1
		and String((state.zones[0] as Dictionary)["kind"]) == BattleZones.NOXIOUS, str(state.zones.size()))
	TestFixtures.check(res, "a Noxious cloud reveals the disguised user", not m.disguised
		and TestFixtures.count_hits(lines, "REVEAL:") == 1, str(lines))
	var dark_user: Monster = _disguised()
	var dark_state: BattleState = _field(dark_user, merc, Vector2i(12, 5))
	var dark: EffectAction = _row("Dark Probe", "self")
	dark.zones = ActionTokens.parse_inflict("zone:dark:5:minutes:1")["zones"]
	EffectExecutor.resolve(dark_user, dark, [dark_user] as Array[Battler], dark_state, 0, {})
	TestFixtures.check(res, "a Dark cloud keeps the disguise", dark_state.zones.size() == 1 and dark_user.disguised,
		str(dark_state.zones.size()))
	var bare_state: BattleState = _field(_creature("Plain"), merc, Vector2i(12, 5))
	EffectExecutor.resolve(bare_state.teams[1][0], _row("Plain Probe", "self"), [bare_state.teams[1][0]] as Array[Battler],
		bare_state, 0, {})
	TestFixtures.check(res, "a row without zones releases none", bare_state.zones.is_empty(), str(bare_state.zones.size()))


static func _case_start_form(res: Dictionary) -> void:
	var req := OpponentRequest.new()
	req.count = 1
	req.fixed_level = 4
	var made: Array[Monster] = OpponentGenerator.generate_monsters(req, MonsterSheet.def_named(PRIMARY))
	TestFixtures.check(res, "a generated shifter rolls its start form", made.size() == 1 and made[0].kind == FORM
		and made[0].true_kind == PRIMARY, str(made.map(func(x: Monster) -> String: return x.kind)))


static func _case_loop_regen(res: Dictionary) -> void:
	var troll: Monster = _creature("Troll")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(troll, merc)
	var top: int = int(troll.stats.get("maximum_hit_points", troll.current_hp))
	troll.current_hp = top - 5
	_hold(troll, ConstStates.REGENERATING)
	var lines: Array[String] = []
	AutoBattle.process_start_of_turn_states(troll, state, lines)
	TestFixtures.check(res, "the turn start heals a regenerating creature", troll.current_hp == top - 3
		and TestFixtures.count_hits(lines, "REGEN:") == 1, "%d of %d %s" % [troll.current_hp, top, str(lines)])
	var hp: int = merc.current_hp
	lines.clear()
	AutoBattle.process_start_of_turn_states(merc, state, lines)
	TestFixtures.check(res, "the turn start heals nobody without the state", merc.current_hp == hp
		and TestFixtures.count_hits(lines, "REGEN:") == 0, str(lines))


static func _case_loop_charge(res: Dictionary) -> void:
	var bull: Monster = _creature("Bull")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(bull, merc)
	var row: EffectAction = _row("Charge Probe", "enemy:1|seen")
	row.charge = true
	_hold(bull, ConstStates.CHARGING)
	var turn: Dictionary = {"current_target": null}
	AutoBattle._after_slot(bull, {"type": "effect", "effect": row, "target": merc}, turn)
	TestFixtures.check(res, "a charge keeps its target and Charging for the next slot",
		turn["current_target"] == merc and ConstStates.has_state(bull, ConstStates.CHARGING), "")
	AutoBattle._after_slot(bull, {"type": "move", "action_name": "Move Close"}, turn)
	TestFixtures.check(res, "the next other action ends Charging", not ConstStates.has_state(bull, ConstStates.CHARGING), "")
	_hold(bull, ConstStates.CHARGING)
	AutoBattle._end_turn(bull, state, [] as Array[String], false)
	TestFixtures.check(res, "the turn end ends Charging", not ConstStates.has_state(bull, ConstStates.CHARGING), "")


static func _case_loop_rampage(res: Dictionary) -> void:
	var brute: Monster = _creature("Ogre")
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(brute, merc)
	_hold(brute, ConstStates.RAMPAGING)
	AutoBattle._clear_rampaging(state)
	TestFixtures.check(res, "the encounter end clears Rampaging", not ConstStates.has_state(brute, ConstStates.RAMPAGING), "")


static func _case_loop_recognition(res: Dictionary) -> void:
	var m: Monster = _disguised()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(3, 5))
	TestFixtures.check(res, "the turn loop finds no target in an unrecognized creature",
		not AutoBattle.can_attack_target(merc, m, state), AutoBattle._attack_block_reason(merc, m, state))
	m.recognized_by[merc] = true
	TestFixtures.check(res, "the turn loop can target a recognized creature", AutoBattle.can_attack_target(merc, m, state),
		AutoBattle._attack_block_reason(merc, m, state))


static func _case_loop_notice(res: Dictionary) -> void:
	var m: Monster = _disguised()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc, Vector2i(4, 5))
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 400)
	var lines: Array[String] = await AutoBattle._execute_turn(merc, state)
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "a merc turn rolls to notice a disguised creature in sight", ShapeshiftSystem.recognizes(merc, m),
		str(lines))


static func _case_loop_stalemate(res: Dictionary) -> void:
	var m: Monster = _disguised()
	var merc: MercenaryData = TestFixtures.fixed_merc("Mark", {}, true)
	var state: BattleState = _field(m, merc)
	state.turn_queue.clear()
	state.round_number = 1
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = AutoBattle.NO_TARGET_ROUNDS - 1
	AutoBattle._stalemate_end = ""
	var going: bool = await AutoBattle.step_round(state)
	TestFixtures.check(res, "a held disguise keeps the round loop from a stalemate",
		going and AutoBattle._stalemate_end == "" and AutoBattle._no_target_rounds < AutoBattle.NO_TARGET_ROUNDS - 1,
		"%s %s %d" % [going, AutoBattle._stalemate_end, AutoBattle._no_target_rounds])
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	AutoBattle._stalemate_end = ""


#Two mercs, one of them dead, against a creature at 1 HP that neither side can reach.
static func _withdrawal_field() -> BattleState:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var beast: Monster = TestFixtures.monster("Runner", 5)
	var state: BattleState = BattleState.create(mercs, [beast] as Array[Monster], null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, beast, Vector2i(2, 5))
	TestFixtures.place(state, mercs[0], Vector2i(12, 5))
	TestFixtures.place(state, mercs[1], Vector2i(14, 5))
	beast.current_hp = 1
	return state


static func _case_no_target_withdrawal(res: Dictionary) -> void:
	var state: BattleState = _withdrawal_field()
	var alive: Battler = state.teams[0][0]
	var fallen: Battler = state.teams[0][1]
	fallen.current_hp = 0
	fallen.is_dead = true
	AutoBattle._stalemate_end = "stalemate_no_target"
	var out: Array[String] = []
	AutoBattle._end_by_stalemate(state, func(l: String) -> void: out.append(l), "stalemate")
	TestFixtures.check(res, "a no-target stalemate ends as a party escape with the foe side holding the field",
		state.get_winner() == 1 and AutoBattle.end_reason(state) == "escape",
		"winner %d end %s" % [state.get_winner(), AutoBattle.end_reason(state)])
	TestFixtures.check(res, "a no-target withdrawal takes each living merc off the field as fled and leaves the dead",
		state.escaped.size() == 1 and state.escaped.has(alive) and alive.off_field and not fallen.off_field
		and TestFixtures.count_hits(out, "FLED: ") == 1, str(out))
	AutoBattle._stalemate_end = ""


static func _case_dying_withdrawal(res: Dictionary) -> void:
	var state: BattleState = _withdrawal_field()
	var dying: Battler = state.teams[0][0]
	var fallen: Battler = state.teams[0][1]
	fallen.current_hp = 0
	fallen.is_dead = true
	dying.current_hp = 0
	StateCascade.apply_state(dying, ConstStates.DYING)
	AutoBattle._stalemate_end = "stalemate_no_target"
	AutoBattle._end_by_stalemate(state, Callable(), "stalemate")
	TestFixtures.check(res, "a no-target stalemate with only a dying merc left ends as a party escape",
		state.get_winner() == 1 and AutoBattle.end_reason(state) == "escape" and state.escaped.has(dying),
		"winner %d end %s" % [state.get_winner(), AutoBattle.end_reason(state)])
	AutoBattle._stalemate_end = ""


static func _case_merc_no_target_draw(res: Dictionary) -> void:
	var side_a: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var side_b: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var state: BattleState = BattleState.create(side_a, side_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, side_a[0], Vector2i(2, 5))
	TestFixtures.place(state, side_a[1], Vector2i(2, 7))
	TestFixtures.place(state, side_b[0], Vector2i(14, 5))
	TestFixtures.place(state, side_b[1], Vector2i(14, 7))
	AutoBattle._stalemate_end = "stalemate_no_target"
	AutoBattle._end_by_stalemate(state, Callable(), "stalemate")
	TestFixtures.check(res, "a no-target stalemate between two merc sides stays a draw",
		state.get_winner() == -1 and state.escaped.is_empty() and not side_a[0].off_field,
		"winner %d escaped %d" % [state.get_winner(), state.escaped.size()])
	AutoBattle._stalemate_end = ""


static func _case_loop_no_target_withdrawal(res: Dictionary) -> void:
	var state: BattleState = _withdrawal_field()
	state.turn_queue.clear()
	state.round_number = 1
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = AutoBattle.NO_TARGET_ROUNDS - 1
	AutoBattle._stalemate_end = ""
	var out: Array[String] = []
	var going: bool = await AutoBattle.step_round(state, func(l: String) -> void: out.append(l))
	TestFixtures.check(res, "the round loop ends a no-target stalemate as a party escape",
		not going and state.get_winner() == 1 and AutoBattle.end_reason(state) == "escape"
		and state.escaped.size() == 2, "%s %d %s %s" % [going, state.get_winner(), AutoBattle.end_reason(state), str(out)])
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	AutoBattle._stalemate_end = ""


#Two mercs against a burster and its ally: one merc beside the burster, one far off.
static func _burst_field(burster: Monster) -> Dictionary:
	var near: MercenaryData = TestFixtures.fixed_merc("Near", {}, true)
	var far: MercenaryData = TestFixtures.fixed_merc("Far", {}, true)
	var ally: Monster = _creature("Burst Ally")
	var team_b: Array[Monster] = [burster, ally]
	var state: BattleState = BattleState.create([near, far] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, burster, Vector2i(5, 5))
	TestFixtures.place(state, ally, Vector2i(5, 6))
	TestFixtures.place(state, near, Vector2i(6, 5))
	TestFixtures.place(state, far, Vector2i(15, 5))
	return {"state": state, "near": near, "far": far, "ally": ally}


static func _burster(trait_name: String = "Death Burst") -> Monster:
	var m: Monster = _creature("Burster")
	m.trait_names.assign([trait_name])
	m.elemental_series.assign(["Fire"])
	return m


static func _case_death_burst_clause(res: Dictionary) -> void:
	var burst: TraitData = DataManager.traits.get("Death Burst") as TraitData
	var spore: TraitData = DataManager.traits.get("Spore Burst") as TraitData
	TestFixtures.check(res, "the burst traits carry their self-death clauses", burst != null and spore != null
		and burst.effect_dsl == "on:self_death:always:burst" and spore.effect_dsl == "on:self_death:always:burst:Toxic",
		"%s %s" % [burst.effect_dsl if burst != null else "missing", spore.effect_dsl if spore != null else "missing"])
	if burst == null:
		return
	var clause: Dictionary = TraitRuntime._parse_clause("on:self_death:always:burst:Toxic:allies_hit:no", burst)
	TestFixtures.check(res, "a burst clause reads the self_death trigger and keeps its arguments",
		String(clause.get("trigger", "")) == "self_death" and String(clause.get("effect", "")) == "burst:Toxic:allies_hit:no",
		str(clause))
	var holder: Monster = _burster()
	var plain: Monster = _creature("Plain")
	TestFixtures.check(res, "a creature naming Death Burst holds a self_death clause, one without does not",
		TraitRuntime.has(holder, "self_death") and not TraitRuntime.has(plain, "self_death"), "")
	var blank: Monster = _creature("Blank")
	TestFixtures.check(res, "the burst element is the first bare Elemental entry, blank without one",
		TraitRuntime.burst_element(holder) == "Fire" and TraitRuntime.burst_element(blank) == "",
		"%s %s" % [TraitRuntime.burst_element(holder), TraitRuntime.burst_element(blank)])


static func _case_death_burst_area(res: Dictionary) -> void:
	var burster: Monster = _burster()
	var f: Dictionary = _burst_field(burster)
	var state: BattleState = f["state"]
	var with_allies: Array[Battler] = TraitRuntime.burst_members(burster, state, true)
	TestFixtures.check(res, "the burst holds the adjacent merc and ally, never the far merc or the burster",
		with_allies.has(f["near"]) and with_allies.has(f["ally"]) and not with_allies.has(f["far"])
		and not with_allies.has(burster), str(with_allies.size()))
	var spared: Array[Battler] = TraitRuntime.burst_members(burster, state, false)
	TestFixtures.check(res, "allies_hit:no keeps allies out of the burst", spared.has(f["near"]) and not spared.has(f["ally"]),
		str(spared.size()))
	var lines: Array[String] = TraitRuntime.death_burst(burster, state, "Toxic:allies_hit:no")
	TestFixtures.check(res, "a named element overrides the Elemental series", TestFixtures.count_hits(lines, "Toxic blast") == 1,
		str(lines))
	var none: Array[String] = TraitRuntime.death_burst(_creature("Blank"), state, "")
	TestFixtures.check(res, "a burst with no element deals nothing", none.is_empty(), str(none))


static func _case_death_burst_timing(res: Dictionary) -> void:
	var burster: Monster = _burster()
	var f: Dictionary = _burst_field(burster)
	var state: BattleState = f["state"]
	var lines: Array[String] = []
	BattleStateUpdater.mark_dying(burster, burster.merc_name, lines)
	TestFixtures.check(res, "entering Dying does not burst", TestFixtures.count_hits(lines, "blast!") == 0, str(lines))
	BattleStateUpdater.check_hp_death(burster, state, lines)
	TestFixtures.check(res, "dying at 0 HP in Dying bursts once", burster.is_dead
		and TestFixtures.count_hits(lines, "bursts in a Fire blast!") == 1, str(lines))
	var killed: Monster = _burster("Spore Burst")
	var g: Dictionary = _burst_field(killed)
	var kill_lines: Array[String] = []
	BattleStateUpdater.kill(killed, g["near"], g["state"], kill_lines, "  Burster dies!", "test kill")
	TestFixtures.check(res, "a kill bursts the Spore Burst holder with Toxic",
		TestFixtures.count_hits(kill_lines, "bursts in a Toxic blast!") == 1, str(kill_lines))
	var plain: Monster = _creature("Plain")
	var h: Dictionary = _burst_field(plain)
	var plain_lines: Array[String] = []
	BattleStateUpdater.kill(h["near"], plain, h["state"], plain_lines, "  Near dies!", "test kill")
	TestFixtures.check(res, "a merc death without the trait never bursts", TestFixtures.count_hits(plain_lines, "blast!") == 0,
		str(plain_lines))
	TraitRuntime.clear_all()


static func _size(b: Battler, size: int) -> void:
	b.max_stats["size"] = float(size)
	b.stats["size"] = float(size)


#A Size 12 swallower beside a Size 3 merc it holds Grappled.
static func _swallow_field() -> Dictionary:
	var big: Monster = _creature("Gulper")
	_size(big, 12)
	var merc: MercenaryData = TestFixtures.fixed_merc("Morsel", {}, true)
	_size(merc, 3)
	var state: BattleState = _field(big, merc, Vector2i(3, 5))
	StateCascade.apply_state(merc, ConstStates.GRAPPLED, big, "", "engine:test")
	_size(big, 12)
	_size(merc, 3)
	return {"state": state, "big": big, "merc": merc}


static func _case_swallow_gates(res: Dictionary) -> void:
	var f: Dictionary = _swallow_field()
	var state: BattleState = f["state"]
	var big: Monster = f["big"]
	var merc: MercenaryData = f["merc"]
	TestFixtures.check(res, "a Size 12 creature can swallow a Grappled Size 3 merc", SwallowSystem.can_swallow(big, merc, state), "")
	_size(big, 9)
	TestFixtures.check(res, "a Size 9 creature cannot swallow", not SwallowSystem.can_swallow(big, merc, state), "")
	_size(big, 12)
	_size(merc, 5)
	TestFixtures.check(res, "a Size 5 target cannot be swallowed", not SwallowSystem.can_swallow(big, merc, state), "")
	StateCascade.remove_state(merc, ConstStates.GRAPPLED)
	_size(merc, 3)
	var lines: Array[String] = []
	TestFixtures.check(res, "a target that is not Grappled cannot be swallowed",
		not SwallowSystem.swallow(big, merc, state, lines) and not merc.off_field, str(lines))


static func _case_swallow_release(res: Dictionary) -> void:
	var f: Dictionary = _swallow_field()
	var state: BattleState = f["state"]
	var big: Monster = f["big"]
	var merc: MercenaryData = f["merc"]
	var lines: Array[String] = []
	var took: bool = SwallowSystem.swallow(big, merc, state, lines)
	TestFixtures.check(res, "a swallowed target leaves the field and loses Grappled", took and merc.off_field
		and SwallowSystem.holder_of(merc) == big and not ConstStates.has_state(merc, ConstStates.GRAPPLED)
		and not state.get_enemies(big).has(merc), str(lines))
	var won: bool = SwallowSystem.break_free(merc, state, lines)
	TestFixtures.check(res, "a Break Free win frees the target and a loss keeps it", won != SwallowSystem.is_swallowed(merc)
		and won != merc.off_field, "%s %s" % [won, merc.off_field])
	if not won:
		SwallowSystem.release(merc, state, lines)
	StateCascade.apply_state(merc, ConstStates.GRAPPLED, big, "", "engine:test")
	_size(merc, 3)
	_size(big, 12)
	var again: bool = SwallowSystem.swallow(big, merc, state, lines)
	BattleStateUpdater.kill(big, null, state, lines, "  Gulper dies!", "test kill", false)
	TestFixtures.check(res, "the swallower's death frees the target", again and not merc.off_field
		and not SwallowSystem.is_swallowed(merc), str(lines))
	var g: Dictionary = _swallow_field()
	var other: BattleState = g["state"]
	var held: MercenaryData = g["merc"]
	SwallowSystem.swallow(g["big"], held, other, lines)
	var h: Dictionary = _swallow_field()
	SwallowSystem.swallow(h["big"], h["merc"], h["state"], lines)
	SwallowSystem.release_all(other, lines)
	TestFixtures.check(res, "the battle-end release frees that battle's targets alive and only those",
		not held.off_field and not held.is_dead and SwallowSystem.is_swallowed(h["merc"]), "")
	SwallowSystem.release_all(h["state"], lines)
	TestFixtures.check(res, "a released battle holds no swallowed target", not SwallowSystem.is_swallowed(h["merc"]), "")


#The Gulper field with a second merc far off, so the battle goes on while the first is held.
static func _swallow_pair() -> Dictionary:
	var big: Monster = _creature("Gulper")
	var merc: MercenaryData = TestFixtures.fixed_merc("Morsel", {}, true)
	var buddy: MercenaryData = TestFixtures.fixed_merc("Buddy", {}, true)
	var team_b: Array[Monster] = [big]
	var state: BattleState = BattleState.create([merc, buddy] as Array[MercenaryData], team_b, null)
	state.battlefield = TestFixtures.exterior_field()
	TestFixtures.place(state, big, Vector2i(2, 5))
	TestFixtures.place(state, merc, Vector2i(3, 5))
	TestFixtures.place(state, buddy, Vector2i(14, 5))
	StateCascade.apply_state(merc, ConstStates.GRAPPLED, big, "", "engine:test")
	_size(big, 12)
	_size(merc, 3)
	return {"state": state, "big": big, "merc": merc, "buddy": buddy}


static func _swallow_set(b: Battler) -> ActionData:
	var parsed: Dictionary = ActionSheet.row("Swallow")
	var row: ActionData = null if parsed.is_empty() else ActionSheet.build_action(parsed)
	b.action_set = MercActionSet.new()
	if row != null:
		b.action_set.actions.append(row)
	return row


static func _case_swallow_row(res: Dictionary) -> void:
	var big: Monster = _creature("Gulper")
	var row: ActionData = _swallow_set(big)
	TestFixtures.check(res, "the sheet Swallow row is a 2 AP special arm", row != null and row.execution_type == "special"
		and row.action_name == SwallowSystem.ENGINE_NAME and SpecialActionSystem.row_ap(big, SwallowSystem.ENGINE_NAME) == 2,
		str(row))
	big.action_set = null


static func _case_swallow_arm(res: Dictionary) -> void:
	var f: Dictionary = _swallow_field()
	var state: BattleState = f["state"]
	var big: Monster = f["big"]
	var merc: MercenaryData = f["merc"]
	_swallow_set(big)
	_size(big, 10)
	_size(merc, 4)
	_ready(big)
	var lines: Array[String] = SpecialActionSystem.execute({"action_name": "swallow", "target": merc}, big, state, {})
	TestFixtures.check(res, "the Swallow arm takes a Grappled Size 4 target and pays its row", SwallowSystem.holder_of(merc) == big
		and merc.off_field and big.current_ap == 5 - state.get_cost_after(big, "swallow", 2, -1), "%d %s" % [big.current_ap, str(lines)])
	SwallowSystem.release_all(state, lines)
	var refusals: Array[String] = []
	for gate: String in ["target size 5", "not grappled", "holder size 9"]:
		var g: Dictionary = _swallow_field()
		var gs: BattleState = g["state"]
		var gb: Monster = g["big"]
		var gm: MercenaryData = g["merc"]
		_swallow_set(gb)
		_ready(gb)
		if gate == "target size 5":
			_size(gm, 5)
		elif gate == "not grappled":
			StateCascade.remove_state(gm, ConstStates.GRAPPLED)
		else:
			_size(gb, 9)
		SpecialActionSystem.execute({"action_name": "swallow", "target": gm}, gb, gs, {})
		if gm.off_field or gb.current_ap != 5:
			refusals.append("%s: ap %d" % [gate, gb.current_ap])
		SwallowSystem.release_all(gs, lines)
	TestFixtures.check(res, "the Swallow arm refuses a Size 5, ungrappled or Size 9 case and spends no AP", refusals.is_empty(),
		str(refusals))


static func _case_swallow_last_cell(res: Dictionary) -> void:
	var f: Dictionary = _swallow_field()
	var state: BattleState = f["state"]
	var big: Monster = f["big"]
	var merc: MercenaryData = f["merc"]
	var lines: Array[String] = []
	SwallowSystem.swallow(big, merc, state, lines)
	BattleStateUpdater.kill(big, null, state, lines, "  Gulper dies!", "test kill", false)
	TestFixtures.check(res, "the holder's death frees the target at its last cell", not merc.off_field
		and state.get_position(merc) == Vector2i(3, 5), str(state.get_position(merc)))


static func _case_swallow_finalize(res: Dictionary) -> void:
	var f: Dictionary = _swallow_pair()
	var state: BattleState = f["state"]
	var merc: MercenaryData = f["merc"]
	var lines: Array[String] = []
	SwallowSystem.swallow(f["big"], merc, state, lines)
	var out: Array[String] = []
	AutoBattle.finalize(state, func(line: String) -> void: out.append(line))
	TestFixtures.check(res, "the battle end frees every swallowed target alive", not SwallowSystem.is_swallowed(merc)
		and not merc.off_field and not merc.is_dead and TestFixtures.count_hits(out, "free of the swallow") == 1, str(out))


static func _case_swallow_round(res: Dictionary) -> void:
	var f: Dictionary = _swallow_pair()
	var state: BattleState = f["state"]
	var merc: MercenaryData = f["merc"]
	var lines: Array[String] = []
	SwallowSystem.swallow(f["big"], merc, state, lines)
	state.turn_queue.clear()
	state.turn_queue.append(merc)
	state.round_number = 1
	merc.current_ap = 0
	merc.excess_ap = 0
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	AutoBattle._stalemate_end = ""
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 40)
	var out: Array[String] = []
	await AutoBattle.step_round(state, func(line: String) -> void: out.append(line))
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "the round start rolls Break Free for a swallowed target", TestFixtures.count_hits(out, "BREAK FREE") == 1
		and SwallowSystem.is_swallowed(merc), str(out))
	TestFixtures.check(res, "a swallowed target takes no turn", merc.current_ap == 0, str(merc.current_ap))
	SwallowSystem.release_all(state, lines)
	AutoBattle._stale_rounds = 0
	AutoBattle._no_attack_rounds = 0
	AutoBattle._no_target_rounds = 0
	AutoBattle._stalemate_end = ""
