class_name MonsterRollHookTests

#The creature knowledge bonus at every roll site that reads it, and state immunity at the sites that apply states.
#Sites that return their threshold are compared directly; the rest run on forced dice set just above the plain
#threshold, so only a roll carrying the bonus succeeds, and again 27 points above it, so a doubled bonus shows.
#Run through MonsterBattleTests.

const ROLL_COUNT: int = 400
const INSIDE: int = 13
const BEYOND: int = 27


static func run_cases(res: Dictionary) -> void:
	_case_threshold_sites(res)
	_case_area_roll(res)
	_case_shove(res)
	_case_grapple(res)
	_case_break_free(res)
	_case_inflict(res)
	_case_retries(res)
	_case_state_immune_applies(res)
	CheckSystem.forced_rolls.clear()


#A merc with three Vigor and Dexterity dice, no passive tokens and flat odds parts zeroed, so a +25 never meets
#the 100 cap, no roll turns critical and no ancestry immunity skews a roll.
static func _merc() -> MercenaryData:
	var merc: MercenaryData = TestFixtures.generated_team(1, MonsterBattleTests.MERC_LEVEL)[0]
	merc.stats[BattleConfig.BASE_SUCCESS_CHANCE_STAT] = 0.0
	merc.stats[BattleConfig.REROLL_STAT] = 0.0
	merc.stats["luck"] = 0.0
	merc.stats["vigor"] = 3
	merc.stats["dexterity"] = 3
	merc.passive_effects.clear()
	merc.knowledges.clear()
	return merc


static func _monster(def: MonsterDef) -> Monster:
	var monster: Monster = MonsterGenerator.generate(def, MonsterBattleTests.MONSTER_LEVEL)
	monster.stats[BattleConfig.REROLL_STAT] = 0.0
	return monster


static func _know(merc: Battler, on: bool) -> void:
	merc.knowledges.clear()
	if on:
		merc.knowledges.append(ContractFixtures.utility("Zoology"))


#A fresh state with the first two creatures side by side and the rest a few cells apart.
static func _field(side_a: Array, side_b: Array) -> BattleState:
	var state: BattleState = BattleState.create(side_a, side_b, TestFixtures.exterior_field())
	var cells: Array[Vector2i] = [Vector2i(10, 10), Vector2i(10, 12), Vector2i(14, 10)]
	for i: int in range(side_a.size()):
		TestFixtures.place(state, side_a[i], cells[i])
	for i: int in range(side_b.size()):
		TestFixtures.place(state, side_b[i], cells[i] + Vector2i(1, 0))
	return state


#Runs fn with every check die forced to roll; the queue is cleared afterwards.
static func _forced(roll: int, fn: Callable) -> Variant:
	CheckSystem.forced_rolls.clear()
	for _i: int in range(ROLL_COUNT):
		CheckSystem.forced_rolls.append(roll)
	var out: Variant = fn.call()
	CheckSystem.forced_rolls.clear()
	return out


#True when the plain threshold leaves room for both forced values under 100.
static func _room(threshold: float) -> bool:
	return threshold >= 0.0 and threshold + BEYOND <= 100.0


#The three probes of one site: known inside, known beyond and unknown inside. fn takes the roll and returns
#whether the roller's dice succeeded.
static func _probe_site(res: Dictionary, label: String, merc: Battler, threshold: float, fn: Callable) -> void:
	var inside: int = floori(threshold) + INSIDE
	var beyond: int = floori(threshold) + BEYOND
	_know(merc, true)
	var known_in: bool = _forced(inside, fn.bind(inside))
	var known_out: bool = _forced(beyond, fn.bind(beyond))
	_know(merc, false)
	var plain_in: bool = _forced(inside, fn.bind(inside))
	TestFixtures.check(res, label + ": the knowledge bonus lifts the roll by 25 points, once",
		_room(threshold) and known_in and not known_out and not plain_in,
		"threshold=%.1f known_in=%s known_out=%s plain_in=%s" % [threshold, known_in, known_out, plain_in])


static func _first_int(text: String, pattern: String) -> int:
	var found: RegExMatch = RegEx.create_from_string(pattern).search(MonsterBattleTests.plain(text))
	return int(found.get_string(1)) if found != null else -1


