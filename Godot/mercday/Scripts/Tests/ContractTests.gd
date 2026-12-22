class_name ContractTests

#Contract data, penalty, modifier and Overall Success cases.
#Run: godot --headless --path . -- --contract-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_build(res)
	_case_old_sheet(res)
	_case_rows(res)
	_case_builder_military(res)
	_case_builder_entertain(res)
	_case_builder_events(res)
	_case_events_for(res)
	_case_penalty_parse(res)
	_case_penalty_match(res)
	_case_modifiers_apply_revert(res)
	_case_circumstance_boost(res)
	_case_bad_luck(res)
	_case_set_level(res)
	_case_overall_success(res)
	_case_relevance(res)
	_case_enemy_counter(res)
	_case_carry_and_casualties(res)
	_case_forced_generation(res)
	_case_enemy_team(res)
	_case_mishap_roller(res)
	_case_mishap_tally(res)
	_case_formula_eval(res)
	_case_run_helpers(res)
	_case_log_path(res)
	_case_generator(res)
	_case_generator_mercs(res)
	_case_local_cell(res)
	_case_unsavory_column(res)
	_case_unsavory_validator(res)
	_case_generator_locations(res)
	_case_location_pool(res)
	_case_local_home(res)
	_case_generate_for(res)
	_case_check_contract(res)
	_case_target_parse(res)
	_case_target_complete(res)
	_case_target_display(res)
	_case_description_pick(res)
	_case_fill_tags(res)
	_case_fill_tags_guild_name(res)
	_case_fill_tags_empty_guild_name(res)
	_case_requestor_name(res)
	_case_target_name(res)
	_case_build_tags(res)
	_case_log_write(res)
	_case_merc_line(res)
	_case_event_config_validator(res)
	await MatchScoreTests.add_cases(res)
	_case_log_switches(res)
	return TestFixtures.summarize(res, "CONTRACT")


static func _pct(boosts: Dictionary, name: String) -> float:
	return float(boosts.get(name, -1.0))


#The contract type of that name, or null after recording a failed check under label.
static func _loaded_type(res: Dictionary, label: String, type_name: String) -> ContractData:
	var c: ContractData = ContractLibrary.contract_type(type_name)
	if c == null:
		TestFixtures.check(res, label, false, "%s contract resource did not load" % type_name)
	return c


static func _case_build(res: Dictionary) -> void:
	var out: Dictionary = ContractResourceBuilder.build_all()
	var live: int = _live_contract_count()
	TestFixtures.check(res, "build_contract_count", int(out["contracts"]) == live,
		"contracts %d of %d" % [int(out["contracts"]), live])
	TestFixtures.check(res, "build_event_count", int(out["events"]) == 23, "events %d" % int(out["events"]))
	var texts: Array[String] = ContractResourceBuilder.last_warnings
	#Known TSV data gaps the build may warn about; any other warning fails.
	var allowed: Array[String] = [
		"ContractResourceBuilder: Contracts.tsv row 8 column 10% Stat: duplicate entry Luck",
	]
	#Terrain Odds names that are neither an Areas.tsv row nor an Environments tag.
	for area_name: String in ["Sea", "Sky", "Tropical"]:
		allowed.append("ContractResourceBuilder: Contracts.tsv row 13 column Terrain Odds: unknown area %s" % area_name)
	var unexpected: Array[String] = []
	for text: String in texts:
		if not allowed.has(text):
			unexpected.append(text)
	TestFixtures.check(res, "build_warnings", unexpected.is_empty() and int(out["warnings"]) <= allowed.size(),
		"warnings %d, all known data gaps; unexpected: %s"
		% [int(out["warnings"]), "none" if unexpected.is_empty() else ", ".join(unexpected)])


#The live Contracts.tsv rows build_all writes: distinct file stems of the nonblank row names (as BuilderTests counts).
static func _live_contract_count() -> int:
	var seen: Dictionary = {}
	for row: Dictionary in DataManager.contract_rows:
		var name: String = ContractResourceBuilder.row_name(row)
		if name != "":
			seen[ContractResourceBuilder.file_stem(name).to_lower()] = true
	return seen.size()


#The stock rows live in Contracts_OLD.tsv; the live sheet and folder hold none of them.
static func _case_old_sheet(res: Dictionary) -> void:
	var old_names: Array[String] = []
	var untagged: Array[String] = []
	for row: Dictionary in DataManager.contract_rows_old:
		old_names.append(ContractResourceBuilder.row_name(row))
		if not bool(row.get("_old", false)):
			untagged.append(ContractResourceBuilder.row_name(row))
	var missing: Array[String] = []
	for stock: String in HarnessEntry.STOCK_CONTRACTS:
		if not old_names.has(stock):
			missing.append(stock)
	TestFixtures.check(res, "old_sheet_rows", missing.is_empty(),
		"%d old rows" % old_names.size() if missing.is_empty() else "missing: %s" % ", ".join(missing))
	var live_stock: Array[String] = []
	var live: Array[PackedStringArray] = TsvReader.load_tsv(DataManager.CONTRACTS_TSV)
	for i: int in range(1, live.size()):
		var name: String = TsvReader.row_get(live[i], 0)
		if HarnessEntry.STOCK_CONTRACTS.has(name):
			live_stock.append(name)
	TestFixtures.check(res, "live_rows_not_stock", live_stock.is_empty() and live.size() >= 2,
		"%d live lines; stock: %s" % [live.size(), ", ".join(live_stock)])
	var misplaced: Array[String] = []
	for stock: String in HarnessEntry.STOCK_CONTRACTS:
		var stem: String = ContractResourceBuilder.file_stem(stock)
		if FileAccess.file_exists("res://Resources/Contracts/%s.tres" % stem):
			misplaced.append(stem)
	TestFixtures.check(res, "stock_tres_moved", misplaced.is_empty(),
		TestFixtures.detail(misplaced, HarnessEntry.STOCK_CONTRACTS.size(), "stems"))
	var live_tagged: Array[String] = []
	for row: Dictionary in DataManager.contract_rows:
		if bool(row.get("_old", false)) and not old_names.has(ContractResourceBuilder.row_name(row)):
			live_tagged.append(ContractResourceBuilder.row_name(row))
	for row: Dictionary in DataManager.contract_rows_from(live):
		if bool(row.get("_old", false)):
			live_tagged.append(ContractResourceBuilder.row_name(row))
	TestFixtures.check(res, "old_rows_tagged", untagged.is_empty() and live_tagged.is_empty() and not old_names.is_empty(),
		"untagged %s; live tagged %s" % [", ".join(untagged), ", ".join(live_tagged)])


#A row named apart from its type lists, generates, counts for rest demand and posts by its own name; build_all prunes it.
static func _case_rows(res: Dictionary) -> void:
	TestFixtures.check(res, "rows_harness_pin", ContractLibrary.pinned_names == HarnessEntry.STOCK_CONTRACTS,
		"pin %s" % ", ".join(ContractLibrary.pinned_names))
	var saved_rows: Array[Dictionary] = DataManager.contract_rows
	var saved_pin: Array[String] = ContractLibrary.pinned_names.duplicate()
	var before_names: Array[String] = ContractLibrary.contract_names()
	var military: Dictionary = ContractFixtures.row_named(saved_rows, "Military")
	if military.is_empty():
		TestFixtures.check(res, "rows_listed", false, "no Military row")
		return
	var extra: Dictionary = military.duplicate(true)
	extra["Contract Name"] = "TEST Row Named"
	extra["Contract Type"] = "TEST Kind"
	extra["15% Knowledge"] = "TEST Lore"
	extra["_row"] = 99
	var rows: Array[Dictionary] = []
	rows.append_array(saved_rows)
	rows.append(extra)
	DataManager.contract_rows = rows
	ContractResourceBuilder.build_all()
	var unpinned: Array[String] = []
	ContractLibrary.pinned_names = unpinned
	var names: Array[String] = ContractLibrary.row_names()
	var types: Array[String] = ContractLibrary.contract_type_names()
	TestFixtures.check(res, "rows_listed", names.has("TEST Row Named") and types.has("TEST Kind")
		and not names.has("TEST Kind") and ContractLibrary.contracts_for_type("TEST Kind").size() == 1,
		"rows %s; types %s" % [", ".join(names), ", ".join(types)])
	var named: ContractData = ContractGenerator.generate_named("TEST Row Named")
	TestFixtures.check(res, "rows_generate_named",
		named != null and named.contract_name == "TEST Row Named" and named.contract_type == "TEST Kind",
		"contract %s" % ("null" if named == null else "%s of %s" % [named.contract_name, named.contract_type]))
	var template: ContractData = ContractLibrary.contract_type("TEST Kind")
	var stock: ContractData = ContractLibrary.contract_type("Military")
	var by_type: ContractData = ContractGenerator.generate("TEST Kind")
	TestFixtures.check(res, "rows_type_template", template != null and template.contract_name == "TEST Row Named"
		and stock != null and stock.contract_name == "Military" and by_type != null and by_type.contract_type == "TEST Kind",
		"TEST Kind %s, Military %s, generate %s" % ["null" if template == null else template.contract_name,
		"null" if stock == null else stock.contract_name, "null" if by_type == null else by_type.contract_type])
	var kept_table: Dictionary = RestActions._demand_table
	var kept_max: float = RestActions._demand_max
	var kept_built: bool = RestActions._demand_built
	RestActions._demand_built = false
	RestActions._demand_table = {}
	RestActions._demand_max = 0.0
	var lore: float = RestActions.demand("knowledge:TEST Lore")
	RestActions._demand_table = kept_table
	RestActions._demand_max = kept_max
	RestActions._demand_built = kept_built
	TestFixtures.check(res, "rows_rest_demand", lore == 3.0, "knowledge:TEST Lore %.2f, want 3.00" % lore)
	var kinds: Array[String] = ["TEST Kind"]
	var anywhere: Array[String] = []
	var off: String = ""
	for _i: int in range(20):
		var drawn: ContractData = ContractGenerator.generate_for(kinds, anywhere, 0.5, 5.0)
		if off == "" and (drawn == null or drawn.contract_name != "TEST Row Named"):
			off = "null" if drawn == null else drawn.contract_name
	TestFixtures.check(res, "rows_generate_for_type", off == "", "first draw off the row: %s" % (off if off != "" else "none"))
	var board := ContractBoard.new()
	var kept_roster: Array[MercenaryData] = []
	kept_roster.assign(GuildRoster.mercs)
	GuildRoster.reset()
	board.launch(0, names.size())
	GuildRoster.set_roster(kept_roster)
	var posted: Array[String] = []
	for entry: BoardEntry in board.entries:
		posted.append(entry.contract.contract_name if entry.contract != null else "")
	posted.sort()
	TestFixtures.check(res, "rows_board_every_row", posted == names, "posted %s" % ", ".join(posted))
	var only: Array[String] = ["Military"]
	ContractLibrary.pinned_names = only.duplicate()
	var pinned_rows: Array[String] = ContractLibrary.row_names()
	var pinned_types: Array[String] = ContractLibrary.contract_type_names()
	var pin_ok: bool = (pinned_rows == only and pinned_types == only
		and ContractLibrary.contracts_for_type("TEST Kind").is_empty()
		and ContractLibrary.contracts_for_type("Military").size() == 1
		and ContractLibrary.contract_type("TEST Kind") == null
		and ContractGenerator.generate_named("TEST Row Named") != null
		and ContractLibrary.contract_names().has("TEST Row Named"))
	TestFixtures.check(res, "rows_pin_filters", pin_ok,
		"rows %s; types %s" % [", ".join(pinned_rows), ", ".join(pinned_types)])
	ContractLibrary.pinned_names = saved_pin
	DataManager.contract_rows = saved_rows
	ContractResourceBuilder.build_all()
	var after_names: Array[String] = ContractLibrary.contract_names()
	TestFixtures.check(res, "rows_cleanup", not FileAccess.file_exists(ContractResourceBuilder.contract_path("TEST Row Named"))
		and after_names == before_names, "names %s" % ", ".join(after_names))


