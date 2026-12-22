class_name MonsterBalanceTests

#The balance sweep tooling: the live roster reaches the sheet capabilities it fights with, the star anchor creatures
#hold their star levels, crews hold their casters, monster levels follow the star formula,
#the CSV and summary keep their shape and count the hunt opening.
#Run: godot --headless --path . -- --monster-balance-tests

const CREW_LEVELS: Array[int] = [5, 20, 40]
const CREW_SEEDS: Array[int] = [3, 11]
const STAR_LEVEL: int = 20
const END_REASONS: Array[String] = ["kill", "escape", "stalemate_no_target", "stalemate_idle", "round_cap"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved: bool = EncounterLogger.suppressed
	EncounterLogger.suppressed = true
	MonsterBalanceSheets.reset()
	var loaded: bool = ActionSheet.load_sheet(ActionSheet.PATH, false)
	loaded = MonsterSheet.load_sheet(MonsterSheet.PATH, false) and loaded
	var sheet_errors: Array[String] = ActionSheet.errors()
	sheet_errors.append_array(MonsterSheet.errors())
	TestFixtures.check(res, "the shipped Actions and Monsters sheets load clean", loaded, "; ".join(sheet_errors))
	if loaded:
		_case_files_current(res)
		var parsed: Array[Dictionary] = _roster_rows()
		_case_kinds_and_targets(res, parsed)
		_case_damage(res, parsed)
		_case_inflict_remove(res, parsed)
		_case_react_decide(res, parsed)
		_case_monsters(res)
		_case_anchors(res)
		_case_crew(res)
		_case_star_formula(res)
		_case_spec_and_terrain(res)
		_case_pass_use(res)
		_case_escape_end(res)
		_case_stalemate_counter(res)
		_case_stalemate_draw(res)
		_case_report_draws(res)
		_case_hour_spec(res)
		_case_hunt_summary(res)
		await _case_csv(res)
		await _case_hunt_row(res)
		await _case_pack(res)
		_case_creatures_fled(res)
		await _case_dice_spec(res)
		_case_live_party(res)
		_case_flags(res)
		_case_decision_checks(res)
	MonsterBalanceSheets.reset()
	EncounterLogger.suppressed = saved
	return TestFixtures.summarize(res, "MONSTER BALANCE")


#The anchor sheets hold one row per anchor and the action rows they fight with, and read back cell for cell.
static func _case_files_current(res: Dictionary) -> void:
	var dir: String = "user://monster_balance_tests"
	TestFixtures.check(res, "the anchor sheets are written", MonsterBalanceGen.write(dir))
	TestFixtures.check(res, "the anchor sheet holds one Monsters row per anchor",
		MonsterBalanceGen.monster_rows().size() == MonsterBalanceGen.ANCHORS.size(),
		str(MonsterBalanceGen.monster_rows().size()))
	var named: Array[String] = []
	for def: MonsterDef in MonsterBalanceGen.anchor_defs():
		named.append_array(def.action_keys)
	var written: Array = MonsterBalanceGen.action_rows().map(func(r: Dictionary) -> String:
		return ActionTokens.norm(String(r.get("Action", ""))))
	TestFixtures.check(res, "the anchor action sheet holds every action an anchor names",
		not named.is_empty() and named.all(func(k: String) -> bool: return written.has(ActionTokens.norm(k))),
		str(named))
	for pair: Array in [[MonsterBalanceGen.ACTIONS_FILE, MonsterBalanceGen.action_rows(), ActionSheet.COLUMNS],
			[MonsterBalanceGen.MONSTERS_FILE, MonsterBalanceGen.monster_rows(), MonsterSheet.COLUMNS]]:
		var path: String = dir.path_join(String(pair[0]))
		var disk: Array[Dictionary] = TsvReader.load_header_rows(path)
		var built: Array = pair[1]
		var same: bool = disk.size() == built.size()
		for i: int in range(mini(disk.size(), built.size())):
			for column: String in pair[2]:
				same = same and str(disk[i].get(column, "")) == str((built[i] as Dictionary).get(column, ""))
		TestFixtures.check(res, "%s reads back as the shipped rows" % String(pair[0]), same,
			"disk=%d built=%d" % [disk.size(), built.size()])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))


#Parsed Actions rows some live creature names or joins by set, in sheet order.
static func _roster_rows() -> Array[Dictionary]:
	var keys: Dictionary = {}
	var sets: Dictionary = {}
	for def: MonsterDef in MonsterSheet.defs():
		for key: String in def.action_keys:
			keys[ActionTokens.norm(key)] = true
		for set_id: String in def.action_set_ids():
			sets[set_id] = true
	var out: Array[Dictionary] = []
	for row: Dictionary in ActionSheet.rows():
		if keys.has(String(row["key"])) or (row["sets"] as Array).any(func(s: String) -> bool: return sets.has(s)):
			out.append(row)
	return out


static func _case_kinds_and_targets(res: Dictionary, parsed: Array[Dictionary]) -> void:
	var kinds: Dictionary = {}
	for row: Dictionary in parsed:
		kinds[String(row["kind"]["value"])] = true
	for kind: String in ["pass", "special", "attack", "move", "effect", "multi"]:
		TestFixtures.check(res, "a live action has kind %s" % kind, kinds.has(kind))
	var t: Array = parsed.map(func(r: Dictionary) -> Dictionary: return r["target"])
	TestFixtures.check(res, "a live action targets a single enemy",
		t.any(func(x: Dictionary) -> bool: return x["pick"] == "enemy" and int(x["count"]) == 1))
	TestFixtures.check(res, "a live action targets self",
		t.any(func(x: Dictionary) -> bool: return x["pick"] == "self"))
	TestFixtures.check(res, "a live action targets a seen point",
		t.any(func(x: Dictionary) -> bool: return x["pick"] == "point" and bool(x["seen"])))
	TestFixtures.check(res, "a live area bursts from its user",
		t.any(func(x: Dictionary) -> bool: return x["area_from"] == "self"))
	TestFixtures.check(res, "live actions use both reach and range",
		t.any(func(x: Dictionary) -> bool: return x["reach"] != "")
		and t.any(func(x: Dictionary) -> bool: return int(x["range"]) > 0))
	TestFixtures.check(res, "a live action reaches as far as its weapon",
		t.any(func(x: Dictionary) -> bool: return x["reach"] == "weapon"))
	for mode: String in ["none", "nearest_enemy", "mover"]:
		TestFixtures.check(res, "a live action uses target mode %s" % mode,
			t.any(func(x: Dictionary) -> bool: return x["mode"] == mode))
	var gates: Dictionary = {}
	var flags: Dictionary = {}
	for row: Dictionary in parsed:
		gates.merge(row["require"]["require"])
		for flag: String in ActionTokens.FLAGS:
			if bool(row["flags"][flag]):
				flags[flag] = true
	TestFixtures.check(res, "a live action requires movement_blocked", gates.has("movement_blocked"),
		str(gates.keys()))
	for flag: String in ["dive", "charge", "shapeshift", "once_per_respite"]:
		TestFixtures.check(res, "a live action sets flag %s" % flag, flags.has(flag))