static func _case_threshold_sites(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var other: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var elemental: Monster = _monster(MonsterBattleTests._elemental())
	var attack := func(target: Battler) -> float:
		var atk: Dictionary = AttackSystem.execute_attack(merc, 0, 0, target, false, null, true)
		return float((atk.get("check_def", {}) as Dictionary).get("flat_threshold_bonus", -1000.0))
	_know(merc, false)
	var plain_wolf: float = attack.call(wolf)
	var plain_other: float = attack.call(other)
	_know(merc, true)
	TestFixtures.check(res, "an attack against a known creature type gains exactly 25 threshold points",
		is_equal_approx(float(attack.call(wolf)) - plain_wolf, 25.0) and plain_wolf > -1000.0, str(plain_wolf))
	TestFixtures.check(res, "an attack against a merc or an unknown type gains nothing",
		is_equal_approx(float(attack.call(other)), plain_other)
		and is_equal_approx(float(attack.call(elemental)), plain_wolf))
	for kind: String in ["defend", "dodge"]:
		var roll := func(roller: Battler, source: Battler) -> float:
			var out: Dictionary = DefenseSystem._roll_defend(roller, 0, 0, source) if kind == "defend" \
				else DefenseSystem._roll_dodge(roller, 0, 0, source)
			return float(out["threshold"])
		_know(merc, false)
		var base: float = roll.call(merc, wolf)
		var vs_merc: float = roll.call(merc, other)
		_know(merc, true)
		TestFixtures.check(res, "a %s roll against a known creature type gains exactly 25 points" % kind,
			base <= 75.0 and is_equal_approx(float(roll.call(merc, wolf)) - base, 25.0), "base=%.1f" % base)
		TestFixtures.check(res, "a %s roll against a merc or an unknown type is unchanged" % kind,
			is_equal_approx(float(roll.call(merc, other)), vs_merc) and is_equal_approx(float(roll.call(merc, elemental)), base))
		TestFixtures.check(res, "a monster %s roll against a knowing merc gains nothing" % kind,
			is_equal_approx(float(roll.call(wolf, merc)), float(roll.call(wolf, null))))
	merc.stats["melee_accuracy"] = 40.0
	var claw: EffectAction = ActionSheet.action("Claw Attack") as EffectAction
	var state: BattleState = _field([merc, other], [wolf, elemental])
	var check := func(target: Battler) -> float:
		return float(EffectExecutor.roll(merc, claw, target, state, 0, {})["threshold"])
	_know(merc, false)
	var base_check: float = check.call(wolf)
	var base_other: float = check.call(elemental)
	_know(merc, true)
	TestFixtures.check(res, "an effect check against a known creature type gains exactly 25 points",
		base_check <= 75.0 and is_equal_approx(float(check.call(wolf)) - base_check, 25.0), "base=%.1f" % base_check)
	TestFixtures.check(res, "an effect check against an unknown type is unchanged",
		is_equal_approx(float(check.call(elemental)), base_other))


#An area check row rolls once per matched knowledge: the wolf shares the bonus roll, the merc ally the plain one.
static func _case_area_roll(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var ally: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var pulse: EffectAction = ActionSheet.action("Knowledge Pulse") as EffectAction
	var wolf_name: String = wolf.merc_name.get_slice(" ", 0)
	var ally_name: String = ally.merc_name.get_slice(" ", 0)
	var threshold: float = CheckSystem.threshold_for(merc, EffectExecutor.check_def(merc, pulse, null, 0))
	var avoided := func(_roll: int) -> String:
		var state: BattleState = _field([merc, ally], [wolf])
		var hits: Array[Battler] = [wolf, ally]
		return MonsterBattleTests.plain("\n".join(EffectExecutor.resolve(merc, pulse, hits, state, 0, {})))
	var inside: int = floori(threshold) + INSIDE
	var beyond: int = floori(threshold) + BEYOND
	_know(merc, true)
	var known_in: String = _forced(inside, avoided.bind(inside))
	var known_out: String = _forced(beyond, avoided.bind(beyond))
	_know(merc, false)
	var plain_in: String = _forced(inside, avoided.bind(inside))
	TestFixtures.check(res, "an area check splits its roll by knowledge: the known wolf is hit, the ally avoids",
		_room(threshold) and not known_in.contains(wolf_name + " avoids") and known_in.contains(ally_name + " avoids"),
		known_in)
	TestFixtures.check(res, "an area check adds the bonus once and only with the knowledge",
		known_out.contains(wolf_name + " avoids") and plain_in.contains(wolf_name + " avoids"), plain_in)


static func _case_shove(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	#A small merc yields to a much larger shover without a roll; matching sizes keep the resist roll in play.
	merc.stats["size"] = int(wolf.stats.get("size", 1))
	var contest: Dictionary = {"stat_keys": ["dexterity", "vigor"], "formula": "melee_accuracy"}
	var shover := func(_roll: int) -> bool:
		var state: BattleState = _field([merc], [wolf])
		return _first_int("\n".join(ShoveResolver.shove(merc, wolf, state, 0)), "Shover: (\\d+)") > 0
	_probe_site(res, "a shove by a knowing merc", merc, CheckSystem.threshold_for(merc, contest), shover)
	var shoved := func(_roll: int) -> bool:
		var state: BattleState = _field([merc], [wolf])
		return _first_int("\n".join(ShoveResolver.shove(wolf, merc, state, 0)), "Shoved: (\\d+)") > 0
	_probe_site(res, "a knowing merc resisting a shove", merc, CheckSystem.threshold_for(merc, contest), shoved)


static func _case_grapple(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var grab := func(_roll: int) -> bool:
		var state: BattleState = _field([merc], [wolf])
		return "\n".join(SpecialActionSystem.do_grapple(merc, wolf, state)).contains("-> holds")
	_probe_site(res, "a grapple by a knowing merc", merc,
		CheckSystem.threshold_for(merc, SpecialActionSystem.grapple_def()), grab)


static func _case_break_free(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var held := func() -> BattleState:
		var state: BattleState = _field([merc], [wolf])
		StateCascade.apply_state(merc, ConstStates.GRAPPLED, wolf, "", "inflict:" + wolf.merc_name)
		return state
	held.call()
	var threshold: float = CheckSystem.threshold_for(merc, SpecialActionSystem.break_free_def())
	var escape := func(_roll: int) -> bool:
		var state: BattleState = held.call()
		var lines: Array[String] = []
		SpecialActionSystem._do_break_free(merc, state, 0, lines)
		return _first_int("\n".join(lines), "BREAK FREE: \\S+ (\\d+) successes vs") > 0
	_probe_site(res, "a knowing merc breaking a wolf's hold", merc, threshold, escape)


static func _poison_spec(trial: int, attempt: String) -> String:
	return "Resist:vigor:%d:%s" % [trial, attempt]


static func _case_inflict(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var spec: Dictionary = StateInfliction.parse_resist("Resist:vigor:9")
	var threshold: float = CheckSystem.threshold_for(merc,
		StateInfliction._check_def(merc, spec, ConstStates.POISONED, 0))
	var resist := func(_roll: int) -> bool:
		var state: BattleState = _field([merc], [wolf])
		var lines: Array[String] = StateInfliction.inflict(merc, ConstStates.POISONED, "Resist:vigor:9", "1 minute",
			"", wolf, state)
		return _first_int("\n".join(lines), "Resist Vigor: (\\d+)") > 0
	_probe_site(res, "a knowing merc resisting a wolf's Poisoned", merc, threshold, resist)


#End Turn and Interact retries read the state's recorded source.
static func _case_retries(res: Dictionary) -> void:
	var merc: MercenaryData = _merc()
	var helper: MercenaryData = _merc()
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var spec: Dictionary = StateInfliction.parse_resist(_poison_spec(1, "End Turn"))
	var poisoned := func(bearer: Battler, attempt: String) -> BattleState:
		var state: BattleState = _field([merc, helper], [wolf])
		StateCascade.apply_state(bearer, ConstStates.POISONED, wolf, "", "inflict:" + wolf.merc_name)
		state.set_state_timer(bearer, ConstStates.POISONED, 0, _poison_spec(1, attempt), wolf)
		return state
	var end_turn := func(_roll: int) -> bool:
		var state: BattleState = poisoned.call(merc, "End Turn")
		StateInfliction.end_of_turn(merc, state)
		return not ConstStates.has_state(merc, ConstStates.POISONED)
	_probe_site(res, "an End Turn retry against a wolf's Poisoned", merc,
		CheckSystem.threshold_for(merc, StateInfliction._check_def(merc, spec, ConstStates.POISONED, 0)), end_turn)
	var aid := func(_roll: int) -> bool:
		var state: BattleState = poisoned.call(merc, "Interact")
		StateInfliction.attempt_interact(merc, ConstStates.POISONED, state, helper)
		return not ConstStates.has_state(merc, ConstStates.POISONED)
	_probe_site(res, "a knowing helper's Interact retry for a merc", helper,
		CheckSystem.threshold_for(helper, StateInfliction._check_def(helper, spec, ConstStates.POISONED, 0, 0, merc)), aid)


#A state immune target takes no state from an effect row or a called shot; the source learns the immunity.
static func _case_state_immune_applies(res: Dictionary) -> void:
	var wolf: Monster = _monster(MonsterBattleTests._wolf())
	var elemental: Monster = _monster(MonsterBattleTests._elemental())
	var state: BattleState = BattleState.create([wolf], [elemental], TestFixtures.exterior_field())
	var lines: Array[String] = EffectExecutor.land(wolf, elemental, ConstStates.POISONED,
		{"duration": "1 minute", "remove": ""}, [] as Array[String], 1, state)
	TestFixtures.check(res, "an effect row state misses a Poisoned immune elemental",
		not ConstStates.has_state(elemental, ConstStates.POISONED) and "
".join(lines).contains("is immune to")
		and str(wolf.known_immunities.get(elemental, [])).contains("poisoned"), "
".join(lines))
	var merc: MercenaryData = _merc()
	var warden: Monster = _monster(MonsterBattleTests._warden())
	state = _field([merc], [warden])
	lines = []
	var applied: bool = CalledShotSystem._apply_state(merc, warden, ConstStates.BLINDED, 2, state, lines)
	TestFixtures.check(res, "a called shot puts no state on a Blinded immune monster",
		not applied and not ConstStates.has_state(warden, ConstStates.BLINDED)
		and "
".join(lines).contains("is immune to"), "
".join(lines))
	TestFixtures.check(res, "the damage estimator reads a damage type immunity",
		DefenseSystem.damage_modifier_for(warden, "Strike") == "immune"
		and DefenseSystem.damage_modifier_for(warden, "Fire") == "none")
