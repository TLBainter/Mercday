class_name MonsterBattleTests

#Full headless battles of sheet-built monsters against generated mercs, with the custom effect rows, creature type
#resistances and the knowledge bonus they rely on. Run: godot --headless --path . -- --monster-battle-tests

const SET_ID: String = "monsterbattletest"
const SEEDS: Array[int] = [5, 17, 29, 43]
#A lone monster battle can end on an early merc escape before the monster reaches melee, so it runs more seeds.
const SINGLE_SEEDS: Array[int] = [5, 17, 29, 43, 61, 73, 89, 97]
const MERC_LEVEL: int = 5
const MONSTER_LEVEL: int = 6


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	var sheet: Array[Dictionary] = TsvReader.load_header_rows(ActionSheet.PATH)
	sheet.append_array(_action_rows())
	var loaded: bool = ActionSheet.load_rows(ActionSheet.COLUMNS, sheet, "monster battle fixture", false)
	TestFixtures.check(res, "monster battle action rows load clean", loaded, str(ActionSheet.errors()))
	if loaded:
		loaded = _case_fixtures(res)
	if loaded:
		_case_defs(res)
		_case_knowledge(res)
		_case_packet_resist(res)
		MonsterRollHookTests.run_cases(res)
		await _case_single(res)
		await _case_group(res)
		await _case_movers(res)
		await _case_area(res)
	ActionSheet.reset()
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "MONSTER BATTLE")


static func _action_rows() -> Array[Dictionary]:
	return [
		{"Action": "Claw Attack", "Sets": SET_ID, "Kind": "effect", "Priority": "44", "Cost": "ap:1",
			"Target": "enemy:1|seen|reach:1", "Threshold": "0.3",
			"Roll": "check:dexterity,vigor:melee_accuracy|defense:defend,dodge",
			"Damage": "dmg:success+1d6:Lacerate | dmg:1:Impale",
			"Decide": "CtxFlag:req:key=valid_targets | ActionRange:req | HpRatio:w=1.0 | KillLikelihood:w=0.5", "_row": 2},
		{"Action": "Fireball", "Sets": SET_ID, "Kind": "effect", "Class": "Effect", "Priority": "40", "Cost": "ap:1|ep:1",
			"Target": "point|seen|range:12|area:sphere:4|allies_hit:yes", "Threshold": "0.6",
			"Roll": "check:cognition:ranged_accuracy|avoid:avoid_aoe|defense:none", "Damage": "dmg:3d6:Fire",
			"Inflict": "inflict:Burning:resist:dexterity:2:retry:interact:for:3:round:on:hit",
			"Decide": "ActionRange:req | AreaPayoff:req:w=2.0", "_row": 3},
		{"Action": "Venom Bite", "Sets": SET_ID, "Kind": "effect", "Priority": "44", "Cost": "ap:1", "Target": "enemy:1|reach:1",
			"Roll": "check:dexterity:melee_accuracy", "Damage": "dmg:success:Impale",
			"Inflict": "inflict:Poisoned:resist:vigor:2:retry:end_turn:for:1:minute:sev:LVL/10",
			"Decide": "CtxFlag:req:key=valid_targets | ActionRange:req | TargetLacksState:states=Poisoned:w=1.5",
			"_row": 4},
		{"Action": "Knowledge Pulse", "Sets": SET_ID, "Kind": "effect", "Priority": "10", "Cost": "ap:1",
			"Target": "point|seen|range:12|area:sphere:3|allies_hit:yes",
			"Roll": "check:cognition:ranged_accuracy|defense:none", "Damage": "dmg:1:Strike",
			"Decide": "ActionRange:req", "_row": 5},
	]


