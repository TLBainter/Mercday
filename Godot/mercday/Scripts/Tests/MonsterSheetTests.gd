class_name MonsterSheetTests

#Monsters.tsv rows into MonsterDefs: cell parsing, every validator error, lookups, the action set a row names,
#resistance tokens, the row writer round trip, the footprint table and the knowledge map.
#Run: godot --headless --path . -- --monster-sheet-tests

const SCRATCH_PATH: String = "user://monster_sheet_tests.tsv"
#[Size, paces] for every Size the sheet allows.
const FOOTPRINTS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(6, 1), Vector2i(7, 2), Vector2i(9, 2),
	Vector2i(10, 3), Vector2i(12, 3), Vector2i(13, 4), Vector2i(15, 4), Vector2i(16, 6), Vector2i(20, 6),
	Vector2i(21, 8), Vector2i(25, 8), Vector2i(26, 10), Vector2i(30, 10)]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_shipped(res)
	_case_full_row(res)
	_case_defaults(res)
	_case_row_errors(res)
	_case_sheet_errors(res)
	_case_lookups(res)
	_case_action_set(res)
	_case_resist_tokens(res)
	_case_round_trip(res)
	_case_footprint(res)
	_case_knowledge(res)
	_case_level_zero(res)
	_case_new_columns(res)
	MonsterSheet.reset()
	return TestFixtures.summarize(res, "MONSTER SHEET")


#A row every validator accepts; overrides replace cells by column title.
static func _row(overrides: Dictionary = {}) -> Dictionary:
	var row: Dictionary = {"Name": "Cave Troll", "Types": "Beast, Myth", "Level Min": "3", "Level Max": "9",
		"CGN": "0", "DEX": "1", "VGR": "3", "WIL": "1", "Size": "8", "Walk": "TRUE", "Swim": "FALSE", "Fly": "",
		"Climb": "TRUE", "Burrow": "", "Immunities": "Poisoned", "Susceptibilities": "Fire, Holy",
		"Protections": "Standard, Burning", "Bonuses": "stat:max_hp:+4 | stat:max_vigor:-1", "Actions": "Shove",
		"Description": "A hulking cave dweller.", "Traits": "", "Sleep": "nocturnal",
		"Circumstances": "Notice (Cognition)", "_row": 2}
	row.merge(overrides, true)
	return row


static func _header() -> Array[String]:
	return MonsterSheet.COLUMNS.duplicate()


static func _case_shipped(res: Dictionary) -> void:
	var ok: bool = MonsterSheet.load_sheet(MonsterSheet.PATH, false)
	TestFixtures.check(res, "the shipped sheet loads with no error", ok, str(MonsterSheet.errors()))
	var rows: Array[Dictionary] = []
	ok = MonsterSheet.load_rows(_header(), rows, "header only", false)
	TestFixtures.check(res, "a header with no rows loads clean and empty", ok and MonsterSheet.defs().is_empty(),
		str(MonsterSheet.errors()))


