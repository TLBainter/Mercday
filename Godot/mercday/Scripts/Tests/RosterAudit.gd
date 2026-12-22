class_name RosterAudit

#Roster rules over the creature sheet. Each check returns its problem lines, so the audit flag and the roster suite
#share one rule set. Run: godot --headless --path . -- --roster-audit[=sheet=<path>,top=<n>,hard=<n>,soft=<n>,
#bans=<path>,out=<dir>]. Prints FAIL and WARN lines (PRINT_CAP at most) and a summary; audit.txt holds them all.

const FLAG: String = "--roster-audit"
const QUOTA_TOP: int = 104
const HARD: int = 3
const SOFT: int = 5
const BANS_PATH: String = "res://Scripts/Tests/Fixtures/CreatureNameBans.txt"
const DEFAULT_OUT: String = "user://roster_audit"
const PRINT_CAP: int = 40
const PLACEHOLDER_PREFIX: String = "PH_"
const SET_WORD: String = "monster"
const ATTACK_KINDS: Array[String] = ["attack", "multi"]
const NATURAL_ROLL: String = "natural"
#Level bands every creature type needs a row in; -1 leaves the top open.
const BANDS: Array[Array] = [[0, 19], [20, 40], [41, -1]]
const KNOWN_TYPES: Array[String] = ["Assembly", "Beast", "Daemon", "Elemental", "Ethereal", "Fey", "Hominid",
	"Immortal", "Mire", "Myth", "Plant", "Undead"]
const MIN_TYPE_ROWS: int = 2
const ELEMENTAL_ROWS: int = 3
const ELEMENTAL_KINDS: Array[String] = ["Spirit", "Force", "Djinn"]
const GRIFFIN_WORD: String = "Griffin"
const GRIFFINS: int = 3
const GRIFFIN_TYPE: String = "Myth"
#Dragon family word and its breath damage type with the states that type causes.
const DRAGON_FAMILIES: Dictionary = {
	"Bog": ["Acid"], "Storm": ["Electric", "Shocked"], "Ember": ["Fire", "Burning", "Heat Exhaustion"],
	"Frost": ["Frost", "Frostbite"], "Venom": ["Toxic", "Poisoned"], "Dawn": ["Holy"], "Blight": ["Rot"],
	"Echo": ["Sonic", "Deafened"], "Mind": ["Will", "Charmed", "Madness"]}
const ESOTERIC_FAMILIES: Array[String] = ["Dawn", "Blight", "Echo", "Mind"]
#Tier name pattern (family word replaces %s) in rising level order, with the states each tier holds in Immunities
#or Protections.
const DRAGON_TIERS: Array[Array] = [["%s Wyrmling", []], ["%s Wyrm", ["Terrified"]],
	["%s Dragon", ["Terrified", "Charmed", "Deposed"]], ["Ancient %s Dragon", ["Terrified", "Charmed", "Deposed",
	"Surprised"]]]
const ELEMENT_NAMES: Array[String] = ["Acid", "Electric", "Fire", "Frost", "Toxic", "Holy", "Rot", "Sonic", "Will"]
const BEAST_BAND: Array[int] = [0, 9]
const DIRE_BAND: Array[int] = [7, 19]
#Beast rows held to DIRE_BAND; every other first-type Beast row is held to BEAST_BAND.
const DIRE_BEASTS: Array[String] = [
	"Dire Rat", "Dire Wasp", "Dire Bat", "Dire Wolf", "Dire Panther", "Razorback", "Dire Beetle", "Dire Lizard",
	"Dire Spider", "Dire Elk", "Dire Hyena", "Cave Bear", "Aurochs", "Dire Mantis", "Dire Eagle", "Sabertooth",
	"Dire Serpent", "Dire Scorpion", "Dire Lion", "Dire Bear", "Dire Ape", "Dire Crocodile", "Dire Tortoise",
	"Mammoth"]
#Beast rows allowed an open top level.
const OPEN_TOP_BEASTS: Array[String] = ["Mammoth"]
const PLANT_SUSCEPTIBLE: String = "Fire"
const RULES: Array[String] = ["raw", "load", "names", "bans", "types", "levels", "quota", "actions", "families",
	"cells", "spawn"]


