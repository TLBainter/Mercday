class_name MonsterRowParser

#Reads one header-keyed Monsters.tsv row into a MonsterDef and lists every cell the validator refuses.
#Name tables (creature types, damage types, states, traits, Actions.tsv) are checked only while they hold names.

const WEIGHT_COLUMNS: Array[String] = ["CGN", "DEX", "VGR", "WIL"]
const MOVEMENT_COLUMNS: Array[String] = ["Walk", "Swim", "Fly", "Climb", "Burrow"]
const RESIST_COLUMNS: Dictionary = {"Immunities": "immunities", "Susceptibilities": "susceptibilities",
	"Protections": "protections"}
#Kind prefixes a resistance entry may carry: damage type or category, state.
const RESIST_KINDS: Array[String] = ["damage", "state"]
const WEIGHT_MAX: int = 4
const WEIGHT_TOTAL_MAX: int = 5
const SIZE_MIN: int = 0
const SIZE_MAX: int = 30
const BONUS_VERB: String = "stat"
const LEVEL_MIN: int = 0
const DICE_SHIFT_MIN: int = -2
const DICE_SHIFT_MAX: int = 2
const PACK_MIN: int = 1
const FORM_KINDS: Array[String] = ["alt", "of"]
const FORM_START: String = "start"
const FORM_HARMLESS: String = "harmless"
const SERIES_SEP: String = "|"
#Damage type categories each breath column takes as a series type.
const SERIES_CATEGORIES: Dictionary = {
	"Elemental": [ConstDamageTypes.STANDARD, ConstDamageTypes.ELEMENTAL],
	"Esoteric": [ConstDamageTypes.STANDARD, ConstDamageTypes.ELEMENTAL, ConstDamageTypes.ESOTERIC],
}
const SERIES_FIELDS: Dictionary = {"Elemental": "elemental_series", "Esoteric": "esoteric_series"}
const NO_SERIES_TYPE: String = "Fall"


#{"def": MonsterDef, "errors": Array[String]}; each message reads "<Column>: <reason>".
static func parse(raw: Dictionary) -> Dictionary:
	var def := MonsterDef.new()
	var errors: Array[String] = []
	var row_name: String = column_cell(raw, "Name")
	def.kind = row_name
	def.display_name = row_name
	if row_name == "":
		errors.append("Name: blank name")
	def.description = column_cell(raw, "Description")
	_parse_types(column_cell(raw, "Types"), def, errors)
	_parse_levels(raw, def, errors)
	_parse_weights(raw, def, errors)
	_parse_size(column_cell(raw, "Size"), def, errors)
	_parse_movement(raw, def, errors)
	_parse_resists(raw, def, errors)
	_parse_bonuses(column_cell(raw, "Bonuses"), def, errors)
	_parse_actions(column_cell(raw, "Actions"), def, errors)
	_parse_traits(column_cell(raw, "Traits"), def, errors)
	_parse_sleep(column_cell(raw, "Sleep"), def, errors)
	_parse_circumstances(column_cell(raw, "Circumstances"), def, errors)
	_parse_form(column_cell(raw, "Form"), def, errors)
	_parse_dice_shift(column_cell(raw, "Level Dice"), def, errors)
	for column: String in SERIES_FIELDS:
		def.set(String(SERIES_FIELDS[column]), _series(column_cell(raw, column), column, errors))
	_parse_states(column_cell(raw, "States"), def, errors)
	_parse_pool(column_cell(raw, "pool"), def, errors)
	def.art = column_cell(raw, "Art")
	def.habitat = split_list(column_cell(raw, "Habitat"))
	_parse_pack(raw, def, errors)
	return {"def": def, "errors": errors}


#The column's cell with its edges trimmed; "" when the row has no such column.
static func column_cell(raw: Dictionary, column: String) -> String:
	return String(raw.get(column, "")).strip_edges()


#The trimmed, non-blank entries of a cell split on sep, each kept once in first-seen order.
static func split_list(text: String, sep: String = ",") -> Array[String]:
	var out: Array[String] = []
	for part: String in text.split(sep):
		var entry: String = part.strip_edges()
		if entry != "" and not out.has(entry):
			out.append(entry)
	return out