#Override cells for every fixture monster row, keyed by fixture name.
static func _fixtures() -> Dictionary:
	return {
		"wolf": {},
		"spider": {"Name": "Cave Spider", "DEX": "3", "VGR": "1", "WIL": "0", "Size": "3", "Climb": "TRUE",
			"Immunities": "Poisoned", "Bonuses": "stat:max_hp:+4", "Actions": "Venom Bite"},
		"imp": {"Name": "Ember Imp", "Types": "Daemon", "CGN": "2", "DEX": "0", "VGR": "2", "WIL": "1", "Size": "3",
			"Walk": "", "Fly": "TRUE", "Immunities": "Fire", "Bonuses": "stat:max_hp:+6", "Actions": "Fireball"},
		"wyrm": {"Name": "Deep Wyrm", "Types": "Myth", "CGN": "0", "DEX": "1", "VGR": "3", "WIL": "1", "Size": "16",
			"Walk": "", "Burrow": "TRUE", "Protections": "state:Poisoned, damage:Lacerate", "Actions": "Claw Attack"},
		"elemental": {"Name": "Cinder Elemental", "Types": "Elemental", "CGN": "1", "DEX": "1", "VGR": "2", "WIL": "1",
			"Immunities": "Fire, state:Poisoned", "Susceptibilities": "Frost", "Actions": "Claw Attack"},
		"warden": {"Name": "Stone Warden", "Types": "Assembly", "Immunities": "state:Blinded, damage:Strike"},
	}


#A Monsters.tsv row every validator accepts; overrides replace cells by column title.
static func _row(overrides: Dictionary) -> Dictionary:
	var row: Dictionary = {"Name": "Grey Wolf", "Types": "Beast", "Level Min": "", "Level Max": "",
		"CGN": "0", "DEX": "2", "VGR": "2", "WIL": "1", "Size": "4", "Walk": "TRUE", "Swim": "", "Fly": "",
		"Climb": "", "Burrow": "", "Immunities": "", "Susceptibilities": "", "Protections": "", "Bonuses": "",
		"Actions": "Claw Attack", "Description": "", "Traits": "", "_row": 2}
	row.merge(overrides, true)
	return row


static func _def(key: String) -> MonsterDef:
	return MonsterRowParser.parse(_row(_fixtures()[key]))["def"]


static func _wolf() -> MonsterDef:
	return _def("wolf")


static func _spider() -> MonsterDef:
	return _def("spider")


static func _imp() -> MonsterDef:
	return _def("imp")


static func _wyrm() -> MonsterDef:
	return _def("wyrm")


static func _elemental() -> MonsterDef:
	return _def("elemental")


static func _warden() -> MonsterDef:
	return _def("warden")


#Every fixture row parses with no errors; the other cases run only when they all do.
static func _case_fixtures(res: Dictionary) -> bool:
	var clean: bool = true
	var fixtures: Dictionary = _fixtures()
	for key: String in fixtures:
		var parsed: Dictionary = MonsterRowParser.parse(_row(fixtures[key]))
		var errors: Array = parsed["errors"]
		var ok: bool = errors.is_empty() and parsed["def"] != null
		TestFixtures.check(res, "monster battle fixture row %s parses clean" % key, ok, str(errors))
		clean = clean and ok
	return clean


static func _pack(def: MonsterDef, count: int) -> Array[Monster]:
	var req := OpponentRequest.new()
	req.count = count
	req.fixed_level = MONSTER_LEVEL
	return OpponentGenerator.generate_monsters(req, def)


static func _case_defs(res: Dictionary) -> void:
	var wolf: MonsterDef = _wolf()
	TestFixtures.check(res, "a row naming a custom effect row puts it in the monster set",
		wolf.action_set().actions.any(func(a: ActionData) -> bool: return a.action_name == "Claw Attack"))
	var flier: Monster = MonsterGenerator.generate(_imp(), MONSTER_LEVEL)
	TestFixtures.check(res, "a fire immune flier carries its immunity token", flier.passive_effects.has("immune:fire"),
		str(flier.passive_effects))
	var wyrm: Monster = MonsterGenerator.generate(_wyrm(), MONSTER_LEVEL)
	TestFixtures.check(res, "state and damage protections become their lowercase tokens",
		wyrm.passive_effects.has("protected:poisoned") and wyrm.passive_effects.has("protected:lacerate"),
		str(wyrm.passive_effects))