static func _case_builder_military(res: Dictionary) -> void:
	var c: ContractData = _loaded_type(res, "builder_military", "Military")
	if c == null:
		return
	TestFixtures.check(res, "builder_military_primary_pool",
		TestFixtures.same_text(c.primary_event_pool, ["Assist with the Skirmish", "Battle"]),
		"primary pool %s" % str(c.primary_event_pool))
	TestFixtures.check(res, "builder_military_mishap_pool", TestFixtures.same_text(c.mishap_pool, ["Tavern Brawl"]),
		"mishap pool %s" % str(c.mishap_pool))
	var stats_ok: bool = _pct(c.stat_boosts, "Combat") == 15.0 and _pct(c.stat_boosts, "Accuracy") == 10.0 \
		and _pct(c.stat_boosts, "Negotiate") == 5.0 and _pct(c.stat_boosts, "Support") == 15.0 \
		and _pct(c.stat_boosts, "Assassinate") == 5.0
	TestFixtures.check(res, "builder_military_stat_boosts", stats_ok, "stat boosts %s" % str(c.stat_boosts))
	var circ_ok: bool = _pct(c.circumstance_boosts, "Attack (Dexterity)") == 15.0 \
		and _pct(c.circumstance_boosts, "Speech (Wile)") == 5.0
	TestFixtures.check(res, "builder_military_circumstance_boosts", circ_ok, "circumstance boosts %s" % str(c.circumstance_boosts))
	var tool_ok: bool = _pct(c.tool_boosts, "Scout's") == 15.0 and _pct(c.tool_boosts, "Assassin's") == 5.0
	TestFixtures.check(res, "builder_military_tool_boosts", tool_ok, "tool boosts %s" % str(c.tool_boosts))
	var know_ok: bool = _pct(c.knowledge_boosts, "Dueling") == 15.0 and _pct(c.knowledge_boosts, "History") == 10.0 \
		and _pct(c.knowledge_boosts, "Psychology") == 5.0
	TestFixtures.check(res, "builder_military_knowledge_boosts", know_ok, "knowledge boosts %s" % str(c.knowledge_boosts))
	var trad_ok: bool = _pct(c.tradition_boosts, "Warrior") == 15.0 and _pct(c.tradition_boosts, "Brave") == 10.0 \
		and _pct(c.tradition_boosts, "Honorable") == 5.0
	TestFixtures.check(res, "builder_military_tradition_boosts", trad_ok, "tradition boosts %s" % str(c.tradition_boosts))
	var pen_ok: bool = c.penalties.size() == 3 and String(c.penalties[0].get("expr", "")) == "tradition = mage" \
		and float(c.penalties[0].get("percent", 0.0)) == 15.0
	TestFixtures.check(res, "builder_military_penalties", pen_ok, "penalties %s" % str(c.penalties))
	TestFixtures.check(res, "builder_military_description",
		c.description_template.begins_with("Assist the [location_a.demonym]"),
		"template %s" % c.description_template)


static func _case_builder_entertain(res: Dictionary) -> void:
	var c: ContractData = _loaded_type(res, "builder_entertain", "Entertain")
	if c == null:
		return
	TestFixtures.check(res, "builder_entertain_primary_pool",
		TestFixtures.same_text(c.primary_event_pool, ["Put on a Show", "Competition"]),
		"primary pool %s" % str(c.primary_event_pool))


static func _case_builder_events(res: Dictionary) -> void:
	var brawl: EventData = ContractLibrary.event("Tavern Brawl")
	if brawl == null:
		TestFixtures.check(res, "builder_events", false, "Tavern Brawl event did not load")
		return
	var brawl_ok: bool = brawl.event_type == "Mishap" and brawl.enemy == "Taverngoer" \
		and brawl.enemy_counter == "party.merc_count + bad_luck_roll" and brawl.map_rule == "Interior:Tavern" \
		and brawl.is_battle() and brawl.knowledges.has("Dueling") and TestFixtures.same_text(brawl.tools, ["Brewer's"]) \
		and brawl.possible_contracts.size() == 6
	TestFixtures.check(res, "builder_events_tavern_brawl", brawl_ok,
		"type %s enemy %s counter %s map %s tools %s contracts %d"
		% [brawl.event_type, brawl.enemy, brawl.enemy_counter, brawl.map_rule, str(brawl.tools), brawl.possible_contracts.size()])
	var skirmish: EventData = ContractLibrary.event("Assist with the Skirmish")
	var skirmish_ok: bool = skirmish != null and skirmish.event_type == "Primary" and skirmish.enemy == "Mercs" \
		and skirmish.enemy_counter == "party.merc_count + 2" and skirmish.map_rule == "Location"
	TestFixtures.check(res, "builder_events_skirmish", skirmish_ok,
		"type %s enemy %s counter %s map %s" % [skirmish.event_type, skirmish.enemy, skirmish.enemy_counter, skirmish.map_rule] if skirmish != null else "event missing")
	var poison: EventData = ContractLibrary.event("Poison the Target")
	var poison_ok: bool = poison != null and not poison.is_battle() and poison.enemy == ""
	TestFixtures.check(res, "builder_events_poison", poison_ok,
		"battle %s enemy '%s'" % [str(poison.is_battle()), poison.enemy] if poison != null else "event missing")


static func _case_events_for(res: Dictionary) -> void:
	var military_mishaps: Array[String] = _event_names(ContractLibrary.events_for("Military", "Mishap"))
	TestFixtures.check(res, "events_for_military_mishap", TestFixtures.same_text(military_mishaps, ["Tavern Brawl"]),
		"names %s" % str(military_mishaps))
	var escort_mishaps: Array[String] = _event_names(ContractLibrary.events_for("Escort", "Mishap"))
	TestFixtures.check(res, "events_for_escort_mishap", escort_mishaps.has("Tavern Brawl"), "names %s" % str(escort_mishaps))
	var hunt_mishaps: Array[String] = _event_names(ContractLibrary.events_for("Monster Hunt", "Mishap"))
	TestFixtures.check(res, "events_for_monster_hunt_mishap", hunt_mishaps.is_empty(), "names %s" % str(hunt_mishaps))
	var military_primary: Array[String] = _event_names(ContractLibrary.events_for("Military", "Primary"))
	TestFixtures.check(res, "events_for_military_primary",
		TestFixtures.same_text(military_primary, ["Assist with the Skirmish", "Battle"]), "names %s" % str(military_primary))


static func _event_names(events: Array[EventData]) -> Array[String]:
	var out: Array[String] = []
	for e: EventData in events:
		out.append(e.event_name)
	return out


static func _case_penalty_parse(res: Dictionary) -> void:
	var a: Dictionary = ContractPenalty.parse("tradition = mage")
	TestFixtures.check(res, "penalty_parse_tradition",
		bool(a["ok"]) and String(a["kind"]) == "tradition" and String(a["value"]) == "mage",
		"parsed %s" % str(a))
	var b: Dictionary = ContractPenalty.parse("2 >= cognition")
	TestFixtures.check(res, "penalty_parse_number_first",
		bool(b["ok"]) and String(b["kind"]) == "stat" and String(b["operand"]) == "cognition" \
			and String(b["op"]) == "<=" and is_equal_approx(float(b["value"]), 2.0),
		"parsed %s" % str(b))
	var c: Dictionary = ContractPenalty.parse("3 <= team.merc_count")
	TestFixtures.check(res, "penalty_parse_team",
		bool(c["ok"]) and String(c["kind"]) == "team" and String(c["op"]) == ">=" \
			and is_equal_approx(float(c["value"]), 3.0),
		"parsed %s" % str(c))
	var d: Dictionary = ContractPenalty.parse("3>=team.merc_count")
	TestFixtures.check(res, "penalty_parse_no_spaces", bool(d["ok"]) and String(d["op"]) == "<=", "parsed %s" % str(d))
	var e: Dictionary = ContractPenalty.parse("cognition <= 2")
	TestFixtures.check(res, "penalty_parse_operand_first",
		bool(e["ok"]) and String(e["operand"]) == "cognition" and String(e["op"]) == "<=", "parsed %s" % str(e))
	var f: Dictionary = ContractPenalty.parse("")
	TestFixtures.check(res, "penalty_parse_empty", not bool(f["ok"]), "parsed %s" % str(f))
	var g: Dictionary = ContractPenalty.parse("banana")
	TestFixtures.check(res, "penalty_parse_garbage", not bool(g["ok"]), "parsed %s" % str(g))
	var h: Dictionary = ContractPenalty.parse("2 >= ")
	TestFixtures.check(res, "penalty_parse_missing_operand", not bool(h["ok"]), "parsed %s" % str(h))


#A bare merc holding exactly the given stats.
static func _stat_merc(merc_name: String, stats: Dictionary = {}) -> MercenaryData:
	var merc := MercenaryData.new()
	merc.merc_name = merc_name
	merc.stats = stats
	return merc


#A traitless merc with size 0 and flat maxima, so its calculated stats move only by what a case applies.
static func _probe(merc_name: String, dexterity: int = 8, other: int = 8) -> MercenaryData:
	var probe: MercenaryData = _stat_merc(merc_name)
	probe.max_stats = {"size": 0, "max_cognition": other, "max_dexterity": dexterity, "max_vigor": other, "max_wile": other}
	probe.stats = StatCalculator.calculate_all(probe)
	return probe


