class_name LevelUpTests

#Level-up schedule, pool building and pick application. Run with --levelup-tests.

#Stats the four attributes cascade into. One attribute point moves every one of them and the
#dialog shows none of them, so no record row may ever name one.
const DERIVED_KEYS: PackedStringArray = ["luck", "healthiness", "accuracy", "dodge", "avoid",
	"tolerance", "combat", "social", "intellect", "speed"]

static func run() -> bool:
	seed(4242)
	var res := {"pass": 0, "fail": 0}
	_case_schedule(res)
	_case_sheet(res)
	_case_marks(res)
	_case_attribute_pool(res)
	_case_magic_pool(res)
	_case_apply(res)
	_case_gear_perk(res)
	_case_gear_weight(res)
	_case_lifepath(res)
	_case_bank(res)
	_case_catch_up(res)
	_case_resolve(res)
	_case_generation(res)
	_case_sheet_printer(res)
	_case_gain_record(res)
	_case_records(res)
	_case_whitelist(res)
	_case_lock_keys(res)
	_case_max_attribute_pair(res)
	_case_row_order(res)
	_case_pool_rows(res)
	_case_named_rows(res)
	_case_every_option(res)
	_case_captions(res)
	_case_derived_pick(res)
	_case_owned_perk(res)
	return TestFixtures.summarize(res, "LEVELUP")


static func _case_schedule(res: Dictionary) -> void:
	var exp_ok: bool = true
	for level: int in [0, 1, 2, 4, 40]:
		exp_ok = exp_ok and LevelUpSystem.is_experience_level(level)
	TestFixtures.check(res, "even levels and 0 and 1 spend an experience point", exp_ok,
		"0, 1, 2, 4 and 40")
	var exp_off: bool = true
	for level: int in [3, 5, 41, 42]:
		exp_off = exp_off and not LevelUpSystem.is_experience_level(level)
	TestFixtures.check(res, "odd levels and levels past the cap spend none", exp_off,
		"3, 5, 41 and 42")
	var skill_ok: bool = true
	for level: int in [3, 5, 39]:
		skill_ok = skill_ok and LevelUpSystem.is_skill_level(level)
	TestFixtures.check(res, "odd levels from 3 to 39 give a skill point", skill_ok, "3, 5 and 39")
	var skill_off: bool = true
	for level: int in [0, 1, 2, 40, 41]:
		skill_off = skill_off and not LevelUpSystem.is_skill_level(level)
	TestFixtures.check(res, "even levels and levels past 39 give none", skill_off,
		"0, 1, 2, 40 and 41")


static func _case_sheet(res: Dictionary) -> void:
	TestFixtures.check(res, "Level Ups.tsv loads its 46 option rows",
		DataManager.level_up_rows.size() == 46, "%d rows" % DataManager.level_up_rows.size())
	var expected: Array = [[0, 7], [1, 6], [2, 8], [8, 8], [10, 8], [18, 8], [20, 7], [28, 7],
		[30, 10], [40, 10], [3, 0], [41, 0]]
	for pair: Array in expected:
		var level: int = int(pair[0])
		var want: int = int(pair[1])
		var got: int = LevelUpSystem.tier_rows(level).size()
		TestFixtures.check(res, "level %d offers %d rows" % [level, want], got == want,
			"%d rows" % got)
	var ordinals: Array[int] = []
	for row: Dictionary in LevelUpSystem.tier_rows(30):
		if str(row.get("option", "")) == "lifepath_event":
			ordinals.append(int(row.get("ordinal", 0)))
	TestFixtures.check(res, "the duplicated lifepath rows get separate ordinals",
		ordinals.size() == 2 and ordinals[0] == 1 and ordinals[1] == 2, "ordinals %s" % str(ordinals))


