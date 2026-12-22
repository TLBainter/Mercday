class_name CreatureDiceTests

#Covers creature level dice: the ladder sheet, the die lookup, shifts, the attack hook, the effect row carrier,
#the expected-value helper and the preview text. Run: godot --headless --path . -- --creature-dice-tests

const LADDER: Array = [["5", "2d20"], ["11", "3d20"], ["20", "5d20"], ["29", "6d20"], ["40", "8d20"], ["60", "8d12"],
	["80", "8d6"], ["100", "9d4"], ["200", "10d4"], ["240", "11d4"]]
#Level, die count, die sides (0 for none), flat.
const LADDER_LEVELS: Array = [[1, 0, 0, 0], [4, 0, 0, 0], [5, 2, 20, 0], [10, 2, 20, 0], [11, 3, 20, 0],
	[19, 3, 20, 0], [20, 5, 20, 0], [28, 5, 20, 0], [29, 6, 20, 0], [39, 6, 20, 0], [40, 8, 20, 0], [59, 8, 20, 0],
	[60, 8, 12, 0], [79, 8, 12, 0], [80, 8, 6, 0], [99, 8, 6, 0], [100, 9, 4, 0], [199, 9, 4, 0], [200, 10, 4, 0],
	[239, 10, 4, 0], [240, 11, 4, 0]]
const LOG_DIR: String = "user://creature_dice_test"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-dice-tests", "res://Scripts/Tests/CreatureDiceTests.gd"), "--creature-dice-tests")
	var was_enabled: bool = MonsterDice.enabled
	MonsterDice.enabled = true
	_load_ladder()
	_case_ladder_levels(res)
	_case_sheet_validation(res)
	_case_full_and_zero_threshold(res)
	_case_die_rounding(res)
	_case_hook_adds_dice(res)
	_case_stat_choice(res)
	_case_shift_and_weapon(res)
	_case_shift_count(res)
	_case_effect_row(res)
	_case_miss_gives_none(res)
	_case_expected_helper(res)
	_case_sheet_column(res)
	_case_preview_text(res)
	CheckSystem.forced_rolls.clear()
	MonsterDice.enabled = was_enabled
	MonsterDice.load_sheet(MonsterDice.PATH, false)
	return TestFixtures.summarize(res, "CREATURE_DICE")


static func _row(level: String, dice: String, flat: String, n: int = 2) -> Dictionary:
	return {"Level": level, "Dice": dice, "Flat": flat, "_row": n}


static func _load_ladder() -> bool:
	var rows: Array[Dictionary] = []
	for entry: Array in LADDER:
		rows.append(_row(String(entry[0]), String(entry[1]), "0", rows.size() + 2))
	return MonsterDice.load_rows(MonsterDice.COLUMNS, rows, "ladder", false)


static func _monster(level: int, shift: int = 0) -> Monster:
	var m: Monster = TestFixtures.monster("Dice Beast", level)
	m.level_dice_shift = shift
	return m


static func _case_ladder_levels(res: Dictionary) -> void:
	for entry: Array in LADDER_LEVELS:
		var level: int = entry[0]
		var dice: Array[int] = MonsterDice.dice_for(level)
		TestFixtures.check(res, "level %d rolls %d level dice" % [level, int(entry[1])], dice.size() == int(entry[1]),
			str(dice))
		var sides: int = int(entry[2])
		var sides_ok: bool = dice.is_empty() if sides == 0 else dice.all(func(s: int) -> bool: return s == sides)
		TestFixtures.check(res, "level %d dice have %d sides" % [level, sides], sides_ok, str(dice))
		TestFixtures.check(res, "level %d adds flat %d" % [level, int(entry[3])],
			MonsterDice.flat_for(level) == int(entry[3]), str(MonsterDice.tier_for(level)))