static func _case_full_row(res: Dictionary) -> void:
	var parsed: Dictionary = MonsterRowParser.parse(_row())
	var def: MonsterDef = parsed["def"]
	TestFixtures.check(res, "a full row parses clean", (parsed["errors"] as Array).is_empty(),
		str(parsed["errors"]))
	TestFixtures.check(res, "name and types", def.kind == "Cave Troll" and def.display_name == "Cave Troll"
		and def.creature_types == ["Beast", "Myth"], str(def.creature_types))
	TestFixtures.check(res, "level clamps", def.level_min == 3 and def.level_max == 9 and def.clamp_level(1) == 3
		and def.clamp_level(12) == 9, "%d-%d" % [def.level_min, def.level_max])
	TestFixtures.check(res, "stat weights by core stat", def.stat_weights == {"cognition": 0, "dexterity": 1,
		"vigor": 3, "wile": 1}, str(def.stat_weights))
	TestFixtures.check(res, "size", def.size == 8, str(def.size))
	TestFixtures.check(res, "movement flags", def.movement == {"walk": true, "swim": false, "fly": false,
		"climb": true, "burrow": false}, str(def.movement))
	TestFixtures.check(res, "resistance lists keep kind and table spelling", def.immunities == ["state:Poisoned"]
		and def.susceptibilities == ["damage:Fire", "damage:Holy"]
		and def.protections == ["damage:Standard", "state:Burning"],
		"%s %s %s" % [def.immunities, def.susceptibilities, def.protections])
	parsed = MonsterRowParser.parse(_row({"Immunities": "state:Poisoned", "Protections": "Damage: elemental"}))
	def = parsed["def"]
	TestFixtures.check(res, "a kind prefix in any case names its kind",
		(parsed["errors"] as Array).is_empty() and def.immunities == ["state:Poisoned"]
		and def.protections == ["damage:Elemental"], "%s %s %s" % [parsed["errors"], def.immunities, def.protections])
	var want_bonuses: Array[Dictionary] = [{"key": "maximum_hit_points", "store": "flat", "amount": 4},
		{"key": "max_vigor", "store": "max", "amount": -1}]
	TestFixtures.check(res, "bonus tokens route as trait stat tokens", def.bonuses == want_bonuses, str(def.bonuses))
	TestFixtures.check(res, "sleep and circumstances", def.sleep == "nocturnal"
		and def.circumstances == [ConstCircumstances.NOTICE_COGNITION], "%s %s" % [def.sleep, def.circumstances])
	parsed = MonsterRowParser.parse(_row({"Sleep": "DIURNAL", "Circumstances": "notice (cognition), Search (Cognition)"}))
	def = parsed["def"]
	TestFixtures.check(res, "sleep and circumstance names read in any case", (parsed["errors"] as Array).is_empty()
		and def.sleep == "diurnal" and def.circumstances == [ConstCircumstances.NOTICE_COGNITION,
		ConstCircumstances.SEARCH_COGNITION], "%s %s %s" % [parsed["errors"], def.sleep, def.circumstances])
	TestFixtures.check(res, "a row key joins the action keys", def.action_keys == ["Shove"] and def.set_ids.is_empty(),
		"%s %s" % [def.action_keys, def.set_ids])
	TestFixtures.check(res, "description", def.description == "A hulking cave dweller.")
	var any_trait: String = ""
	for trait_name: String in DataManager.traits:
		any_trait = trait_name
		break
	parsed = MonsterRowParser.parse(_row({"Traits": any_trait}))
	TestFixtures.check(res, "a Traits.tsv name is kept", (parsed["errors"] as Array).is_empty()
		and (parsed["def"] as MonsterDef).trait_names == [any_trait], str(parsed["errors"]))


static func _case_defaults(res: Dictionary) -> void:
	var parsed: Dictionary = MonsterRowParser.parse(_row({"Level Min": "", "Level Max": "", "CGN": "", "DEX": "",
		"VGR": "", "WIL": "", "Walk": "", "Climb": "", "Immunities": "", "Susceptibilities": "", "Protections": "",
		"Bonuses": "", "Actions": "", "Sleep": "", "Circumstances": ""}))
	var def: MonsterDef = parsed["def"]
	TestFixtures.check(res, "blank optional cells parse clean", (parsed["errors"] as Array).is_empty(),
		str(parsed["errors"]))
	TestFixtures.check(res, "blank levels leave the clamps off", def.level_min == -1 and def.level_max == -1
		and def.covers_level(1) and def.covers_level(40) and def.covers_level(164))
	TestFixtures.check(res, "blank sleep is none and blank circumstances are none", def.sleep == "none"
		and def.circumstances.is_empty(), "%s %s" % [def.sleep, def.circumstances])
	TestFixtures.check(res, "blank weights are 0", def.stat_weights.values().all(func(v: int) -> bool: return v == 0),
		str(def.stat_weights))
	TestFixtures.check(res, "no movement set walks", bool(def.movement["walk"])
		and not def.movement.values().slice(1).has(true), str(def.movement))
	parsed = MonsterRowParser.parse(_row({"Walk": "FALSE", "Climb": "", "Burrow": "yes"}))
	def = parsed["def"]
	TestFixtures.check(res, "Burrow alone also walks", (parsed["errors"] as Array).is_empty()
		and bool(def.movement["burrow"]) and bool(def.movement["walk"]), str(parsed["errors"]))
	parsed = MonsterRowParser.parse(_row({"Walk": "FALSE", "Climb": "TRUE", "Burrow": "TRUE"}))
	def = parsed["def"]
	TestFixtures.check(res, "Burrow beside Climb keeps Climb without walking", (parsed["errors"] as Array).is_empty()
		and bool(def.movement["climb"]) and not bool(def.movement["walk"]), str(parsed["errors"]))
	parsed = MonsterRowParser.parse(_row({"CGN": "1", "DEX": "1", "VGR": "2", "WIL": "1"}))
	TestFixtures.check(res, "weights totalling 5 pass", (parsed["errors"] as Array).is_empty(), str(parsed["errors"]))
	parsed = MonsterRowParser.parse(_row({"Size": "0"}))
	TestFixtures.check(res, "size 0 passes", (parsed["errors"] as Array).is_empty(), str(parsed["errors"]))
	parsed = MonsterRowParser.parse(_row({"Size": "30", "Level Min": "5", "Level Max": "5"}))
	TestFixtures.check(res, "size 30 and equal level clamps pass", (parsed["errors"] as Array).is_empty(),
		str(parsed["errors"]))


