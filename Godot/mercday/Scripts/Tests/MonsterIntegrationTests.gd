class_name MonsterIntegrationTests

#Monsters through the contract path: the opponent request monster source, the Slay the Monster team, the target
#knowledge boosts, the log lines, the Builder pick list and one full battle event.
#Run: godot --headless --path . -- --monster-integration-tests

const SEED: int = 4242
const PARTY_LEVEL: int = 5


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved_log: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	var loaded: bool = MonsterSheet.load_sheet(HarnessMonsterHunt.SAMPLE_SHEET, false)
	TestFixtures.check(res, "the sample monster sheet loads clean", loaded and MonsterSheet.defs().size() == 4,
		"%d defs, errors %s" % [MonsterSheet.defs().size(), str(MonsterSheet.errors())])
	if loaded:
		_case_defs(res)
		_case_generate(res)
		_case_stars(res)
		_case_fallback(res)
		_case_target_request(res)
		_case_team_builder(res)
		_case_knowledge(res)
		_case_target_warnings(res)
		_case_odds(res)
		_case_log_and_speed(res)
		_case_award(res)
		await _case_pick_list(res)
		await _case_battle(res)
	_case_empty_sheet(res)
	MonsterSheet.reset()
	EncounterLogger.suppressed = saved_log
	return TestFixtures.summarize(res, "MONSTER INTEGRATION")


static func _party(count: int = 3) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = []
	for i: int in range(count):
		team.append(TestFixtures.fixed_merc("Hunter %d" % i, {"level": float(PARTY_LEVEL)}, true))
	return team


static func _request(type_name: String, monster_name: String = "", count: int = 1) -> OpponentRequest:
	var req := OpponentRequest.new()
	req.monster_type = type_name
	req.monster_name = monster_name
	req.wants_monster = true
	req.count = count
	req.party = _party()
	req.difficulty = 3.0
	req.tag = "MonsterIntegration"
	return req


static func _kinds(defs: Array[MonsterDef]) -> String:
	var names: Array[String] = []
	for def: MonsterDef in defs:
		names.append(def.kind)
	return ", ".join(names)


static func _names(team: Array[Battler]) -> String:
	return ", ".join(ContractRun.new().merc_names(team))


static func _levels(team: Array[Battler]) -> Array[int]:
	var out: Array[int] = []
	for member: Battler in team:
		out.append(int(member.stats.get("level", 0)))
	return out


static func _is_kind(team: Array[Battler], kind: String) -> bool:
	return team.size() == 1 and team[0] is Monster and (team[0] as Monster).kind == kind


static func _case_defs(res: Dictionary) -> void:
	var beast: String = _kinds(OpponentGenerator.monster_defs(_request("Beast")))
	TestFixtures.check(res, "a creature type request draws every kind of that type", beast == "Grey Wolf, Dire Boar",
		beast)
	var named: String = _kinds(OpponentGenerator.monster_defs(_request("", "dire boar")))
	TestFixtures.check(res, "a named request draws that kind alone in any letter case", named == "Dire Boar", named)
	var crossed: String = _kinds(OpponentGenerator.monster_defs(_request("Undead", "Dire Boar")))
	TestFixtures.check(res, "a named kind outside the requested type draws nothing", crossed == "", crossed)
	var every: Array[MonsterDef] = OpponentGenerator.monster_defs(_request(ContractTarget.PICK_ALL))
	TestFixtures.check(res, "an all request draws every sheet kind", every.size() == 4, _kinds(every))
	var low: OpponentRequest = _request("Beast")
	low.level_max = 2
	var banded: String = _kinds(OpponentGenerator.monster_defs(low))
	TestFixtures.check(res, "the request level band drops a kind whose Level Min sits above it",
		banded == "Grey Wolf", banded)
	var high: OpponentRequest = _request("Beast")
	high.level_min = 31
	var floored: String = _kinds(OpponentGenerator.monster_defs(high))
	TestFixtures.check(res, "the request level band drops a kind whose Level Max sits below it",
		floored == "Grey Wolf", floored)
	var plain := OpponentRequest.new()
	TestFixtures.check(res, "a request with no monster field wants no monsters",
		not OpponentGenerator.wants_monsters(plain) and OpponentGenerator.monster_defs(plain).is_empty())