#{"rows", "defs", "errors"}: header-keyed rows parsed one by one without touching the loaded sheet.
static func parse(rows: Array[Dictionary]) -> Dictionary:
	var defs: Array[MonsterDef] = []
	var errors: Array[String] = []
	for raw: Dictionary in rows:
		var parsed: Dictionary = MonsterRowParser.parse(raw)
		var def: MonsterDef = parsed["def"]
		for err: String in parsed["errors"]:
			errors.append("row %d %s: %s" % [int(raw.get("_row", 0)), def.kind, err])
		if (parsed["errors"] as Array).is_empty():
			defs.append(def)
	return {"rows": rows, "defs": defs, "errors": errors}


static func load_roster(path: String) -> Dictionary:
	return parse(TsvReader.load_header_rows(path))


#Rule raw: header equals COLUMNS, every line has the header's cell count, bytes 9, 13, 10 and 32-126 only, CRLF line
#ends and no final newline.
static func check_raw(bytes: PackedByteArray, columns: Array[String] = MonsterSheet.COLUMNS) -> Array[String]:
	var out: Array[String] = []
	if bytes.is_empty():
		return ["file is empty"]
	var bad: int = 0
	for i: int in range(bytes.size()):
		var b: int = bytes[i]
		if not (b == 9 or b == 10 or b == 13 or (b >= 32 and b <= 126)):
			if bad == 0:
				out.append("byte %d at offset %d is outside ASCII text" % [b, i])
			bad += 1
		if b == 10 and (i == 0 or bytes[i - 1] != 13):
			out.append("line end at offset %d is not CRLF" % i)
			break
	if bytes[bytes.size() - 1] == 10:
		out.append("file ends with a newline")
	var lines: PackedStringArray = bytes.get_string_from_ascii().replace("\r\n", "\n").split("\n")
	var header: PackedStringArray = lines[0].split("\t")
	if Array(header) != Array(columns):
		out.append("header is not the %d sheet columns in order" % columns.size())
	for i: int in range(1, lines.size()):
		if lines[i] == "":
			continue
		var cells: int = lines[i].split("\t").size()
		if cells != header.size():
			out.append("line %d has %d cells, header %d" % [i + 1, cells, header.size()])
	return out