static func _case_row_errors(res: Dictionary) -> void:
	var cases: Array = [
		["blank name", {"Name": ""}, "Name:"],
		["no creature type", {"Types": ""}, "Types:"],
		["unknown creature type", {"Types": "Beast, Dragonkin"}, "Types:"],
		["creature type twice in another case", {"Types": "Beast, beast"}, "Types:"],
		["level min not a number", {"Level Min": "two"}, "Level Min:"],
		["level min below 0", {"Level Min": "-1"}, "Level Min:"],
		["form kind unknown", {"Form": "twin:Cave Ogre"}, "Form:"],
		["form start on an of form", {"Form": "of:Cave Ogre|start:50"}, "Form:"],
		["form start above 100", {"Form": "alt:Cave Ogre|start:150"}, "Form:"],
		["form with no partner", {"Form": "alt:"}, "Form:"],
		["level dice above 2", {"Level Dice": "3"}, "Level Dice:"],
		["level dice below -2", {"Level Dice": "-3"}, "Level Dice:"],
		["level dice not whole", {"Level Dice": "one"}, "Level Dice:"],
		["elemental series of an esoteric type", {"Elemental": "Holy"}, "Elemental:"],
		["fall series", {"Esoteric": "Fall"}, "Esoteric:"],
		["weapon series token", {"Elemental": "dmg:1d6:Weapon"}, "Elemental:"],
		["unreadable series token", {"Esoteric": "dmg:Holy"}, "Esoteric:"],
		["unknown pool type", {"pool": "Laser Sword"}, "pool:"],
		["pack min 0", {"Pack Min": "0"}, "Pack Min:"],
		["pack max not whole", {"Pack Max": "many"}, "Pack Max:"],
		["pack max below pack min", {"Pack Min": "3", "Pack Max": "2"}, "Pack Max:"],
		["level min above the sheet bound", {"Level Min": "241", "Level Max": ""}, "Level Min:"],
		["level max above the sheet bound", {"Level Max": "241"}, "Level Max:"],
		["level max not whole", {"Level Max": "4.5"}, "Level Max:"],
		["level min above max", {"Level Min": "10", "Level Max": "9"}, "Level Min:"],
		["weight not a number", {"CGN": "x"}, "CGN:"],
		["weight above 4", {"DEX": "5", "VGR": "0", "WIL": "0"}, "DEX:"],
		["weight below 0", {"WIL": "-1"}, "WIL:"],
		["weights above 5", {"CGN": "2", "DEX": "1", "VGR": "2", "WIL": "1"}, "CGN/DEX/VGR/WIL:"],
		["blank size", {"Size": ""}, "Size:"],
		["size above 30", {"Size": "31"}, "Size:"],
		["size below 0", {"Size": "-1"}, "Size:"],
		["movement not a flag", {"Swim": "maybe"}, "Swim:"],
		["unknown resistance", {"Immunities": "Gravity"}, "Immunities:"],
		["entry in two lists", {"Protections": "Fire"}, "Protections:"],
		["entry twice in one list", {"Susceptibilities": "Fire, fire"}, "Susceptibilities:"],
		["immunity to Dying", {"Immunities": "Dying"}, "Immunities:"],
		["immunity to Climbing", {"Immunities": "Climbing"}, "Immunities:"],
		["unknown kind prefix", {"Protections": "element:Fire"}, "Protections:"],
		["prefix of the wrong kind", {"Protections": "state:Frost"}, "Protections:"],
		["creature type entry", {"Immunities": "type:Undead"}, "Immunities:"],
		["bonus not a stat token", {"Bonuses": "grant:ability:darksight"}, "Bonuses:"],
		["bonus repeats a stat", {"Bonuses": "stat:max_hp:+2 | stat:max_hp:+2"}, "Bonuses:"],
		["bonus amount not whole", {"Bonuses": "stat:max_hp:two"}, "Bonuses:"],
		["bonus names no stat", {"Bonuses": "stat:nonsense_stat:+1"}, "Bonuses:"],
		["bonus sets size", {"Size": "30", "Bonuses": "stat:size:+10"}, "Bonuses:"],
		["unknown action", {"Actions": "Breathe Fire Now"}, "Actions:"],
		["rule row action", {"Actions": "Defend"}, "Actions:"],
		["unknown trait", {"Traits": "No Such Trait Anywhere"}, "Traits:"],
		["sleep not a sleep value", {"Sleep": "crepuscular"}, "Sleep:"],
		["unknown circumstance", {"Circumstances": "Smell (Nose)"}, "Circumstances:"],
		["circumstance twice in another case", {"Circumstances": "Notice (Cognition), notice (cognition)"},
			"Circumstances:"],
	]
	for entry: Array in cases:
		var parsed: Dictionary = MonsterRowParser.parse(_row(entry[1]))
		var errors: Array = parsed["errors"]
		TestFixtures.check(res, "error: " + String(entry[0]), errors.size() == 1
			and String(errors[0]).begins_with(String(entry[2])), str(errors))
	var typed: Array = MonsterRowParser.parse(_row({"Immunities": "type:Undead"}))["errors"]
	TestFixtures.check(res, "a creature type entry names the two allowed kinds", typed.size() == 1
		and String(typed[0]).contains("damage:") and String(typed[0]).contains("state:"), str(typed))
	var high: Dictionary = MonsterRowParser.parse(_row({"Level Min": "120", "Level Max": "164"}))
	TestFixtures.check(res, "levels above 40 are accepted", (high["errors"] as Array).is_empty()
		and (high["def"] as MonsterDef).level_max == 164, str(high["errors"]))
	var bare: Dictionary = MonsterRowParser.parse(_row({"Protections": "Standard, Elemental"}))
	TestFixtures.check(res, "bare damage category names read as damage entries", (bare["errors"] as Array).is_empty()
		and (bare["def"] as MonsterDef).protections == ["damage:Standard", "damage:Elemental"], str(bare["errors"]))