#One bad row next to a good one: the bad row is left out with one error naming its column.
static func _case_sheet_validation(res: Dictionary) -> void:
	var cases: Array = [["a level not above the previous row", _row("5", "3d20", "0", 3), "Level:"],
		["level 0", _row("0", "2d20", "0", 3), "Level:"],
		["a level above the cap", _row(str(ContractDataValidator.LEVEL_CAP + 1), "2d20", "0", 3), "Level:"],
		["unreadable Dice text", _row("11", "2x20", "0", 3), "Dice:"],
		["a zero die count", _row("11", "0d20", "0", 3), "Dice:"],
		["a negative Flat", _row("11", "2d20", "-1", 3), "Flat:"],
		["an empty row", _row("", "", "", 3), "Level:"]]
	for c: Array in cases:
		var rows: Array[Dictionary] = [_row("5", "2d20", "0"), c[1]]
		var ok: bool = MonsterDice.load_rows(MonsterDice.COLUMNS, rows, "fixture", false)
		var errs: Array[String] = MonsterDice.errors()
		TestFixtures.check(res, "%s is a row error" % c[0], not ok and errs.size() == 1
			and errs[0].begins_with("fixture row 3 %s" % c[2]) and MonsterDice.count_for(5) == 2, str(errs))
	var no_flat: Array[String] = ["Level", "Dice"]
	var loaded: bool = MonsterDice.load_rows(no_flat, [_row("5", "2d20", "0")] as Array[Dictionary], "fixture", false)
	TestFixtures.check(res, "a sheet with no Flat column loads empty", not loaded
		and MonsterDice.errors() == (["fixture has no Flat column"] as Array[String]) and MonsterDice.count_for(5) == 0,
		str(MonsterDice.errors()))
	_load_ladder()


static func _case_full_and_zero_threshold(res: Dictionary) -> void:
	for level: int in [5, 40, 60, 100]:
		var dice: Array[int] = MonsterDice.dice_for(level)
		var full: int = MonsterDice.hits(dice, 100.0)
		TestFixtures.check(res, "every level %d die scores at threshold 100" % level,
			full == dice.size() and full > 0, "%d of %d" % [full, dice.size()])
		var none: int = MonsterDice.hits(dice, 0.01)
		TestFixtures.check(res, "no level %d die scores at threshold 0.01" % level, none == 0, str(none))


static func _case_die_rounding(res: Dictionary) -> void:
	for pair: Array in [[20, 0.65], [12, 7.0 / 12.0], [6, 0.5], [4, 0.5]]:
		var got: float = MonsterDice.hit_chance(int(pair[0]), 65.0)
		TestFixtures.check(res, "a d%d scores %.3f at threshold 65" % [int(pair[0]), float(pair[1])],
			TestFixtures.near(got, float(pair[1]), 0.0001), str(got))


static func _case_hook_adds_dice(res: Dictionary) -> void:
	for pair: Array in [[40, 8], [5, 2], [4, 0]]:
		var m: Monster = _monster(int(pair[0]))
		var r: Dictionary = AttackSystem.natural_attack(m, 0, null, null, "melee")
		var rolled: int = ((r["bonus"] as Dictionary)["level_dice"] as Array).size()
		var scored: int = int(r["weapon_die_successes"])
		var full: bool = float(r["threshold"]) < 100.0 or scored == int(pair[1])
		TestFixtures.check(res, "a level %d creature rolls %d level dice" % [int(pair[0]), int(pair[1])],
			rolled == int(pair[1]) and scored <= rolled and full,
			"threshold %s rolled %d scored %d" % [str(r["threshold"]), rolled, scored])
	var merc: MercenaryData = TestFixtures.fixed_merc("Dice Merc", {"level": 40.0}, true)
	var mr: Dictionary = AttackSystem.natural_attack(merc, 0, null, null, "melee")
	TestFixtures.check(res, "a level 40 mercenary rolls no level dice",
		int(mr["weapon_die_successes"]) == 0 and (AttackSystem.level_dice(merc, "melee") as Array).is_empty(),
		str(mr["weapon_die_successes"]))


static func _case_stat_choice(res: Dictionary) -> void:
	var fight: WeaponData = DataManager.fight_weapon
	var keys: Array[String] = AttackSystem.attack_stat_keys(fight)
	TestFixtures.check(res, "the Fight weapon rolls the higher of Dexterity and Vigor",
		keys.has("dexterity") and keys.has("vigor"), str(keys))
	var m: Monster = _monster(20)
	for c: Array in [[6, 3, 6, "Dexterity above Vigor"], [3, 7, 7, "Vigor above Dexterity"], [4, 4, 4, "equal stats"]]:
		m.stats["dexterity"] = int(c[0])
		m.stats["vigor"] = int(c[1])
		var pool: int = AttackSystem.attack_pool_size(m, fight)
		TestFixtures.check(res, "the pool with %s is %d" % [String(c[3]), int(c[2])], pool == int(c[2]), str(pool))
	m.stats["dexterity"] = 6
	m.stats["vigor"] = 2
	var r: Dictionary = AttackSystem.natural_attack(m, 0, null, null, "melee")
	TestFixtures.check(res, "a rolled attack uses the higher stat", String(r["stat_used"]) == "dexterity",
		String(r["stat_used"]))