static func _case_damage(res: Dictionary, parsed: Array[Dictionary]) -> void:
	var atoms: Dictionary = {}
	var types: Dictionary = {}
	for row: Dictionary in parsed:
		for packet: Dictionary in row["damage"]["packets"]:
			types[String(packet["type"])] = true
			for term: Dictionary in packet["terms"]:
				atoms[String(term["atom"]["kind"])] = true
	for kind: String in ["weapon", "success"]:
		TestFixtures.check(res, "a live damage formula uses a %s term" % kind, atoms.has(kind))
	for damage_type: String in ["Impale", "Lacerate", "Strike"]:
		TestFixtures.check(res, "a live action deals %s damage" % damage_type, types.has(damage_type))


static func _case_inflict_remove(res: Dictionary, parsed: Array[Dictionary]) -> void:
	var inflicts: Array = []
	for row: Dictionary in parsed:
		inflicts.append_array(row["inflict"]["inflicts"])
	var has := func(pred: Callable) -> bool: return inflicts.any(pred)
	TestFixtures.check(res, "a live inflict lasts a duration",
		has.call(func(s: Dictionary) -> bool: return String(s["duration"]) != ""))
	for unit: String in ["round", "minute"]:
		TestFixtures.check(res, "a live inflict lasts some %ss" % unit,
			has.call(func(s: Dictionary) -> bool: return String(s["duration"]).to_lower().ends_with(" " + unit)))
	TestFixtures.check(res, "a live inflict names a resist",
		has.call(func(s: Dictionary) -> bool: return not (s["resist"] as Dictionary).is_empty()))
	for on: String in ["hit", "trade"]:
		TestFixtures.check(res, "a live inflict lands on %s" % on,
			has.call(func(s: Dictionary) -> bool: return s["on"] == on))
	TestFixtures.check(res, "a live inflict uses the default resist",
		has.call(func(s: Dictionary) -> bool: return bool(s["default"])))


static func _case_react_decide(res: Dictionary, parsed: Array[Dictionary]) -> void:
	var triggers: Dictionary = {}
	var facets: Dictionary = {}
	for row: Dictionary in parsed:
		triggers[String(row["react"]["trigger"])] = true
		for spec: Dictionary in row["decide"]["facets"]:
			facets[String(spec["class"])] = true
	TestFixtures.check(res, "a live action reacts to enemy_leaves_melee_range",
		triggers.has("enemy_leaves_melee_range"), str(triggers.keys()))
	TestFixtures.check(res, "live actions name at least six decide facets", facets.size() >= 6,
		str(facets.keys()))