static func _case_sheet_errors(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [_row(), _row({"Name": "cave troll", "_row": 3})]
	var ok: bool = MonsterSheet.load_rows(_header(), rows, "dupes", false)
	TestFixtures.check(res, "a repeated name in any case errs and the first row stays", not ok
		and MonsterSheet.errors().size() == 1 and MonsterSheet.errors()[0].contains("Name: duplicate")
		and MonsterSheet.defs().size() == 1, str(MonsterSheet.errors()))
	rows = [_row(), _row({"Name": "Mire Hag", "Size": "99", "_row": 3})]
	ok = MonsterSheet.load_rows(_header(), rows, "bad row", false)
	TestFixtures.check(res, "a row with an error is left out and named", not ok and MonsterSheet.defs().size() == 1
		and MonsterSheet.errors()[0].begins_with("bad row row 3 Mire Hag Size:"), str(MonsterSheet.errors()))
	var header: Array[String] = _header()
	header.erase("Burrow")
	ok = MonsterSheet.load_rows(header, [] as Array[Dictionary], "short", false)
	TestFixtures.check(res, "a missing column errs", not ok and MonsterSheet.errors() == ["short has no Burrow column"],
		str(MonsterSheet.errors()))
	header = _header()
	header.erase("Sleep")
	ok = MonsterSheet.load_rows(header, [_row()] as Array[Dictionary], "no sleep", false)
	TestFixtures.check(res, "a missing Sleep column fails the load", not ok and MonsterSheet.defs().is_empty()
		and MonsterSheet.errors() == ["no sleep has no Sleep column"], str(MonsterSheet.errors()))
	ok = MonsterSheet.load_rows([] as Array[String], [] as Array[Dictionary], "empty", false)
	TestFixtures.check(res, "a file with no header errs", not ok and MonsterSheet.errors() == ["empty has no header"],
		str(MonsterSheet.errors()))
	rows = [_row({"Burrow": "TRUE"})]
	ok = MonsterSheet.load_rows(_header(), rows, "burrow", false)
	TestFixtures.check(res, "a Burrow row loads", ok and MonsterSheet.defs().size() == 1, str(MonsterSheet.errors()))
	var cells: PackedStringArray = PackedStringArray()
	for column: String in MonsterSheet.COLUMNS:
		cells.append(String(_row({"Name": ""}).get(column, "")))
	var file: FileAccess = FileAccess.open(SCRATCH_PATH, FileAccess.WRITE)
	file.store_string("\t".join(PackedStringArray(MonsterSheet.COLUMNS)) + "\n" + "\t".join(cells) + "\n\t\t\n")
	file.close()
	ok = MonsterSheet.load_sheet(SCRATCH_PATH, false)
	TestFixtures.check(res, "a filled row with a blank Name in the file errs", not ok
		and MonsterSheet.errors().size() == 1 and MonsterSheet.errors()[0].contains("Name: blank name"),
		str(MonsterSheet.errors()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_PATH))


static func _case_lookups(res: Dictionary) -> void:
	var rows: Array[Dictionary] = [_row(),
		_row({"Name": "Bog Wisp", "Types": "Mire", "Level Min": "1", "Level Max": "4", "_row": 3}),
		_row({"Name": "Old Wurm", "Types": "Beast", "Level Min": "12", "Level Max": "", "_row": 4})]
	var ok: bool = MonsterSheet.load_rows(_header(), rows, "lookups", false)
	TestFixtures.check(res, "lookup rows load", ok and MonsterSheet.defs().size() == 3, str(MonsterSheet.errors()))
	var found: MonsterDef = MonsterSheet.def_named("  bog WISP ")
	TestFixtures.check(res, "lookup by name in any case", found != null and found.kind == "Bog Wisp")
	TestFixtures.check(res, "an unknown name finds nothing", MonsterSheet.def_named("Nobody") == null)
	TestFixtures.check(res, "lookup by type in sheet order", _kinds(MonsterSheet.defs_of_type("beast"))
		== ["Cave Troll", "Old Wurm"], str(_kinds(MonsterSheet.defs_of_type("beast"))))
	TestFixtures.check(res, "lookup by type and level", _kinds(MonsterSheet.defs_of_type("Beast", 5)) == ["Cave Troll"]
		and _kinds(MonsterSheet.defs_of_type("Beast", 30)) == ["Old Wurm"]
		and MonsterSheet.defs_of_type("Mire", 5).is_empty() and _kinds(MonsterSheet.defs_of_type("Mire", 4))
		== ["Bog Wisp"], str(_kinds(MonsterSheet.defs_of_type("Beast", 5))))
	TestFixtures.check(res, "a type no row carries finds nothing", MonsterSheet.defs_of_type("Undead").is_empty())


static func _kinds(defs: Array[MonsterDef]) -> Array[String]:
	var out: Array[String] = []
	for def: MonsterDef in defs:
		out.append(def.kind)
	return out


static func _case_action_set(res: Dictionary) -> void:
	var def: MonsterDef = MonsterRowParser.parse(_row({"Actions": "Shove, Attack Melee"}))["def"]
	var names: Array[String] = _action_names(def.action_set())
	TestFixtures.check(res, "row keys join the standard monster set in sheet order", names == ["pass", "break_free",
		"get_up", "seek_cover", "Move Far", "Move Close", "shove", "Attack", "Advantage Attack", "Monster Attack"],
		str(names))
	TestFixtures.check(res, "row keys keep the kind id in the set lookup",
		def.action_set_ids() == ["monster", "cave_troll"], str(def.action_set_ids()))
	TestFixtures.check(res, "a row key set is one shared instance", def.action_set() == def.action_set())
	def = MonsterRowParser.parse(_row({"Actions": "default"}))["def"]
	TestFixtures.check(res, "a set id replaces the kind id", def.set_ids == ["default"] and def.action_keys.is_empty()
		and def.action_set_ids() == ["monster", "default"], "%s %s" % [def.set_ids, def.action_keys])
	TestFixtures.check(res, "a set id brings its rows", _action_names(def.action_set()).has("withdraw")
		and _action_names(def.action_set()).has("Monster Attack"))
	def = MonsterRowParser.parse(_row({"Actions": "Monster"}))["def"]
	TestFixtures.check(res, "naming the standard set adds it once", def.set_ids == ["Monster"]
		and def.action_set_ids() == ["monster"], str(def.action_set_ids()))


static func _action_names(action_set: MercActionSet) -> Array[String]:
	var out: Array[String] = []
	for action: ActionData in action_set.actions:
		out.append(action.action_name)
	return out


static func _case_resist_tokens(res: Dictionary) -> void:
	var def: MonsterDef = MonsterRowParser.parse(_row())["def"]
	var monster: Monster = MonsterGenerator.generate(def, 5)
	var want: Array[String] = ["immune:poisoned", "susceptible:fire", "susceptible:holy", "protected:impale",
		"protected:lacerate", "protected:strike", "protected:fall", "protected:burning"]
	var missing: Array[String] = []
	for token: String in want:
		if not monster.passive_effects.has(token):
			missing.append(token)
	TestFixtures.check(res, "a built monster carries its resistance tokens", missing.is_empty()
		and monster.passive_effects.size() == want.size(), "%s %s" % [missing, monster.passive_effects])
	TestFixtures.check(res, "an immunity to a state reads as immune", StateEffects.is_immune(monster, "Poisoned"))
	TestFixtures.check(res, "a susceptibility reaches the damage modifier",
		DefenseSystem.damage_modifier_for(monster, "Fire") == "susceptible")
	TestFixtures.check(res, "a protected category covers its damage types",
		DefenseSystem.damage_modifier_for(monster, "Strike") == "protected"
		and DefenseSystem.damage_modifier_for(monster, "Fall") == "protected")
	TestFixtures.check(res, "an unlisted damage type has no modifier",
		DefenseSystem.damage_modifier_for(monster, "Frost") == "none")
	def = MonsterRowParser.parse(_row({"Immunities": "", "Susceptibilities": "", "Protections": "damage:Elemental"}))["def"]
	monster = MonsterGenerator.generate(def, 5)
	TestFixtures.check(res, "the Elemental category protects against Acid and Toxic",
		DefenseSystem.damage_modifier_for(monster, "Acid") == "protected"
		and DefenseSystem.damage_modifier_for(monster, "Toxic") == "protected"
		and DefenseSystem.damage_modifier_for(monster, "Holy") == "none", str(monster.passive_effects))


#The cells the monster builder writes for one header-keyed row.
static func _draft_cells(raw: Dictionary) -> Dictionary:
	var draft: MonsterDraft = MonsterDraft.new()
	draft.from_cells(raw)
	return draft.cells()


static func _scratch_row(monster_name: String) -> Dictionary:
	for row: Dictionary in TsvReader.load_header_rows(SCRATCH_PATH):
		if String(row.get("Name", "")).strip_edges() == monster_name:
			return row
	return {}


static func _case_round_trip(res: Dictionary) -> void:
	var header: String = "\t".join(PackedStringArray(MonsterSheet.COLUMNS))
	var file: FileAccess = FileAccess.open(SCRATCH_PATH, FileAccess.WRITE)
	file.store_string(header + "\r\n")
	file.close()
	var cells: Dictionary = _draft_cells(_row({"Actions": "default, Shove", "Immunities": "Poisoned, damage:Elemental"}))
	TestFixtures.check(res, "the draft keeps resistance entries as the row writes them",
		String(cells["Immunities"]) == "Poisoned, damage:Elemental"
		and String(cells["Protections"]) == "Standard, Burning", "%s / %s" % [cells["Immunities"], cells["Protections"]])
	var error: String = MonsterRowWriter.save(SCRATCH_PATH, cells, "")
	TestFixtures.check(res, "the writer appends a new row", error == "", error)
	var other: Dictionary = _draft_cells(_row({"Name": "Bog Wisp", "Types": "Mire"}))
	error = MonsterRowWriter.save(SCRATCH_PATH, other, "")
	var ok: bool = MonsterSheet.load_sheet(SCRATCH_PATH, false)
	var back: MonsterDef = MonsterSheet.def_named("Cave Troll")
	TestFixtures.check(res, "written rows load clean", error == "" and ok and MonsterSheet.defs().size() == 2,
		str(MonsterSheet.errors()))
	var read_back: Dictionary = _draft_cells(_scratch_row("Cave Troll"))
	TestFixtures.check(res, "a written row reads back cell for cell", back != null and read_back == cells, str(read_back))
	cells["Size"] = "12"
	cells["Description"] = "Grown larger."
	error = MonsterRowWriter.save(SCRATCH_PATH, cells, "Cave Troll")
	ok = MonsterSheet.load_sheet(SCRATCH_PATH, false)
	back = MonsterSheet.def_named("Cave Troll")
	TestFixtures.check(res, "saving under the loaded name replaces the row in place", error == "" and ok
		and MonsterSheet.defs().size() == 2 and MonsterSheet.defs()[0].kind == "Cave Troll" and back.size == 12
		and back.description == "Grown larger.", error)
	var before: String = FileAccess.get_file_as_string(SCRATCH_PATH)
	var copy: Dictionary = cells.duplicate()
	copy["Name"] = "cave troll"
	error = MonsterRowWriter.save(SCRATCH_PATH, copy, "")
	TestFixtures.check(res, "a new row under a name the sheet holds in any case is refused", error != ""
		and FileAccess.get_file_as_string(SCRATCH_PATH) == before, error)
	copy["Name"] = "Bog Wisp"
	error = MonsterRowWriter.save(SCRATCH_PATH, copy, "Cave Troll")
	TestFixtures.check(res, "renaming onto another row's name is refused", error != ""
		and FileAccess.get_file_as_string(SCRATCH_PATH) == before, error)
	copy["Name"] = "  "
	error = MonsterRowWriter.save(SCRATCH_PATH, copy, "")
	TestFixtures.check(res, "a blank name is refused", error != ""
		and FileAccess.get_file_as_string(SCRATCH_PATH) == before, error)
	cells["Description"] = "Bad\tcell"
	error = MonsterRowWriter.save(SCRATCH_PATH, cells, "Cave Troll")
	ok = MonsterSheet.load_sheet(SCRATCH_PATH, false)
	back = MonsterSheet.def_named("Cave Troll")
	TestFixtures.check(res, "a cell with a tab is refused and the file is left as it was", error != ""
		and FileAccess.get_file_as_string(SCRATCH_PATH) == before and ok and back != null
		and back.description == "Grown larger.", error)
	var table: Dictionary = TsvRowWriter.read_table(SCRATCH_PATH)
	TestFixtures.check(res, "the sheet keeps its CRLF endings", String(table["eol"]) == TsvRowWriter.CRLF)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_PATH))