static func _case_shift_and_weapon(res: Dictionary) -> void:
	var lo: int = MonsterDice.battler_dice(_monster(40, -2)).size()
	var hi: int = MonsterDice.battler_dice(_monster(40, 2)).size()
	TestFixtures.check(res, "shifts -2 and 2 give 6 and 10 dice at level 40", lo == 6 and hi == 10,
		"%d and %d" % [lo, hi])
	var saved: Monster = _monster(40, -2)
	saved.kind = "No Such Creature"
	var ctx := SaveContext.new()
	var packed: Dictionary = SaveKit.round_trip({"beast": SaveWalk.pack(saved, ctx)})
	var back: Variant = SaveWalk.restore(packed["beast"], ctx)
	var restored: Monster = back as Monster if back is Monster else null
	TestFixtures.check(res, "the shift returns after a save and restore",
		restored != null and restored.level_dice_shift == -2 and MonsterDice.battler_dice(restored).size() == 6,
		str(restored.level_dice_shift if restored != null else "none"))
	var plain := Monster.new()
	plain.kind = "No Such Creature"
	plain.stats = {"level": 40.0}
	TestFixtures.check(res, "a kind without a sheet row reads shift 0",
		plain.level_dice_shift == 0 and MonsterDice.battler_dice(plain).size() == 8, str(plain.level_dice_shift))
	var weapon: WeaponData = _melee_weapon()
	if weapon == null:
		TestFixtures.check(res, "a held weapon adds its own dice to the full level dice", false, "no melee weapon")
		return
	var holder: Monster = _monster(40)
	holder.equipped_weapon = weapon
	MonsterDice.enabled = false
	var bare: Dictionary = AttackSystem.execute_attack(holder, 0, 0, null, false, null)
	MonsterDice.enabled = true
	var full: Dictionary = AttackSystem.execute_attack(holder, 0, 0, null, false, null)
	TestFixtures.check(res, "a held weapon adds its own dice to the full level dice",
		float(full["threshold"]) >= 100.0 and int(bare["weapon_die_successes"]) > 0
		and int(full["weapon_die_successes"]) == int(bare["weapon_die_successes"]) + 8,
		"%s: %d then %d" % [weapon.item_name, int(bare["weapon_die_successes"]), int(full["weapon_die_successes"])])


#A melee weapon that rolls damage dice and never breaks.
static func _melee_weapon() -> WeaponData:
	for value: Variant in DataManager.weapons.values():
		var w: WeaponData = value as WeaponData
		if w == null or w.is_ranged or w.fragility > 0:
			continue
		var parsed: Dictionary = AttackSystem.parse_damage_formula(w.damage_formula_1)
		if not bool(parsed["is_todo"]) and int(parsed["num_dice"]) > 0:
			return w
	return null


static func _case_shift_count(res: Dictionary) -> void:
	for c: Array in [[5, -2, 0], [5, 2, 4], [40, -2, 6], [40, 2, 10], [100, -2, 7], [100, 2, 11]]:
		var got: int = MonsterDice.count_for(int(c[0]), int(c[1]))
		TestFixtures.check(res, "level %d with shift %d rolls %d dice" % [int(c[0]), int(c[1]), int(c[2])],
			got == int(c[2]), str(got))
	for level: int in range(0, 5):
		for shift: int in range(-2, 3):
			var dice: Array[int] = MonsterDice.dice_for(level, shift)
			TestFixtures.check(res, "level %d with shift %d rolls %d d20" % [level, shift, maxi(0, shift)],
				dice.size() == maxi(0, shift) and dice.all(func(s: int) -> bool: return s == 20), str(dice))


static func _monster_attack() -> EffectAction:
	return ActionSheet.build_action(ActionSheet.row("Monster Attack")) as EffectAction


static func _case_effect_row(res: Dictionary) -> void:
	var action: EffectAction = _monster_attack()
	if action == null or action.damage_packets.is_empty():
		TestFixtures.check(res, "the Monster Attack row is built", false, str(ActionSheet.errors()))
		return
	var m: Monster = _monster(40)
	var r: Dictionary = EffectExecutor.roll(m, action, null, null, 0, {})
	var amount: int = DamageSpec.evaluate((action.damage_packets[0] as Dictionary)["terms"], m, r)
	TestFixtures.check(res, "a level 40 Monster Attack packet is the core successes plus 8",
		int(r["weapon"]) == 8 and amount == int(r["successes"]) + 8, "%d from %s" % [amount, str(r)])
	var core_only: Dictionary = (ActionTokens.parse_damage("dmg:success:Strike")["packets"] as Array)[0]
	var plain: int = DamageSpec.evaluate(core_only["terms"], m, r)
	TestFixtures.check(res, "a row without the weapon atom deals the core successes only",
		plain == int(r["successes"]), "%d from %s" % [plain, str(r)])
	var text: String = _logged_attack(m)
	TestFixtures.check(res, "the verbose log names the level dice roll",
		text.contains("LEVEL DICE: Dice Beast level 40 rolls 8d20 for 8 successes"), "%d chars" % text.length())