static func _case_penalty_match(res: Dictionary) -> void:
	var expr_stat: Dictionary = ContractPenalty.parse("2 >= cognition")
	var low: MercenaryData = _stat_merc("Low", {"cognition": 2})
	var high: MercenaryData = _stat_merc("High", {"cognition": 3})
	TestFixtures.check(res, "penalty_match_stat",
		ContractPenalty.matches(expr_stat, low, 1) and not ContractPenalty.matches(expr_stat, high, 1),
		"cognition 2 matched %s, cognition 3 matched %s"
		% [str(ContractPenalty.matches(expr_stat, low, 1)), str(ContractPenalty.matches(expr_stat, high, 1))])
	var expr_team: Dictionary = ContractPenalty.parse("3 <= team.merc_count")
	TestFixtures.check(res, "penalty_match_team",
		ContractPenalty.matches(expr_team, low, 3) and not ContractPenalty.matches(expr_team, low, 2),
		"team 3 matched %s, team 2 matched %s"
		% [str(ContractPenalty.matches(expr_team, low, 3)), str(ContractPenalty.matches(expr_team, low, 2))])
	var expr_trad: Dictionary = ContractPenalty.parse("tradition = mage")
	var mage: MercenaryData = _stat_merc("Mage")
	mage.tradition = DataManager.traditions.get("Mage") as TraditionData
	var warrior: MercenaryData = _stat_merc("Warrior")
	warrior.tradition = DataManager.traditions.get("Warrior") as TraditionData
	var none: MercenaryData = _stat_merc("None")
	var trad_ok: bool = ContractPenalty.matches(expr_trad, mage, 1) \
		and not ContractPenalty.matches(expr_trad, warrior, 1) \
		and not ContractPenalty.matches(expr_trad, none, 1)
	TestFixtures.check(res, "penalty_match_tradition", trad_ok,
		"mage %s warrior %s none %s" % [str(ContractPenalty.matches(expr_trad, mage, 1)),
			str(ContractPenalty.matches(expr_trad, warrior, 1)), str(ContractPenalty.matches(expr_trad, none, 1))])
	var expr_size: Dictionary = ContractPenalty.parse("3 <= size")
	var sized: MercenaryData = _stat_merc("Sized")
	sized.max_stats = {"size": 3}
	TestFixtures.check(res, "penalty_match_max_stat_fallback", ContractPenalty.matches(expr_size, sized, 1),
		"size from max_stats matched %s" % str(ContractPenalty.matches(expr_size, sized, 1)))


static func _case_modifiers_apply_revert(res: Dictionary) -> void:
	var contract: ContractData = _loaded_type(res, "modifiers_apply_revert", "Military")
	if contract == null:
		return
	#A clean probe carries no trait multipliers, so the boosted values stay exact.
	var probe: MercenaryData = _probe("BoostProbe")
	var combat_before: float = float(probe.stats.get("combat", 0.0))
	var accuracy_before: float = float(probe.stats.get("accuracy", 0.0))
	var probe_team: Array[MercenaryData] = [probe]
	ContractModifiers.apply(contract, probe_team)
	var combat_after: float = float(probe.stats.get("combat", 0.0))
	var accuracy_after: float = float(probe.stats.get("accuracy", 0.0))
	var want_combat: float = combat_before * 1.15
	#Accuracy adds combat with a coefficient of one, so the combat boost reaches it before its own 10%.
	var want_accuracy: float = (accuracy_before - combat_before + want_combat) * 1.10
	TestFixtures.check(res, "modifiers_combat_boost", absf(combat_after - want_combat) < 0.01,
		"combat %.3f -> %.3f (expected %.3f)" % [combat_before, combat_after, want_combat])
	TestFixtures.check(res, "modifiers_accuracy_boost", absf(accuracy_after - want_accuracy) < 0.01,
		"accuracy %.3f -> %.3f (expected %.3f)" % [accuracy_before, accuracy_after, want_accuracy])
	var merc: MercenaryData = MercGenerator.generate(0)
	var snapshot: Dictionary = merc.stats.duplicate()
	var team: Array[MercenaryData] = [merc]
	var record: Dictionary = ContractModifiers.apply(contract, team)
	ContractModifiers.revert(record)
	var drift: String = ""
	for key: String in snapshot:
		if not merc.stats.has(key):
			drift = "%s missing" % key
			break
		if snapshot[key] is int:
			if int(merc.stats[key]) != int(snapshot[key]):
				drift = "%s %d -> %d" % [key, int(snapshot[key]), int(merc.stats[key])]
				break
		elif absf(float(merc.stats[key]) - float(snapshot[key])) > 0.001:
			drift = "%s %.4f -> %.4f" % [key, float(snapshot[key]), float(merc.stats[key])]
			break
	TestFixtures.check(res, "modifiers_revert", drift == "", "drift: %s" % ("none" if drift == "" else drift))


static func _case_circumstance_boost(res: Dictionary) -> void:
	var contract: ContractData = _loaded_type(res, "circumstance_boost", "Military")
	if contract == null:
		return
	var display: String = ConstCircumstances.ATTACK_DEXTERITY
	var flagged: MercenaryData = MercGenerator.generate(0)
	flagged.circumstance_flags[display] = true
	flagged.circumstance_additional_bonus[display] = 0.0
	var unflagged: MercenaryData = MercGenerator.generate(1)
	unflagged.circumstance_flags[display] = false
	unflagged.circumstance_additional_bonus[display] = 0.0
	var team: Array[MercenaryData] = [flagged, unflagged]
	var record: Dictionary = ContractModifiers.apply(contract, team)
	var got: float = float(flagged.circumstance_additional_bonus.get(display, -1.0))
	TestFixtures.check(res, "circumstance_boost_applied", absf(got - 2.25) < 0.001, "additional bonus %.4f" % got)
	var skipped: float = float(unflagged.circumstance_additional_bonus.get(display, -1.0))
	TestFixtures.check(res, "circumstance_boost_skipped", absf(skipped) < 0.001, "unflagged additional bonus %.4f" % skipped)
	ContractModifiers.revert(record)
	var reverted: float = float(flagged.circumstance_additional_bonus.get(display, -1.0))
	TestFixtures.check(res, "circumstance_boost_reverted", absf(reverted) < 0.001, "additional bonus %.4f" % reverted)


static func _case_bad_luck(res: Dictionary) -> void:
	var merc: MercenaryData = _stat_merc("Lucky", {"luck": 20.0})
	var team: Array[MercenaryData] = [merc]
	var step: int = 10
	BadLuckRoll.forced_d100 = 65
	var a: Dictionary = BadLuckRoll.roll(team, step)
	TestFixtures.check(res, "bad_luck_above", int(a["extra"]) == 4, a["line"])
	BadLuckRoll.forced_d100 = 10
	var b: Dictionary = BadLuckRoll.roll(team, step)
	TestFixtures.check(res, "bad_luck_below", int(b["extra"]) == 0, b["line"])
	BadLuckRoll.forced_d100 = 100
	var c: Dictionary = BadLuckRoll.roll(team, step)
	TestFixtures.check(res, "bad_luck_max", int(c["extra"]) == 8, c["line"])
	TestFixtures.check(res, "bad_luck_forced_consumed", BadLuckRoll.forced_d100 == -1,
		"forced_d100 %d" % BadLuckRoll.forced_d100)


#The multiplier factor StatCalculator applies to one stat; the factor never goes below zero.
static func _stat_factor(merc: MercenaryData, key: String) -> float:
	return maxf(0.0, 1.0 + float(merc.stat_multipliers.get(key, 0.0)))


static func _case_set_level(res: Dictionary) -> void:
	var merc: MercenaryData = MercGenerator.generate(0)
	var level_before: float = float(merc.stats.get("level", 0.0))
	var base_before: float = float(merc.stats.get("base_success_chance", 0.0))
	TestFixtures.set_level(merc, 5)
	TestFixtures.check(res, "set_level_level", int(merc.stats.get("level", 0)) == 5, "level %s" % str(merc.stats.get("level", 0)))
	var base_after: float = float(merc.stats.get("base_success_chance", -1.0))
	#Base success chance is the level, so a generated multiplier on either stat scales the delta.
	var want_delta: float = (5.0 - level_before) * _stat_factor(merc, "level") * _stat_factor(merc, "base_success_chance")
	TestFixtures.check(res, "set_level_base_success", absf((base_after - base_before) - want_delta) < 0.001,
		"base success chance %.4f -> %.4f want delta %.4f" % [base_before, base_after, want_delta])
	#Speed is (dexterity - size * 10) + level floored at 0, so the probe uses size 0 to stay off the clamp.
	var probe: MercenaryData = _probe("SpeedProbe", 20, 4)
	var speed_before: float = float(probe.stats.get("speed", 0.0))
	TestFixtures.set_level(probe, 5)
	var speed_after: float = float(probe.stats.get("speed", 0.0))
	TestFixtures.check(res, "set_level_speed", absf(speed_after - (speed_before + 5.0)) < 0.001,
		"speed %.3f -> %.3f" % [speed_before, speed_after])
	var probe_base: float = float(probe.stats.get("base_success_chance", -1.0))
	TestFixtures.check(res, "set_level_probe_base_success", absf(probe_base - 5.0) < 0.001,
		"base success chance %.4f" % probe_base)


static func _synthetic_contract() -> ContractData:
	var c := ContractData.new()
	c.contract_type = "Probe"
	c.tool_boosts = {"Scout's": 15.0}
	var penalties: Array[Dictionary] = [{"expr": "2 >= cognition", "percent": 10.0}]
	c.penalties = penalties
	return c


static func _case_overall_success(res: Dictionary) -> void:
	var merc: MercenaryData = _stat_merc("Probe", {"base_success_chance": 5.0, "cognition": 2, "level": 5.0})
	merc.tools = [ContractFixtures.utility("Scout's Kit")] as Array[UtilityTraitData]
	var contract: ContractData = _synthetic_contract()
	var team: Array[MercenaryData] = [merc]
	var info: Dictionary = OverallSuccess.for_merc(contract, team, merc, null)
	var plain_ok: bool = is_equal_approx(float(info["boost_percent"]), 15.0) \
		and is_equal_approx(float(info["relevance_percent"]), 0.0) \
		and is_equal_approx(float(info["penalty_percent"]), 10.0) \
		and is_equal_approx(float(info["net_percent"]), 5.0) \
		and absf(float(info["value"]) - 5.25) < 0.0001 and absf(float(info["delta"]) - 0.25) < 0.0001
	TestFixtures.check(res, "overall_success_no_event", plain_ok, OverallSuccess.describe(merc, info))
	merc.knowledges = [ContractFixtures.utility("Dueling")] as Array[UtilityTraitData]
	var event: EventData = ContractLibrary.event("Tavern Brawl")
	var with_event: Dictionary = OverallSuccess.for_merc(contract, team, merc, event)
	var event_ok: bool = is_equal_approx(float(with_event["relevance_percent"]), 15.0) \
		and is_equal_approx(float(with_event["net_percent"]), 20.0) \
		and absf(float(with_event["value"]) - 6.0) < 0.0001
	TestFixtures.check(res, "overall_success_with_event", event_ok, OverallSuccess.describe(merc, with_event))
	var record: Dictionary = OverallSuccess.apply_event_delta(contract, team, event)
	var applied: float = float(merc.stats["base_success_chance"])
	TestFixtures.check(res, "overall_success_apply", absf(applied - 6.0) < 0.0001, "base success chance %.4f" % applied)
	OverallSuccess.revert_event_delta(record)
	var restored: float = float(merc.stats["base_success_chance"])
	TestFixtures.check(res, "overall_success_revert", restored == 5.0, "base success chance %.4f" % restored)