static func _case_generate(res: Dictionary) -> void:
	var first: Array[Battler] = OpponentGenerator.generate_battlers(_request("Beast", "", 3), TestFixtures.rng(SEED))
	var second: Array[Battler] = OpponentGenerator.generate_battlers(_request("Beast", "", 3), TestFixtures.rng(SEED))
	var beasts: bool = first.size() == 3
	for member: Battler in first:
		beasts = beasts and member is Monster and member.creature_types.has("Beast")
	TestFixtures.check(res, "generate_battlers builds monsters of the requested type", beasts, _names(first))
	TestFixtures.check(res, "one seed draws the same kinds and levels",
		_names(first) == _names(second) and _levels(first) == _levels(second),
		"%s %s vs %s %s" % [_names(first), str(_levels(first)), _names(second), str(_levels(second))])
	var undead: Array[Battler] = OpponentGenerator.generate_battlers(_request("Undead"), TestFixtures.rng(SEED))
	TestFixtures.check(res, "an undead request builds the undead kind with no campaign uid",
		_is_kind(undead, "Grave Walker") and undead[0].campaign_uid() <= 0, _names(undead))
	var wolf: MonsterDef = MonsterSheet.def_named("Grey Wolf")
	var counted: OpponentRequest = _request("Beast", "", -1)
	counted.count_formula = "2"
	var pair: Array[Monster] = OpponentGenerator.generate_monsters(counted, wolf, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a count of -1 reads the count formula", pair.size() == 2 and counted.resolved_count == 2,
		"%d monsters, resolved %d" % [pair.size(), counted.resolved_count])
	var blank: OpponentRequest = _request("Beast", "", -1)
	var single: Array[Monster] = OpponentGenerator.generate_monsters(blank, wolf, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a blank count formula builds one monster", single.size() == 1, str(single.size()))
	TestFixtures.check(res, "a missing request or kind builds no monster",
		OpponentGenerator.generate_monsters(null, wolf).is_empty()
		and OpponentGenerator.generate_monsters(_request("Beast"), null).is_empty())


static func _case_stars(res: Dictionary) -> void:
	var wolf: MonsterDef = MonsterSheet.def_named("Grey Wolf")
	var detail: Array[String] = []
	var rising: bool = true
	var matches: bool = true
	var last: int = -1
	for stars: int in [1, 2, 3, 4, 5]:
		var req: OpponentRequest = _request("", "Grey Wolf")
		req.difficulty = float(stars)
		var made: Array[Battler] = OpponentGenerator.generate_battlers(req, TestFixtures.rng(SEED))
		var level: int = _levels(made)[0] if made.size() == 1 else -1
		var want: int = MonsterLevel.levels_for(wolf, req.party, req.difficulty, 1)[0]
		matches = matches and level == want
		rising = rising and level >= last
		last = level
		detail.append("%d stars L%d want L%d" % [stars, level, want])
	TestFixtures.check(res, "contract stars set the monster level and more stars never lower it",
		matches and rising and last > MonsterLevel.levels_for(wolf, _party(), 1.0, 1)[0], ", ".join(detail))
	var group: OpponentRequest = _request("", "Grey Wolf", 3)
	group.difficulty = 4.0
	var pack: Array[Battler] = OpponentGenerator.generate_battlers(group, TestFixtures.rng(SEED))
	var total: int = 0
	for level: int in _levels(pack):
		total += level
	var score: int = MonsterLevel.group_score(PARTY_LEVEL * 3, 3, 4.0)
	TestFixtures.check(res, "a group combined level plus its count reaches the group score",
		pack.size() == 3 and total + pack.size() == score, "levels %s, score %d" % [str(_levels(pack)), score])
	var boar: OpponentRequest = _request("", "Dire Boar")
	boar.difficulty = 1.0
	boar.party = []
	var clamped: Array[Battler] = OpponentGenerator.generate_battlers(boar, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a kind Level Min clamps a low star level", _levels(clamped) == ([3] as Array[int]),
		str(_levels(clamped)))


static func _case_fallback(res: Dictionary) -> void:
	var req: OpponentRequest = _request("Plant")
	req.fixed_level = 4
	var built: Array[Battler] = OpponentGenerator.generate_battlers(req, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a type with no sheet kind falls back to the merc source",
		built.size() == 1 and built[0] is MercenaryData and _levels(built) == ([4] as Array[int]), str(_levels(built)))
	var mercs := OpponentRequest.new()
	mercs.count = 2
	mercs.fixed_level = 3
	var plain: Array[Battler] = OpponentGenerator.generate_battlers(mercs, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a request with no monster field builds mercs",
		plain.size() == 2 and plain[0] is MercenaryData and plain[1] is MercenaryData, _names(plain))


static func _case_target_request(res: Dictionary) -> void:
	var contract := ContractData.new()
	contract.difficulty = 3.0
	var req: OpponentRequest = ContractTarget.request("monster:Undead:all", _party(), contract)
	TestFixtures.check(res, "a monster target cell asks for one monster of its type",
		req.wants_monster and req.monster_type == "Undead" and req.monster_name == "" and req.count == 1,
		"%s %s [%s] %d" % [req.wants_monster, req.monster_type, req.monster_name, req.count])
	var named: OpponentRequest = ContractTarget.request("monster:Beast:Dire Boar", _party(), contract)
	var made: Array[Battler] = OpponentGenerator.generate_battlers(named, TestFixtures.rng(SEED))
	TestFixtures.check(res, "a named target pick builds that kind",
		named.monster_name == "Dire Boar" and _is_kind(made, "Dire Boar"), _names(made))
	var npc: OpponentRequest = ContractTarget.request("npc:Bandit Leader", _party(), contract)
	TestFixtures.check(res, "an npc target wants no monsters", not OpponentGenerator.wants_monsters(npc))


static func _hunt(target: String) -> ContractRun:
	var contract := ContractData.new()
	contract.contract_name = "Monster Integration Hunt"
	contract.contract_type = "Monster Hunt"
	contract.difficulty = 3.0
	contract.contract_level = 4
	contract.target = target
	return ContractFixtures.contract_run(contract, _party())


static func _case_team_builder(res: Dictionary) -> void:
	var event: EventData = ContractLibrary.event(EnemyTeamBuilder.MONSTER_EVENT)
	if event == null:
		TestFixtures.check(res, "the Slay the Monster event loads", false, "event not found")
		return
	var undead: Array[Battler] = EnemyTeamBuilder.build(event, _hunt("monster:Undead:all"), 0)
	TestFixtures.check(res, "Slay the Monster builds one sheet monster of the target type",
		_is_kind(undead, "Grave Walker"), _names(undead))
	var walker: MonsterDef = MonsterSheet.def_named("Grave Walker")
	var want: int = MonsterLevel.levels_for(walker, _party(), 3.0, 1)[0]
	TestFixtures.check(res, "the hunted monster level comes from the contract stars",
		_levels(undead) == ([want] as Array[int]), "%s want %d" % [str(_levels(undead)), want])
	var any: Array[Battler] = EnemyTeamBuilder.build(event, _hunt(""), 0)
	TestFixtures.check(res, "Slay the Monster with no target draws any sheet kind",
		any.size() == 1 and any[0] is Monster, _names(any))
	var plant_run: ContractRun = _hunt("monster:Plant:all")
	var req: OpponentRequest = EnemyTeamBuilder.request_for(event, plant_run.living_team(), plant_run.contract,
		3.0, "", 0)
	var plant: Array[Battler] = EnemyTeamBuilder.build(event, plant_run, 0)
	var formula: String = ContractLibrary.config().monster_level_formula
	TestFixtures.check(res, "a target type with no sheet kind falls back to a merc-built foe on the config formula",
		plant.size() >= 1 and plant[0] is MercenaryData and req.level_formula == formula,
		"%s [%s]" % [_names(plant), req.level_formula])
	var beast_run: ContractRun = _hunt("monster:Beast:all")
	var stars: OpponentRequest = EnemyTeamBuilder.request_for(event, beast_run.living_team(), beast_run.contract,
		3.0, "", 0)
	TestFixtures.check(res, "a target type with sheet kinds leaves the level to the stars",
		stars.level_formula == "" and stars.monster_type == "Beast", stars.level_formula)
	var mercs_only: Array[MercenaryData] = EnemyTeamBuilder.build_mercs(event, _hunt("monster:Undead:all"), 0)
	TestFixtures.check(res, "the merc-only team view drops monsters", mercs_only.is_empty(), str(mercs_only.size()))


static func _case_knowledge(res: Dictionary) -> void:
	var expect: Dictionary = {}
	for knowledge: String in MonsterKnowledge.for_type("Beast"):
		if DataManager.knowledges.has(knowledge):
			expect[knowledge] = MonsterKnowledge.TARGET_BOOST_PCT
	var got: Dictionary = MonsterKnowledge.target_boosts("monster:Beast:all")
	TestFixtures.check(res, "a monster target recommends its type knowledges at the top percent",
		not got.is_empty() and got == expect, str(got))
	var warden: MonsterDef = MonsterSheet.def_named("Stone Warden")
	var kind_expect: Dictionary = {}
	for knowledge: String in MonsterKnowledge.for_def(warden):
		if DataManager.knowledges.has(knowledge):
			kind_expect[knowledge] = MonsterKnowledge.TARGET_BOOST_PCT
	var named: Dictionary = MonsterKnowledge.target_boosts("monster:Assembly:Stone Warden")
	var assembly: Dictionary = MonsterKnowledge.target_boosts("monster:Assembly:all")
	TestFixtures.check(res, "a named pick recommends the knowledges of every type of its kind",
		named.size() > assembly.size() and named == kind_expect and named.has("Elemental")
		and not assembly.has("Elemental"), "%s vs %s" % [str(named), str(assembly)])
	var crossed: Dictionary = MonsterKnowledge.target_boosts("monster:Beast:Stone Warden")
	TestFixtures.check(res, "a named pick of another type recommends the cell type knowledges",
		crossed == got, str(crossed))
	TestFixtures.check(res, "an npc or blank target recommends no knowledge",
		MonsterKnowledge.target_boosts("npc:Bandit Leader").is_empty() and MonsterKnowledge.target_boosts("").is_empty())
	if got.is_empty():
		return
	var key: String = str(got.keys()[0])
	var contract := ContractData.new()
	contract.target = "monster:Beast:all"
	contract.knowledge_boosts = {key: 5.0, "Unrelated Lore": 10.0}
	MonsterKnowledge.add_target_boosts(contract)
	var lifted: bool = (float(contract.knowledge_boosts.get(key, 0.0)) == MonsterKnowledge.TARGET_BOOST_PCT
		and float(contract.knowledge_boosts.get("Unrelated Lore", 0.0)) == 10.0)
	contract.knowledge_boosts[key] = 20.0
	MonsterKnowledge.add_target_boosts(contract)
	TestFixtures.check(res, "the target boost lifts a lower sheet percent and keeps a higher one",
		lifted and float(contract.knowledge_boosts[key]) == 20.0, str(contract.knowledge_boosts))


static func _case_target_warnings(res: Dictionary) -> void:
	var cases: Array[Array] = [
		["monster:Beast:all", ""],
		["monster:all:Grave Walker", ""],
		["monster:Beast:grey wolf", ""],
		["monster:Beest:all", "unknown creature type Beest"],
		["monster:Plant:all", "no Monsters.tsv kind of type Plant"],
		["monster:Beast:Lich King", "no Monsters.tsv kind named Lich King"],
		["monster:Undead:Dire Boar", "Dire Boar is no Undead"],
		["monster:", "monster needs a creature type"],
	]
	for entry: Array in cases:
		var warnings: Array[String] = ContractDataValidator._target_warnings(str(entry[0]), 2)
		var want: String = str(entry[1])
		var ok: bool = warnings.is_empty() if want == "" else (warnings.size() == 1 and warnings[0].contains(want))
		TestFixtures.check(res, "the validator reads target %s" % entry[0], ok, str(warnings))


#The odds proxies for a hunt take the level and the Defend Reduction the stars give the hunted kind.
static func _case_odds(res: Dictionary) -> void:
	var event: EventData = ContractLibrary.event(EnemyTeamBuilder.MONSTER_EVENT)
	if event == null:
		TestFixtures.check(res, "the odds case has its event", false)
		return
	var run: ContractRun = _hunt("monster:Beast:Grey Wolf")
	var model := OddsModel.new()
	model.contract = run.contract
	var req: OpponentRequest = EnemyTeamBuilder.request_for(event, _party(), run.contract, run.contract.difficulty,
		model.event_config(), 0)
	var per_call: int = OpponentFormula.eval_count(req.count_formula, OpponentGenerator.context(req), "Odds")
	var want: Array[int] = MonsterLevel.levels_for(MonsterSheet.def_named("Grey Wolf"), _party(),
		run.contract.difficulty, maxi(1, per_call))
	var samples: Array[MercenaryData] = OddsEstimator.enemy_unit_samples(model, _party(), event,
		TestFixtures.rng(SEED))
	var levels: Array[int] = []
	var matched: bool = not samples.is_empty()
	for merc: MercenaryData in samples:
		var level: int = int(merc.stats.get("level", 0))
		levels.append(level)
		matched = matched and want.has(level)
	TestFixtures.check(res, "the hunt odds proxies take the star level of the hunted kind", matched,
		"levels %s want %s" % [str(levels), str(want)])
	var low: MercenaryData = TestFixtures.sheet_merc("Low Proxy", 5.0, {"size": 10})
	var size: float = float(low.max_stats.get("size", 0))
	var merc_dice: int = int(low.stats.get("defend_reduction", 0))
	OddsEstimator._defend_as_monster(low, 1.0)
	var top: MercenaryData = TestFixtures.sheet_merc("Top Proxy", 5.0, {"size": 10})
	OddsEstimator._defend_as_monster(top, 5.0)
	TestFixtures.check(res, "an odds proxy defends with the monster dice at 1 star and the merc dice at 5",
		int(low.stats.get("defend_reduction", 0)) == merc_dice - (MonsterStats.defend_reduction(size, 5.0)
		- MonsterStats.defend_reduction(size, 1.0)) and int(top.stats.get("defend_reduction", 0)) == merc_dice,
		"size %d merc %d at 1 star %d at 5 stars %d" % [int(size), merc_dice,
		int(low.stats.get("defend_reduction", 0)), int(top.stats.get("defend_reduction", 0))])


static func _case_log_and_speed(res: Dictionary) -> void:
	var wolf: Monster = MonsterGenerator.generate(MonsterSheet.def_named("Grey Wolf"), 6)
	var line: String = ContractLog.merc_line(wolf)
	TestFixtures.check(res, "the log line names the monster, its level, kind and types",
		line == "Grey Wolf L6 monster Grey Wolf [Beast]", line)
	wolf.trait_names.assign(["Brave", "Keen"])
	wolf.description = "Hunts in packs."
	var traited: String = ContractLog.merc_line(wolf)
	TestFixtures.check(res, "a monster log line lists its sheet traits and its note reads the description",
		traited.ends_with("[Beast] traits: Brave, Keen") and ContractLog.monster_note(wolf) == "Hunts in packs."
		and ContractLog.monster_note(_party(1)[0]) == "", traited)
	var merc_line: String = ContractLog.merc_line(_party(1)[0])
	TestFixtures.check(res, "a merc log line keeps name and level",
		merc_line.begins_with("Hunter 0 L%d " % PARTY_LEVEL), merc_line)
	var speed: float = ChaseResolver.side_speed([wolf])
	var own: float = float(wolf.stats.get("speed", 0)) + float(wolf.stats.get("pace", 1))
	TestFixtures.check(res, "a monster counts toward its side chase speed", is_equal_approx(speed, own),
		"%.2f want %.2f" % [speed, own])


static func _case_award(res: Dictionary) -> void:
	var dead: Monster = MonsterGenerator.generate(MonsterSheet.def_named("Grey Wolf"), PARTY_LEVEL)
	dead.current_hp = 0
	var team: Array[MercenaryData] = _party(1)
	var want: int = ExperienceSystem.enemy_xp(ExperienceSystem.current_level(team[0]), PARTY_LEVEL)
	var award: Array[String] = ExperienceSystem.award_encounter(team, [dead], {team[0]: {dead: 5}}, "Hunt")
	var needle: String = "Grey Wolf L%d hit %d" % [PARTY_LEVEL, want]
	TestFixtures.check(res, "a monster kill pays the level-matched enemy xp",
		want > 0 and TestFixtures.count_lines(award, needle) > 0, "want %d, %s" % [want, str(award)])
	var standing: Monster = MonsterGenerator.generate(MonsterSheet.def_named("Grey Wolf"), PARTY_LEVEL)
	var none: Array[String] = ExperienceSystem.award_encounter(_party(1), [standing], {}, "Hunt")
	TestFixtures.check(res, "a standing monster pays no xp", none.is_empty(), str(none))


static func _case_pick_list(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var host := Control.new()
	host.size = Vector2(1280, 720)
	tree.root.add_child(host)
	var page := TargetPage.new()
	await BuilderPageTests._mount(host, page)
	var draft := ContractDraft.new()
	draft.target = "monster:Beast:Dire Boar"
	page.load_draft(draft)
	var keys: String = ",".join(BuilderPageTests._keys(page.pick_dropdown))
	TestFixtures.check(res, "the Monster pick lists all then the sheet kinds of the type",
		keys == "all,Grey Wolf,Dire Boar" and String(page.pick_dropdown.selected) == "Dire Boar"
		and not page.pick_dropdown.disabled, "%s / %s" % [keys, page.pick_dropdown.selected])
	page.type_dropdown.select(&"Undead", true)
	keys = ",".join(BuilderPageTests._keys(page.pick_dropdown))
	TestFixtures.check(res, "a type change relists the picks and drops a kind of another type",
		keys == "all,Grave Walker" and String(page.pick_dropdown.selected) == ContractTarget.PICK_ALL,
		"%s / %s" % [keys, page.pick_dropdown.selected])
	draft.target = "monster:Beast:dire boar"
	page.load_draft(draft)
	TestFixtures.check(res, "a pick in other letter case selects the sheet kind",
		String(page.pick_dropdown.selected) == "Dire Boar", String(page.pick_dropdown.selected))
	draft.target = "monster:Beast:All"
	page.load_draft(draft)
	keys = ",".join(BuilderPageTests._keys(page.pick_dropdown))
	TestFixtures.check(res, "an All pick in any letter case selects all with no missing row",
		keys == "all,Grey Wolf,Dire Boar" and String(page.pick_dropdown.selected) == ContractTarget.PICK_ALL, keys)
	draft.target = "monster:Undead:Lich King"
	page.load_draft(draft)
	keys = ",".join(BuilderPageTests._keys(page.pick_dropdown))
	TestFixtures.check(res, "a pick the sheet lacks stays listed as missing",
		keys == "all,Grave Walker,Lich King" and String(page.pick_dropdown.selected) == "Lich King", keys)
	draft.target = "monster:Plant:all"
	page.load_draft(draft)
	TestFixtures.check(res, "a type with no sheet kind leaves only all and disables the pick",
		BuilderPageTests._keys(page.pick_dropdown).size() == 1 and page.pick_dropdown.disabled)
	host.queue_free()
	await tree.process_frame


static func _case_battle(res: Dictionary) -> void:
	var event: EventData = ContractLibrary.event(EnemyTeamBuilder.MONSTER_EVENT)
	var places: Array[LocationData] = TestFixtures.wilderness_pool()
	if event == null or places.is_empty():
		TestFixtures.check(res, "the battle case has its event and a site", false)
		return
	seed(SEED)
	var lines: Array[String] = []
	var run: ContractRun = _hunt("monster:Beast:Grey Wolf")
	run.location = places[0]
	run.line_fn = func(line: String) -> void: lines.append(line)
	run.contract.assigned_primary_event = event.event_name
	var out: Dictionary = await BattleEventResolver.resolve(event, run)
	var foes: Array[Battler] = BattleEventResolver.last_enemies
	TestFixtures.check(res, "a Slay the Monster battle runs against the sheet monster",
		_is_kind(foes, "Grey Wolf") and int(out.get("winner", -1)) >= 0,
		"foes %s winner %d" % [_names(foes), int(out.get("winner", -1))])
	var enemy_line: String = ContractFixtures.first_with_prefix(lines, "ENEMY: ")
	TestFixtures.check(res, "the battle log names the monster kind and type",
		enemy_line.begins_with("ENEMY: Grey Wolf L") and enemy_line.ends_with(" monster Grey Wolf [Beast]"), enemy_line)
	var named: Array = out.get("enemies", [])
	TestFixtures.check(res, "the outcome names the monster as the enemy", named.size() == 1 and named[0] == "Grey Wolf",
		str(named))
	var tags: Array = run.target_record.get("tags", [])
	TestFixtures.check(res, "the target record carries the creature type of the monster", tags.has("beast"), str(tags))


static func _case_empty_sheet(res: Dictionary) -> void:
	var empty: bool = MonsterSheet.load_rows(MonsterSheet.COLUMNS, [] as Array[Dictionary], "Monsters.tsv", false)
	var event: EventData = ContractLibrary.event(EnemyTeamBuilder.MONSTER_EVENT)
	var built: Array[Battler] = []
	if event != null:
		built = EnemyTeamBuilder.build(event, _hunt("monster:Beast:all"), 0)
	TestFixtures.check(res, "a sheet with no rows keeps the merc-built foe",
		empty and MonsterSheet.defs().is_empty() and not built.is_empty() and built[0] is MercenaryData,
		"%d defs, %s" % [MonsterSheet.defs().size(), _names(built)])
