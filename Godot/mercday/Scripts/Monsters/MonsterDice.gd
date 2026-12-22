class_name MonsterDice

#Reads TSVs/Monster Dice.tsv: each row names the bonus dice and flat damage a creature's attacks add from its Level
#up to the next row. Each level die rolls against the attack threshold like a weapon die. A creature's sheet shift
#adds or takes whole dice of the tier's die size; below the first row a shift die takes the first row's size.

const PATH: String = "res://TSVs/Monster Dice.tsv"
const COLUMNS: Array[String] = ["Level", "Dice", "Flat"]
const MAX_COUNT: int = 40
const MIN_SIDES: int = 2
const MAX_SIDES: int = 100

#False turns the level dice off for every creature.
static var enabled: bool = true
#{"level", "dice": Array[int] of die sides, "flat"} in rising Level order.
static var _tiers: Array[Dictionary] = []
static var _errors: Array[String] = []
static var _loaded: bool = false


static func reset() -> void:
	_tiers.clear()
	_errors.clear()
	_loaded = false


static func load_sheet(path: String = PATH, report: bool = true) -> bool:
	var table: Array[PackedStringArray] = TsvReader.load_tsv(path)
	var rows: Array[Dictionary] = TsvReader.header_rows(table, path.get_file(), _has_content)
	return load_rows(TsvReader.header(table), rows, path.get_file(), report)


static func _has_content(row: Dictionary) -> bool:
	for value: Variant in row.values():
		if String(value).strip_edges() != "":
			return true
	return false


#Parses header-keyed rows; a row with an error is left out. True when nothing erred.
static func load_rows(header: Array[String], rows: Array[Dictionary], source: String = "Monster Dice.tsv",
		report: bool = true) -> bool:
	reset()
	_loaded = true
	if header.is_empty():
		_add("%s has no header" % source, report)
		return false
	for column: String in TsvReader.missing_columns(header, COLUMNS):
		_add("%s has no %s column" % [source, column], report)
	if not _errors.is_empty():
		return false
	var row_number: int = 1
	for raw: Dictionary in rows:
		row_number += 1
		var where: String = "%s row %d" % [source, int(raw.get("_row", row_number))]
		var floor_level: int = int(_tiers[-1]["level"]) if not _tiers.is_empty() else 0
		var parsed: Dictionary = _parse_row(raw, floor_level)
		for err: String in parsed["errors"] as Array[String]:
			_add("%s %s" % [where, err], report)
		if (parsed["errors"] as Array[String]).is_empty():
			_tiers.append(parsed["tier"])
	return _errors.is_empty()


static func _parse_row(raw: Dictionary, floor_level: int) -> Dictionary:
	var errors: Array[String] = []
	var level_cell: String = String(raw.get("Level", "")).strip_edges()
	var dice_cell: String = String(raw.get("Dice", "")).strip_edges()
	var flat_cell: String = String(raw.get("Flat", "")).strip_edges()
	var level: int = level_cell.to_int() if level_cell.is_valid_int() else 0
	if not level_cell.is_valid_int() or level < 1 or level > ContractDataValidator.LEVEL_CAP:
		errors.append("Level: '%s' is not a whole number from 1 to %d" % [level_cell, ContractDataValidator.LEVEL_CAP])
	elif level <= floor_level:
		errors.append("Level: %d is not above the previous row's %d" % [level, floor_level])
	var dice: Array[int] = []
	var group_re := RegEx.create_from_string("^(\\d+)d(\\d+)$")
	for part: String in dice_cell.split(",", false):
		var group: String = part.strip_edges()
		var m: RegExMatch = group_re.search(group)
		if m == null:
			errors.append("Dice: '%s' is not a count and sides such as 2d20" % group)
			continue
		var count: int = m.get_string(1).to_int()
		var sides: int = m.get_string(2).to_int()
		if count < 1 or count > MAX_COUNT or sides < MIN_SIDES or sides > MAX_SIDES:
			errors.append("Dice: '%s' needs 1 to %d dice of %d to %d sides" % [group, MAX_COUNT, MIN_SIDES, MAX_SIDES])
			continue
		for _i: int in range(count):
			dice.append(sides)
	var flat: int = 0
	if flat_cell != "":
		if not flat_cell.is_valid_int() or flat_cell.to_int() < 0:
			errors.append("Flat: '%s' is not a whole number of 0 or more" % flat_cell)
		else:
			flat = flat_cell.to_int()
	if dice_cell == "" and flat == 0 and errors.is_empty():
		errors.append("Dice: blank with Flat 0 adds nothing")
	return {"errors": errors, "tier": {"level": level, "dice": dice, "flat": flat}}