static func _case_knowledge(res: Dictionary) -> void:
	var merc: MercenaryData = TestFixtures.generated_team(1, MERC_LEVEL)[0]
	var wolf: Monster = MonsterGenerator.generate(_wolf(), MONSTER_LEVEL)
	var elemental: Monster = MonsterGenerator.generate(_elemental(), MONSTER_LEVEL)
	var other: MercenaryData = TestFixtures.generated_team(1, MERC_LEVEL)[0]
	merc.knowledges.clear()
	TestFixtures.check(res, "no knowledge gives no bonus", MonsterKnowledge.roll_bonus(merc, wolf) == 0.0)
	merc.knowledges.append(ContractFixtures.utility("Zoology"))
	TestFixtures.check(res, "a matching knowledge adds 25 points against its creature type",
		MonsterKnowledge.roll_bonus(merc, wolf) == MonsterKnowledge.ROLL_BONUS and MonsterKnowledge.ROLL_BONUS == 25.0)
	TestFixtures.check(res, "a knowledge of another type adds nothing", MonsterKnowledge.roll_bonus(merc, elemental) == 0.0)
	TestFixtures.check(res, "a knowledge adds nothing against a merc", MonsterKnowledge.roll_bonus(merc, other) == 0.0)
	TestFixtures.check(res, "a monster gains no knowledge bonus", MonsterKnowledge.roll_bonus(wolf, merc) == 0.0)
	var def: Dictionary = CheckSystem.check_def(["dexterity"], [], "melee_accuracy")
	def["flat_threshold_bonus"] = 5.0
	var raised: Dictionary = MonsterKnowledge.with_bonus(def, merc, wolf)
	TestFixtures.check(res, "the bonus adds to the flat threshold bonus and leaves the source def",
		float(raised["flat_threshold_bonus"]) == 30.0 and float(def["flat_threshold_bonus"]) == 5.0, str(raised))
	TestFixtures.check(res, "no match returns the def untouched", MonsterKnowledge.with_bonus(def, merc, elemental) == def)
	var base_t: float = CheckSystem.threshold_for(merc, CheckSystem.check_def(["dexterity"], [], "melee_accuracy"))
	var known_t: float = CheckSystem.threshold_for(merc,
		MonsterKnowledge.with_bonus(CheckSystem.check_def(["dexterity"], [], "melee_accuracy"), merc, wolf))
	TestFixtures.check(res, "the knowledge bonus lifts the roll threshold by 25 points",
		is_equal_approx(known_t - base_t, 25.0), "base=%.2f known=%.2f" % [base_t, known_t])


#Every damage packet meets the target's own resistance for its type.
static func _case_packet_resist(res: Dictionary) -> void:
	var elemental: Monster = MonsterGenerator.generate(_elemental(), MONSTER_LEVEL)
	var imp: Monster = MonsterGenerator.generate(_imp(), MONSTER_LEVEL)
	var fire: Dictionary = DefenseSystem.resolve(elemental, 5, "Fire", 0, true, true, false, 0, {}, imp)
	var frost: Dictionary = DefenseSystem.resolve(elemental, 3, "Frost", 0, true, true, false, 0, {}, imp)
	TestFixtures.check(res, "a fire immune creature takes no fire packet", bool(fire["is_immune"]))
	TestFixtures.check(res, "a frost susceptible creature takes a doubled frost packet",
		str(frost["modifier"]) == "susceptible" and int(frost["modified_damage"]) == 6, str(frost["modified_damage"]))


#An open fight with every monster awake; the hunt opening has its own suite.
static func _state(mercs: int, monsters: Array[Monster]) -> BattleState:
	var st := BattleState.create(TestFixtures.generated_team(mercs, MERC_LEVEL), monsters, TestFixtures.exterior_field())
	st.hunt_opening = false
	return st