static func _case_monsters(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = MonsterBalanceSheets.live_defs()
	TestFixtures.check(res, "the live roster loads", not defs.is_empty(), str(defs.size()))
	var types: Dictionary = {}
	var moves: Dictionary = {}
	var bands: Dictionary = {}
	var lists: Dictionary = {}
	var unbounded: bool = false
	for def: MonsterDef in defs:
		for t: String in def.creature_types:
			types[t] = true
		for key: String in MonsterDef.MOVEMENT_KEYS:
			if bool(def.movement.get(key, false)):
				moves[key] = true
		bands[MonsterFootprint.paces(def.size)] = true
		for list_name: String in MonsterDef.RESIST_VERBS:
			if not (def.get(list_name) as Array).is_empty():
				lists[list_name] = true
		unbounded = unbounded or def.level_max < 0
	for t: String in DataManager.creature_types:
		TestFixtures.check(res, "a live monster is a %s" % t, types.has(t))
	for key: String in MonsterDef.MOVEMENT_KEYS:
		TestFixtures.check(res, "a live monster can %s" % key, moves.has(key))
	for pace: int in [1, 2, 3, 4, 6, 8]:
		TestFixtures.check(res, "a live monster covers a %d pace footprint" % pace, bands.has(pace))
	for list_name: String in MonsterDef.RESIST_VERBS:
		TestFixtures.check(res, "a live monster lists %s" % list_name, lists.has(list_name))
	TestFixtures.check(res, "a live monster carries no level maximum", unbounded)
	var knowledge: bool = true
	for t: String in types:
		knowledge = knowledge and (t == "Hominid" or MonsterKnowledge.BY_TYPE.has(t))
	TestFixtures.check(res, "every live creature type sits in the knowledge map or is Hominid", knowledge)


#Each anchor's band holds the lone creature level of its star for every party size at one party level at least, and
#every anchor fits a 3 star party, so the pooled 3 star check runs no battle below range.
static func _case_anchors(res: Dictionary) -> void:
	var defs: Array[MonsterDef] = MonsterBalanceGen.anchor_defs()
	TestFixtures.check(res, "one live anchor loads per star rating 1, 3 and 5",
		defs.size() == 3 and MonsterBalanceGen.ANCHORS.keys() == [1, 3, 5], str(defs.size()))
	for star: int in MonsterBalanceGen.ANCHORS:
		var def: MonsterDef = MonsterSheet.def_named(String(MonsterBalanceGen.ANCHORS[star]))
		if def == null:
			continue
		var held: Array[int] = []
		for level: int in range(1, MonsterBalanceRunner.PARTY_LEVEL_TOP + 1):
			if BalanceCrew.SIZES.all(func(size: int) -> bool:
					return def.covers_level(MonsterLevel.group_score(level * size, size, float(star)) - 1)):
				held.append(level)
		TestFixtures.check(res, "the %d star anchor %s holds its star level for 3 to 5 mercs" % [star, def.kind],
			not held.is_empty(), "band %d..%d" % [def.level_min, def.level_max])
		var sizes: Dictionary = {}
		for pair: Array in MonsterBalanceRunner.fitting_pairs(def):
			sizes[int(pair[0])] = true
		var want: Array = [3, 4, 5]
		var got: Array = sizes.keys()
		got.sort()
		TestFixtures.check(res, "the %d star anchor %s fits 3 star parties of exactly %s mercs" % [star, def.kind, str(want)],
			got == want, str(got))
		var missing: Array = def.action_keys.filter(func(k: String) -> bool: return ActionSheet.row(k).is_empty())
		TestFixtures.check(res, "every action the %d star anchor names has a sheet row" % star, missing.is_empty(),
			str(missing))


static func _case_crew(res: Dictionary) -> void:
	TestFixtures.check(res, "the caster and non-caster tradition pools are both filled",
		not BalanceCrew.magic_traditions().is_empty() and not BalanceCrew.mundane_traditions().is_empty())
	for level: int in CREW_LEVELS:
		for s: int in CREW_SEEDS:
			seed(s)
			TestFixtures.reset_generator_rolls()
			var crew: Array[MercenaryData] = BalanceCrew.build(level)
			var levels_ok: bool = crew.all(func(m: MercenaryData) -> bool: return int(m.stats.get("level", 0)) == level)
			var geared: bool = crew.all(func(m: MercenaryData) -> bool: return m.equipped_weapon != null)
			TestFixtures.check(res, "a level %d crew (seed %d) is four mercs, two casters, all at its level" % [level, s],
				crew.size() == 4 and BalanceCrew.magic_count(crew) == 2 and levels_ok,
				"size=%d magic=%d" % [crew.size(), BalanceCrew.magic_count(crew)])
			TestFixtures.check(res, "a level %d crew (seed %d) carries generated gear" % [level, s], geared)


static func _case_star_formula(res: Dictionary) -> void:
	seed(5)
	TestFixtures.reset_generator_rolls()
	var crew: Array[MercenaryData] = BalanceCrew.build(STAR_LEVEL)
	var levels: Array[int] = []
	for def: MonsterDef in MonsterBalanceGen.anchor_defs():
		for star: int in MonsterBalanceRunner.DEFAULT_STARS:
			var want: int = MonsterLevel.levels_for(def, crew, float(star), 1)[0]
			var got: int = int(MonsterBalanceRunner.monster_for(def, crew, star).stats.get("level", 0))
			TestFixtures.check(res, "%s at %d stars takes the star formula level" % [def.kind, star], got == want,
				"got=%d want=%d" % [got, want])
	var open: MonsterDef = MonsterSheet.def_named(String(MonsterBalanceGen.ANCHORS[5]))
	var top_crew: Array[MercenaryData] = BalanceCrew.build(CREW_LEVELS[2])
	for star: int in MonsterBalanceRunner.DEFAULT_STARS:
		levels.append(int(MonsterBalanceRunner.monster_for(open, top_crew, star).stats.get("level", 0)))
	TestFixtures.check(res, "an unclamped monster rises in level with its stars",
		levels[0] < levels[1] and levels[1] < levels[2], str(levels))


static func _case_spec_and_terrain(res: Dictionary) -> void:
	var spec: Dictionary = MonsterBalanceRunner.parse_spec("20,stars=1,3,5,monsters=Thrall/Mammoth")
	TestFixtures.check(res, "the sweep spec reads count, stars and monsters",
		(spec["errors"] as Array).is_empty() and int(spec["count"]) == 20
		and spec["stars"] == [1, 3, 5] and (spec["monsters"] as Array).size() == 2, str(spec))
	TestFixtures.check(res, "a sweep spec with no count is refused",
		not (MonsterBalanceRunner.parse_spec("stars=5")["errors"] as Array).is_empty())
	TestFixtures.check(res, "a sweep spec with an unknown key is refused",
		not (MonsterBalanceRunner.parse_spec("5,levels=5..40")["errors"] as Array).is_empty())
	TestFixtures.check(res, "monster names match in any case, with underscores for spaces",
		MonsterBalanceSheets.live_defs(["thrall", "VALKYRIE", "mammoth"] as Array[String]).size() == 3
		and MonsterBalanceSheets.live_defs(["Two-Headed_Troll"] as Array[String]).size() == 1)
	TestFixtures.check(res, "battle slots rotate outdoor, cavern and forest",
		[0, 1, 2, 3].map(MonsterBalanceRunner.terrain_for) == ["outdoor", "cavern", "forest", "outdoor"])
	seed(9)
	var cavern: BattlefieldArea = MonsterBalanceRunner.field_for("cavern", 3)
	var forest: BattlefieldArea = MonsterBalanceRunner.field_for("forest", 3)
	var outdoor: BattlefieldArea = MonsterBalanceRunner.field_for("outdoor", 3)
	TestFixtures.check(res, "the cavern slot runs the cavern generator", cavern.is_cavern, cavern.area_name)
	TestFixtures.check(res, "the forest slot is the Forest area", forest.area_name == "Forest", forest.area_name)
	TestFixtures.check(res, "the outdoor slot is an open exterior", not outdoor.area_name.contains("Forest")
		and not outdoor.is_cavern and not outdoor.is_interior_map, outdoor.area_name)


#The use listener hears pass picks; the Merc Viewer tally leaves them out.
static func _case_pass_use(res: Dictionary) -> void:
	var heard: Array[String] = []
	var merc := MercenaryData.new()
	AutoBattle.use_listener = func(_b: Battler, action_name: String) -> void: heard.append(action_name)
	AutoBattle._count_action_use(merc, {"action_name": "Idle", "type": "pass"})
	AutoBattle.use_listener = Callable()
	TestFixtures.check(res, "a pass pick reaches the use listener but not the merc tally",
		heard == ["Idle"] and not merc.action_uses.has("Idle"), str(heard))


#A beaten monster that left the field alive ends the battle by escape, which the summary keeps out of kills.
static func _case_escape_end(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var beast: Monster = TestFixtures.monster("Runner", 5)
	var state: BattleState = BattleState.create(mercs, [beast] as Array[Monster], TestFixtures.exterior_field())
	AutoBattle._stalemate_end = ""
	beast.current_hp = maxi(1, beast.current_hp)
	beast.off_field = true
	TestFixtures.check(res, "a beaten side that fled alive ends the battle by escape",
		AutoBattle.end_reason(state) == "escape", AutoBattle.end_reason(state))
	beast.off_field = false
	beast.current_hp = 0
	beast.is_dead = true
	TestFixtures.check(res, "a beaten side that fell ends the battle by kill", AutoBattle.end_reason(state) == "kill")
	var row: Dictionary = {"party_won": true, "end": "escape", "rounds": 1, "merc_deaths": 0,
		"monster_hp_left_pct": 50.0, "monster_level": 5}
	var stats: Dictionary = MonsterBalanceReport.group_stats([row])
	var ends: Dictionary = stats.get("ends", {})
	TestFixtures.check(res, "an escape is tallied as an escape and never as a party win",
		int(ends.get("escape", 0)) == 1 and int(ends.get("stalemate", -1)) == 0
		and float(stats.get("win_pct", -1.0)) == 0.0, str(stats))
	_case_end_tally(res)


#Each end type is tallied apart; only a decisive victory counts toward either side's win rate.
static func _case_end_tally(res: Dictionary) -> void:
	var rows: Array[Dictionary] = []
	for cell: Array in [[0, "kill"], [1, "kill"], [0, "escape"], [0, "round_cap"], [1, "stalemate_idle"],
			[-1, "stalemate_no_target"], [0, "surrender"]]:
		rows.append({"monster": "Probe", "merc_level": 5, "stars": 3, "winner": cell[0], "party_won": cell[0] == 0,
			"end": cell[1], "rounds": 4, "merc_deaths": 0, "monster_hp_left_pct": 50.0, "monster_level": 5})
	var stats: Dictionary = MonsterBalanceReport.group_stats(rows)
	var ends: Dictionary = stats.get("ends", {})
	TestFixtures.check(res, "the report tallies every end type apart",
		ends == {"victory": 2, "escape": 1, "round_cap": 1, "stalemate": 2, "other": 1}, str(ends))
	TestFixtures.check(res, "the win rates count decisive victories only",
		is_equal_approx(float(stats["win_pct"]), 100.0 / 7.0) and is_equal_approx(float(stats["monster_win_pct"]), 100.0 / 7.0),
		str(stats))
	TestFixtures.check(res, "a default win by round cap or idle stalemate is no party victory",
		not MonsterBalanceReport.party_victory(rows[3]) and not MonsterBalanceReport.party_victory(rows[4])
		and MonsterBalanceReport.party_victory(rows[0]), "")
	var table: String = MonsterBalanceReport.summary_text(rows, 1.0)
	TestFixtures.check(res, "the summary prints the fight end tally",
		table.contains("Fight ends: victory 2, escape 1, round cap 1, stalemate 2, other 1")
		and table.contains("Pooled 3 star party wins: 1 of 7"), table)
	var line: String = MonsterBalanceReport.csv_line(rows[2])
	TestFixtures.check(res, "the CSV writes the end type", MonsterBalanceReport.CSV_COLUMNS.has("end_type")
		and line.split(",")[MonsterBalanceReport.CSV_COLUMNS.find("end_type")] == "escape", line)


static func _case_csv(res: Dictionary) -> void:
	var def: MonsterDef = MonsterSheet.def_named(String(MonsterBalanceGen.ANCHORS[1]))
	var rows: Array[Dictionary] = []
	rows.append(await MonsterBalanceRunner.battle(def, 5, 3, 0, 101, MonsterBalanceRunner.TERRAINS, false,
		MonsterBalanceRunner.HOUR_RANDOM, def.level_max))
	rows.append(await MonsterBalanceRunner.battle(def, 5, 3, 1, 102, MonsterBalanceRunner.TERRAINS, false))
	for row: Dictionary in rows:
		row.erase("staged_log")
		row["log"] = ""
	var lines: PackedStringArray = MonsterBalanceReport.csv_text(rows).strip_edges().split("\n")
	TestFixtures.check(res, "the CSV has a header and one line per battle", lines.size() == 3, str(lines.size()))
	TestFixtures.check(res, "the CSV header lists its columns in order", lines[0] == ",".join(MonsterBalanceReport.CSV_COLUMNS))
	var widths: bool = true
	for i: int in range(1, lines.size()):
		widths = widths and lines[i].split(",").size() == MonsterBalanceReport.CSV_COLUMNS.size()
	TestFixtures.check(res, "every CSV line has one cell per column", widths, lines[1] if lines.size() > 1 else "")
	var ends: Array = rows.map(func(r: Dictionary) -> String: return String(r.get("end", "")))
	TestFixtures.check(res, "battle rows name how the battle ended",
		ends.all(func(e: String) -> bool: return END_REASONS.has(e)), str(ends))
	TestFixtures.check(res, "battle rows record their seed and rotation slot",
		int(rows[0]["seed"]) == 101 and rows[1]["terrain"] == "cavern")
	var monster_acted: bool = not (rows[0]["monster_actions"] as Dictionary).is_empty() or bool(rows[0]["party_won"])
	TestFixtures.check(res, "battle rows tally the actions of both sides, a monster slain before its turn aside",
		not (rows[0]["merc_actions"] as Dictionary).is_empty() and monster_acted,
		"%s / %s, end %s, monster level %d" % [str(rows[0]["merc_actions"]), str(rows[0]["monster_actions"]),
		String(rows[0].get("end", "")), int(rows[0].get("monster_level", 0))])
	var table: String = MonsterBalanceReport.summary_text(rows, 1.0)
	TestFixtures.check(res, "the summary lists the group with its win rate and both histograms",
		table.contains(def.kind) and table.contains("merc actions:") and table.contains("monster actions:"))


#The no-target count resets when a battler closes on an enemy, holds while a runner has a reachable goal, and
#ends the battle after its tenth idle round; a step back and forth is not closing.
static func _case_stalemate_counter(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var foes: Array[MercenaryData] = TestFixtures.generated_team(1, 5)
	var state: BattleState = TestFixtures.battle_state(mercs, foes, TestFixtures.exterior_field())
	var m: MercenaryData = mercs[0]
	TestFixtures.place(state, m, Vector2i(2, 2))
	TestFixtures.place(state, foes[0], Vector2i(20, 20))
	GuiFixtures.fresh_flee()
	StalemateProgress.reset()
	AutoBattle.no_target_tick(state, true)
	AutoBattle._no_target_rounds = 9
	TestFixtures.place(state, m, Vector2i(4, 4))
	var ended: bool = AutoBattle.no_target_tick(state, false)
	TestFixtures.check(res, "closing on an enemy resets the no-target count",
		not ended and AutoBattle._no_target_rounds == 0, "rounds %d" % AutoBattle._no_target_rounds)
	TestFixtures.place(state, m, Vector2i(3, 3))
	AutoBattle.no_target_tick(state, false)
	TestFixtures.place(state, m, Vector2i(4, 4))
	AutoBattle.no_target_tick(state, false)
	TestFixtures.check(res, "stepping back to a distance already reached is not closing",
		AutoBattle._no_target_rounds == 2, "rounds %d" % AutoBattle._no_target_rounds)
	GuiFixtures.flee_on(m)
	FleeSystem.goal_cache[m] = {"round": state.round_number, "goal": Vector3i(0, 4, 0), "tier": 1}
	AutoBattle.no_target_tick(state, false)
	TestFixtures.check(res, "a runner with a reachable goal holds the count",
		AutoBattle._no_target_rounds == 2, "rounds %d" % AutoBattle._no_target_rounds)
	FleeSystem.goal_cache[m] = {"round": state.round_number, "goal": PathTargeter.NO_CELL, "tier": 0}
	AutoBattle.no_target_tick(state, false)
	TestFixtures.check(res, "a runner with no goal does not hold the count",
		AutoBattle._no_target_rounds == 3, "rounds %d" % AutoBattle._no_target_rounds)
	GuiFixtures.fresh_flee()
	StalemateProgress.reset()
	AutoBattle._no_target_rounds = 0
	var tenth := -1
	for i: int in range(1, 12):
		if AutoBattle.no_target_tick(state, false):
			tenth = i
			break
	TestFixtures.check(res, "ten idle rounds end the battle", tenth == 10, "ended on %d" % tenth)
	AutoBattle._no_target_rounds = 0


#A no-target stalemate ends as a party withdrawal: the creature side wins and the mercs are escaped.
static func _case_stalemate_draw(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var beast: Monster = TestFixtures.monster("Runner", 5)
	var state: BattleState = BattleState.create(mercs, [beast] as Array[Monster], TestFixtures.exterior_field())
	beast.current_hp = 1
	AutoBattle._stalemate_end = "stalemate_no_target"
	var lines: Array[String] = []
	AutoBattle._end_by_stalemate(state, func(l: String) -> void: lines.append(l), "stalemate")
	TestFixtures.check(res, "a no-target stalemate ends as a party escape",
		state.get_winner() == 1 and AutoBattle.end_reason(state) == "escape" and state.escaped.size() == 2,
		"winner %d escaped %d lines %s" % [state.get_winner(), state.escaped.size(), str(lines)])
	var idle: BattleState = BattleState.create(TestFixtures.generated_team(2, 5),
		[TestFixtures.monster("Runner", 5)] as Array[Monster], TestFixtures.exterior_field())
	(idle.teams[1][0] as Battler).current_hp = 1
	AutoBattle._stalemate_end = "stalemate_idle"
	AutoBattle._end_by_stalemate(idle, Callable(), "stalemate")
	TestFixtures.check(res, "an idle stalemate still awards the default win", idle.get_winner() == 0,
		"winner %d" % idle.get_winner())
	AutoBattle._stalemate_end = ""


#Draws are counted apart from party and monster wins, and the CSV carries a draw column.
static func _case_report_draws(res: Dictionary) -> void:
	var base: Dictionary = {"rounds": 10, "merc_deaths": 0, "monster_hp_left_pct": 50.0, "monster_level": 5}
	var rows: Array = []
	for w: int in [0, 1, -1, -1]:
		var row: Dictionary = base.duplicate()
		row["winner"] = w
		row["party_won"] = w == 0
		row["draw"] = w < 0
		row["end"] = "stalemate_no_target" if w < 0 else "kill"
		rows.append(row)
	var stats: Dictionary = MonsterBalanceReport.group_stats(rows)
	TestFixtures.check(res, "the report counts draws apart from party and monster wins",
		int(stats.get("draws", -1)) == 2 and is_equal_approx(float(stats.get("win_pct", 0.0)), 25.0)
		and is_equal_approx(float(stats.get("monster_win_pct", 0.0)), 25.0), str(stats))
	TestFixtures.check(res, "the CSV has a draw column", MonsterBalanceReport.CSV_COLUMNS.has("draw"))
	var spec: Dictionary = MonsterBalanceRunner.parse_spec("5,terrain=cavern")
	TestFixtures.check(res, "terrain= limits the sweep to the terrains named",
		(spec["errors"] as Array).is_empty() and spec["terrains"] == ["cavern"]
		and [0, 1, 2].map(func(n: int) -> String: return MonsterBalanceRunner.terrain_for(n, spec["terrains"]))
			== ["cavern", "cavern", "cavern"], str(spec))
	TestFixtures.check(res, "an unknown terrain is refused",
		not (MonsterBalanceRunner.parse_spec("5,terrain=swamp")["errors"] as Array).is_empty())


#hour= pins the battle hour or leaves it random; the random draw stays in the contract hours and off the global stream.
static func _case_hour_spec(res: Dictionary) -> void:
	TestFixtures.check(res, "the sweep hour is random by default",
		int(MonsterBalanceRunner.parse_spec("5")["hour"]) == MonsterBalanceRunner.HOUR_RANDOM)
	var pinned: Dictionary = MonsterBalanceRunner.parse_spec("5,hour=23")
	TestFixtures.check(res, "hour= pins the battle hour", (pinned["errors"] as Array).is_empty()
		and int(pinned["hour"]) == 23, str(pinned))
	TestFixtures.check(res, "hour=random reads as random",
		int(MonsterBalanceRunner.parse_spec("5,hour=random")["hour"]) == MonsterBalanceRunner.HOUR_RANDOM)
	TestFixtures.check(res, "an hour outside 0 to 23 is refused",
		not (MonsterBalanceRunner.parse_spec("5,hour=24")["errors"] as Array).is_empty()
		and not (MonsterBalanceRunner.parse_spec("5,hour=noon")["errors"] as Array).is_empty())
	var inside: bool = true
	var seen: Dictionary = {}
	for i: int in range(400):
		var hour: int = MonsterBalanceRunner.hour_for(7001 + i)
		inside = inside and hour >= MonsterBalanceRunner.HOUR_FIRST and hour <= MonsterBalanceRunner.HOUR_LAST
		seen[hour] = true
	TestFixtures.check(res, "a creature that never sleeps draws hours from 6 to 21 and reaches every one",
		inside and seen.size() == MonsterBalanceRunner.HOUR_LAST - MonsterBalanceRunner.HOUR_FIRST + 1, str(seen.keys()))
	TestFixtures.check(res, "the hour draw repeats for a seed",
		MonsterBalanceRunner.hour_for(42) == MonsterBalanceRunner.hour_for(42))
	seed(5)
	var plain: int = randi()
	seed(5)
	MonsterBalanceRunner.hour_for(5)
	TestFixtures.check(res, "the hour draw leaves the global random stream alone", randi() == plain)
	_case_waking_hours(res)


#The sweep fights each creature awake: a draw never lands in the sleep band or the hour before it.
static func _case_waking_hours(res: Dictionary) -> void:
	TestFixtures.check(res, "a diurnal creature wakes from 7 to 18",
		MonsterBalanceRunner.waking_hours("diurnal") == [7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18],
		str(MonsterBalanceRunner.waking_hours("diurnal")))
	TestFixtures.check(res, "a nocturnal creature wakes from 22 to 4",
		MonsterBalanceRunner.waking_hours("nocturnal") == [0, 1, 2, 3, 4, 22, 23],
		str(MonsterBalanceRunner.waking_hours("nocturnal")))
	for kind: String in MonsterDef.SLEEP_VALUES:
		var awake: bool = true
		var seen: Dictionary = {}
		for i: int in range(300):
			var hour: int = MonsterBalanceRunner.hour_for(9001 + i, kind)
			awake = awake and not MonsterHunt.in_sleep_band(kind, hour) and not MonsterHunt.near_bedtime(kind, hour)
			seen[hour] = true
		TestFixtures.check(res, "a %s creature is drawn only awake hours and every one of them" % kind,
			awake and seen.size() == MonsterBalanceRunner.waking_hours(kind).size(), str(seen.keys()))


#The summary counts sleeping monsters, spotted battles with their mean spot round, and the battle hours.
static func _case_hunt_summary(res: Dictionary) -> void:
	var base: Dictionary = {"monster": String(MonsterBalanceGen.ANCHORS[3]), "merc_level": 5, "stars": 3, "winner": 0, "party_won": true,
		"end": "kill", "rounds": 8, "merc_deaths": 0, "monster_hp_left_pct": 0.0, "monster_level": 5}
	var rows: Array[Dictionary] = []
	for cell: Array in [[true, 2, 7], [true, 4, 7], [false, -1, 20], [false, 3, 9]]:
		var row: Dictionary = base.duplicate()
		row["asleep"] = cell[0]
		row["spotted_round"] = cell[1]
		row["hour"] = cell[2]
		rows.append(row)
	var stats: Dictionary = MonsterBalanceReport.group_stats(rows)
	TestFixtures.check(res, "group stats count sleepers, spotted and unspotted battles",
		int(stats.get("asleep", -1)) == 2 and int(stats.get("spotted", -1)) == 3 and int(stats.get("unspotted", -1)) == 1
		and is_equal_approx(float(stats.get("spot_round", 0.0)), 3.0), str(stats))
	var none: Dictionary = MonsterBalanceReport.group_stats([base.duplicate()])
	TestFixtures.check(res, "a row with no hunt fields counts as awake and never spotted",
		int(none.get("asleep", -1)) == 0 and int(none.get("unspotted", -1)) == 1
		and float(none.get("spot_round", 0.0)) < 0.0, str(none))
	var table: String = MonsterBalanceReport.summary_text(rows, 1.0)
	TestFixtures.check(res, "the summary carries the hunt counts and the hour tally",
		table.contains("asleep") and table.contains("Hunt: 2 asleep, 3 spotted (mean round 3.0), 1 never spotted")
		and table.contains("Battle hours: 7:2;9:1;20:1"), table)
	for column: String in ["hour", "asleep", "spotted_round"]:
		TestFixtures.check(res, "the CSV has a %s column" % column, MonsterBalanceReport.CSV_COLUMNS.has(column))
	var line: String = MonsterBalanceReport.csv_line(rows[0])
	var cells: PackedStringArray = line.split(",")
	var at: Callable = func(column: String) -> String: return cells[MonsterBalanceReport.CSV_COLUMNS.find(column)]
	TestFixtures.check(res, "the CSV writes the hour, the sleep flag and the spot round",
		at.call("hour") == "7" and at.call("asleep") == "1" and at.call("spotted_round") == "2", line)


#A hunt battle reports its drawn hour, whether the monster slept and the round the party was spotted in;
#a battle without the hunt opening reports neither a sleep nor a spot.
static func _case_hunt_row(res: Dictionary) -> void:
	var def: MonsterDef = MonsterSheet.def_named(String(MonsterBalanceGen.ANCHORS[1]))
	var row: Dictionary = await MonsterBalanceRunner.battle(def, 5, 3, 1, 103)
	TestFixtures.check(res, "a hunt battle records the hour drawn for its seed",
		int(row.get("hour", -1)) == MonsterBalanceRunner.hour_for(103, def.sleep), str(row.get("hour")))
	var spot: int = int(row.get("spotted_round", -2))
	TestFixtures.check(res, "a hunt battle records a spot round inside the battle or -1",
		spot == -1 or (spot >= 1 and spot <= int(row.get("rounds", 0))), "spot %d rounds %d" % [spot, int(row.get("rounds", 0))])
	TestFixtures.check(res, "a hunt battle records the sleep outcome", row.get("asleep") is bool, str(row.get("asleep")))
	var pinned: Dictionary = await MonsterBalanceRunner.battle(def, 5, 3, 1, 104, MonsterBalanceRunner.TERRAINS, false, 22)
	TestFixtures.check(res, "a pinned hour reaches the battle and an open fight neither sleeps nor spots",
		int(pinned.get("hour", -1)) == 22 and not bool(pinned.get("asleep", true))
		and int(pinned.get("spotted_round", 0)) == -1, str([pinned.get("hour"), pinned.get("asleep"),
		pinned.get("spotted_round")]))


#A kind with a Pack Min above 1 fights that many members; a solo kind fights alone.
static func _case_pack(res: Dictionary) -> void:
	var pack_def: MonsterDef = null
	var solo_def: MonsterDef = null
	for def: MonsterDef in MonsterBalanceSheets.live_defs():
		if pack_def == null and def.pack_min >= 2:
			pack_def = def
		if solo_def == null and def.pack_min <= 1:
			solo_def = def
	TestFixtures.check(res, "the live roster holds a pack kind and a solo kind", pack_def != null and solo_def != null)
	if pack_def == null or solo_def == null:
		return
	var row: Dictionary = await MonsterBalanceRunner.battle(pack_def, 5, 3, 0, 105, MonsterBalanceRunner.TERRAINS,
		false)
	TestFixtures.check(res, "a pack kind fields its Pack Min members and the row still names the kind",
		int(row.get("pack", 0)) == pack_def.pack_min and row.get("monster") == pack_def.kind,
		"%s pack %s of %d" % [pack_def.kind, str(row.get("pack")), pack_def.pack_min])
	var solo: Dictionary = await MonsterBalanceRunner.battle(solo_def, 5, 3, 0, 106, MonsterBalanceRunner.TERRAINS, false)
	TestFixtures.check(res, "a solo kind fields one member", int(solo.get("pack", 0)) == 1,
		"%s pack %s" % [solo_def.kind, str(solo.get("pack"))])


#A battle counts the creatures that fled alive, not fleeing mercs; a fled creature leaves party_won to its own rule.
static func _case_creatures_fled(res: Dictionary) -> void:
	var mercs: Array[MercenaryData] = TestFixtures.generated_team(2, 5)
	var pack: Array[Monster] = [TestFixtures.monster("Runner", 5), TestFixtures.monster("Stayer", 5)]
	var state: BattleState = BattleState.create(mercs, pack, TestFixtures.exterior_field())
	var calm: Dictionary = MonsterBalanceRunner.outcome({"winner": 0, "end": "kill"}, state)
	TestFixtures.check(res, "a battle where no creature flees counts 0 fled and a kill is a party win",
		int(calm.get("creatures_fled", -1)) == 0 and bool(calm.get("party_won", false)), str(calm))
	var lines: Array[String] = []
	state.remove_from_field(pack[0], "fled", lines)
	state.remove_from_field(mercs[0], "fled", lines)
	var fled: Dictionary = MonsterBalanceRunner.outcome({"winner": 0, "end": "escape"}, state)
	TestFixtures.check(res, "a battle where one creature flees counts 1 fled and the escape is no party win",
		int(fled.get("creatures_fled", -1)) == 1 and not bool(fled.get("party_won", true))
		and not bool(fled.get("draw", true)), str(fled))
	var lost: Dictionary = MonsterBalanceRunner.outcome({"winner": 1, "end": "kill"}, state)
	TestFixtures.check(res, "a creature kill of the party is no party win", not bool(lost.get("party_won", true)),
		str(lost))
	var rows: Array[Dictionary] = []
	for row: Dictionary in [calm, fled]:
		var full: Dictionary = row.duplicate()
		full.merge({"monster": "Runner", "merc_level": 5, "stars": 3, "pack": 2, "rounds": 3, "ms": 30,
			"merc_deaths": 0, "monster_hp_left_pct": 0.0, "monster_level": 5})
		rows.append(full)
	var csv: PackedStringArray = MonsterBalanceReport.csv_text(rows).split("\n")
	var header: PackedStringArray = csv[0].split(",")
	var pack_at: int = header.find("pack")
	var fled_at: int = header.find("creatures_fled")
	TestFixtures.check(res, "the CSV carries the pack size and the creatures fled of each battle",
		pack_at >= 0 and fled_at >= 0 and csv[1].split(",")[pack_at] == "2" and csv[1].split(",")[fled_at] == "0"
		and csv[2].split(",")[fled_at] == "1", csv[0])
	TestFixtures.check(res, "the creature fled column comes last so older readers keep their columns",
		fled_at == header.size() - 1 and pack_at == header.size() - 2, csv[0])
	var line: String = MonsterBalanceReport.creature_lines(rows)[0]
	TestFixtures.check(res, "the creature line sums the creatures fled over its battles", line.ends_with("| fled 1"), line)
	TestFixtures.check(res, "the summary carries the creatures fled", MonsterBalanceReport.summary_text(rows, 1.0)
		.contains("| fled 1"))


#dice=off turns the creature level dice off for one sweep and the run puts the prior setting back.
static func _case_dice_spec(res: Dictionary) -> void:
	TestFixtures.check(res, "the level dice are on by default", bool(MonsterBalanceRunner.parse_spec("5")["dice"]))
	var off: Dictionary = MonsterBalanceRunner.parse_spec("5,dice=off")
	TestFixtures.check(res, "dice=off turns the level dice off", (off["errors"] as Array).is_empty()
		and not bool(off["dice"]), str(off))
	var ran: bool = await MonsterBalanceRunner.run("1,dice=off,logs=no,monsters=No Such Creature")
	TestFixtures.check(res, "a run with dice=off restores the level dice setting", not ran and MonsterDice.enabled)


static func _case_live_party(res: Dictionary) -> void:
	var spec: Dictionary = MonsterBalanceRunner.parse_spec("10,source=live,types=Beast/Myth")
	TestFixtures.check(res, "source and types keys read", String(spec["source"]) == MonsterBalanceRunner.SOURCE_LIVE
		and spec["types"] == (["Beast", "Myth"] as Array[String]) and (spec["errors"] as Array).is_empty(), str(spec))
	TestFixtures.check(res, "source defaults to live and rejects other words",
		String(MonsterBalanceRunner.parse_spec("5")["source"]) == MonsterBalanceRunner.SOURCE_LIVE
		and not (MonsterBalanceRunner.parse_spec("5,source=shop")["errors"] as Array).is_empty())
	var def := MonsterDef.new()
	def.level_min = 20
	def.level_max = 30
	var pairs: Array[Array] = MonsterBalanceRunner.fitting_pairs(def)
	var fits: bool = not pairs.is_empty()
	for pair: Array in pairs:
		var lone: int = MonsterLevel.group_score(int(pair[1]) * int(pair[0]), int(pair[0]), 3.0) - 1
		fits = fits and lone >= 20 and lone <= 30
	TestFixtures.check(res, "every fitting pair puts the lone 3 star level inside the band", fits, str(pairs.size()))
	seed(11)
	var sizes: Dictionary = {}
	var inside: bool = true
	for i: int in range(400):
		var party: Dictionary = MonsterBalanceRunner.draw_party(def)
		sizes[int(party["size"])] = int(sizes.get(int(party["size"]), 0)) + 1
		inside = inside and pairs.has([int(party["size"]), int(party["level"])]) and not bool(party["below_range"])
	TestFixtures.check(res, "party draws stay on fitting pairs with size 4 drawn most", inside
		and int(sizes.get(4, 0)) > int(sizes.get(3, 0)) and int(sizes.get(4, 0)) > int(sizes.get(5, 0)), str(sizes))
	var tiny := MonsterDef.new()
	tiny.level_min = 0
	tiny.level_max = 2
	var low: Dictionary = MonsterBalanceRunner.draw_party(tiny)
	TestFixtures.check(res, "a band no pair reaches fights 3 mercs at level 1 below range",
		int(low["size"]) == 3 and int(low["level"]) == 1 and bool(low["below_range"]), str(low))
	var counts: Dictionary = {}
	for i: int in range(200):
		var key: String = "%d:%d" % [3, BalanceCrew.caster_count(3)]
		counts[key] = int(counts.get(key, 0)) + 1
	TestFixtures.check(res, "an odd crew rounds its casters on a coin, an even crew takes half",
		counts.size() == 2 and counts.has("3:1") and counts.has("3:2") and BalanceCrew.caster_count(4) == 2, str(counts))
	var crew: Array[MercenaryData] = BalanceCrew.build(STAR_LEVEL, 5, 3)
	TestFixtures.check(res, "a crew of 5 with 3 casters builds", crew.size() == 5 and BalanceCrew.magic_count(crew) == 3,
		"size=%d magic=%d" % [crew.size(), BalanceCrew.magic_count(crew)])


static func _flag_row(kind: String, won: bool, below: bool = false) -> Dictionary:
	return {"monster": kind, "stars": 3, "party_won": won, "below_range": below}


static func _case_flags(res: Dictionary) -> void:
	var rows: Array[Dictionary] = []
	for i: int in range(10):
		rows.append(_flag_row("Even", i < 5))
		rows.append(_flag_row("Easy", true))
		rows.append(_flag_row("Low", i < 3, i == 0))
	TestFixtures.check(res, "a 5 of 10 creature carries no flag", MonsterBalanceReport.flag_for(rows.filter(
		func(r: Dictionary) -> bool: return r["monster"] == "Even")) == "")
	TestFixtures.check(res, "a 10 of 10 creature is flagged", MonsterBalanceReport.flag_for(rows.filter(
		func(r: Dictionary) -> bool: return r["monster"] == "Easy")) == "flagged")
	TestFixtures.check(res, "a below range battle marks the creature", MonsterBalanceReport.flag_for(rows.filter(
		func(r: Dictionary) -> bool: return r["monster"] == "Low")) == "below range")
	var pooled: String = MonsterBalanceReport.pooled_text(rows)
	TestFixtures.check(res, "the pooled 3 star figure counts every terrain", pooled.contains("18 of 30"), pooled)
	TestFixtures.check(res, "one creature line per creature", MonsterBalanceReport.creature_lines(rows).size() == 3)


static func _case_decision_checks(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [
		{"monster": "Croc", "stars": 3, "party_won": true, "end": "kill", "rounds": 4, "ms": 40,
			"owned_actions": ["Bite", "Tail Sweep"], "monster_actions": {"bite": 3, "Rampage": 2}},
		{"monster": "Croc", "stars": 3, "party_won": false, "end": "round_cap", "rounds": 6, "ms": 80,
			"owned_actions": ["Bite", "Tail Sweep"], "monster_actions": {"Rampage": 1}}]
	TestFixtures.check(res, "an owned action no battle used is listed, a used one in any case is not",
		MonsterBalanceReport.unused_actions(rows) == (["Tail Sweep"] as Array[String]), str(MonsterBalanceReport.unused_actions(rows)))
	TestFixtures.check(res, "a round cap end counts as a bad end", MonsterBalanceReport.bad_end_count(rows) == 1)
	TestFixtures.check(res, "a once per battle action used twice counts once", MonsterBalanceReport.once_breaks(rows) == 1)
	TestFixtures.check(res, "ms per round pools every battle", is_equal_approx(MonsterBalanceReport.ms_per_round(rows), 12.0),
		str(MonsterBalanceReport.ms_per_round(rows)))
	var failed: Array[Dictionary] = rows.duplicate()
	failed.append({"monster": "Croc", "stars": 3, "error": true})
	TestFixtures.check(res, "a battle with no row flags the creature error", MonsterBalanceReport.flag_for(failed) == "error")
	var line: String = MonsterBalanceReport.creature_lines(rows)[0]
	TestFixtures.check(res, "the creature line carries the unused list", line.contains("| Tail Sweep |"), line)