static func _case_footprint(res: Dictionary) -> void:
	var bad: Array[String] = []
	for pair: Vector2i in FOOTPRINTS:
		if MonsterFootprint.paces(pair.x) != pair.y:
			bad.append("size %d gave %d" % [pair.x, MonsterFootprint.paces(pair.x)])
	TestFixtures.check(res, "footprint paces follow the size bands", bad.is_empty(), str(bad))
	var last: int = 0
	var rising: bool = true
	for size: int in range(MonsterRowParser.SIZE_MIN, MonsterRowParser.SIZE_MAX + 1):
		rising = rising and MonsterFootprint.paces(size) >= last
		last = MonsterFootprint.paces(size)
	TestFixtures.check(res, "footprint never shrinks as size grows", rising)


static func _case_knowledge(res: Dictionary) -> void:
	var same: Array[String] = ["Assembly", "Daemon", "Elemental", "Ethereal", "Fey", "Immortal", "Mire", "Undead"]
	var bad: Array[String] = []
	for type_name: String in same:
		if MonsterKnowledge.for_type(type_name) != [type_name]:
			bad.append(type_name)
	TestFixtures.check(res, "same-name knowledge types", bad.is_empty(), str(bad))
	TestFixtures.check(res, "Beast matches Zoology", MonsterKnowledge.for_type("beast") == ["Zoology"])
	TestFixtures.check(res, "Myth matches Mythozoology", MonsterKnowledge.for_type("Myth") == ["Mythozoology"])
	TestFixtures.check(res, "Plant matches Plant and Botany", MonsterKnowledge.for_type("Plant") == ["Plant", "Botany"])
	TestFixtures.check(res, "Hominid matches none", MonsterKnowledge.for_type("Hominid").is_empty())
	var missing: Array[String] = []
	for type_name: String in MonsterKnowledge.BY_TYPE:
		for knowledge: String in MonsterKnowledge.BY_TYPE[type_name]:
			if not DataManager.knowledges.has(knowledge):
				missing.append(knowledge)
	TestFixtures.check(res, "every mapped knowledge is in Knowledges and Tools.tsv", missing.is_empty(), str(missing))
	var unmapped: Array[String] = []
	for type_name: String in DataManager.creature_types:
		if type_name != "Hominid" and MonsterKnowledge.for_type(type_name).is_empty():
			unmapped.append(type_name)
	TestFixtures.check(res, "every creature type but Hominid maps", unmapped.is_empty(), str(unmapped))
	var def: MonsterDef = MonsterRowParser.parse(_row({"Types": "Plant, Myth, Hominid"}))["def"]
	TestFixtures.check(res, "a def gathers its types' knowledges in type order", MonsterKnowledge.for_def(def)
		== ["Plant", "Botany", "Mythozoology"], str(MonsterKnowledge.for_def(def)))