#Runs one battle; returns its lines with the result and the sanity of every combatant attached.
static func _battle(state: BattleState) -> Dictionary:
	var lines: Array[String] = []
	var result: Dictionary = await AutoBattle.run_battle(state, func(l: String) -> void: lines.append(l), "Hunt")
	var sane: bool = true
	var bad: Array[String] = []
	var everyone: Array[Battler] = []
	for team: Variant in state.teams:
		everyone.append_array(team)
	for b: Battler in everyone:
		var cap: int = int(b.stats.get("maximum_hit_points", 0))
		if b.current_hp > cap or (b.current_hp < 0 and not b.is_dead):
			sane = false
			bad.append("%s hp=%d/%d" % [b.merc_name, b.current_hp, cap])
	return {"lines": "\n".join(lines), "result": result, "sane": sane, "bad": bad}


#A decisive end: a winner, before the round cap, with no stalemate line.
static func _ended(run: Dictionary, max_rounds: int) -> bool:
	var result: Dictionary = run["result"]
	var rounds: int = int(result.get("rounds", 0))
	return int(result.get("winner", -1)) >= 0 and rounds > 0 and rounds < max_rounds \
		and not String(run["lines"]).contains("Stalemate:")


#The battle text with its color tags removed, so names read as plain words.
static func plain(text: String) -> String:
	var tags := RegEx.create_from_string("\\[/?color[^\\]]*\\]")
	return tags.sub(text, "", true)


#actor, when set, is the name the action line must carry.
static func _check_runs(res: Dictionary, label: String, runs: Array[Dictionary], used: String,
		actor: String = "") -> void:
	var max_rounds: int = AutoBattle.MAX_ROUNDS
	var ended: bool = true
	var sane: bool = true
	var seen: bool = false
	var bad: Array[String] = []
	var stalled: Array[String] = []
	var needle: String = (actor + " uses " + used) if actor != "" else ("uses " + used)
	for run: Dictionary in runs:
		if not _ended(run, max_rounds):
			ended = false
			stalled.append(" / ".join(plain(String(run["lines"])).split("\n").slice(-6)))
		sane = sane and bool(run["sane"])
		bad.append_array(run["bad"])
		seen = seen or plain(String(run["lines"])).contains(needle)
	TestFixtures.check(res, label + " battles end with a winner inside the round limit", ended,
		str(runs.map(func(r: Dictionary) -> Dictionary: return r["result"])) + " " + str(stalled))
	TestFixtures.check(res, label + " hit points stay inside their bounds", sane, str(bad))
	TestFixtures.check(res, label + " " + (actor if actor != "" else "monsters") + " use " + used, seen)


static func _case_single(res: Dictionary) -> void:
	var runs: Array[Dictionary] = []
	var ap_ok: bool = true
	for s: int in SINGLE_SEEDS:
		seed(s)
		var pack: Array[Monster] = _pack(_wolf(), 1)
		var state: BattleState = _state(2, pack)
		ap_ok = ap_ok and pack[0].battle_ap == 3
		runs.append(await _battle(state))
	TestFixtures.check(res, "a lone monster gets one AP more than the mercs it faces", ap_ok)
	_check_runs(res, "lone wolf", runs, "Claw Attack")


static func _case_group(res: Dictionary) -> void:
	var runs: Array[Dictionary] = []
	var poisoned: bool = false
	for s: int in SEEDS:
		seed(s)
		var pack: Array[Monster] = _pack(_spider(), 3)
		runs.append(await _battle(_state(3, pack)))
		poisoned = poisoned or String(runs[-1]["lines"]).contains("fails to resist Poisoned")
	_check_runs(res, "spider group", runs, "Venom Bite")
	TestFixtures.check(res, "spider group bites leave a merc Poisoned", poisoned)


static func _case_movers(res: Dictionary) -> void:
	var probe: Monster = _pack(_wyrm(), 1)[0]
	TestFixtures.check(res, "a size 16 burrower covers a 6 pace footprint and digs",
		probe.footprint_paces() == 6 and int(probe.stats.get("burrow", 0)) > 0,
		"paces=%d burrow=%s" % [probe.footprint_paces(), str(probe.stats.get("burrow"))])
	var runs: Array[Dictionary] = []
	for s: int in SEEDS:
		seed(s)
		runs.append(await _battle(_state(3, _pack(_wyrm(), 1))))
	_check_runs(res, "large burrower", runs, "Claw Attack", probe.merc_name)
	runs.clear()
	for s: int in SEEDS:
		seed(s)
		runs.append(await _battle(_state(2, _pack(_elemental(), 2))))
	_check_runs(res, "elemental pair", runs, "Claw Attack")