static func _case_relevance(res: Dictionary) -> void:
	var event: EventData = ContractLibrary.event("Tavern Brawl")
	var brewer: MercenaryData = _stat_merc("Brewer")
	brewer.tools = [ContractFixtures.utility("Brewer's Kit")] as Array[UtilityTraitData]
	var plain: MercenaryData = _stat_merc("Plain")
	plain.tools = [ContractFixtures.utility("Miner's Kit")] as Array[UtilityTraitData]
	var hit: float = OverallSuccess.relevance_percent(brewer, event)
	var miss: float = OverallSuccess.relevance_percent(plain, event)
	TestFixtures.check(res, "relevance_tool_prefix", is_equal_approx(hit, 15.0), "relevance %.1f" % hit)
	TestFixtures.check(res, "relevance_no_match", is_equal_approx(miss, 0.0), "relevance %.1f" % miss)


static func _case_enemy_counter(res: Dictionary) -> void:
	var ctx: Dictionary = {"merc_count": 3, "average_level": 5.0, "bad_luck_roll": 0}
	var a: int = OpponentFormula.eval_count("party.merc_count + 2", ctx)
	TestFixtures.check(res, "enemy_counter_plus_two", a == 5, "count %d" % a)
	var ctx2: Dictionary = {"merc_count": 3, "average_level": 5.0, "bad_luck_roll": 2}
	var b: int = OpponentFormula.eval_count("party.merc_count + bad_luck_roll", ctx2)
	TestFixtures.check(res, "enemy_counter_bad_luck", b == 5, "count %d" % b)
	var c: int = OpponentFormula.eval_count("0", ctx)
	TestFixtures.check(res, "enemy_counter_floor_one", c == 1, "count %d" % c)
	var d: int = OpponentFormula.eval_count("party.average_level / 2", ctx)
	TestFixtures.check(res, "enemy_counter_average_level", d == 2, "count %d" % d)


static func _case_carry_and_casualties(res: Dictionary) -> void:
	var a: Array[MercenaryData] = [MercGenerator.generate(0)]
	var b: Array[MercenaryData] = [MercGenerator.generate(1)]
	a[0].current_hp = 3
	a[0].current_ep = 2
	var state: BattleState = BattleState.create(a, b, null)
	var pools_kept: bool = a[0].current_hp == 3 and a[0].current_ep == 2
	TestFixtures.check(res, "create_keeps_pools", pools_kept, "hp %d ep %d" % [a[0].current_hp, a[0].current_ep])
	a[0].is_dead = true
	AutoBattle.finalize(state, Callable())
	var cas_ok: bool = state.casualties.size() == 1 and state.casualties[0] == a[0] \
		and a[0].is_dead and a[0].current_hp == 3
	TestFixtures.check(res, "carry_casualties_recorded", cas_ok,
		"casualties %d dead %s hp %d" % [state.casualties.size(), str(a[0].is_dead), a[0].current_hp])
	var state2: BattleState = BattleState.create(a, b, null)
	TestFixtures.check(res, "create_never_refills", a[0].is_dead and a[0].current_hp == 3,
		"dead %s hp %d" % [str(a[0].is_dead), a[0].current_hp])
	AutoBattle.finalize(state2, Callable())
	TestFixtures.check(res, "finalize_never_revives", state2.casualties.size() == 1 and a[0].is_dead,
		"casualties %d dead %s" % [state2.casualties.size(), str(a[0].is_dead)])


static func _case_forced_generation(res: Dictionary) -> void:
	MercGenerator.forced_level = 3
	MercGenerator.forced_tradition = "Brave"
	var m: MercenaryData = MercGenerator.generate(0)
	var level_ok: bool = int(m.stats.get("level", -1)) == 3 \
		and float(m.stats.get("base_success_chance", -1.0)) >= 3.0 - 0.001
	TestFixtures.check(res, "forced_level_applied", level_ok,
		"level %s base %s" % [str(m.stats.get("level", -1)), str(m.stats.get("base_success_chance", -1.0))])
	TestFixtures.check(res, "forced_tradition_applied", m.tradition != null and m.tradition.tradition_name == "Brave",
		"tradition %s" % ContractFixtures.trad_name(m))
	MercGenerator.forced_level = -1
	MercGenerator.forced_tradition = ""
	var m2: MercenaryData = MercGenerator.generate(0)
	TestFixtures.check(res, "forced_reset", int(m2.stats.get("level", 0)) == 0, "level %s" % str(m2.stats.get("level", 0)))
	MercGenerator.forced_tradition = "Nonsense"
	var m3: MercenaryData = MercGenerator.generate(0)
	TestFixtures.check(res, "forced_tradition_unknown_falls_back", m3.tradition != null,
		"tradition %s" % ContractFixtures.trad_name(m3))
	MercGenerator.forced_tradition = ""


static func _contract_run(contract_name: String, count: int, level: int) -> ContractRun:
	var r := ContractRun.new()
	r.contract = ContractLibrary.contract_type(contract_name)
	if level > 0:
		r.team = TestFixtures.generated_team(count, level)
		return r
	for i: int in range(count):
		r.team.append(MercGenerator.generate(i))
	return r


static func _case_enemy_team(res: Dictionary) -> void:
	var contract_run: ContractRun = _contract_run("Military", 3, 5)
	var skirmish: EventData = ContractLibrary.event("Assist with the Skirmish")
	var mercs: Array[MercenaryData] = EnemyTeamBuilder.build_mercs(skirmish, contract_run, 0)
	TestFixtures.check(res, "enemy_team_merc_count", mercs.size() == 5, "enemies %d" % mercs.size())
	var avg: float = float(PartyStats.context(contract_run.living_team())["average_level"])
	var lo: int = maxi(1, int(floorf(avg * 0.5)))
	var hi: int = maxi(1, int(floorf(avg * 2.0)))
	var levels_ok: bool = true
	var trads_ok: bool = mercs.size() == 5
	var detail: Array[String] = []
	for i: int in range(mercs.size()):
		var lvl: int = int(mercs[i].stats.get("level", -1))
		if lvl < lo or lvl > hi:
			levels_ok = false
		var want: String = "Brave" if i == 0 else "Warrior"
		if ContractFixtures.trad_name(mercs[i]) != want:
			trads_ok = false
		detail.append("L%d %s" % [lvl, ContractFixtures.trad_name(mercs[i])])
	TestFixtures.check(res, "enemy_team_merc_levels", levels_ok,
		"enemies %s against a band of %d to %d" % [", ".join(detail), lo, hi])
	TestFixtures.check(res, "enemy_team_merc_traditions", trads_ok, "enemies %s" % ", ".join(detail))
	TestFixtures.check(res, "enemy_team_statics_reset",
		MercGenerator.forced_level == -1 and MercGenerator.forced_tradition == ""
		and MercGenerator.tradition_odds.is_empty(),
		"forced_level %d forced_tradition '%s' odds %s"
		% [MercGenerator.forced_level, MercGenerator.forced_tradition, str(MercGenerator.tradition_odds)])
	var brawl: EventData = ContractLibrary.event("Tavern Brawl")
	var npcs: Array[MercenaryData] = EnemyTeamBuilder.build_mercs(brawl, contract_run, 2)
	var npc_ok: bool = npcs.size() == 5
	for npc: MercenaryData in npcs:
		if npc.tradition != null:
			npc_ok = false
	TestFixtures.check(res, "enemy_team_npc", npc_ok, "enemies %d, Taverngoers carry no tradition" % npcs.size())


static func _case_mishap_roller(res: Dictionary) -> void:
	var config: ContractConfig = ContractLibrary.config().duplicate() as ContractConfig
	var military: ContractData = ContractLibrary.contract_type("Military")
	config.mishap_chance = 100.0
	config.max_mishaps = 1
	var a: Array[String] = MishapRoller.roll(military, config)
	TestFixtures.check(res, "mishap_always", TestFixtures.same_text(a, ["Tavern Brawl"]), "picked %s" % str(a))
	config.mishap_chance = 0.0
	var b: Array[String] = MishapRoller.roll(military, config)
	TestFixtures.check(res, "mishap_never", b.is_empty(), "picked %s" % str(b))
	config.mishap_chance = 100.0
	config.max_mishaps = 3
	var c: Array[String] = MishapRoller.roll(military, config)
	TestFixtures.check(res, "mishap_no_repeat", TestFixtures.same_text(c, ["Tavern Brawl"]), "picked %s" % str(c))
	config.max_mishaps = 1
	var hunt: ContractData = ContractLibrary.contract_type("Monster Hunt")
	var d: Array[String] = MishapRoller.roll(hunt, config)
	TestFixtures.check(res, "mishap_empty_pool", d.is_empty(), "picked %s" % str(d))
	MishapRoller.forced_d100 = 10
	var e: Array[String] = MishapRoller.roll(military, config, 25.0)
	TestFixtures.check(res, "mishap_forced_under", TestFixtures.same_text(e, ["Tavern Brawl"])
		and MishapRoller.last_line == "MISHAP ROLL: d100 10 vs 25.0%", "picked %s line %s" % [str(e), MishapRoller.last_line])
	MishapRoller.forced_d100 = 30
	var f: Array[String] = MishapRoller.roll(military, config, 25.0)
	TestFixtures.check(res, "mishap_forced_over", f.is_empty(), "picked %s" % str(f))
	MishapRoller.forced_d100 = 2
	var g: Array[String] = MishapRoller.roll(military, config, 2.5)
	MishapRoller.forced_d100 = 3
	var h: Array[String] = MishapRoller.roll(military, config, 2.5)
	TestFixtures.check(res, "mishap_forced_fraction", TestFixtures.same_text(g, ["Tavern Brawl"]) and h.is_empty(),
		"d100 2 picked %s, d100 3 picked %s" % [str(g), str(h)])
	MishapRoller.forced_d100 = -1