static func _case_marks(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Marks")
	var before: int = _count_option(LevelUpSystem.build_pool(merc, 30), "skill_point")
	TestFixtures.check(res, "both duplicated skill point rows are offered", before == 2,
		"%d offered" % before)
	for row: Dictionary in LevelUpSystem.tier_rows(30):
		if str(row.get("option", "")) == "skill_point" and int(row.get("ordinal", 0)) == 1:
			merc.level_up_marks[LevelUpSystem.mark_key(row)] = true
	var pool: Array[Dictionary] = LevelUpSystem.build_pool(merc, 30)
	var left: int = _count_option(pool, "skill_point")
	var left_ordinal: int = 0
	for entry: Dictionary in pool:
		var row: Dictionary = entry.get("row", {}) as Dictionary
		if str(row.get("option", "")) == "skill_point":
			left_ordinal = int(row.get("ordinal", 0))
	TestFixtures.check(res, "a marked row leaves its duplicate in the pool",
		left == 1 and left_ordinal == 2, "%d left, ordinal %d" % [left, left_ordinal])


static func _case_attribute_pool(res: Dictionary) -> void:
	var even := TestFixtures.sheet_merc("Even")
	TestFixtures.check(res, "cores already at 4 are offered no 2 to 3 step",
		not _has_option(LevelUpSystem.build_pool(even, 2), "attribute:2:3"),
		"dexterity %d" % int(even.stats.get("dexterity", 0)))
	var low := TestFixtures.sheet_merc("Low", 5.0, {"max_dexterity": 4})
	TestFixtures.check(res, "a core at 2 with room to grow is offered the step",
		_has_option(LevelUpSystem.build_pool(low, 2), "attribute:2:3"),
		"dexterity %d of %d" % [int(low.stats.get("dexterity", 0)),
			int(low.max_stats.get("max_dexterity", 0))])
	low.max_stats["max_dexterity"] = 2
	TestFixtures.check(res, "a core with no room to grow is not offered the step",
		not _has_option(LevelUpSystem.build_pool(low, 2), "attribute:2:3"),
		"dexterity %d of %d" % [int(low.stats.get("dexterity", 0)),
			int(low.max_stats.get("max_dexterity", 0))])


static func _case_magic_pool(res: Dictionary) -> void:
	var warrior := TestFixtures.sheet_merc("Warrior")
	warrior.tradition = DataManager.traditions.get("Warrior", null) as TraditionData
	var mage := TestFixtures.sheet_merc("Mage")
	mage.tradition = DataManager.traditions.get("Mage", null) as TraditionData
	if warrior.tradition == null or mage.tradition == null:
		TestFixtures.check(res, "the Warrior and Mage traditions load", false,
			"Traditions.tsv is missing one of them")
		return
	TestFixtures.check(res, "a non-caster is offered no magic points",
		not _has_option(LevelUpSystem.build_pool(warrior, 2), "max_mp"), "Warrior")
	TestFixtures.check(res, "a casting tradition is offered magic points",
		_has_option(LevelUpSystem.build_pool(mage, 2), "max_mp"), "Mage")
	warrior.circumstance_flags["Spellcast (Vigor)"] = true
	TestFixtures.check(res, "a Spellcast circumstance opens magic points",
		_has_option(LevelUpSystem.build_pool(warrior, 2), "max_mp"), "Warrior with Spellcast (Vigor)")


#The detail text of one pick, for the checks that report it.
static func _apply_detail(merc: MercenaryData, row: Dictionary) -> String:
	return str(LevelUpSystem._apply(merc, row).get("detail", ""))


static func _case_apply(res: Dictionary) -> void:
	_check_pool_gain(res, "max_hp", "maximum_hit_points", "current_hp")
	_check_pool_gain(res, "max_ep", "maximum_endurance_points", "current_ep")
	_check_pool_gain(res, "max_mp", "maximum_magic_points", "current_mp")
	_check_pool_gain(res, "action_points", "action_points", "current_ap")
	var pacer := TestFixtures.sheet_merc("Pace")
	var before_pace: int = int(pacer.stats.get("pace", 0))
	LevelUpSystem._apply(pacer, _row("Test", [0], "pace"))
	StatCalculator.refresh(pacer)
	TestFixtures.check(res, "a pace pick raises pace by one",
		int(pacer.stats.get("pace", 0)) == before_pace + 1,
		"pace %d to %d" % [before_pace, int(pacer.stats.get("pace", 0))])
	var att := TestFixtures.sheet_merc("Attribute", 5.0, {"max_dexterity": 4})
	var att_detail: String = _apply_detail(att, _row("Test", [2], "attribute:2:3"))
	TestFixtures.check(res, "an attribute pick raises the bonus and the core",
		int(att.stat_bonuses.get("dexterity", 0)) == 1 and int(att.stats.get("dexterity", 0)) == 3,
		"bonus %s, dexterity %d, %s" % [str(att.stat_bonuses.get("dexterity", 0)),
			int(att.stats.get("dexterity", 0)), att_detail])
	var circ := TestFixtures.sheet_merc("Circumstance")
	var flags_before: int = TestFixtures.true_flags(circ).size()
	var circ_detail: String = _apply_detail(circ, _row("Test", [0], "circumstance"))
	TestFixtures.check(res, "a circumstance pick sets exactly one new flag",
		TestFixtures.true_flags(circ).size() == flags_before + 1 and ConstCircumstances.DATA.has(circ_detail)
			and not circ.blocked_circumstances.has(circ_detail),
		"%d to %d flags, %s" % [flags_before, TestFixtures.true_flags(circ).size(), circ_detail])
	var kno := TestFixtures.sheet_merc("Knowledge")
	var kno_detail: String = _apply_detail(kno, _row("Test", [0], "knowledge"))
	TestFixtures.check(res, "a knowledge pick appends one knowledge",
		kno.knowledges.size() == 1 and kno.tools.is_empty(), kno_detail)
	var tool := TestFixtures.sheet_merc("Tool")
	var tool_detail: String = _apply_detail(tool, _row("Test", [0], "tool"))
	TestFixtures.check(res, "a tool pick appends one tool",
		tool.tools.size() == 1 and tool.knowledges.is_empty(), tool_detail)
	var either := TestFixtures.sheet_merc("Either")
	var either_detail: String = _apply_detail(either, _row("Test", [1], "knowledge_or_tool"))
	TestFixtures.check(res, "a knowledge or tool pick fills exactly one of the two lists",
		either.knowledges.size() + either.tools.size() == 1, either_detail)
	var pts := TestFixtures.sheet_merc("Points")
	LevelUpSystem._apply(pts, _row("Test", [1], "skill_point"))
	LevelUpSystem._apply(pts, _row("Test", [2], "tradition_skill_point"))
	LevelUpSystem._apply(pts, _row("Test", [10], "class_skill_tree"))
	TestFixtures.check(res, "the three point counters each rise by one",
		pts.skill_points == 1 and pts.tradition_skill_points == 1 and pts.class_skill_trees == 1,
		LevelUpSystem.counters(pts))
	LevelUpSystem._apply(pts, _row("Test", [0], "bank"))
	TestFixtures.check(res, "a bank pick banks the point", pts.banked_experience_points == 1,
		LevelUpSystem.counters(pts))


static func _case_gear_perk(res: Dictionary) -> void:
	var bare := TestFixtures.sheet_merc("Bare")
	TestFixtures.check(res, "a merc with no gear is offered no gear perk",
		not _has_option(LevelUpSystem.build_pool(bare, 1), "armor_or_weapon_perk"), "no gear held")
	var weapon_keys: Array[String] = _weapon_library_keys(1)
	var armor_key: String = _armor_library_key()
	if weapon_keys.is_empty() or armor_key == "":
		TestFixtures.check(res, "the gear perk libraries load", false,
			"weapon keys %d, armor key '%s'" % [weapon_keys.size(), armor_key])
		return
	var armed := TestFixtures.sheet_merc("Armed")
	armed.equipped_weapon = TestFixtures.weapon(weapon_keys[0])
	TestFixtures.check(res, "an owned weapon type offers its perks",
		_has_option(LevelUpSystem.build_pool(armed, 1), "armor_or_weapon_perk"),
		"weapon key %s" % weapon_keys[0])
	var had: int = WeaponArmorPerkLibrary.owned_for_key(armed.weapon_perks, weapon_keys[0]).size()
	var weapon_detail: String = _apply_detail(armed, _row("Test", [1], "armor_or_weapon_perk"))
	var gained: int = WeaponArmorPerkLibrary.owned_for_key(armed.weapon_perks, weapon_keys[0]).size()
	TestFixtures.check(res, "a weapon perk lands under the weapon type key",
		had == 0 and gained == 1, "%s: %s" % [weapon_keys[0], weapon_detail])
	var clad := TestFixtures.sheet_merc("Clad")
	clad.equipped_armor = _armor(armor_key)
	var armor_detail: String = _apply_detail(clad, _row("Test", [1], "armor_or_weapon_perk"))
	var armor_gained: int = WeaponArmorPerkLibrary.owned_for_key(clad.armor_perks, armor_key).size()
	TestFixtures.check(res, "an armor perk lands under the armor type",
		armor_gained == 1, "%s: %s" % [armor_key, armor_detail])


static func _case_gear_weight(res: Dictionary) -> void:
	var keys: Array[String] = _weapon_library_keys(2)
	if keys.size() < 2:
		TestFixtures.check(res, "two weapon types carry perks", false, "%d found" % keys.size())
		return
	var merc := TestFixtures.sheet_merc("Gear")
	merc.equipped_weapon = TestFixtures.weapon(keys[0])
	merc.inventory.append({"type": "weapon", "data": TestFixtures.weapon(keys[1])})
	var weights: Dictionary = _gear_weights(merc)
	TestFixtures.check(res, "the equipped weapon weighs three times the stowed one",
		is_equal_approx(float(weights.get(keys[0], 0.0)), 3.0)
			and is_equal_approx(float(weights.get(keys[1], 0.0)), 1.0),
		"%s %s against %s %s" % [keys[0], str(weights.get(keys[0], 0.0)), keys[1],
			str(weights.get(keys[1], 0.0))])
	merc.gear_use_counts["weapon:" + keys[1]] = 9
	weights = _gear_weights(merc)
	TestFixtures.check(res, "nine swings outweigh the equipped bonus",
		is_equal_approx(float(weights.get(keys[1], 0.0)), 10.0)
			and is_equal_approx(float(weights.get(keys[0], 0.0)), 3.0),
		"%s %s against %s %s" % [keys[1], str(weights.get(keys[1], 0.0)), keys[0],
			str(weights.get(keys[0], 0.0))])
	var user := TestFixtures.sheet_merc("Uses")
	LevelUpSystem.note_weapon_use(user, TestFixtures.weapon(keys[0]))
	LevelUpSystem.note_weapon_use(user, TestFixtures.weapon(keys[0]))
	TestFixtures.check(res, "note_weapon_use counts every swing",
		int(user.gear_use_counts.get("weapon:" + keys[0], 0)) == 2, str(user.gear_use_counts))
	var virtual_weapon: WeaponData = TestFixtures.weapon(keys[0])
	virtual_weapon.is_virtual = true
	LevelUpSystem.note_weapon_use(user, virtual_weapon)
	TestFixtures.check(res, "a virtual weapon is never counted",
		int(user.gear_use_counts.get("weapon:" + keys[0], 0)) == 2, str(user.gear_use_counts))
	var armor_key: String = _armor_library_key()
	if armor_key == "":
		TestFixtures.check(res, "an armor type carries perks", false, "no armor library key")
		return
	user.equipped_armor = _armor(armor_key)
	LevelUpSystem.note_armor_use(user)
	TestFixtures.check(res, "note_armor_use counts the battle",
		int(user.gear_use_counts.get("armor:" + armor_key, 0)) == 1, str(user.gear_use_counts))


static func _case_lifepath(res: Dictionary) -> void:
	var common := TestFixtures.register_stub(TestFixtures.lifepath_stub("Levelup Test Common", "Common"))
	var rare := TestFixtures.register_stub(TestFixtures.lifepath_stub("Levelup Test Rare", "Rare"))
	var very_rare := TestFixtures.register_stub(TestFixtures.lifepath_stub("Levelup Test Very Rare", "Very Rare"))
	var merc := TestFixtures.sheet_merc("Lifepath")
	merc.lifepath_pool.append(common.event_name)
	merc.lifepath_pool.append(rare.event_name)
	merc.lifepath_pool.append(very_rare.event_name)
	var detail: String = _apply_detail(merc, _row("Test", [2], "lifepath_event"))
	var taken: String = ""
	if not merc.lifepaths.is_empty():
		taken = merc.lifepaths[0].event_name
	TestFixtures.check(res, "the highest scored event is the one taken",
		taken == very_rare.event_name, "took '%s', %s" % [taken, detail])
	var full := TestFixtures.sheet_merc("Full")
	for i: int in range(LifepathProgression.MAX_EVENTS):
		full.lifepaths.append(TestFixtures.lifepath_stub("Levelup Test Filler %d" % i, "Common"))
	full.lifepath_pool.append(very_rare.event_name)
	TestFixtures.check(res, "eight events close the lifepath option",
		not _has_option(LevelUpSystem.build_pool(full, 2), "lifepath_event"),
		"%d events held" % full.lifepaths.size())
	TestFixtures.unregister_stub(common)
	TestFixtures.unregister_stub(rare)
	TestFixtures.unregister_stub(very_rare)


static func _case_bank(res: Dictionary) -> void:
	var saved: Array[Dictionary] = DataManager.level_up_rows
	var rows: Array[Dictionary] = []
	rows.append(_row("Bank Tier", [0], "bank"))
	rows.append(_row("Point Tier", [1], "skill_point", 1))
	rows.append(_row("Point Tier", [1], "skill_point", 2))
	DataManager.level_up_rows = rows
	var merc := TestFixtures.sheet_merc("Banker")
	var first: Array[String] = LevelUpSystem.on_level(merc, 0)
	TestFixtures.check(res, "a bank pick stores the point for later",
		first.size() == 1 and merc.banked_experience_points == 1,
		"%d lines, banked %d" % [first.size(), merc.banked_experience_points])
	var second: Array[String] = LevelUpSystem.on_level(merc, 1)
	var picks: int = TestFixtures.count_lines(second, "LEVEL UP PICK:", true)
	TestFixtures.check(res, "the banked point buys a second pick",
		picks == 2 and merc.banked_experience_points == 0 and merc.skill_points == 2,
		"%d picks, banked %d, %d skill points" % [picks, merc.banked_experience_points,
			merc.skill_points])
	var third: Array[String] = LevelUpSystem.on_level(merc, 1)
	TestFixtures.check(res, "an empty pool banks the point",
		TestFixtures.count_lines(third, "EXPERIENCE POINT BANKED:", true) == 1 and merc.banked_experience_points == 1,
		"%d lines, banked %d" % [third.size(), merc.banked_experience_points])
	DataManager.level_up_rows = saved


static func _case_catch_up(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Ladder")
	StatCalculator.prime(merc)
	merc.stats["level"] = 9.0
	StatCalculator.refresh(merc)
	var lines: Array[String] = LevelUpSystem.catch_up(merc)
	TestFixtures.check(res, "catch_up resolves every level to date",
		merc.level_ups_resolved == 9, "resolved %d over %d lines" % [merc.level_ups_resolved,
			lines.size()])
	var schedule: int = 0
	var spent: int = 0
	var bank_picks: int = 0
	for entry: Dictionary in merc.level_up_log:
		if str(entry.get("option", "")) == "schedule_skill_point":
			schedule += 1
			continue
		spent += 1
		if str(entry.get("option", "")) == "bank":
			bank_picks += 1
	TestFixtures.check(res, "the four odd levels each give a skill point",
		schedule == 4 and merc.skill_points >= 4,
		"%d schedule entries, %d skill points" % [schedule, merc.skill_points])
	TestFixtures.check(res, "every experience point is spent or banked",
		6 + bank_picks == spent + merc.banked_experience_points,
		"%d points, %d spent, %d banked" % [6 + bank_picks, spent, merc.banked_experience_points])
	TestFixtures.check(res, "a second catch_up does nothing",
		LevelUpSystem.catch_up(merc).is_empty(), "resolved %d" % merc.level_ups_resolved)


static func _case_resolve(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Resolver")
	merc.level_ups_resolved = 5
	merc.xp = ExperienceSystem.xp_for_level(6)
	var lines: Array[String] = ExperienceSystem.resolve_level_ups(merc)
	TestFixtures.check(res, "a level gained prints its level line",
		TestFixtures.count_lines(lines, "LEVEL UP:", true) == 1, "%d lines" % lines.size())
	TestFixtures.check(res, "a level gained spends or banks its point",
		TestFixtures.count_lines(lines, "LEVEL UP PICK:", true)
			+ TestFixtures.count_lines(lines, "EXPERIENCE POINT BANKED:", true) >= 1,
		" | ".join(lines))
	TestFixtures.check(res, "resolve_level_ups records the level it ran",
		merc.level_ups_resolved == 6, "resolved %d" % merc.level_ups_resolved)


static func _case_generation(res: Dictionary) -> void:
	MercGenerator.forced_level = 9
	var merc: MercenaryData = MercGenerator.generate()
	MercGenerator.forced_level = -1
	if merc == null:
		TestFixtures.check(res, "merc generation returns a merc", false, "null merc")
		return
	TestFixtures.check(res, "a generated merc arrives with its levels resolved",
		merc.level_ups_resolved == 9 and merc.skill_points >= 4,
		"resolved %d, %d skill points" % [merc.level_ups_resolved, merc.skill_points])
	var template: NPCTemplate = DataManager.npc_templates.get("Bandit Melee", null) as NPCTemplate
	if template == null:
		TestFixtures.check(res, "an NPC template loads", false, "Bandit Melee is missing")
		return
	var npc: MercenaryData = NPCGenerator.generate(template, {}, 5)
	if npc == null:
		TestFixtures.check(res, "NPC generation returns a merc", false, "null NPC")
		return
	TestFixtures.check(res, "a generated NPC arrives with its levels resolved",
		npc.level_ups_resolved == 5 and npc.skill_points >= 2,
		"resolved %d, %d skill points" % [npc.level_ups_resolved, npc.skill_points])


static func _case_sheet_printer(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Printed")
	merc.skill_points = 2
	merc.level_up_log.append({"level": 2, "tier": "Levels 2-8", "option": "skill_point",
		"detail": "skill points 1"})
	var text: String = MercSheetPrinter.merc_to_string(merc)
	TestFixtures.check(res, "the sheet prints the level-up picks",
		text.contains("Level Ups:") and text.contains("L2 skill_point"), "Level Ups line")
	TestFixtures.check(res, "the sheet prints the point counters",
		text.contains("Skill Points:") and text.contains("skill 2"), "Skill Points line")


#GainRecord on its own: what a record takes, what it refuses and what close drops.
static func _case_gain_record(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Recorder", 5.0, {"max_wile": 4})
	var opened: Dictionary = GainRecord.open(merc, 4, true)
	TestFixtures.check(res, "an opened record is the current one",
		merc.gain_records.size() == 1 and GainRecord.current(merc) == opened
			and int(opened.get("level", 0)) == 4 and bool(opened.get("fanfare", false)),
		"%d records, level %s" % [merc.gain_records.size(), str(opened.get("level", 0))])
	GainRecord.stat(merc, "wile", 3, 3)
	TestFixtures.check(res, "a stat that did not move writes no row",
		(opened["changes"] as Array).is_empty(), "%d rows" % (opened["changes"] as Array).size())
	GainRecord.lifepath(merc, "Recorder Event")
	GainRecord.lifepath(merc, "Recorder Event")
	GainRecord.perk(merc, "Recorder Perk")
	GainRecord.note(merc, "")
	TestFixtures.check(res, "a duplicate name and an empty one are both refused",
		(opened["lifepaths"] as Array).size() == 1 and (opened["perks"] as Array).size() == 1
			and (opened["notes"] as Array).is_empty(),
		"%s %s %s" % [str(opened["lifepaths"]), str(opened["perks"]), str(opened["notes"])])
	TestFixtures.check(res, "ensure returns the open record of the same level",
		GainRecord.ensure(merc, 4) == opened and merc.gain_records.size() == 1,
		"%d records" % merc.gain_records.size())
	StatCalculator.prime(merc)
	var moved: Dictionary = GainRecord.snapshot(merc)
	merc.stat_bonuses["wile"] = float(merc.stat_bonuses.get("wile", 0.0)) + 1.0
	StatCalculator.refresh(merc)
	GainRecord.diff(merc, moved)
	var rows: Array = opened["changes"]
	var keys: Array[String] = []
	var still: int = 0
	for entry: Dictionary in rows:
		keys.append(String(entry.get("key", "")))
		if int(entry.get("before", 0)) == int(entry.get("after", 0)):
			still += 1
	TestFixtures.check(res, "diff writes the one whitelisted stat that moved and nothing derived",
		keys == (["wile"] as Array[String]) and still == 0,
		"%d rows, %d still, %s" % [rows.size(), still, str(keys)])
	TestFixtures.check(res, "a whitelisted key reads the abbreviation the dialog shows",
		GainRecord.label_of("maximum_hit_points") == "HP"
			and GainRecord.label_of("wile") == "WIL"
			and GainRecord.label_of("max_cognition") == "CGN MAX",
		"%s, %s, %s" % [GainRecord.label_of("maximum_hit_points"), GainRecord.label_of("wile"),
			GainRecord.label_of("max_cognition")])
	GainRecord.stat(merc, "luck", 4, 9)
	GainRecord.named(merc, "accuracy", "Nothing")
	TestFixtures.check(res, "a key outside the whitelist writes no row and carries no label",
		(opened["changes"] as Array).size() == 1 and GainRecord.label_of("luck") == "",
		"%d rows, label '%s'" % [(opened["changes"] as Array).size(),
			GainRecord.label_of("luck")])
	GainRecord.close(merc)
	TestFixtures.check(res, "a closed record takes no more writes",
		GainRecord.current(merc).is_empty() and merc.gain_records.size() == 1,
		"%d records" % merc.gain_records.size())
	GainRecord.lifepath(merc, "After Close")
	TestFixtures.check(res, "a write with no record open is dropped",
		(opened["lifepaths"] as Array).size() == 1, str(opened["lifepaths"]))
	GainRecord.open(merc, 5, false)
	GainRecord.close(merc)
	TestFixtures.check(res, "a quiet record with nothing in it is dropped on close",
		merc.gain_records.size() == 1, "%d records" % merc.gain_records.size())
	GainRecord.open(merc, 6, true)
	GainRecord.close(merc)
	TestFixtures.check(res, "an empty fanfare record is kept",
		merc.gain_records.size() == 2
			and int((merc.gain_records[1] as Dictionary).get("level", 0)) == 6,
		"%d records" % merc.gain_records.size())


#The records a level up leaves behind, and the writers that stay silent with no record open.
static func _case_records(res: Dictionary) -> void:
	var one := TestFixtures.sheet_merc("Record One")
	one.xp = ExperienceSystem.xp_for_level(6)
	var lines: Array[String] = ExperienceSystem.resolve_level_ups(one)
	var first: Dictionary = one.gain_records[0] if not one.gain_records.is_empty() else {}
	TestFixtures.check(res, "one level gained leaves one fanfare record",
		one.gain_records.size() == 1 and bool(first.get("fanfare", false))
			and int(first.get("level", 0)) == 6,
		"%d records, level %s" % [one.gain_records.size(), str(first.get("level", 0))])
	TestFixtures.check(res, "the level up line is unchanged",
		TestFixtures.has_line(lines, "LEVEL UP: Record One is now level 6 (600 xp)"),
		" | ".join(lines))
	var two := TestFixtures.sheet_merc("Record Two")
	two.xp = ExperienceSystem.xp_for_level(7)
	var _two_lines: Array[String] = ExperienceSystem.resolve_level_ups(two)
	var levels: Array[int] = []
	for record: Dictionary in two.gain_records:
		levels.append(int(record.get("level", 0)))
	TestFixtures.check(res, "two levels in one award leave two records in level order",
		levels == ([6, 7] as Array[int]), str(levels))
	var att := TestFixtures.sheet_merc("Record Attribute", 5.0, {"max_dexterity": 4})
	GainRecord.open(att, 2, true)
	var att_detail: String = _apply_detail(att, _row("Test", [2], "attribute:2:3"))
	var att_rows: Array = (GainRecord.current(att) as Dictionary).get("changes", [])
	var att_row: Dictionary = att_rows[0] if not att_rows.is_empty() else {}
	TestFixtures.check(res, "an attribute pick writes the row its log line names",
		att_rows.size() == 1 and int(att_row.get("after", 0)) - int(att_row.get("before", 0)) == 1
			and att_detail.begins_with(str(att_row.get("key", ""))),
		"%s against '%s'" % [str(att_row), att_detail])
	var pool := TestFixtures.sheet_merc("Record Pool")
	GainRecord.open(pool, 2, true)
	var pool_detail: String = _apply_detail(pool, _row("Test", [0], "max_hp"))
	var pool_rows: Array = (GainRecord.current(pool) as Dictionary).get("changes", [])
	var pool_row: Dictionary = pool_rows[0] if not pool_rows.is_empty() else {}
	TestFixtures.check(res, "a pool pick writes one row under its whitelist label",
		pool_rows.size() == 1 and str(pool_row.get("key", "")) == "maximum_hit_points"
			and str(pool_row.get("label", "")) == "HP"
			and int(pool_row.get("after", 0)) - int(pool_row.get("before", 0)) == 1,
		"%s" % str(pool_row))
	TestFixtures.check(res, "the pool pick's log detail keeps its own wording",
		pool_detail.begins_with("max HP"), pool_detail)
	var quiet := TestFixtures.sheet_merc("Record Quiet")
	var loose_perk: TraitData = TestFixtures.perk("Record Loose Perk", "")
	loose_perk.gear_key = "Sword"
	var loose_detail: String = PerkGrants.grant_weapon_perk(quiet, loose_perk, "critical")
	TestFixtures.check(res, "a perk won with no record open writes nothing and opens nothing",
		quiet.gain_records.is_empty() and quiet.weapon_perks.size() == 1 and loose_detail != "",
		"%d records, %d perks, '%s'" % [quiet.gain_records.size(), quiet.weapon_perks.size(),
			loose_detail])
	GainRecord.open(quiet, 2, true)
	var picked_perk: TraitData = TestFixtures.perk("Record Picked Perk", "")
	picked_perk.gear_key = "Sword"
	PerkGrants.grant_weapon_perk(quiet, picked_perk, "level up")
	var picked: Array = (GainRecord.current(quiet) as Dictionary).get("perks", [])
	TestFixtures.check(res, "a perk taken with a record open lands under its gear key",
		picked == ["Sword Record Picked Perk"], str(picked))
	var ladder := TestFixtures.sheet_merc("Record Ladder")
	StatCalculator.prime(ladder)
	ladder.stats["level"] = 9.0
	StatCalculator.refresh(ladder)
	var _caught: Array[String] = LevelUpSystem.catch_up(ladder)
	TestFixtures.check(res, "catch_up opens no record",
		ladder.gain_records.is_empty() and ladder.level_ups_resolved == 9,
		"%d records over %d levels" % [ladder.gain_records.size(), ladder.level_ups_resolved])
	MercGenerator.forced_level = 9
	var made: MercenaryData = MercGenerator.generate()
	MercGenerator.forced_level = -1
	TestFixtures.check(res, "a generated merc arrives with no records",
		made != null and made.gain_records.is_empty(),
		"%d records" % (made.gain_records.size() if made != null else -1))


static func _row(tier: String, levels: Array, option: String, ordinal: int = 1) -> Dictionary:
	return {"tier": tier, "levels": levels, "option": option, "weight": 1.0,
		"description": "", "ordinal": ordinal}


static func _armor(armor_type: String) -> ArmorData:
	var a := ArmorData.new()
	a.item_name = armor_type + " (test)"
	a.armor_type = armor_type
	return a


#Raises one pool stat through _apply and reports the stat and its current counterpart.
static func _check_pool_gain(res: Dictionary, option: String, stat_key: String,
		current_field: String) -> void:
	var merc := TestFixtures.sheet_merc("Pool " + option)
	var before_stat: int = int(merc.stats.get(stat_key, 0))
	var before_current: int = int(merc.get(current_field))
	LevelUpSystem._apply(merc, _row("Test", [0], option))
	StatCalculator.refresh(merc)
	var after_stat: int = int(merc.stats.get(stat_key, 0))
	var after_current: int = int(merc.get(current_field))
	TestFixtures.check(res, "%s raises %s and survives a refresh" % [option, stat_key],
		after_stat == before_stat + 1 and after_current == before_current + 1,
		"%s %d to %d, %s %d to %d" % [stat_key, before_stat, after_stat, current_field,
			before_current, after_current])


static func _has_option(pool: Array[Dictionary], option: String) -> bool:
	return _count_option(pool, option) > 0


static func _count_option(pool: Array[Dictionary], option: String) -> int:
	var total: int = 0
	for entry: Dictionary in pool:
		var row: Dictionary = entry.get("row", {}) as Dictionary
		if str(row.get("option", "")) == option:
			total += 1
	return total


static func _gear_weights(merc: MercenaryData) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in LevelUpSystem._gear_candidates(merc):
		out[str(entry.get("key", ""))] = float(entry.get("weight", 0.0))
	return out


static func _weapon_library_keys(wanted: int) -> Array[String]:
	var keys: Array[String] = []
	for key: String in DataManager.weapon_trait_library:
		if (DataManager.weapon_trait_library[key] as Array).is_empty():
			continue
		keys.append(key)
		if keys.size() >= wanted:
			break
	return keys


static func _armor_library_key() -> String:
	for key: String in DataManager.armor_trait_library:
		for entry: Variant in (DataManager.armor_trait_library[key] as Array):
			var td: TraitData = entry as TraitData
			if td != null and td.trait_type == "Perk":
				return key
	return ""


#The whitelist is the whole of what a record may say: a wile point moves a dozen stats and the
#record names one of them.
static func _case_whitelist(res: Dictionary) -> void:
	var listed: Array[String] = []
	for key: String in DERIVED_KEYS:
		if GainRecord.SHOWN.has(key):
			listed.append(key)
	TestFixtures.check(res, "no derived stat is in the whitelist at all", listed.is_empty(),
		TestFixtures.detail(listed, DERIVED_KEYS.size(), "keys"))
	var merc := TestFixtures.sheet_merc("Whitelist", 5.0, {"max_wile": 4})
	GainRecord.open(merc, 4, true)
	StatCalculator.prime(merc)
	var snap: Dictionary = GainRecord.snapshot(merc)
	merc.stat_bonuses["wile"] = float(merc.stat_bonuses.get("wile", 0.0)) + 1.0
	StatCalculator.refresh(merc)
	GainRecord.diff(merc, snap)
	TestFixtures.check(res, "a wile point writes the wile row and nothing the cascade moved",
		_row_keys(merc) == (["wile"] as Array[String]), str(_row_keys(merc)))
	GainRecord.close(merc)
	var mover := TestFixtures.sheet_merc("Whitelist Level")
	GainRecord.open(mover, 5, true)
	StatCalculator.prime(mover)
	var level_snap: Dictionary = GainRecord.snapshot(mover)
	var speed_before: float = float(mover.stats.get("speed", 0.0))
	TestFixtures.set_level(mover, 6)
	GainRecord.diff(mover, level_snap)
	var off_list: Array[String] = []
	for key: String in _row_keys(mover):
		if DERIVED_KEYS.has(key) or not GainRecord.SHOWN.has(key):
			off_list.append(key)
	TestFixtures.check(res, "a level gain moves speed and leaves no row naming it",
		off_list.is_empty() and float(mover.stats.get("speed", 0.0)) != speed_before,
		"%s against speed %.1f" % [str(_row_keys(mover)), speed_before])
	GainRecord.close(mover)
	var maxed := TestFixtures.sheet_merc("Whitelist Max")
	GainRecord.open(maxed, 4, true)
	var max_snap: Dictionary = GainRecord.snapshot(maxed)
	maxed.max_stats["max_cognition"] = int(maxed.max_stats.get("max_cognition", 0)) + 1
	StatCalculator.refresh(maxed)
	GainRecord.diff(maxed, max_snap)
	var max_row: Dictionary = _first_row(maxed)
	TestFixtures.check(res, "a max attribute gain reads out of max_stats under its MAX label",
		_row_keys(maxed) == (["max_cognition"] as Array[String])
			and String(max_row.get("label", "")) == "CGN MAX"
			and int(max_row.get("after", 0)) - int(max_row.get("before", 0)) == 1,
		str(max_row))
	GainRecord.close(maxed)


#What each row gates on. The four attributes, their maximums, Tools and Knowledges wait on a plan
#key; the five pools carry none, because the contract result row behind the dialog prints HP, EP
#and MP to every plan already.
static func _case_lock_keys(res: Dictionary) -> void:
	var open_keys: PackedStringArray = ["maximum_hit_points", "maximum_endurance_points",
		"maximum_magic_points", "action_points", "pace"]
	var gated: Dictionary = {"cognition": MercLocks.K_COGNITION,
		"dexterity": MercLocks.K_DEXTERITY, "vigor": MercLocks.K_VIGOR, "wile": MercLocks.K_WILE,
		"max_cognition": MercLocks.K_COGNITION, "max_dexterity": MercLocks.K_DEXTERITY,
		"max_vigor": MercLocks.K_VIGOR, "max_wile": MercLocks.K_WILE,
		"tools": MercLocks.K_TOOLS, "knowledges": MercLocks.K_KNOWLEDGES}
	var leaks: Array[String] = []
	for key: String in open_keys:
		if GainRecord.lock_of(key) != GainRecord.NO_LOCK:
			leaks.append(key)
	TestFixtures.check(res, "the five pool rows name no entitlement key to gate them on",
		leaks.is_empty(), str(leaks))
	var wrong: Array[String] = []
	var untabled: Array[String] = []
	for key: String in gated:
		if GainRecord.lock_of(key) != String(gated[key]):
			wrong.append(key)
		elif not MercLocks.has(String(gated[key])):
			untabled.append(key)
	TestFixtures.check(res, "every other row still names the key the Merc Viewer gates it on",
		wrong.is_empty() and untabled.is_empty()
			and gated.size() + open_keys.size() == GainRecord.SHOWN.size(),
		"%s %s over %d rows" % [str(wrong), str(untabled), GainRecord.SHOWN.size()])
	TestFixtures.check(res, "a row with no key reads as entitled, so the dialog draws no lock",
		MercLocks.entitled(GainRecord.NO_LOCK, {})
			and not MercLocks.locked(GainRecord.NO_LOCK, {}),
		"entitled %s" % MercLocks.entitled(GainRecord.NO_LOCK, {}))


#A max attribute grant lifts the attribute with it, through Stats.tsv's clamp on half the maximum.
#Neither key is derived, so the record shows the maximum and the number it moved.
static func _case_max_attribute_pair(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Max Pair", 5.0, {"max_vigor": 7})
	GainRecord.open(merc, 4, true)
	StatCalculator.prime(merc)
	var snap: Dictionary = GainRecord.snapshot(merc)
	var vigor_before: int = int(merc.stats.get("vigor", 0))
	merc.max_stats["max_vigor"] = 8
	StatCalculator.refresh(merc)
	GainRecord.diff(merc, snap)
	TestFixtures.check(res, "a max vigor grant writes the VGR MAX row and the VGR row it lifted",
		_row_keys(merc) == (["vigor", "max_vigor"] as Array[String])
			and int(merc.stats.get("vigor", 0)) == vigor_before + 1,
		"%s from vigor %d" % [str(_row_keys(merc)), vigor_before])
	var labels: Array[String] = []
	for row: Dictionary in (GainRecord.current(merc) as Dictionary).get("changes", []) as Array:
		labels.append(String(row.get("label", "")))
	TestFixtures.check(res, "each of the pair wears its own label",
		labels == (["VGR", "VGR MAX"] as Array[String]), str(labels))
	GainRecord.close(merc)


#Row order is the whitelist's order, so the dialog never has to sort what a system wrote.
static func _case_row_order(res: Dictionary) -> void:
	var merc := TestFixtures.sheet_merc("Order")
	GainRecord.open(merc, 4, true)
	GainRecord.named(merc, "knowledges", "Astronomy")
	GainRecord.stat(merc, "pace", 5, 6)
	GainRecord.stat(merc, "max_vigor", 8, 9)
	GainRecord.named(merc, "tools", "Lockpicks")
	GainRecord.stat(merc, "cognition", 4, 5)
	TestFixtures.check(res, "rows sit in whitelist order whatever order they were written in",
		_row_keys(merc) == (["cognition", "max_vigor", "pace", "tools",
			"knowledges"] as Array[String]), str(_row_keys(merc)))
	GainRecord.close(merc)


#Each pool pick writes one row, under the whitelist's abbreviation rather than its log wording.
static func _case_pool_rows(res: Dictionary) -> void:
	var specs: Array = [["max_hp", "maximum_hit_points", "HP"],
		["max_ep", "maximum_endurance_points", "EP"], ["max_mp", "maximum_magic_points", "MP"],
		["action_points", "action_points", "AP"], ["pace", "pace", "PACE"]]
	for spec: Array in specs:
		var option: String = String(spec[0])
		var merc := TestFixtures.sheet_merc("Pool Row " + option)
		GainRecord.open(merc, 2, true)
		var detail: String = _apply_detail(merc, _row("Test", [0], option))
		var row: Dictionary = _first_row(merc)
		TestFixtures.check(res, "a %s pick writes one %s row labelled %s" % spec,
			_row_keys(merc) == ([String(spec[1])] as Array[String])
				and String(row.get("label", "")) == String(spec[2])
				and int(row.get("after", 0)) - int(row.get("before", 0)) == 1,
			"%s from '%s'" % [str(row), detail])
		GainRecord.close(merc)


#A tool or knowledge gain names what was won; it carries no before and no after at all.
static func _case_named_rows(res: Dictionary) -> void:
	var tool := TestFixtures.sheet_merc("Named Tool")
	GainRecord.open(tool, 2, true)
	var tool_detail: String = _apply_detail(tool, _row("Test", [0], "tool"))
	var tool_row: Dictionary = _first_row(tool)
	var drawn: String = tool.tools[0].utility_name if not tool.tools.is_empty() else ""
	TestFixtures.check(res, "a tool pick writes the drawn name with no before and no after",
		_row_keys(tool) == (["tools"] as Array[String])
			and String(tool_row.get("label", "")) == "TOOL" and drawn != ""
			and String(tool_row.get("name", "")) == drawn
			and not tool_row.has("before") and not tool_row.has("after"),
		"%s from '%s'" % [str(tool_row), tool_detail])
	GainRecord.close(tool)
	var know := TestFixtures.sheet_merc("Named Knowledge")
	GainRecord.open(know, 2, true)
	var know_detail: String = _apply_detail(know, _row("Test", [0], "knowledge"))
	var know_row: Dictionary = _first_row(know)
	var learnt: String = know.knowledges[0].utility_name if not know.knowledges.is_empty() else ""
	TestFixtures.check(res, "a knowledge pick writes the drawn name under the KNOW label",
		_row_keys(know) == (["knowledges"] as Array[String])
			and String(know_row.get("label", "")) == "KNOW" and learnt != ""
			and String(know_row.get("name", "")) == learnt,
		"%s from '%s'" % [str(know_row), know_detail])
	GainRecord.close(know)
	var appended := TestFixtures.sheet_merc("Named Diff")
	GainRecord.open(appended, 2, true)
	var app_snap: Dictionary = GainRecord.snapshot(appended)
	if not tool.tools.is_empty():
		appended.tools.append(tool.tools[0])
	GainRecord.diff(appended, app_snap)
	TestFixtures.check(res, "a trait appended behind the diff's back still names itself",
		_row_keys(appended) == (["tools"] as Array[String])
			and String(_first_row(appended).get("name", "")) == drawn,
		str(_first_row(appended)))
	GainRecord.close(appended)


#No option may apply and leave the dialog with nothing to show for the point it spent.
static func _case_every_option(res: Dictionary) -> void:
	var rows: Dictionary = {}
	for row: Dictionary in DataManager.level_up_rows:
		var option: String = str(row.get("option", ""))
		if option != "":
			rows[option] = row
	var quiet: Array[String] = []
	var applied: int = 0
	for option: String in rows:
		var merc := TestFixtures.sheet_merc("Option " + option, 5.0, {"max_dexterity": 4})
		merc.hire_index = 0
		var record: Dictionary = GainRecord.open(merc, 2, false)
		var outcome: Dictionary = LevelUpSystem._apply(merc, rows[option] as Dictionary)
		GainRecord.close(merc)
		if not bool(outcome.get("applied", false)):
			continue
		applied += 1
		if _record_quiet(record):
			quiet.append(option)
	TestFixtures.check(res, "every option that applies leaves something in the record",
		quiet.is_empty() and applied >= 10,
		"%d of %d applied, %s" % [applied, rows.size(),
			TestFixtures.detail(quiet, applied, "options")])


static func _row_keys(merc: MercenaryData) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in (GainRecord.current(merc) as Dictionary).get("changes", []) as Array:
		out.append(String(entry.get("key", "")))
	return out


static func _first_row(merc: MercenaryData) -> Dictionary:
	var rows: Array = (GainRecord.current(merc) as Dictionary).get("changes", [])
	return rows[0] as Dictionary if not rows.is_empty() else {}


static func _record_quiet(record: Dictionary) -> bool:
	for field: String in GainRecord.CONTENT_FIELDS:
		if not (record.get(field, []) as Array).is_empty():
			return false
	return true


#A pick that moves no number says so in words; the log line it returns keeps its running total.
static func _case_captions(res: Dictionary) -> void:
	var specs: Array = [["skill_point", LevelUpSystem.SKILL_POINT_NOTE, "skill points 1"],
		["tradition_skill_point", LevelUpSystem.TRADITION_POINT_NOTE, "tradition skill points 1"],
		["class_skill_tree", LevelUpSystem.SKILL_TREE_NOTE, "class skill trees 1"],
		["bank", LevelUpSystem.BANKED_NOTE, "banked 1"]]
	for spec: Array in specs:
		var option: String = String(spec[0])
		var merc := TestFixtures.sheet_merc("Caption " + option)
		GainRecord.open(merc, 2, true)
		var detail: String = _apply_detail(merc, _row("Test", [0], option))
		var notes: Array = (GainRecord.current(merc) as Dictionary).get("notes", [])
		var caption: String = String(notes[0]) if not notes.is_empty() else ""
		TestFixtures.check(res, "the %s caption is words with no number in it" % option,
			notes.size() == 1 and caption == String(spec[1]) and not _has_digit(caption),
			"'%s' against '%s'" % [caption, String(spec[1])])
		TestFixtures.check(res, "the %s log detail still carries its total" % option,
			detail == String(spec[2]), "'%s' against '%s'" % [detail, String(spec[2])])
		GainRecord.close(merc)
	var sched := TestFixtures.sheet_merc("Caption Schedule")
	GainRecord.open(sched, 3, true)
	var lines: Array[String] = LevelUpSystem.on_level(sched, 3)
	var sched_notes: Array = (GainRecord.current(sched) as Dictionary).get("notes", [])
	TestFixtures.check(res, "the scheduled skill point banks a wordless caption beside its line",
		sched_notes.has(LevelUpSystem.SKILL_POINT_NOTE)
			and TestFixtures.has_line(lines, "SKILL POINT: Caption Schedule L3 total 1"),
		"%s | %s" % [str(sched_notes), " | ".join(lines)])
	GainRecord.close(sched)


static func _has_digit(text: String) -> bool:
	for index: int in range(text.length()):
		if text[index] >= "0" and text[index] <= "9":
			return true
	return false


#The pool stats the cascade also lifts: a row only when the caller names the key it granted.
static func _case_derived_pick(res: Dictionary) -> void:
	var missing: Array[String] = []
	for key: String in ["maximum_hit_points", "maximum_endurance_points",
			"maximum_magic_points", "action_points", "pace"]:
		if not GainRecord.DERIVED.has(key):
			missing.append(key)
	TestFixtures.check(res, "every pool stat an attribute lifts is marked derived",
		missing.is_empty(), TestFixtures.detail(missing, 5, "keys"))
	var merc := TestFixtures.sheet_merc("Derived Pick")
	GainRecord.open(merc, 2, true)
	var detail: String = _apply_detail(merc, _row("Test", [0], "max_hp"))
	var row: Dictionary = _first_row(merc)
	TestFixtures.check(res, "a max hp pick still writes its one row under the HP label",
		_row_keys(merc) == (["maximum_hit_points"] as Array[String])
			and String(row.get("label", "")) == "HP"
			and int(row.get("after", 0)) - int(row.get("before", 0)) == 1,
		"%s from '%s'" % [str(row), detail])
	GainRecord.close(merc)
	var shown := TestFixtures.sheet_merc("Derived Diff")
	GainRecord.open(shown, 2, true)
	var snap: Dictionary = GainRecord.snapshot(shown)
	StatCalculator.add_flat(shown, "maximum_hit_points", 1.0)
	StatCalculator.refresh(shown)
	GainRecord.diff(shown, snap)
	TestFixtures.check(res, "a derived stat no caller named is no row of its own",
		_row_keys(shown).is_empty(), str(_row_keys(shown)))
	GainRecord.diff(shown, snap, {"maximum_hit_points": true})
	TestFixtures.check(res, "the same stat named as a granted target writes its row",
		_row_keys(shown) == (["maximum_hit_points"] as Array[String]), str(_row_keys(shown)))
	GainRecord.close(shown)


#A gear perk the merc already holds grants nothing, so the pick misses and records nothing.
static func _case_owned_perk(res: Dictionary) -> void:
	var keys: Array[String] = _weapon_library_keys(1)
	if keys.is_empty():
		TestFixtures.check(res, "a weapon library key carries perks", false, "none found")
		return
	var merc := TestFixtures.sheet_merc("Owned Perk")
	merc.equipped_weapon = TestFixtures.weapon(keys[0])
	for entry: Variant in (DataManager.weapon_trait_library.get(keys[0], []) as Array):
		var held: TraitData = entry as TraitData
		if held != null:
			merc.weapon_perks.append(held)
	var owned: int = merc.weapon_perks.size()
	var record: Dictionary = GainRecord.open(merc, 2, true)
	var outcome: Dictionary = LevelUpSystem._apply(merc, _row("Test", [1], "armor_or_weapon_perk"))
	GainRecord.close(merc)
	TestFixtures.check(res, "a gear pick with every perk already held misses and records nothing",
		not bool(outcome.get("applied", true)) and str(outcome.get("detail", "")) == "no gear perk"
			and merc.weapon_perks.size() == owned and _record_quiet(record),
		"%s over %d perks" % [str(outcome), owned])
	var twice := TestFixtures.sheet_merc("Owned Twice")
	GainRecord.open(twice, 2, true)
	var perk: TraitData = TestFixtures.perk("Owned Twice Perk", "")
	perk.gear_key = "Sword"
	var first: String = PerkGrants.grant_weapon_perk(twice, perk, "level up")
	var again: String = PerkGrants.grant_weapon_perk(twice, perk, "level up")
	var listed: Array = (GainRecord.current(twice) as Dictionary).get("perks", [])
	TestFixtures.check(res, "granting a held perk again returns nothing and adds no second row",
		first != "" and again == "" and twice.weapon_perks.size() == 1 and listed.size() == 1,
		"'%s' then '%s', %d perks, %s" % [first, again, twice.weapon_perks.size(), str(listed)])
	GainRecord.close(twice)