static func _case_level_zero(res: Dictionary) -> void:
	var parsed: Dictionary = MonsterRowParser.parse(_row({"Level Min": "0", "Level Max": "4"}))
	var def: MonsterDef = parsed["def"]
	TestFixtures.check(res, "level min 0 parses", (parsed["errors"] as Array).is_empty() and def.level_min == 0,
		str(parsed["errors"]))
	TestFixtures.check(res, "a level min 0 row covers and keeps level 0", def.covers_level(0) and def.clamp_level(0) == 0,
		"%d" % def.clamp_level(0))
	var one: MonsterDef = MonsterRowParser.parse(_row({"Level Min": "1"}))["def"]
	TestFixtures.check(res, "a level min 1 row lifts level 0 to 1", one.clamp_level(0) == 1 and not one.covers_level(0),
		"%d" % one.clamp_level(0))


static func _case_new_columns(res: Dictionary) -> void:
	var state_name: String = ConstStates.ALL[0] if not ConstStates.ALL.is_empty() else "Prone"
	var full_type: String = ""
	for weapon: Variant in DataManager.weapons.values():
		if (weapon as WeaponData).weapon_type.contains("("):
			full_type = (weapon as WeaponData).weapon_type
			break
	var bare_type: String = full_type.left(full_type.find("(")).strip_edges()
	var parsed: Dictionary = MonsterRowParser.parse(_row({"Form": "alt:Cave Ogre|start:40", "Level Dice": "+1",
		"Elemental": "Fire | dmg:2d6:Frost", "Esoteric": "Holy", "States": state_name.to_lower(), "pool": bare_type,
		"Art": "cave_troll", "Habitat": "Cave, Mountain", "Pack Min": "2", "Pack Max": "4"}))
	var def: MonsterDef = parsed["def"]
	TestFixtures.check(res, "a row with every added column parses clean", (parsed["errors"] as Array).is_empty(),
		str(parsed["errors"]))
	TestFixtures.check(res, "form alt with a start percent", def.form_kind == "alt" and def.form_partner == "Cave Ogre"
		and def.form_start == 40 and not def.form_harmless, "%s %s %d" % [def.form_kind, def.form_partner, def.form_start])
	TestFixtures.check(res, "level dice +1 reads 1", def.level_dice_shift == 1, str(def.level_dice_shift))
	TestFixtures.check(res, "series keep bare names and full tokens", def.elemental_series == ["Fire", "dmg:2d6:Frost"]
		and def.esoteric_series == ["Holy"], "%s %s" % [def.elemental_series, def.esoteric_series])
	TestFixtures.check(res, "states keep the table spelling", def.spawn_states == [state_name], str(def.spawn_states))
	TestFixtures.check(res, "pool, art, habitat and pack read", def.weapon_pool == [bare_type] and def.art == "cave_troll"
		and def.habitat == ["Cave", "Mountain"] and def.pack_min == 2 and def.pack_max == 4,
		"%s %s %s %d %d" % [def.weapon_pool, def.art, def.habitat, def.pack_min, def.pack_max])
	TestFixtures.check(res, "a bare weapon type finds the rows of its full name", full_type != ""
		and MonsterRowParser.weapon_type_rows(bare_type) == MonsterRowParser.weapon_type_rows(full_type)
		and not MonsterRowParser.weapon_type_rows(bare_type).is_empty(), full_type)
	var harmless: MonsterDef = MonsterRowParser.parse(_row({"Form": "of:Cave Ogre|harmless"}))["def"]
	TestFixtures.check(res, "form of with harmless", harmless.form_kind == "of" and harmless.form_harmless
		and harmless.form_start == -1, harmless.form_kind)
	var blank: MonsterDef = MonsterRowParser.parse(_row())["def"]
	TestFixtures.check(res, "blank added cells read as no form, no shift, no lists and a pack of 1", blank.form_kind == ""
		and blank.level_dice_shift == 0 and blank.elemental_series.is_empty() and blank.spawn_states.is_empty()
		and blank.weapon_pool.is_empty() and blank.habitat.is_empty() and blank.pack_min == 1 and blank.pack_max == 1)
	var min_only: MonsterDef = MonsterRowParser.parse(_row({"Pack Min": "3"}))["def"]
	TestFixtures.check(res, "a blank pack max reads pack min", min_only.pack_max == 3, str(min_only.pack_max))
	var twice: Array = MonsterRowParser.parse(_row({"States": "%s, %s" % [state_name, state_name.to_upper()]}))["errors"]
	TestFixtures.check(res, "a state listed twice errs", twice.size() == 1 and String(twice[0]).begins_with("States:"),
		str(twice))
	var header: Array[String] = _header()
	header.erase("Level Dice")
	var ok: bool = MonsterSheet.load_rows(header, [_row()] as Array[Dictionary], "no dice", false)
	TestFixtures.check(res, "a sheet with no Level Dice column fails the load", not ok
		and MonsterSheet.errors() == ["no dice has no Level Dice column"], str(MonsterSheet.errors()))
	MonsterSheet.reset()