#The global chance: mercs and Luck price it, clean successes grow it, a fired mishap zeroes it; dispatch rolls it.
static func _case_mishap_tally(res: Dictionary) -> void:
	MishapTally.reset()
	TestFixtures.check(res, "mishap_tally_chance", absf(MishapTally.chance_of(4, 12.0) - 1.4) < 0.001,
		"chance %.3f" % MishapTally.chance_of(4, 12.0))
	TestFixtures.check(res, "mishap_tally_luck_floor", MishapTally.chance_of(4, 40.0) == 0.0,
		"chance %.3f" % MishapTally.chance_of(4, 40.0))
	MishapTally.accrued = 50.0
	TestFixtures.check(res, "mishap_tally_cap", MishapTally.chance_of(4, 12.0) == 40.0,
		"chance %.3f" % MishapTally.chance_of(4, 12.0))
	MishapTally.reset()
	var lucky: MercenaryData = _stat_merc("", {"luck": 10.0})
	var team: Array[MercenaryData] = [lucky]
	TestFixtures.check(res, "mishap_tally_team", absf(MishapTally.chance(team) - 0.5) < 0.001,
		"chance %.3f" % MishapTally.chance(team))
	var other: MercenaryData = _stat_merc("", {"luck": 0.0})
	var padded: Array[MercenaryData] = [lucky, null, other]
	TestFixtures.check(res, "mishap_tally_null_slot", PartyStats.member_count(padded) == 2
		and absf(MishapTally.chance(padded) - MishapTally.chance_of(2, 5.0)) < 0.001,
		"count %d chance %.3f" % [PartyStats.member_count(padded), MishapTally.chance(padded)])
	MishapTally.settle(false, true, team)
	var first: float = MishapTally.accrued
	MishapTally.settle(false, true, team)
	TestFixtures.check(res, "mishap_tally_clean_grows", absf(first - 1.9) < 0.001
		and absf(MishapTally.accrued - 4.1) < 0.001 and MishapTally.clean_streak == 2,
		"accrued %.2f then %.2f streak %d" % [first, MishapTally.accrued, MishapTally.clean_streak])
	var line: String = MishapTally.settle(false, false, team)
	TestFixtures.check(res, "mishap_tally_failure_holds", absf(MishapTally.accrued - 4.1) < 0.001
		and MishapTally.clean_streak == 2 and line == "MISHAP TALLY: failed -> accrued 4.1, streak 2", "line %s" % line)
	line = MishapTally.settle(true, true, team)
	TestFixtures.check(res, "mishap_tally_fired_zeroes", MishapTally.accrued == 0.0 and MishapTally.clean_streak == 0
		and line == "MISHAP TALLY: fired -> accrued 0.0, streak 0", "line %s" % line)
	CampaignClock.reset()
	var contract: ContractData = ContractGenerator.generate("Military")
	var board := ContractBoard.new()
	var posted: BoardEntry = board.post(contract, 0)
	posted.expires_minute = 10000
	var crew: Array[MercenaryData] = ContractFixtures.generated_team(2, 5)
	MishapTally.accrued = 50.0
	MishapRoller.forced_d100 = 1
	var scheduler: ContractScheduler = board.activate(posted.id, crew, 240, 0, Callable())
	MishapRoller.forced_d100 = -1
	var lines: Array[String] = []
	if scheduler != null:
		lines = scheduler.run.log_lines
	TestFixtures.check(res, "mishap_rolled_at_dispatch", scheduler != null
		and TestFixtures.same_text(contract.rolled_mishaps, ["Tavern Brawl"])
		and ContractFixtures.index_of_prefix(lines, "MISHAP CHANCE: ") >= 0,
		"mishaps %s lines %d" % [str(contract.rolled_mishaps), lines.size()])
	if scheduler != null:
		ContractManagerTests._leave(scheduler.run)
	MishapTally.reset()


static func _case_formula_eval(res: Dictionary) -> void:
	var merc: MercenaryData = _stat_merc("Formula", {"cognition": 2, "rescue": 40})
	var a: float = FormulaEventResolver.evaluate("team.rescue - (location.difficulty - 10.0)", merc)
	TestFixtures.check(res, "formula_location_zero", absf(a - 50.0) < 0.001, "value %.3f" % a)
	var b: float = FormulaEventResolver.evaluate("team.cognition * 10.0 - target.luck", merc)
	TestFixtures.check(res, "formula_target_zero", absf(b - 20.0) < 0.001, "value %.3f" % b)
	var c: float = FormulaEventResolver.evaluate("", merc)
	TestFixtures.check(res, "formula_empty", absf(c) < 0.001, "value %.3f" % c)


static func _case_run_helpers(res: Dictionary) -> void:
	var contract_run: ContractRun = _contract_run("Military", 3, 0)
	var doomed: MercenaryData = contract_run.team[1]
	doomed.is_dead = true
	TestFixtures.check(res, "run_living_team", contract_run.living_team().size() == 2,
		"living %d" % contract_run.living_team().size())
	var dead: Array[MercenaryData] = [doomed]
	var moved: Array[MercenaryData] = contract_run.remove_dead(dead)
	TestFixtures.check(res, "run_remove_dead",
		moved.size() == 1 and contract_run.team.size() == 2 and contract_run.casualties.size() == 1,
		"moved %d team %d casualties %d" % [moved.size(), contract_run.team.size(), contract_run.casualties.size()])
	var got: Array[String] = []
	contract_run.line_fn = func(line: String) -> void: got.append(line)
	contract_run.emit("x")
	TestFixtures.check(res, "run_emit", contract_run.log_lines.has("x") and got.size() == 1 and got[0] == "x",
		"log_lines %d collected %s" % [contract_run.log_lines.size(), str(got)])


static func _case_log_path(res: Dictionary) -> void:
	var path: String = EncounterLogger.current_log_path()
	TestFixtures.check(res, "log_path_shape", path == "" or path.ends_with(".txt"), "path '%s'" % path)


#One battle set up and finalized per flag set in a scratch folder under user://: no flags write no file,
#--include_log the text log only, --view_map the viewer pages and the level dump only, and suppressed set
#on top of --view_map writes nothing.
static func _case_log_switches(res: Dictionary) -> void:
	var kept: Array = [EncounterLogger.suppressed, EncounterLogger.text_log, EncounterLogger.view_map,
		EncounterLogger.log_dir]
	var dir: String = EncounterLogger.LOG_DIR + "/log_switch_test"
	var field: BattlefieldArea = ContractTerrain.field_for(ContractLibrary.event("Assist with the Skirmish"),
		ContractFixtures.location("Rossade"), 1, 1)
	var cases: Array = [["none", [], false, 0, 0, 0], ["include_log", ["--include_log"], false, 1, 0, 0],
		["view_map", ["--view_map"], false, 0, 2, 1], ["both", ["--include_log", "--view_map"], false, 1, 2, 1],
		["suppressed_view_map", ["--view_map"], true, 0, 0, 0]]
	for case: Array in cases:
		_clear_dir(dir)
		EncounterLogger.log_dir = dir
		EncounterLogger.apply_flags(PackedStringArray(case[1]))
		if bool(case[2]):
			EncounterLogger.suppressed = true
		var a: Array[MercenaryData] = [MercGenerator.generate(0)]
		var b: Array[MercenaryData] = [MercGenerator.generate(1)]
		var state: BattleState = BattleState.create(a, b, field)
		AutoBattle.setup(state, Callable(), "switch test")
		CriticalSuccessSystem.banking = false
		AutoBattle.finalize(state, Callable())
		var counts: Array[int] = [0, 0, 0]
		var files: PackedStringArray = _files_in(dir)
		for file_name: String in files:
			if file_name.ends_with("_level.txt"):
				counts[2] += 1
			elif file_name.ends_with(".html"):
				counts[1] += 1
			elif file_name.ends_with(".txt"):
				counts[0] += 1
		TestFixtures.check(res, "log_switch_%s" % str(case[0]),
			counts[0] == int(case[3]) and counts[1] == int(case[4]) and counts[2] == int(case[5])
			and files.size() == int(case[3]) + int(case[4]) + int(case[5]),
			"text %d html %d level %d of %d files" % [counts[0], counts[1], counts[2], files.size()])
	_clear_dir(dir)
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	EncounterLogger.suppressed = kept[0]
	EncounterLogger.text_log = kept[1]
	EncounterLogger.view_map = kept[2]
	EncounterLogger.log_dir = kept[3]