static func _add(text: String, report: bool) -> void:
	_errors.append(text)
	if report:
		push_warning("MonsterDice: " + text)


static func errors() -> Array[String]:
	return _errors.duplicate()


static func _ensure_loaded() -> void:
	if not _loaded:
		load_sheet()


#The row with the highest Level at or below level; {"level": 0, "dice": [], "flat": 0} below the first row.
static func tier_for(level: int) -> Dictionary:
	_ensure_loaded()
	var dice: Array[int] = []
	var found: Dictionary = {"level": 0, "dice": dice, "flat": 0}
	for tier: Dictionary in _tiers:
		if int(tier["level"]) > level:
			break
		found = tier
	return {"level": int(found["level"]), "dice": (found["dice"] as Array[int]).duplicate(), "flat": int(found["flat"])}


#Sides of the dice a shift adds: the tier's last die, else the first die of the sheet.
static func _shift_sides(tier: Dictionary) -> int:
	var dice: Array[int] = tier["dice"]
	if not dice.is_empty():
		return dice[-1]
	for row: Dictionary in _tiers:
		if not (row["dice"] as Array[int]).is_empty():
			return (row["dice"] as Array[int])[0]
	return 0


#Die sides rolled at level with the creature's shift; the count never falls below 0.
static func dice_for(level: int, shift: int = 0) -> Array[int]:
	var tier: Dictionary = tier_for(level)
	var dice: Array[int] = tier["dice"]
	if shift < 0:
		dice.resize(maxi(0, dice.size() + shift))
	elif shift > 0:
		var sides: int = _shift_sides(tier)
		for _i: int in range(shift if sides > 0 else 0):
			dice.append(sides)
	return dice


static func count_for(level: int, shift: int = 0) -> int:
	return dice_for(level, shift).size()


static func flat_for(level: int) -> int:
	return int(tier_for(level)["flat"])


static func applies(attacker: Battler) -> bool:
	return enabled and attacker is Monster


#The level dice an attacker's attack rolls; empty for any battler that is not a creature.
static func battler_dice(attacker: Battler) -> Array[int]:
	if not applies(attacker):
		return [] as Array[int]
	return dice_for(int(attacker.stats.get("level", 0)), (attacker as Monster).level_dice_shift)


static func battler_flat(attacker: Battler) -> int:
	return flat_for(int(attacker.stats.get("level", 0))) if applies(attacker) else 0


#Successes the dice roll against threshold.
static func hits(dice: Array, threshold: float) -> int:
	var out: int = 0
	for sides: int in dice:
		if AttackSystem.die_hits(sides, threshold):
			out += 1
	return out


#Chance one die of sides scores at threshold.
static func hit_chance(sides: int, threshold: float) -> float:
	return floorf(threshold / 100.0 * float(sides)) / float(sides) if sides > 0 else 0.0


#Mean bonus damage of a hit at level and threshold with the creature's shift.
static func expected(level: int, threshold: float, shift: int = 0) -> float:
	var out: float = float(flat_for(level))
	for sides: int in dice_for(level, shift):
		out += hit_chance(sides, threshold)
	return out


#"none", "8d20", "2d20 + 1d12" or "2d4 + 7".
static func dice_text(dice: Array, flat: int) -> String:
	var parts: Array[String] = []
	var i: int = 0
	while i < dice.size():
		var sides: int = dice[i]
		var count: int = 0
		while i < dice.size() and int(dice[i]) == sides:
			count += 1
			i += 1
		parts.append("%dd%d" % [count, sides])
	if flat > 0:
		parts.append(str(flat))
	return " + ".join(parts) if not parts.is_empty() else "none"


static func text_for(level: int, shift: int = 0) -> String:
	return dice_text(dice_for(level, shift), flat_for(level))


#One line per stretch of levels from level_min to level_max that adds anything, such as "5-10: 2d20".
static func band_lines(level_min: int, level_max: int, shift: int = 0) -> Array[String]:
	_ensure_loaded()
	var starts: Array[int] = [level_min]
	for tier: Dictionary in _tiers:
		var start: int = int(tier["level"])
		if start > level_min and start <= level_max:
			starts.append(start)
	var out: Array[String] = []
	for i: int in range(starts.size()):
		var lo: int = starts[i]
		var hi: int = starts[i + 1] - 1 if i + 1 < starts.size() else level_max
		var text: String = text_for(lo, shift)
		if text == "none":
			continue
		out.append("%s: %s" % [str(lo) if lo == hi else "%d-%d" % [lo, hi], text])
	return out