static func _parse_types(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	var entries: Array[String] = split_list(cell)
	if entries.is_empty():
		errors.append("Types: needs at least one creature type")
	for entry: String in entries:
		var named: String = _creature_type(entry)
		if named == "" and not DataManager.creature_types.is_empty():
			errors.append("Types: unknown creature type '%s'" % entry)
			continue
		var resolved: String = named if named != "" else entry
		if def.has_type(resolved):
			errors.append("Types: '%s' is listed twice" % resolved)
			continue
		def.creature_types.append(resolved)


static func _creature_type(entry: String) -> String:
	for type_name: String in DataManager.creature_types:
		if type_name.to_lower() == entry.to_lower():
			return type_name
	return ""


#A blank level cell leaves that clamp off.
static func _parse_levels(raw: Dictionary, def: MonsterDef, errors: Array[String]) -> void:
	def.level_min = _level(column_cell(raw, "Level Min"), "Level Min", errors)
	def.level_max = _level(column_cell(raw, "Level Max"), "Level Max", errors)
	if def.level_min >= 0 and def.level_max >= 0 and def.level_min > def.level_max:
		errors.append("Level Min: %d is above Level Max %d" % [def.level_min, def.level_max])


static func _level(cell: String, column: String, errors: Array[String]) -> int:
	if cell == "":
		return -1
	if not cell.is_valid_int() or int(cell) < LEVEL_MIN or int(cell) > ContractDataValidator.LEVEL_CAP:
		errors.append("%s: '%s' is not a whole number from %d to %d" % [column, cell, LEVEL_MIN,
			ContractDataValidator.LEVEL_CAP])
		return -1
	return int(cell)


#A blank weight cell is 0.
static func _parse_weights(raw: Dictionary, def: MonsterDef, errors: Array[String]) -> void:
	var total: int = 0
	for i: int in range(WEIGHT_COLUMNS.size()):
		var column: String = WEIGHT_COLUMNS[i]
		var cell: String = column_cell(raw, column)
		var weight: int = 0
		if cell != "":
			if not cell.is_valid_int() or int(cell) < 0 or int(cell) > WEIGHT_MAX:
				errors.append("%s: '%s' is not a whole number from 0 to %d" % [column, cell, WEIGHT_MAX])
				continue
			weight = int(cell)
		def.stat_weights[MonsterDef.WEIGHT_KEYS[i]] = weight
		total += weight
	if total > WEIGHT_TOTAL_MAX:
		errors.append("%s: weights total %d, above %d" % ["/".join(WEIGHT_COLUMNS), total, WEIGHT_TOTAL_MAX])


static func _parse_size(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	if not cell.is_valid_int() or int(cell) < SIZE_MIN or int(cell) > SIZE_MAX:
		errors.append("Size: '%s' is not a whole number from %d to %d" % [cell, SIZE_MIN, SIZE_MAX])
		return
	def.size = int(cell)


#A blank movement cell is false; a row with no surface movement (Burrow alone counts as none) walks, so the kind
#comes up out of the ground to move and fight.
static func _parse_movement(raw: Dictionary, def: MonsterDef, errors: Array[String]) -> void:
	var usable: bool = false
	for i: int in range(MOVEMENT_COLUMNS.size()):
		var column: String = MOVEMENT_COLUMNS[i]
		var cell: String = column_cell(raw, column)
		var value: bool = false
		if cell != "":
			var parsed: Dictionary = ActionTokens.parse_bool(cell)
			if not bool(parsed["ok"]):
				errors.append("%s: '%s' is not TRUE or FALSE" % [column, cell])
				continue
			value = bool(parsed["value"])
		def.movement[MonsterDef.MOVEMENT_KEYS[i]] = value
		usable = usable or (value and MonsterDef.MOVEMENT_KEYS[i] != "burrow")
	if not usable:
		def.movement["walk"] = true


#Each entry is stored as "<kind>:<table name>"; a bare name that reads as two kinds must carry its kind prefix.
static func _parse_resists(raw: Dictionary, def: MonsterDef, errors: Array[String]) -> void:
	var owner: Dictionary = {}
	for column: String in RESIST_COLUMNS:
		var list: Array[String] = []
		for entry: String in split_list(column_cell(raw, column)):
			var meanings: Array[String] = resist_meanings(entry)
			if meanings.is_empty():
				errors.append("%s: '%s' is no damage type, damage category or state; write damage:<name> or state:<name>"
					% [column, entry])
				continue
			if meanings.size() > 1:
				errors.append("%s: '%s' reads as %s; write one of them" % [column, entry, " or ".join(meanings)])
				continue
			var named: String = meanings[0]
			var key: String = ActionTokens.norm(named)
			if owner.has(key):
				var where: String = "listed twice" if owner[key] == column else "also in %s" % owner[key]
				errors.append("%s: '%s' is %s" % [column, named, where])
				continue
			if column == "Immunities" and named.begins_with("state:") \
					and ConstStates.NEVER_IMMUNE.has(named.get_slice(":", 1)):
				errors.append("%s: immunity to %s is not allowed" % [column, named.get_slice(":", 1)])
				continue
			owner[key] = column
			list.append(named)
		def.set(String(RESIST_COLUMNS[column]), list)


#Every "<kind>:<table name>" an entry can mean, kinds in RESIST_KINDS order; a kind prefix keeps only that kind.
static func resist_meanings(entry: String) -> Array[String]:
	var kinds: Array[String] = RESIST_KINDS.duplicate()
	var bare: String = entry.strip_edges()
	var colon: int = bare.find(":")
	var out: Array[String] = []
	if colon >= 0:
		var kind: String = bare.left(colon).strip_edges().to_lower()
		if not RESIST_KINDS.has(kind):
			return out
		kinds.clear()
		kinds.append(kind)
		bare = bare.substr(colon + 1).strip_edges()
	for kind: String in kinds:
		var named: String = _resist_name(kind, bare)
		if named != "":
			out.append(kind + ":" + named)
	return out


#The damage categories, then every damage type, as a Damage resistance entry can name them.
static func damage_names() -> Array[String]:
	var out: Array[String] = [ConstDamageTypes.STANDARD, ConstDamageTypes.ELEMENTAL, ConstDamageTypes.ESOTERIC]
	for damage_name: String in ConstDamageTypes.DAMAGE_TYPES:
		out.append(damage_name)
	return out


#The table spelling of entry read as one resistance kind; "" when that kind has no such name.
static func _resist_name(kind: String, entry: String) -> String:
	if entry == "":
		return ""
	var wanted: String = ActionTokens.norm(entry)
	if kind == "damage":
		for damage_name: String in damage_names():
			if ActionTokens.norm(damage_name) == wanted:
				return damage_name
		return ""
	var state: String = ConstStates.state_from_token(entry)
	if state != "":
		return state
	for never: String in ConstStates.NEVER_IMMUNE:
		if ActionTokens.norm(never) == wanted:
			return never
	return ""


#"|"-separated stat:<key>:<signed whole number> tokens, as Traits.tsv writes them; each stat may appear once.
#Size is set only by the Size column.
static func _parse_bonuses(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	var seen: Dictionary = {}
	for part: String in cell.split("|"):
		var token: String = part.strip_edges()
		if token == "":
			continue
		var parts: PackedStringArray = token.split(":")
		var amount: String = parts[2].strip_edges() if parts.size() == 3 else ""
		if parts.size() != 3 or parts[0].strip_edges() != BONUS_VERB \
				or not amount.trim_prefix("+").is_valid_int():
			errors.append("Bonuses: '%s' is not stat:<key>:<whole number>" % token)
			continue
		var route: Dictionary = TraitDSL.route_stat_key(parts[1].strip_edges())
		if String(route["store"]) == "dead":
			errors.append("Bonuses: '%s' names no stat" % token)
			continue
		var key: String = String(route["key"])
		if key == "size":
			errors.append("Bonuses: '%s' sets size; use the Size column" % token)
			continue
		if seen.has(key):
			errors.append("Bonuses: '%s' repeats stat %s" % [token, key])
			continue
		seen[key] = true
		def.bonuses.append({"key": String(route["key"]), "store": String(route["store"]),
			"amount": TraitDSL.signed_int(amount)})


#Each entry is an Actions.tsv set id, a row key, or both. A rule row builds no action: an entry that is only a rule row
#is refused, and one that is also a set id keeps its set meaning.
static func _parse_actions(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	for entry: String in split_list(cell):
		var is_set: bool = ActionSheet.has_set(entry)
		var row: Dictionary = ActionSheet.row(entry)
		if not is_set and row.is_empty():
			errors.append("Actions: '%s' is no Actions.tsv set id or row" % entry)
			continue
		if is_set:
			def.set_ids.append(entry)
		if row.is_empty():
			continue
		if ActionSheet.UNBUILT_KINDS.has(String(row["kind"]["value"])):
			if not is_set:
				errors.append("Actions: '%s' is a rule row and builds no action" % entry)
			continue
		def.action_keys.append(String(row["action"]))


static func _parse_traits(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	for entry: String in split_list(cell):
		if not DataManager.traits.is_empty() and not DataManager.traits.has(entry):
			errors.append("Traits: unknown trait '%s'" % entry)
			continue
		def.trait_names.append(entry)


#A blank cell is none; any case of a SLEEP_VALUES word is read.
static func _parse_sleep(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	if cell == "":
		return
	if not MonsterDef.SLEEP_VALUES.has(cell.to_lower()):
		errors.append("Sleep: '%s' is not %s" % [cell, ", ".join(MonsterDef.SLEEP_VALUES.slice(0, -1)) + " or "
			+ MonsterDef.SLEEP_VALUES[-1]])
		return
	def.sleep = cell.to_lower()


#Each entry is a Circumstances.tsv display name in any case, kept in the table spelling.
static func _parse_circumstances(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	for entry: String in split_list(cell):
		var named: String = circumstance_name(entry)
		if named == "" and not ConstCircumstances.ALL.is_empty():
			errors.append("Circumstances: '%s' is not a circumstance" % entry)
			continue
		var resolved: String = named if named != "" else entry
		if def.circumstances.has(resolved):
			errors.append("Circumstances: '%s' is listed twice" % resolved)
			continue
		def.circumstances.append(resolved)


#The ConstCircumstances display name entry spells in any case, or "".
static func circumstance_name(entry: String) -> String:
	for display_name: String in ConstCircumstances.ALL:
		if display_name.to_lower() == entry.strip_edges().to_lower():
			return display_name
	return ""


#alt:<row name>, alt:<row name>|start:<percent>, of:<row name> or of:<row name>|harmless; blank is no form.
static func _parse_form(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	if cell == "":
		return
	var parts: PackedStringArray = cell.split("|")
	var head: String = parts[0].strip_edges()
	var kind: String = head.get_slice(":", 0).strip_edges().to_lower()
	var partner: String = head.substr(head.find(":") + 1).strip_edges() if head.contains(":") else ""
	if not FORM_KINDS.has(kind) or partner == "" or parts.size() > 2:
		errors.append("Form: '%s' is not alt:<name>, alt:<name>|start:<percent>, of:<name> or of:<name>|harmless" % cell)
		return
	var start: int = -1
	var harmless: bool = false
	if parts.size() == 2:
		var tail: String = parts[1].strip_edges()
		var percent: String = tail.get_slice(":", 1).strip_edges()
		if kind == "alt" and tail.get_slice(":", 0).strip_edges().to_lower() == FORM_START \
				and tail.get_slice_count(":") == 2 and percent.is_valid_int() and int(percent) >= 0 and int(percent) <= 100:
			start = int(percent)
		elif kind == "of" and tail.to_lower() == FORM_HARMLESS:
			harmless = true
		else:
			errors.append("Form: '%s' is not start:<percent 0 to 100> on alt or harmless on of" % tail)
			return
	def.form_kind = kind
	def.form_partner = partner
	def.form_start = start
	def.form_harmless = harmless


#A blank cell is no shift.
static func _parse_dice_shift(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	if cell == "":
		return
	var number: String = cell.trim_prefix("+")
	if not number.is_valid_int() or int(number) < DICE_SHIFT_MIN or int(number) > DICE_SHIFT_MAX:
		errors.append("Level Dice: '%s' is not a whole number from %d to %d" % [cell, DICE_SHIFT_MIN, DICE_SHIFT_MAX])
		return
	def.level_dice_shift = int(number)


#The series entries of one breath column as written; each names a damage type of the column's categories, bare or as
#the type of one dmg:<calc>:<Type> token.
static func _series(cell: String, column: String, errors: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for entry: String in split_list(cell, SERIES_SEP):
		var type_name: String = entry
		if ActionTokens.norm(entry.get_slice(":", 0)) == "dmg":
			var parsed: Dictionary = ActionTokens.parse_damage(entry)
			if not (parsed["errors"] as Array).is_empty() or (parsed["packets"] as Array).size() != 1:
				errors.append("%s: '%s' is not a dmg:<calc>:<Type> token" % [column, entry])
				continue
			type_name = String((parsed["packets"] as Array)[0]["type"])
		var named: String = series_type(type_name, column)
		if named == "":
			errors.append("%s: '%s' is no %s damage type" % [column, type_name,
				" or ".join(PackedStringArray(SERIES_CATEGORIES[column]))])
			continue
		out.append(entry)
	return out


#The table spelling of a damage type the breath column takes, or "".
static func series_type(type_name: String, column: String) -> String:
	var wanted: String = ActionTokens.norm(type_name)
	for damage_name: String in ConstDamageTypes.DAMAGE_TYPES:
		if ActionTokens.norm(damage_name) != wanted or damage_name == NO_SERIES_TYPE:
			continue
		var category: String = String(ConstDamageTypes.DAMAGE_TYPES[damage_name]["category"])
		return damage_name if (SERIES_CATEGORIES.get(column, []) as Array).has(category) else ""
	return ""


#Each entry is a States.tsv name in any case, kept in the table spelling.
static func _parse_states(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	for entry: String in split_list(cell):
		var named: String = ConstStates.state_from_token(entry)
		if named == "" and not ConstStates.ALL.is_empty():
			errors.append("States: '%s' is not a state" % entry)
			continue
		var resolved: String = named if named != "" else entry
		if def.spawn_states.has(resolved):
			errors.append("States: '%s' is listed twice" % resolved)
			continue
		def.spawn_states.append(resolved)


static func _parse_pool(cell: String, def: MonsterDef, errors: Array[String]) -> void:
	for entry: String in split_list(cell):
		if weapon_type_rows(entry).is_empty() and not DataManager.weapons.is_empty():
			errors.append("pool: unknown weapon type '%s'" % entry)
			continue
		def.weapon_pool.append(entry)


#Weapons.tsv rows of one weapon type, in sheet order; the type matches with or without its bracketed family.
static func weapon_type_rows(type_name: String) -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	var wanted: String = ActionTokens.norm(type_name)
	if wanted == "":
		return out
	for weapon: Variant in DataManager.weapons.values():
		var w: WeaponData = weapon as WeaponData
		if w == null:
			continue
		var full: String = w.weapon_type.strip_edges()
		var bare: String = full.left(full.find("(")).strip_edges() if full.contains("(") else full
		if ActionTokens.norm(full) == wanted or ActionTokens.norm(bare) == wanted:
			out.append(w)
	return out


#A blank Pack Min reads 1 and a blank Pack Max reads Pack Min.
static func _parse_pack(raw: Dictionary, def: MonsterDef, errors: Array[String]) -> void:
	def.pack_min = _pack_count(column_cell(raw, "Pack Min"), "Pack Min", PACK_MIN, errors)
	def.pack_max = _pack_count(column_cell(raw, "Pack Max"), "Pack Max", def.pack_min, errors)
	if def.pack_max < def.pack_min:
		errors.append("Pack Max: %d is below Pack Min %d" % [def.pack_max, def.pack_min])
		def.pack_max = def.pack_min


static func _pack_count(cell: String, column: String, blank: int, errors: Array[String]) -> int:
	if cell == "":
		return blank
	if not cell.is_valid_int() or int(cell) < PACK_MIN:
		errors.append("%s: '%s' is not a whole number from %d up" % [column, cell, PACK_MIN])
		return blank
	return int(cell)