#The text log of one attack by m, written to a scratch folder under user:// and removed again.
static func _logged_attack(m: Monster) -> String:
	var kept: Array = [EncounterLogger.suppressed, EncounterLogger.text_log, EncounterLogger.view_map,
		EncounterLogger.log_dir]
	EncounterLogger.suppressed = false
	EncounterLogger.text_log = true
	EncounterLogger.view_map = false
	EncounterLogger.log_dir = LOG_DIR
	EncounterLogger.begin("dice test", null)
	AttackSystem.natural_attack(m, 0, null, null, "melee")
	EncounterLogger.end({})
	var path: String = EncounterLogger.current_log_path()
	var text: String = FileAccess.get_file_as_string(path) if path != "" else ""
	if path != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))
	EncounterLogger.suppressed = kept[0]
	EncounterLogger.text_log = kept[1]
	EncounterLogger.view_map = kept[2]
	EncounterLogger.log_dir = kept[3]
	return text


static func _case_miss_gives_none(res: Dictionary) -> void:
	var action: EffectAction = _monster_attack()
	if action == null:
		TestFixtures.check(res, "the Monster Attack row is built", false, str(ActionSheet.errors()))
		return
	var m: Monster = _monster(5)
	var target: MercenaryData = TestFixtures.fixed_merc("Dice Target", {}, true)
	var before: int = target.current_hp
	CheckSystem.forced_rolls.clear()
	TestFixtures.force_rolls(100, 200)
	var r: Dictionary = EffectExecutor.roll(m, action, null, null, 0, {})
	CheckSystem.forced_rolls.clear()
	TestFixtures.check(res, "no core successes is no hit", int(r["successes"]) == 0 and not bool(r["hit"]), str(r))
	EffectExecutor.apply_to(m, action, target, r, bool(r["hit"]), false, null)
	TestFixtures.check(res, "a miss leaves the target's hit points", target.current_hp == before,
		"%d then %d" % [before, target.current_hp])


static func _case_expected_helper(res: Dictionary) -> void:
	for c: Array in [[4, 100.0, 0.0], [5, 80.0, 1.6], [5, 100.0, 2.0], [40, 100.0, 8.0], [60, 65.0, 8.0 * 7.0 / 12.0],
			[100, 100.0, 9.0]]:
		var got: float = MonsterDice.expected(int(c[0]), float(c[1]))
		TestFixtures.check(res, "expected bonus at level %d threshold %d is %.2f" % [int(c[0]), int(c[1]), float(c[2])],
			TestFixtures.near(got, float(c[2]), 0.001), str(got))


static func _case_sheet_column(res: Dictionary) -> void:
	for c: Array in [["-2", -2], ["2", 2], ["", 0]]:
		var parsed: Dictionary = MonsterRowParser.parse(MonsterSheetTests._row({"Level Dice": String(c[0])}))
		var def: MonsterDef = parsed["def"]
		TestFixtures.check(res, "Level Dice '%s' reads shift %d" % [String(c[0]), int(c[1])],
			(parsed["errors"] as Array).is_empty() and def.level_dice_shift == int(c[1]), str(parsed["errors"]))
	var bad: Dictionary = MonsterRowParser.parse(MonsterSheetTests._row({"Level Dice": "maybe"}))
	TestFixtures.check(res, "Level Dice 'maybe' is a row error",
		(bad["errors"] as Array).any(func(e: String) -> bool: return e.begins_with("Level Dice:")), str(bad["errors"]))


static func _case_preview_text(res: Dictionary) -> void:
	for pair: Array in [[4, "none"], [5, "2d20"], [60, "8d12"], [100, "9d4"]]:
		var got: String = MonsterDice.text_for(int(pair[0]))
		TestFixtures.check(res, "level %d previews as %s" % [int(pair[0]), String(pair[1])], got == String(pair[1]), got)
	var lines: Array[String] = MonsterDice.band_lines(1, 19)
	TestFixtures.check(res, "levels 1 to 19 list two bands", lines == (["5-10: 2d20", "11-19: 3d20"] as Array[String]),
		str(lines))