static func _clear_dir(dir: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(dir)
	for file_name: String in _files_in(dir):
		DirAccess.remove_absolute(abs_dir + "/" + file_name)


#File names in a user:// folder; empty when the folder does not exist.
static func _files_in(dir: String) -> PackedStringArray:
	var abs_dir: String = ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return PackedStringArray()
	return DirAccess.get_files_at(abs_dir)


static func _display_name(loc: LocationData) -> String:
	if loc == null:
		return "Unknown"
	if loc.demonym != "":
		return loc.demonym
	return loc.location_name


#The Cat row's Min and Max Mercs 1 reach the generated contract; a blank row keeps the config defaults.
static func _case_generator_mercs(res: Dictionary) -> void:
	var config: ContractConfig = ContractLibrary.config()
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	TestFixtures.check(res, "cat_solo", cat != null and cat.max_mercs == 1 and cat.min_mercs == 1
		and ContractBoard.merc_min_for(cat) == 1,
		"null" if cat == null else "max %d min %d" % [cat.max_mercs, cat.min_mercs])
	var crew: ContractData = ContractGenerator.generate("Military")
	TestFixtures.check(res, "blank_defaults", crew != null and crew.max_mercs == config.default_max_mercs
		and crew.min_mercs == config.board_merc_min,
		"null" if crew == null else "max %d min %d" % [crew.max_mercs, crew.min_mercs])
	var events: Array[EventData] = []
	var row: ContractData = ContractResourceBuilder.build_contract({"Contract Name": "TEST Mercs",
		"Contract Type": "Help", "Min Mercs": "2", "Max Mercs": "4", "_row": 97}, events)
	var made: ContractData = ContractGenerator.generate_row(row, 1, 1.0, "")
	TestFixtures.check(res, "generate_row_range", made != null and made.max_mercs == 4 and made.min_mercs == 2
		and row.max_mercs == 4 and row.min_mercs == 2,
		"null" if made == null else "max %d min %d" % [made.max_mercs, made.min_mercs])


#The live header ends in Unsavory with no data cells; the build warns about none and every row reads 0.
static func _case_unsavory_column(res: Dictionary) -> void:
	var live: Array[PackedStringArray] = TsvReader.load_tsv(DataManager.CONTRACTS_TSV)
	var head: PackedStringArray = live[0] if not live.is_empty() else PackedStringArray()
	TestFixtures.check(res, "unsavory:header_last", not head.is_empty() and head[head.size() - 1] == "Unsavory",
		"%d cells" % head.size())
	var out: Dictionary = ContractResourceBuilder.build_all()
	var noisy: Array[String] = []
	for text: String in ContractResourceBuilder.last_warnings:
		if text.contains("Unsavory") or text.contains("unsavory"):
			noisy.append(text)
	TestFixtures.check(res, "unsavory:no_warnings", noisy.is_empty(), ", ".join(noisy))
	var marked: Array[String] = []
	for key: Variant in ContractResourceBuilder.memory_contracts:
		var data: ContractData = ContractResourceBuilder.memory_contracts[key] as ContractData
		if data != null and data.unsavory != 0:
			marked.append("%s %d" % [String(key), data.unsavory])
	TestFixtures.check(res, "unsavory:rows_read_zero", marked.is_empty()
		and ContractResourceBuilder.memory_contracts.size() == int(out["contracts"]),
		"%d rows; nonzero: %s" % [ContractResourceBuilder.memory_contracts.size(), ", ".join(marked)])


#The Unsavory cell check takes blank, true/false/yes/no or 0..100; then the three settlement types.
static func _case_unsavory_validator(res: Dictionary) -> void:
	var events: Array[EventData] = []
	var counts: Array[String] = []
	var expect: Dictionary = {"40": 0, "": 0, "TRUE": 0, "abc": 1, "120": 1}
	var wrong: Array[String] = []
	for cell: String in expect:
		var row: Dictionary = {"Contract Name": "TEST Unsavory", "Contract Type": "Help", "Unsavory": cell, "_row": 98}
		var data: ContractData = ContractResourceBuilder.build_contract(row, events)
		var hits: int = TestFixtures.count_lines(ContractDataValidator.validate_contract(data, row), "Unsavory")
		counts.append("'%s' %d" % [cell, hits])
		if mini(hits, 1) != int(expect[cell]) or ContractDataValidator.unsavory_cell_ok(cell) != (int(expect[cell]) == 0):
			wrong.append(cell)
	TestFixtures.check(res, "unsavory_validator", wrong.is_empty(), ", ".join(PackedStringArray(counts)))
	var types: Array[bool] = []
	for type_name: String in ["Settlement", "Uppercity", "Undercity", "Country", "Area"]:
		types.append(LocationData.is_settlement_type(type_name))
	var want: Array[bool] = [true, true, true, false, false]
	TestFixtures.check(res, "settlement_types", types == want, str(types))


#The Local column; the Cat row reads true, a blank cell false, "yes" false with one validator warning.
static func _case_local_cell(res: Dictionary) -> void:
	var live: Array[PackedStringArray] = TsvReader.load_tsv(DataManager.CONTRACTS_TSV)
	var old: Array[PackedStringArray] = TsvReader.load_tsv(DataManager.CONTRACTS_OLD_TSV)
	var live_head: PackedStringArray = live[0] if not live.is_empty() else PackedStringArray()
	var old_head: PackedStringArray = old[0] if not old.is_empty() else PackedStringArray()
	TestFixtures.check(res, "local:sheet_cells", live_head.size() == 43 and live_head[41] == "Local"
		and old_head.size() == 42 and old_head[41] == "Local",
		"live %d old %d" % [live_head.size(), old_head.size()])
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	TestFixtures.check(res, "local:cat_true", cat != null and cat.local, "null" if cat == null else str(cat.local))
	var events: Array[EventData] = []
	var blank_row: Dictionary = {"Contract Name": "TEST Local Blank", "Contract Type": "Help", "_row": 94}
	var blank: ContractData = ContractResourceBuilder.build_contract(blank_row, events)
	var blank_warned: bool = TestFixtures.has_line(ContractDataValidator.validate_contract(blank, blank_row), "column Local:")
	TestFixtures.check(res, "local:blank_false", not blank.local and not blank_warned, "local %s" % str(blank.local))
	var false_row: Dictionary = {"Contract Name": "TEST Local False", "Contract Type": "Help", "Local": "false", "_row": 95}
	var lower: ContractData = ContractResourceBuilder.build_contract(false_row, events)
	var true_row: Dictionary = {"Contract Name": "TEST Local True", "Contract Type": "Help", "Local": "true", "_row": 96}
	var upper: ContractData = ContractResourceBuilder.build_contract(true_row, events)
	var quiet: int = TestFixtures.count_lines(ContractDataValidator.validate_contract(lower, false_row), "column Local:") \
		+ TestFixtures.count_lines(ContractDataValidator.validate_contract(upper, true_row), "column Local:")
	TestFixtures.check(res, "local:case_free", not lower.local and upper.local and quiet == 0,
		"false %s true %s warnings %d" % [str(lower.local), str(upper.local), quiet])
	var yes_row: Dictionary = {"Contract Name": "TEST Local Yes", "Contract Type": "Help", "Local": "yes", "_row": 97}
	var yes: ContractData = ContractResourceBuilder.build_contract(yes_row, events)
	var warned: Array[String] = ContractDataValidator.validate_contract(yes, yes_row)
	TestFixtures.check(res, "local:yes_false_warns", not yes.local
		and TestFixtures.count_lines(warned, "column Local:") == 1,
		"local %s warnings %s" % [str(yes.local), str(warned)])


static func _case_generator(res: Dictionary) -> void:
	var config: ContractConfig = ContractLibrary.config()
	var saved: String = config.test_primary_event
	config.test_primary_event = "Assist with the Skirmish"
	var c: ContractData = ContractGenerator.generate("Military")
	config.test_primary_event = saved
	TestFixtures.check(res, "generator_not_null", c != null, "contract %s" % ("null" if c == null else c.contract_type))
	if c == null:
		return
	TestFixtures.check(res, "generator_status", c.status == "Draft", "status %s" % c.status)
	TestFixtures.check(res, "generator_reward", c.reward_notes == 300 and c.max_mercs == 3,
		"reward %d max mercs %d" % [c.reward_notes, c.max_mercs])
	TestFixtures.check(res, "generator_primary", c.assigned_primary_event == "Assist with the Skirmish",
		"primary %s" % c.assigned_primary_event)
	TestFixtures.check(res, "generator_mishaps", c.rolled_mishaps.is_empty(), "mishaps %s" % str(c.rolled_mishaps))
	var a: LocationData = ContractFixtures.location(c.location_a)
	TestFixtures.check(res, "generator_location_a", a != null and ContractTerrain.has_terrain(a),
		"location_a %s terrain %s" % [c.location_a, ContractTerrain.describe(a)])
	var b: LocationData = ContractFixtures.location(c.location_b)
	TestFixtures.check(res, "generator_location_b",
		b != null and b.location_type == "Country" and b.demonym != "" and (a == null or b.demonym != a.demonym),
		"location_b %s type %s demonym %s" % [c.location_b, "none" if b == null else b.location_type, "none" if b == null else b.demonym])
	TestFixtures.check(res, "generator_description",
		not c.description.contains("[") and c.description.contains(_display_name(a)) and c.description.contains(_display_name(b)),
		"description %s" % c.description)
	var bad: ContractData = ContractGenerator.generate("Nonsense")
	TestFixtures.check(res, "generator_unknown_type", bad == null, "contract %s" % ("null" if bad == null else bad.contract_type))


static func _case_generator_locations(res: Dictionary) -> void:
	var all_ok: bool = true
	var bad_name: String = ""
	for _i: int in range(50):
		var loc: LocationData = ContractGenerator.pick_location_a()
		if loc == null:
			all_ok = false
			bad_name = "null"
			break
		if not ContractTerrain.has_terrain(loc) or not ContractGenerator._hosts_contracts(loc) \
				or loc.location_type != "Country":
			all_ok = false
			bad_name = loc.location_name
			break
	TestFixtures.check(res, "pick_location_a_terrain", all_ok, "50 rolls, first bad %s" % (bad_name if bad_name != "" else "none"))
	var sea_a: LocationData = ContractFixtures.location("Abbscurite Vein")
	var spared: bool = true
	for _i: int in range(40):
		var opp: LocationData = ContractGenerator.pick_location_b(sea_a)
		if opp == null or sea_a.nations.has(opp.location_name):
			spared = false
	var open_b: LocationData = ContractGenerator.pick_location_b(ContractFixtures.location("Gledd Sea"))
	spared = spared and open_b != null and open_b.location_type == "Country"
	TestFixtures.check(res, "pick_location_b_skips_nations", spared, "Abbscurite Vein nations %s; Gledd Sea opponent %s"
		% [str(sea_a.nations), open_b.location_name if open_b != null else "none"])
	var b: LocationData = ContractGenerator.pick_location_b(null)
	TestFixtures.check(res, "pick_location_b_country",
		b != null and b.location_type == "Country" and b.demonym != "",
		"location %s" % ("null" if b == null else "%s %s %s" % [b.location_name, b.location_type, b.demonym]))
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var austyg: LocationData = ContractFixtures.location("Austyg")
	var want: String = "%s vs %s" % [_display_name(aerdis), _display_name(austyg)]
	var got: String = ContractGenerator.fill_description("[location_a.demonym] vs [location_b.demonym]", aerdis, austyg)
	TestFixtures.check(res, "fill_description", got == want and got.begins_with("Aerdan vs "), "got %s want %s" % [got, want])


#A Local row is placed at the guild home; a row that is not Local keeps its Possible Locations pool.
static func _case_local_home(res: Dictionary) -> void:
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	TestFixtures.check(res, "local:named_home", cat != null and cat.local and cat.location_a == GenConstants.GUILD_HOME,
		"null" if cat == null else "location %s local %s" % [cat.location_a, str(cat.local)])
	var row: ContractData = ContractGenerator.generate("Military")
	if row == null:
		TestFixtures.check(res, "local:named_pool_kept", false, "Military generated null")
		return
	row.local = false
	var pool: Array[String] = ["Aerdis"]
	row.possible_locations = pool
	var made: ContractData = ContractGenerator.generate_row(row, 3, 2.0, "")
	TestFixtures.check(res, "local:named_pool_kept", made != null and pool.has(made.location_a),
		"null" if made == null else "location %s" % made.location_a)


static func _case_location_pool(res: Dictionary) -> void:
	var c := ContractData.new()
	c.contract_type = "TEST Pool"
	var no_names: Array[String] = []
	var ad: Array[String] = ["Aerdis"]
	var row: Array[String] = ["Aerdis", "Buern"]
	var overlap: Array[String] = ["Aerdis", "Okun"]
	var disjoint: Array[String] = ["Okun"]
	var blank_row: Array[String] = ContractGenerator.location_pool(c, ad)
	TestFixtures.check(res, "location_pool_blank_row", _same_names(blank_row, ["Aerdis"]), "pool %s" % str(blank_row))
	c.possible_locations = row
	var no_ad: Array[String] = ContractGenerator.location_pool(c, no_names)
	TestFixtures.check(res, "location_pool_no_ad", _same_names(no_ad, ["Aerdis", "Buern"]), "pool %s" % str(no_ad))
	var shared: Array[String] = ContractGenerator.location_pool(c, overlap)
	TestFixtures.check(res, "location_pool_overlap", _same_names(shared, ["Aerdis"]), "pool %s" % str(shared))
	var apart: Array[String] = ContractGenerator.location_pool(c, disjoint)
	TestFixtures.check(res, "location_pool_disjoint", _same_names(apart, ["Aerdis", "Buern"]), "pool %s" % str(apart))
	var off_pool: String = ""
	for _i: int in range(20):
		var loc: LocationData = ContractGenerator.pick_location_among(ContractGenerator.location_pool(c, no_names))
		var drawn: String = loc.location_name if loc != null else "null"
		if not row.has(drawn):
			off_pool = drawn
			break
	TestFixtures.check(res, "location_pool_draws", off_pool == "",
		"20 draws in Aerdis, Buern" if off_pool == "" else "drew %s" % off_pool)
	var military: Array[String] = ["Military"]
	var made: ContractData = ContractGenerator.generate_for(military, ad, 0.5, 5.0)
	TestFixtures.check(res, "location_pool_generate_for",
		made != null and ContractGenerator.location_pool(made, ad).has(made.location_a),
		"null contract" if made == null else "location_a %s possible locations %s" % [made.location_a, str(made.possible_locations)])


#location_pool promises no order, so its names compare sorted.
static func _same_names(actual: Array, expected: Array) -> bool:
	var a: Array = actual.duplicate()
	var b: Array = expected.duplicate()
	a.sort()
	b.sort()
	return TestFixtures.same_text(a, b)


static func _case_generate_for(res: Dictionary) -> void:
	var home: LocationData = ContractGenerator.pick_location_a()
	var home_name: String = home.location_name if home != null else ""
	var types: Array[String] = ["Entertain", "Military"]
	var places: Array[String] = ["Nowhere", home_name]
	var built: int = 0
	var type_bad: String = ""
	var place_bad: String = ""
	var diff_bad: String = ""
	for _i: int in range(20):
		var c: ContractData = ContractGenerator.generate_for(types, places, 1.5, 3.0)
		if c == null:
			continue
		built += 1
		if type_bad == "" and not types.has(c.contract_type):
			type_bad = c.contract_type
		if place_bad == "" and not ContractGenerator.location_pool(c, places).has(c.location_a):
			place_bad = c.location_a
		if diff_bad == "" and (c.difficulty < 1.5 or c.difficulty > 3.0):
			diff_bad = "%.1f" % c.difficulty
	TestFixtures.check(res, "generate_for_built", home_name != "" and built == 20, "%d of 20 in %s" % [built, home_name])
	TestFixtures.check(res, "generate_for_type", type_bad == "",
		"first type off the picks %s" % (type_bad if type_bad != "" else "none"))
	TestFixtures.check(res, "generate_for_location", place_bad == "",
		"first location_a off %s: %s" % [home_name, place_bad if place_bad != "" else "none"])
	TestFixtures.check(res, "generate_for_difficulty", diff_bad == "",
		"first difficulty off [1.5, 3]: %s" % (diff_bad if diff_bad != "" else "none"))
	var military: Array[String] = ["Military"]
	var nowhere: Array[String] = ["Nowhere"]
	var anywhere: Array[String] = []
	var lost: ContractData = ContractGenerator.generate_for(military, nowhere, 0.5, 5.0)
	var lost_at: LocationData = null
	if lost != null:
		lost_at = ContractFixtures.location(lost.location_a)
	TestFixtures.check(res, "generate_for_unknown_location",
		lost_at != null and ContractTerrain.has_terrain(lost_at) and ContractGenerator._hosts_contracts(lost_at),
		"location_a %s" % ("null contract" if lost == null else lost.location_a))
	var odd: Array[String] = ["Nonsense"]
	var any_type: ContractData = ContractGenerator.generate_for(odd, anywhere, 0.5, 5.0)
	TestFixtures.check(res, "generate_for_unknown_type",
		any_type != null and ContractLibrary.contract_type_names().has(any_type.contract_type),
		"contract %s" % ("null" if any_type == null else any_type.contract_type))
	var flipped: ContractData = ContractGenerator.generate_for(military, anywhere, 4.0, 2.0)
	TestFixtures.check(res, "generate_for_flipped_band",
		flipped != null and flipped.difficulty >= 2.0 and flipped.difficulty <= 4.0,
		"difficulty %s" % ("null" if flipped == null else "%.1f" % flipped.difficulty))
	var pinned: ContractData = ContractGenerator.generate_for(military, anywhere, 2.5, 2.5)
	TestFixtures.check(res, "generate_for_pinned_band", pinned != null and is_equal_approx(pinned.difficulty, 2.5),
		"difficulty %s" % ("null" if pinned == null else "%.1f" % pinned.difficulty))


static func _case_target_parse(res: Dictionary) -> void:
	var full: String = "random:level=10-20, count=party+1, tradition=Warrior, skew=Dexterity, type=Beast"
	var beast: Dictionary = {"source": "monster", "type": "Beast", "pick": "all"}
	var rounds: Array[Dictionary] = [
		{"label": "blank", "cell": "", "out": "", "want": {"source": ""}},
		{"label": "npc", "cell": "npc:Bandit Leader", "out": "npc:Bandit Leader",
			"want": {"source": "npc", "name": "Bandit Leader"}},
		{"label": "monster", "cell": "monster:Beast:all", "out": "monster:Beast:all", "want": beast},
		{"label": "monster_no_pick", "cell": "monster:Beast", "out": "monster:Beast:all", "want": beast},
		{"label": "random_full", "cell": full, "out": full, "want": {"source": "random", "level_mode": "range",
			"level_min": 10, "level_max": 20, "count_mode": "party", "party_plus": 1, "tradition": "Warrior",
			"skew": "Dexterity", "type": "Beast"}},
		{"label": "random_defaults", "cell": "random:", "out": ContractTarget.DEFAULT_RANDOM,
			"want": {"source": "random", "level_mode": "party", "count_mode": "party", "party_plus": 0}},
		{"label": "random_order", "cell": "random:count=3, level=12", "out": "random:level=12, count=3",
			"want": {"source": "random", "level_mode": "fixed", "level": 12, "count_mode": "fixed", "count": 3}},
		{"label": "random_spaces", "cell": " random: level = party , count = party+2 ",
			"out": "random:level=party, count=party+2",
			"want": {"source": "random", "level_mode": "party", "count_mode": "party", "party_plus": 2}},
		{"label": "random_zeros", "cell": "random:level=00000, count=00012", "out": "random:level=0, count=12",
			"want": {"source": "random", "level_mode": "fixed", "level": 0, "count_mode": "fixed", "count": 12}},
	]
	for entry: Dictionary in rounds:
		var spec: Dictionary = ContractTarget.parse(str(entry["cell"]))
		var out: String = ContractTarget.compose(spec)
		TestFixtures.check(res, "target_parse_" + str(entry["label"]),
			_spec_has(spec, entry["want"]) and out == str(entry["out"]),
			"'%s' composed '%s', error '%s'" % [entry["cell"], out, spec["error"]])
	TestFixtures.check(res, "target_parse_monster_same_spec",
		ContractTarget.parse("monster:Beast") == ContractTarget.parse("monster:Beast:all"),
		"monster:Beast against monster:Beast:all")
	var rejects: Array[String] = ["foo:bar", "npc:", "monster:", "monster:Beast:all:x", "random:level=x",
		"random:level=5-3", "random:level=300", "random:count=0", "random:count=100", "random:count=party+10",
		"random:skew=melee", "random:bogus=1", "random:level=1, level=2", "NPC:Bandit Leader", "random:level=00300"]
	var bad: Array[String] = []
	for cell: String in rejects:
		var spec: Dictionary = ContractTarget.parse(cell)
		var rest: Dictionary = spec.duplicate()
		rest["ok"] = true
		rest["error"] = ""
		if bool(spec["ok"]) or str(spec["error"]) == "" or rest != ContractTarget.blank_spec():
			bad.append(cell)
	TestFixtures.check(res, "target_parse_rejects", bad.is_empty(), TestFixtures.detail(bad, rejects.size(), "cells"))


#True when spec parsed ok and holds every value of want.
static func _spec_has(spec: Dictionary, want: Dictionary) -> bool:
	if not bool(spec.get("ok", false)):
		return false
	for key: String in want:
		if str(spec.get(key, "")) != str(want[key]):
			return false
	return true


#complete() is true only for a spec whose composed cell parses back to the same values.
static func _case_target_complete(res: Dictionary) -> void:
	var whole: Array[String] = ["", "random:", "npc:Bandit Leader", "monster:Beast"]
	var done: int = 0
	for cell: String in whole:
		if ContractTarget.complete(ContractTarget.parse(cell)):
			done += 1
	TestFixtures.check(res, "target_complete", done == whole.size(), "%d of %d parsed cells" % [done, whole.size()])
	var kept: Array[Dictionary] = [{"source": "npc", "name": "Bandit Leader"},
		{"source": "monster", "type": "Beast", "pick": "Dire Wolf"},
		{"source": "random", "level_mode": "range", "level_min": 5, "level_max": 9, "party_plus": 3,
			"tradition": "Warrior", "skew": "Vigor", "type": "Undead"}]
	var lost: Array[String] = []
	for want: Dictionary in kept:
		var spec: Dictionary = _target_spec(want)
		var cell: String = ContractTarget.compose(spec)
		if not ContractTarget.complete(spec) or not _spec_has(ContractTarget.parse(cell), want):
			lost.append(cell)
	TestFixtures.check(res, "target_complete_round_trip", lost.is_empty(),
		TestFixtures.detail(lost, kept.size(), "specs"))
	var broken: Array[Dictionary] = [{"source": "npc"}, {"source": "monster"}, {"source": "bogus"},
		{"source": "monster", "type": "Beast:Kin"}, {"source": "monster", "type": "Beast", "pick": "Dire:Wolf"},
		{"source": "random", "tradition": "Hedge, Wild"}, {"source": "random", "type": "Beast, Kin"},
		{"source": "random", "tradition": "Hedge, skew=Vigor"}, {"source": "random", "party_plus": 12},
		{"source": "random", "level_mode": "fixed", "level": 300}, ContractTarget.parse("garbage"),
		{"source": "random", "level_mode": "range", "level_min": 30, "level_max": 10}, ContractTarget.parse("npc:"),
		{"source": "random", "count_mode": "fixed", "count": 0}]
	var passed: Array[String] = []
	for values: Dictionary in broken:
		if ContractTarget.complete(_target_spec(values)):
			passed.append(str(values))
	TestFixtures.check(res, "target_complete_rejects", passed.is_empty(),
		TestFixtures.detail(passed, broken.size(), "specs"))


static func _target_spec(values: Dictionary) -> Dictionary:
	var spec: Dictionary = ContractTarget.blank_spec()
	spec.merge(values, true)
	return spec


static func _case_target_display(res: Dictionary) -> void:
	var cases: Array[Array] = [["npc:Bandit Leader", "Rolf", "Bandit Leader Rolf"],
		["npc:Bandit Leader", "", "Bandit Leader"], ["monster:Beast:all", "", "Beast"],
		["monster:Beast:Dire Wolf", "", "Dire Wolf"], ["random:level=party, count=party", "", "Mercenaries"],
		["random:tradition=Warrior", "", "Warrior"], ["random:type=Undead", "", "Undead"], ["garbage", "x", ""],
		["", "x", ""]]
	for i: int in range(cases.size()):
		var entry: Array = cases[i]
		var got: String = ContractTarget.display_name(str(entry[0]), str(entry[1]))
		TestFixtures.check(res, "target_display_%d" % i, got == str(entry[2]),
			"'%s' with '%s' gave '%s'" % [entry[0], entry[1], got])


static func _case_description_pick(res: Dictionary) -> void:
	var data: ContractData = ContractData.new()
	data.description_template = "T"
	var empty_pick: String = ContractGenerator.pick_description(data)
	data.descriptions.assign(["", " "])
	var blank_pick: String = ContractGenerator.pick_description(data)
	TestFixtures.check(res, "description_pick_template", empty_pick == "T" and blank_pick == "T",
		"no entries '%s', blank entries '%s'" % [empty_pick, blank_pick])
	data.descriptions.assign(["A", "B"])
	var seen: Dictionary = {}
	for _i: int in range(40):
		seen[ContractGenerator.pick_description(data)] = true
	TestFixtures.check(res, "description_pick_entries", seen.size() == 2 and seen.has("A") and seen.has("B"),
		"picked %s" % str(seen.keys()))


static func _case_fill_tags(res: Dictionary) -> void:
	var text: String = "Find %target% near %location% for %requestor%."
	var filled: String = ContractGenerator.fill_tags(text, "Bandit Leader Rolf", "Harrow", "Mira")
	TestFixtures.check(res, "fill_tags_values", filled == "Find Bandit Leader Rolf near Harrow for Mira.", filled)
	var blank: String = ContractGenerator.fill_tags(text, "", "", "")
	TestFixtures.check(res, "fill_tags_blank", blank == "Find Unknown near Unknown for Unknown.", blank)
	var plain: String = ContractGenerator.fill_tags("Escort the caravan.", "x", "y", "z")
	var token: String = ContractGenerator.fill_tags("Rescue [location_a.name]", "x", "y", "z")
	TestFixtures.check(res, "fill_tags_untouched",
		plain == "Escort the caravan." and token == "Rescue [location_a.name]", "'%s' and '%s'" % [plain, token])
	GuildIdentity.reset()
	var guild: String = ContractGenerator.fill_tags("Work for %guildname%.", "x", "y", "z")
	TestFixtures.check(res, "fill_tags_guildname", guild == "Work for %s." % GenConstants.GUILD_NAME
		and GenConstants.GUILD_NAME == "Mercday", guild)


static func _case_fill_tags_guild_name(res: Dictionary) -> void:
	var text: String = "Work for %guildname%."
	GuildIdentity.set_guild_name("Test Guild")
	var named: String = ContractGenerator.fill_tags(text, "x", "y", "z")
	GuildIdentity.reset()
	var reset_text: String = ContractGenerator.fill_tags(text, "x", "y", "z")
	TestFixtures.check(res, "fill_tags_guild_identity",
		named == "Work for Test Guild." and reset_text == "Work for %s." % GenConstants.GUILD_NAME,
		"'%s' and '%s'" % [named, reset_text])


static func _case_fill_tags_empty_guild_name(res: Dictionary) -> void:
	GuildIdentity.set_guild_name("")
	var text: String = ContractGenerator.fill_tags("Work for %guildname%.", "x", "y", "z")
	GuildIdentity.reset()
	TestFixtures.check(res, "fill_tags_empty_guild_name", text == "Work for %s." % GenConstants.GUILD_NAME, text)


static func _case_requestor_name(res: Dictionary) -> void:
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var data: ContractData = ContractData.new()
	data.issuer_type = "place"
	data.issuer = " Aerdis "
	var place: String = ContractGenerator.requestor_name(data, aerdis)
	TestFixtures.check(res, "requestor_place", place == "Aerdis", "'%s'" % place)
	data.issuer_type = "org"
	data.issuer = "Guild"
	var org: String = ContractGenerator.requestor_name(data, aerdis)
	TestFixtures.check(res, "requestor_org", org == "Guild", "'%s'" % org)
	data.issuer_type = "person"
	var person: String = ContractGenerator.requestor_name(data, aerdis)
	var nobody: String = ContractGenerator.requestor_name(data, null)
	TestFixtures.check(res, "requestor_person", aerdis != null and person.strip_edges() != "" and nobody == "",
		"Aerdis '%s', no location '%s'" % [person, nobody])
	data.issuer_type = ""
	var unset: String = ContractGenerator.requestor_name(data, aerdis)
	TestFixtures.check(res, "requestor_unset", unset == "", "'%s'" % unset)
	var events: Array[EventData] = []
	var row: ContractData = ContractResourceBuilder.build_contract({"Contract Name": "TEST Issuers",
		"Contract Type": "Help", "Issuer Type": "place", "Issuer": "Aerdis, Rossade", "_row": 98}, events)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 51
	var made: ContractData = ContractGenerator.generate_row(row, 3, 2.0, "", rng)
	rng.seed = 51
	var twin: ContractData = ContractGenerator.generate_row(row, 3, 2.0, "", rng)
	var one: String = made.issuer if made != null else ""
	TestFixtures.check(res, "requestor_issuer_list_pick", ["Aerdis", "Rossade"].has(one)
		and made.requestor_name == one and row.issuer == "Aerdis, Rossade" and twin != null and twin.issuer == one,
		"picked '%s', requestor '%s', row '%s'" % [one, made.requestor_name if made != null else "", row.issuer])


static func _case_target_name(res: Dictionary) -> void:
	var aerdis: LocationData = ContractFixtures.location("Aerdis")
	var data: ContractData = ContractData.new()
	var cases: Array[Array] = [["", ""], ["monster:Beast:all", "Beast"], ["random:tradition=Warrior", "Warrior"],
		["garbage", ""]]
	for i: int in range(cases.size()):
		var entry: Array = cases[i]
		data.target = str(entry[0])
		var got: String = ContractGenerator.target_name(data, aerdis)
		TestFixtures.check(res, "target_name_%d" % i, got == str(entry[1]), "'%s' gave '%s'" % [entry[0], got])
	data.target = "npc:Bandit Leader"
	var named: String = ContractGenerator.target_name(data, aerdis)
	var one_more: bool = named.begins_with("Bandit Leader ") and named.split(" ", false).size() == 3
	TestFixtures.check(res, "target_name_npc", aerdis != null and (named == "Bandit Leader" or one_more),
		"'%s'" % named)
	var alone: String = ContractGenerator.target_name(data, null)
	TestFixtures.check(res, "target_name_npc_no_place", alone == "Bandit Leader", "'%s'" % alone)


#Every row's Target and Issuer Type cells are blank today, so both generated names stay blank. _build loads its row by
#type name, so the hand-built row runs through pick_description, fill_tags and target_name.
static func _case_build_tags(res: Dictionary) -> void:
	var home: LocationData = ContractGenerator.pick_location_a()
	var home_name: String = home.location_name if home != null else ""
	var types: Array[String] = ["Entertain", "Military"]
	var places: Array[String] = ["Nowhere", home_name]
	var built: int = 0
	var bad: Array[String] = []
	for _i: int in range(10):
		var c: ContractData = ContractGenerator.generate_for(types, places, 1.5, 3.0)
		if c == null:
			continue
		built += 1
		if c.description.contains("%") or c.target_name != "" or c.requestor_name != "":
			bad.append("%s '%s' target '%s' requestor '%s'" % [c.contract_type, c.description, c.target_name,
				c.requestor_name])
	TestFixtures.check(res, "build_tags_generated", built == 10 and bad.is_empty(),
		"%d of 10 built, %s" % [built, TestFixtures.detail(bad, built, "with a percent sign or a name")])
	var row: ContractData = ContractData.new()
	row.descriptions.assign(["Rescue %target% from %location%"])
	row.target = "monster:Beast:all"
	var text: String = ContractGenerator.fill_tags(
		ContractGenerator.fill_description(ContractGenerator.pick_description(row), home, null),
		ContractGenerator.target_name(row, home), ContractGenerator._place_name(home),
		ContractGenerator.requestor_name(row, home))
	TestFixtures.check(res, "build_tags_hand_row", home_name != "" and text == "Rescue Beast from %s" % home_name,
		"'%s' at %s" % [text, home_name])


static func _case_log_write(res: Dictionary) -> void:
	var r := ContractRun.new()
	r.log_lines.assign(["alpha", "beta"])
	var kept_text_log: bool = EncounterLogger.text_log
	EncounterLogger.text_log = false
	var files_before: int = TestFixtures.contract_log_files()
	var off_path: String = ContractLog.write(r)
	TestFixtures.check(res, "log_write_off", off_path == "" and TestFixtures.contract_log_files() == files_before,
		"path %s files %d then %d" % [off_path, files_before, TestFixtures.contract_log_files()])
	EncounterLogger.text_log = true
	var path: String = ContractLog.write(r)
	EncounterLogger.text_log = kept_text_log
	TestFixtures.check(res, "log_write_name",
		path != "" and path.get_file().begins_with("contract_log_") and path.ends_with(".txt"),
		"path %s" % path)
	var text: String = FileAccess.get_file_as_string(path) if path != "" else ""
	TestFixtures.check(res, "log_write_content", text == "alpha\nbeta\n", "text %s" % text.replace("\n", "|"))


static func _case_merc_line(res: Dictionary) -> void:
	var merc: MercenaryData = MercGenerator.generate(0)
	var want: String = "%s L%d %s" % [merc.merc_name, int(merc.stats.get("level", 0)), ContractFixtures.trad_name(merc)]
	TestFixtures.check(res, "merc_line_generated", ContractLog.merc_line(merc) == want, "line %s" % ContractLog.merc_line(merc))
	var empty: MercenaryData = _stat_merc("Nobody")
	TestFixtures.check(res, "merc_line_npc", ContractLog.merc_line(empty) == "Nobody L0 NPC", "line %s" % ContractLog.merc_line(empty))


#Event Config warnings: a bad value, a cell with no event or a blank event name, and a valid Chase cell kept silent.
static func _case_event_config_validator(res: Dictionary) -> void:
	var probe: ContractData = ContractData.new()
	probe.contract_type = "TEST Event"
	probe.completion = "event:Fight Bandits"
	probe.event_config = "bandits=9"
	var warned: Array[String] = _event_config_warnings(probe)
	TestFixtures.check(res, "event_config_warns", warned.size() == 1
		and warned[0].find("bandits must be 0.5 to 4 in steps of 0.5") >= 0, "; ".join(warned))
	probe.completion = ""
	probe.event_config = "bandits=1"
	warned = _event_config_warnings(probe)
	TestFixtures.check(res, "event_config_without_event", warned.size() == 1
		and warned[0].ends_with("set without an event completion"), "; ".join(warned))
	probe.completion = "event:Chase"
	probe.event_config = "chase=foot; chasing=target"
	warned = _event_config_warnings(probe)
	TestFixtures.check(res, "event_config_valid_silent", warned.is_empty(), "; ".join(warned))
	probe.completion = "event:"
	probe.event_config = "bandits=1"
	warned = _event_config_warnings(probe)
	TestFixtures.check(res, "event_config_blank_event", warned.size() == 1
		and warned[0].ends_with("set without an event completion"), "; ".join(warned))


#The Event Config warnings validate_contract gives probe as sheet row 99.
static func _event_config_warnings(probe: ContractData) -> Array[String]:
	var out: Array[String] = []
	for text: String in ContractDataValidator.validate_contract(probe, {"_row": 99}):
		if text.find("column Event Config: ") >= 0:
			out.append(text)
	return out


#The Cat Style check contract: its "check:" primary, no build warning, Checks.tsv hours and dispatch odds above the floor.
static func _case_check_contract(res: Dictionary) -> void:
	CheckStore.reset()
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	if cat == null:
		for label: String in ["cat_primary", "cat_no_warning", "cat_hours", "cat_odds_above_1"]:
			TestFixtures.check(res, label, false, "Cat Stuck in Tree! did not generate")
		return
	cat.rolled_mishaps.clear()
	TestFixtures.check(res, "cat_primary", cat.assigned_primary_event == "check:Get Cat from Tree",
		"primary %s" % cat.assigned_primary_event)
	ContractResourceBuilder.build_all()
	var bad: Array[String] = []
	for text: String in ContractResourceBuilder.last_warnings:
		if text.contains("Cat Stuck in Tree!") or text.contains("no Checks.tsv row named Get Cat from Tree"):
			bad.append(text)
	TestFixtures.check(res, "cat_no_warning", bad.is_empty(), "warnings %s" % str(bad))
	TestFixtures.check(res, "cat_hours", ContractBoard.completion_hours(cat) == 1,
		"hours %d" % ContractBoard.completion_hours(cat))
	var team: Array[MercenaryData] = [TestFixtures.fixed_merc("Cat A", {"base_success_chance": 50.0}),
		TestFixtures.fixed_merc("Cat B", {"base_success_chance": 50.0})]
	var odds: int = OddsEstimator.for_contract(cat, team)
	TestFixtures.check(res, "cat_odds_above_1", odds > 1, "odds %d" % odds)
	CheckStore.reset()