static func check_names(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for raw: Dictionary in roster["rows"]:
		var name: String = String(raw.get("Name", "")).strip_edges()
		var key: String = name.to_lower()
		if seen.has(key):
			out.append("duplicate name '%s'" % name)
		seen[key] = true
		if name.begins_with(PLACEHOLDER_PREFIX):
			out.append("placeholder name '%s'" % name)
	return out


#Ban lines: one name per line, # starts a comment; blank lines skip.
static func read_bans(path: String) -> Array[String]:
	var out: Array[String] = []
	if not FileAccess.file_exists(path):
		return out
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var text: String = line.get_slice("#", 0).strip_edges()
		if text != "":
			out.append(text)
	return out


#Whole word, any case, against Name and Description.
static func check_bans(roster: Dictionary, bans: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for raw: Dictionary in roster["rows"]:
		var text: String = "%s %s" % [String(raw.get("Name", "")), String(raw.get("Description", ""))]
		for ban: String in bans:
			var re := RegEx.new()
			re.compile("(?i)\\b%s\\b" % ban)
			if re.search(text) != null:
				out.append("'%s' names banned '%s'" % [String(raw.get("Name", "")), ban])
	return out


static func check_types(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var counts: Dictionary = {}
	for def: MonsterDef in roster["defs"]:
		for type_name: String in def.creature_types:
			if not _has_word(KNOWN_TYPES, type_name):
				out.append("%s: unknown type '%s'" % [def.kind, type_name])
			counts[type_name.to_lower()] = int(counts.get(type_name.to_lower(), 0)) + 1
		if def.has_type("Hominid") and def.creature_types.size() < 2:
			out.append("%s: Hominid with no second type" % def.kind)
	for type_name: String in KNOWN_TYPES:
		var need: int = ELEMENTAL_ROWS if type_name == "Elemental" else MIN_TYPE_ROWS
		if int(counts.get(type_name.to_lower(), 0)) < need:
			out.append("type %s has %d rows, needs %d" % [type_name, int(counts.get(type_name.to_lower(), 0)), need])
	for kind_word: String in ELEMENTAL_KINDS:
		if not (roster["defs"] as Array).any(func(d: MonsterDef) -> bool:
				return d.has_type("Elemental") and _has_word(Array(d.kind.split(" ")), kind_word)):
			out.append("no Elemental %s row" % kind_word)
	return out


static func check_levels(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for def: MonsterDef in roster["defs"]:
		if def.level_min >= 0 and def.level_max >= 0 and def.level_min > def.level_max:
			out.append("%s: Level Min %d above Level Max %d" % [def.kind, def.level_min, def.level_max])
	for type_name: String in KNOWN_TYPES:
		for band: Array in BANDS:
			var hit: bool = (roster["defs"] as Array).any(func(d: MonsterDef) -> bool:
				return d.has_type(type_name) and _overlaps(d, int(band[0]), int(band[1])))
			if not hit:
				out.append("type %s has no row in %s" % [type_name, band_text(band)])
	return out


#{"fail", "warn"}: levels 0..top whose covering count is under hard (fail) or under soft (warn).
static func check_quota(roster: Dictionary, top: int = QUOTA_TOP, hard: int = HARD, soft: int = SOFT) -> Dictionary:
	var fail: Array[String] = []
	var warn: Array[String] = []
	for level: int in range(0, top + 1):
		var n: int = covering(roster["defs"], level).size()
		if n < hard:
			fail.append("level %d has %d rows, needs %d" % [level, n, hard])
		elif n < soft:
			warn.append("level %d has %d rows, wants %d" % [level, n, soft])
	return {"fail": fail, "warn": warn}


#Actions cell starts with the set word, every key is a row or set id, one own attack row or more, and every own MP
#or EP row is payable once from the pool at Level Min.
static func check_actions(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for raw: Dictionary in roster["rows"]:
		var name: String = String(raw.get("Name", ""))
		var keys: Array[String] = MonsterRowParser.split_list(String(raw.get("Actions", "")))
		if keys.is_empty() or keys[0].to_lower() != SET_WORD:
			out.append("%s: Actions does not start with %s" % [name, SET_WORD])
		var attacks: int = 0
		for key: String in keys:
			var row: Dictionary = ActionSheet.row(key)
			if row.is_empty() and not ActionSheet.has_set(key):
				out.append("%s: '%s' is no action row or set id" % [name, key])
			elif not row.is_empty() and key.to_lower() != SET_WORD and _is_attack(row):
				attacks += 1
		if attacks == 0:
			out.append("%s: no own attack row" % name)
	for def: MonsterDef in roster["defs"]:
		out.append_array(_pool_problems(def))
	return out


static func _is_attack(row: Dictionary) -> bool:
	return ATTACK_KINDS.has(String(row["kind"]["value"])) or String(row["roll"]["mode"]) == NATURAL_ROLL


static func _pool_problems(def: MonsterDef) -> Array[String]:
	var out: Array[String] = []
	var monster: Monster = null
	for key: String in def.action_keys:
		var cost: Dictionary = ActionSheet.row(key).get("cost", {})
		var mp: int = int(cost.get("mp_cost", 0))
		var ep: int = int(cost.get("ep_cost", 0))
		if mp <= 0 and ep <= 0:
			continue
		if monster == null:
			monster = MonsterGenerator.generate(def, low_level(def))
		if int(monster.stats.get("maximum_magic_points", 0)) < mp:
			out.append("%s: %s costs %d MP, pool %d" % [def.kind, key, mp,
				int(monster.stats.get("maximum_magic_points", 0))])
		if int(monster.stats.get("maximum_endurance_points", 0)) < ep:
			out.append("%s: %s costs %d EP, pool %d" % [def.kind, key, ep,
				int(monster.stats.get("maximum_endurance_points", 0))])
	return out


#Griffins, the dragon families, beast bands, plant susceptibility and the rooted plant.
static func check_families(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var defs: Array = roster["defs"]
	var griffins: Array = defs.filter(func(d: MonsterDef) -> bool: return d.kind.contains(GRIFFIN_WORD))
	if griffins.size() != GRIFFINS:
		out.append("%d griffins, needs %d" % [griffins.size(), GRIFFINS])
	for def: MonsterDef in griffins:
		if not def.has_type(GRIFFIN_TYPE):
			out.append("%s: griffin not of type %s" % [def.kind, GRIFFIN_TYPE])
	for family: String in DRAGON_FAMILIES:
		out.append_array(_family_problems(defs, family))
	for def: MonsterDef in defs:
		if def.creature_types.is_empty() or def.creature_types[0] != "Beast":
			continue
		var band: Array[int] = DIRE_BAND if _has_word(DIRE_BEASTS, def.kind) else BEAST_BAND
		if def.level_min < band[0] or def.level_max > band[1] or (def.level_max < 0 and not _has_word(OPEN_TOP_BEASTS, def.kind)):
			out.append("%s: band %s outside %d-%d" % [def.kind, level_text(def), band[0], band[1]])
	var plants: Array = defs.filter(func(d: MonsterDef) -> bool: return d.has_type("Plant"))
	for def: MonsterDef in plants:
		if not _has_word(def.susceptibilities, PLANT_SUSCEPTIBLE):
			out.append("%s: plant without %s under Susceptibilities" % [def.kind, PLANT_SUSCEPTIBLE])
	if not plants.any(func(d: MonsterDef) -> bool: return _has_word(d.spawn_states, ConstStates.ROOTED)):
		out.append("no rooted plant")
	return out


static func _family_problems(defs: Array, family: String) -> Array[String]:
	var out: Array[String] = []
	var own: Array = DRAGON_FAMILIES[family]
	var last_min: int = -1
	for tier: Array in DRAGON_TIERS:
		var name: String = String(tier[0]) % family
		var found: Array = defs.filter(func(d: MonsterDef) -> bool: return d.kind.to_lower() == name.to_lower())
		if found.size() != 1:
			out.append("dragon %s missing" % name)
			continue
		var def: MonsterDef = found[0]
		if def.level_min <= last_min:
			out.append("%s: level range does not rise over the tier below" % name)
		last_min = def.level_min
		for value: String in own:
			if not _has_word(def.immunities, value):
				out.append("%s: not immune to %s" % [name, value])
		for state: String in tier[1]:
			if not _has_word(def.immunities, state) and not _has_word(def.protections, state):
				out.append("%s: tier cell %s missing" % [name, state])
		for element: String in ELEMENT_NAMES:
			if _has_word(def.susceptibilities, element) or _has_word(def.protections, element):
				out.append("%s: element %s under Susceptibilities or Protections" % [name, element])
		var esoteric: bool = ESOTERIC_FAMILIES.has(family)
		if (not def.elemental_series.is_empty()) == esoteric or (not def.esoteric_series.is_empty()) != esoteric:
			out.append("%s: breath series in the wrong column" % name)
	return out


#No value in two of Immunities, Susceptibilities and Protections on one row.
static func check_cells(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for raw: Dictionary in roster["rows"]:
		var seen: Dictionary = {}
		for column: String in ["Immunities", "Susceptibilities", "Protections"]:
			for value: String in MonsterRowParser.split_list(String(raw.get(column, ""))):
				var key: String = value.to_lower()
				if seen.has(key) and seen[key] != column:
					out.append("%s: %s in %s and %s" % [String(raw.get("Name", "")), value, seen[key], column])
				seen[key] = column
	return out


#Every creature spawns at its low and high level through MonsterGenerator.
static func check_spawn(roster: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for def: MonsterDef in roster["defs"]:
		for level: int in [low_level(def), high_level(def)]:
			var monster: Monster = MonsterGenerator.generate(def, level)
			if monster == null or int(monster.stats.get("level", -1)) != level:
				out.append("%s: no spawn at level %d" % [def.kind, level])
	return out


#Defs whose band holds level.
static func covering(defs: Array, level: int) -> Array[MonsterDef]:
	var out: Array[MonsterDef] = []
	for def: MonsterDef in defs:
		if low_level(def) <= level and (def.level_max < 0 or level <= def.level_max):
			out.append(def)
	return out


#Level Min, or 1 when blank.
static func low_level(def: MonsterDef) -> int:
	return def.level_min if def.level_min >= 0 else 1


#Level Max, or the low level when the top is open.
static func high_level(def: MonsterDef) -> int:
	return def.level_max if def.level_max >= 0 else low_level(def)


static func level_text(def: MonsterDef) -> String:
	return "%d-%s" % [low_level(def), str(def.level_max) if def.level_max >= 0 else ""]


static func band_text(band: Array) -> String:
	return "%d-%s" % [int(band[0]), str(band[1]) if int(band[1]) >= 0 else ""]


static func _overlaps(def: MonsterDef, low: int, high: int) -> bool:
	return (def.level_max < 0 or def.level_max >= low) and (high < 0 or low_level(def) <= high)


#Resistance entries carry a "damage:" or "state:" prefix; the name after the last colon is compared.
static func _has_word(list: Array, word: String) -> bool:
	for entry: Variant in list:
		if String(entry).get_slice(":", String(entry).count(":")).strip_edges().to_lower() == word.strip_edges().to_lower():
			return true
	return false


#{"fail", "warn"} lines prefixed by rule name over the sheet file.
static func audit(path: String, top: int = QUOTA_TOP, hard: int = HARD, soft: int = SOFT,
		bans: Array[String] = []) -> Dictionary:
	var roster: Dictionary = load_roster(path)
	var fail: Array[String] = []
	var warn: Array[String] = []
	_tag(fail, "raw", check_raw(FileAccess.get_file_as_bytes(path)))
	_tag(fail, "load", roster["errors"])
	_tag(fail, "names", check_names(roster))
	_tag(fail, "bans", check_bans(roster, bans))
	_tag(fail, "types", check_types(roster))
	_tag(fail, "levels", check_levels(roster))
	var quota: Dictionary = check_quota(roster, top, hard, soft)
	_tag(fail, "quota", quota["fail"])
	_tag(warn, "quota", quota["warn"])
	_tag(fail, "actions", check_actions(roster))
	_tag(fail, "families", check_families(roster))
	_tag(fail, "cells", check_cells(roster))
	_tag(fail, "spawn", check_spawn(roster))
	return {"fail": fail, "warn": warn}


static func _tag(into: Array[String], rule: String, lines: Array) -> void:
	for line: Variant in lines:
		into.append("%s | %s" % [rule, String(line)])


#{"sheet", "top", "hard", "soft", "bans", "out", "errors"} from "key=value,..."; shared with RosterCoverage.
static func parse_spec(spec: String) -> Dictionary:
	var out: Dictionary = {"sheet": MonsterSheet.PATH, "top": QUOTA_TOP, "hard": HARD, "soft": SOFT,
		"bans": BANS_PATH, "out": DEFAULT_OUT, "errors": [] as Array[String]}
	for raw: String in spec.split(",", false):
		var key: String = raw.get_slice("=", 0).strip_edges().to_lower()
		var value: String = raw.substr(raw.find("=") + 1).strip_edges() if raw.contains("=") else ""
		match key:
			"sheet", "bans", "out":
				out[key] = value
			"top", "hard", "soft":
				if value.is_valid_int():
					out[key] = value.to_int()
				else:
					(out["errors"] as Array).append("%s '%s' is not a whole number" % [key, value])
			_:
				(out["errors"] as Array).append("unknown key '%s'" % key)
	return out


static func run(spec_text: String) -> bool:
	var spec: Dictionary = parse_spec(spec_text)
	if not (spec["errors"] as Array).is_empty():
		print("ROSTER AUDIT: bad spec: %s" % "; ".join(PackedStringArray(spec["errors"])))
		return false
	var result: Dictionary = audit(String(spec["sheet"]), int(spec["top"]), int(spec["hard"]), int(spec["soft"]),
		read_bans(String(spec["bans"])))
	var lines: Array[String] = []
	for line: String in result["fail"]:
		lines.append("ROSTER AUDIT: FAIL %s" % line)
	for line: String in result["warn"]:
		lines.append("ROSTER AUDIT: WARN %s" % line)
	var dir: String = ProjectSettings.globalize_path(String(spec["out"]))
	DirAccess.make_dir_recursive_absolute(dir)
	var path: String = dir.path_join("audit.txt")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	for i: int in range(mini(PRINT_CAP, lines.size())):
		print(lines[i])
	print("ROSTER AUDIT: %d rules, %d failed, %d warnings, file=%s" % [RULES.size(), (result["fail"] as Array).size(),
		(result["warn"] as Array).size(), path])
	return (result["fail"] as Array).is_empty()