static func _case_area(res: Dictionary) -> void:
	var flier: Monster = _pack(_imp(), 1)[0]
	TestFixtures.check(res, "a fly only imp moves as a flier and has no walk", flier.is_flying()
		and not bool(_imp().movement.get("walk", true)), str(_imp().movement))
	var runs: Array[Dictionary] = []
	for s: int in SEEDS:
		seed(s)
		var state: BattleState = _clustered(_pack(_imp(), 2), [] as Array[Monster])
		runs.append(await _battle(state))
	_check_runs(res, "flying fire imp", runs, "Fireball", flier.merc_name)
	seed(SEEDS[0])
	var fireball: EffectAction = ActionSheet.action("Fireball") as EffectAction
	var imp: Monster = _pack(_imp(), 1)[0]
	var state: BattleState = _clustered([imp] as Array[Monster], [] as Array[Monster])
	var open: Dictionary = TargetSpec.best_point(imp, fireball.target_spec, state)
	TestFixtures.check(res, "the fireball point covers the whole cluster",
		not open.is_empty() and (open["members"] as Array).size() == 3, str(open.get("members", [])))
	var hits: Array[Battler] = []
	hits.assign(open.get("members", []))
	var blast: String = "
".join(EffectExecutor.resolve(imp, fireball, hits, state, 0, {"weapon_action_taken": false}))
	TestFixtures.check(res, "one fireball reaches more than one merc in a cluster", _fire_victims(blast) >= 2,
		plain(blast))
	var wolf: Monster = _pack(_wolf(), 1)[0]
	state = _clustered([imp] as Array[Monster], [wolf] as Array[Monster])
	var shared: Dictionary = TargetSpec.best_point(imp, fireball.target_spec, state)
	TestFixtures.check(res, "an ally in the blast lowers the area payoff",
		not shared.is_empty() and int(shared["score"]) < int(open["score"]), "%s vs %s" % [shared.get("score"),
		open.get("score")])


#Three mercs on adjacent cells, the casters eight paces off and any packmates inside the cluster.
static func _clustered(casters: Array[Monster], packmates: Array[Monster]) -> BattleState:
	var monsters: Array[Monster] = casters.duplicate()
	monsters.append_array(packmates)
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(3, MERC_LEVEL)
	var state: BattleState = BattleState.create(mercs, monsters, TestFixtures.exterior_field())
	state.hunt_opening = false
	var merc_cells: Array[Vector2i] = [Vector2i(10, 10), Vector2i(11, 10), Vector2i(10, 11)]
	for i: int in range(mercs.size()):
		TestFixtures.place(state, mercs[i], merc_cells[i])
	for i: int in range(casters.size()):
		TestFixtures.place(state, casters[i], Vector2i(10 + i, 18))
	for i: int in range(packmates.size()):
		TestFixtures.place(state, packmates[i], Vector2i(11 + i, 11))
	return state


#Most distinct creatures one Fireball reached: names on its damage and avoid lines before the next action.
static func _fire_victims(text: String) -> int:
	var best: int = 0
	var names: Dictionary = {}
	var inside: bool = false
	for raw: String in text.split("\n"):
		var line: String = plain(raw).strip_edges()
		if line.contains(" uses "):
			inside = line.contains("uses Fireball")
			names.clear()
		elif inside and line == "":
			inside = false
		elif inside:
			var who: String = ""
			if line.contains(" avoids part of the blast") or line.contains(" avoids Fireball"):
				who = line.get_slice(" avoids", 0)
			elif line.contains(" Fire v "):
				who = line.get_slice(" Fire v ", 1).get_slice(" ", 0)
			if who != "":
				names[who] = true
				best = maxi(best, names.size())
	return best
