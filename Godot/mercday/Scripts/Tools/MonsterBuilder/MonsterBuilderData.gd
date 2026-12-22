class_name MonsterBuilderData

#The sheet reads behind the monster builder: Monsters.tsv rows as written, and the pick options of each page.
#Tests point monsters_path at a scratch copy.

const KIND_LABELS: Dictionary = {"damage": "damage", "state": "state"}
const SET_LABEL: String = "%s (set)"
const RESIST_TITLES: Dictionary = {"damage": "Damage", "state": "States"}
const STAT_FAMILIES: Array[String] = ["core", "derived", "granted", "boolean", "level", "ancestry"]
const TRAIT_TYPES: Array[String] = ["Perk", "Drawback", "Descriptor", "Action"]
const TRAIT_OTHER: String = "Other"

const AREAS_PATH: String = "res://TSVs/Areas.tsv"
const ENVIRONMENTS_COLUMN: String = "Environments"
const AREA_NAME_COLUMN: String = "Area Name"
#Form roles: key -> {label, kind}; kind is the MonsterRowParser.FORM_KINDS word the Form cell starts with.
const FORM_ROLES: Array[Dictionary] = [{"key": &"", "label": "None"}, {"key": &"alt", "label": "Has an alternate form"},
	{"key": &"of", "label": "Is an alternate form"}]
const PARTNER_KINDS: Dictionary = {"alt": "of", "of": "alt"}
const LEVEL_ZERO_NOTE: String = "Level Min 0: stats equal level 1; thresholds and level terms are lower"

static var monsters_path: String = MonsterSheet.PATH
static var areas_path: String = AREAS_PATH


static func reset_paths() -> void:
	monsters_path = MonsterSheet.PATH
	areas_path = AREAS_PATH


#Every row with a non-blank Name cell, column title to cell text, in file order; rows the validator refuses too.
static func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in TsvReader.load_header_rows(monsters_path):
		if String(row.get("Name", "")).strip_edges() != "":
			out.append(row)
	return out


static func names() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows():
		out.append(String(row["Name"]).strip_edges())
	return out


#The row named monster_name in any case; {} when the sheet has none.
static func row(monster_name: String) -> Dictionary:
	var wanted: String = monster_name.strip_edges().to_lower()
	for found: Dictionary in rows():
		if String(found["Name"]).strip_edges().to_lower() == wanted:
			return found
	return {}


#True when the sheet already holds name under another row than the one the draft was loaded from.
static func name_taken(monster_name: String, source_name: String) -> bool:
	var wanted: String = monster_name.strip_edges().to_lower()
	if wanted == "" or wanted == source_name.strip_edges().to_lower():
		return false
	return names().any(func(other: String) -> bool: return other.to_lower() == wanted)


static func creature_types() -> Array[String]:
	var out: Array[String] = []
	out.assign(DataManager.creature_types)
	return out


static func trait_names() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in DataManager.traits:
		out.append(String(key))
	out.sort()
	return out


#Circumstances.tsv display names in table order.
static func circumstance_names() -> Array[String]:
	var out: Array[String] = []
	out.assign(ConstCircumstances.ALL)
	return out


#Stat keys a Bonuses token can name: every stats sheet row except size, which the Size column sets.
static func stat_keys() -> Array[String]:
	var out: Array[String] = []
	for stat_def: Dictionary in DataManager.stat_definitions:
		var key: String = str(stat_def["var_name"])
		if key != "size" and not out.has(key):
			out.append(key)
	out.sort()
	return out


#{key, label} per resistance entry the sheet accepts: damage categories and types, states. The key is
#the cell text the row holds: the bare name when it reads as one kind only, else kind-prefixed.
static func resist_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var named: Dictionary = {"damage": MonsterRowParser.damage_names(), "state": _state_names()}
	for kind: String in MonsterRowParser.RESIST_KINDS:
		for entry: String in named[kind]:
			var meanings: Array[String] = MonsterRowParser.resist_meanings(entry)
			var full: String = "%s:%s" % [kind, entry]
			if not meanings.has(full):
				continue
			var key: String = entry if meanings.size() == 1 else full
			out.append({"key": StringName(key), "label": "%s (%s)" % [entry, KIND_LABELS[kind]]})
	return out


#Resistance options as two tabs, Damage and States: {title, options} with options {key, label, kind, name}. The keys
#are resist_options keys; the label is the bare name since the tab names the kind.
static func resist_groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var named: Dictionary = {"damage": MonsterRowParser.damage_names(), "state": _state_names()}
	for kind: String in MonsterRowParser.RESIST_KINDS:
		var options: Array[Dictionary] = []
		for entry: String in named[kind]:
			var meanings: Array[String] = MonsterRowParser.resist_meanings(entry)
			var full: String = "%s:%s" % [kind, entry]
			if not meanings.has(full):
				continue
			var key: String = entry if meanings.size() == 1 else full
			options.append({"key": StringName(key), "label": entry, "kind": kind, "name": entry})
		out.append({"title": RESIST_TITLES[kind], "options": options})
	return out


#Stat keys by sheet family, one tab each in STAT_FAMILIES order: {title, options} with options {key, label}.
static func stat_groups() -> Array[Dictionary]:
	var by_family: Dictionary = {}
	for stat_def: Dictionary in DataManager.stat_definitions:
		var key: String = str(stat_def["var_name"])
		var family: String = str(stat_def["type"]).strip_edges().to_lower()
		if key == "size" or not STAT_FAMILIES.has(family):
			continue
		if not by_family.has(family):
			by_family[family] = []
		if not (by_family[family] as Array).has(key):
			(by_family[family] as Array).append(key)
	var out: Array[Dictionary] = []
	for family: String in STAT_FAMILIES:
		if not by_family.has(family):
			continue
		var keys: Array = by_family[family]
		keys.sort()
		var options: Array[Dictionary] = []
		for key: String in keys:
			options.append({"key": StringName(key), "label": key})
		out.append({"title": family.capitalize(), "options": options})
	return out


#Trait names by Trait Type, one tab each in TRAIT_TYPES order, then Other when a trait has a blank or unknown type.
#Each option text is the description and the effect line.
static func trait_groups() -> Array[Dictionary]:
	var by_type: Dictionary = {}
	for trait_name: String in trait_names():
		var data: TraitData = DataManager.traits[trait_name]
		var type_name: String = data.trait_type.strip_edges()
		if not TRAIT_TYPES.has(type_name):
			type_name = TRAIT_OTHER
		if not by_type.has(type_name):
			by_type[type_name] = []
		var text: String = data.description.strip_edges()
		if data.effect_dsl.strip_edges() != "":
			text += "

Effect: " + data.effect_dsl.strip_edges()
		(by_type[type_name] as Array).append({"key": StringName(trait_name), "label": trait_name, "text": text})
	var out: Array[Dictionary] = []
	var order: Array[String] = TRAIT_TYPES.duplicate()
	order.append(TRAIT_OTHER)
	for type_name: String in order:
		if by_type.has(type_name):
			var options: Array[Dictionary] = []
			options.assign(by_type[type_name])
			out.append({"title": type_name, "options": options})
	return out


static func _state_names() -> Array[String]:
	var out: Array[String] = []
	for state_name: String in ConstStates.ALL:
		if not ConstStates.ENGINE_STATES.has(state_name):
			out.append(state_name)
	return out


#{key, label} per Actions.tsv set id, then per row that builds an action, in sheet order.
static func action_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Array[String] = []
	for parsed: Dictionary in ActionSheet.rows():
		for set_id: String in parsed["sets"]:
			if not seen.has(set_id):
				seen.append(set_id)
				out.append({"key": StringName(set_id), "label": SET_LABEL % set_id})
	for parsed: Dictionary in ActionSheet.rows():
		if ActionSheet.UNBUILT_KINDS.has(String(parsed["kind"]["value"])):
			continue
		var action_name: String = String(parsed["action"])
		if not seen.has(ActionTokens.norm(action_name)):
			seen.append(ActionTokens.norm(action_name))
			out.append({"key": StringName(action_name), "label": action_name})
	return out


#The open load notes, the validator's messages for the draft's cells and a taken name; empty when Confirm can write
#the row.
static func problems(draft: MonsterDraft) -> Array[String]:
	var out: Array[String] = draft.open_load_notes()
	for error: String in MonsterRowParser.parse(draft.cells())["errors"]:
		out.append(error)
	if name_taken(draft.monster_name, draft.source_name):
		out.append("Name: %s already has a monster named %s" % [monsters_path.get_file(), draft.monster_name.strip_edges()])
	return out


#Action name to its parsed Actions.tsv row, for each row that builds an action, in sheet order.
static func action_rows() -> Dictionary:
	var out: Dictionary = {}
	for parsed: Dictionary in ActionSheet.rows():
		if not ActionSheet.UNBUILT_KINDS.has(String(parsed["kind"]["value"])):
			out[String(parsed["action"])] = parsed
	return out


#Plain notes on a draft Confirm still writes: a form partner with no row or no link back, a breath series no picked
#action uses, Level Min 0 and Rooted with Walk.
static func notes(draft: MonsterDraft) -> Array[String]:
	var out: Array[String] = []
	var parts: Dictionary = form_parts(draft.form)
	var partner: String = String(parts["partner"])
	if String(parts["role"]) != "" and partner != "":
		var partner_row: Dictionary = row(partner)
		if partner_row.is_empty():
			out.append("Alternate form '%s' has no row yet" % partner)
		else:
			var back: Dictionary = form_parts(String(partner_row.get("Form", "")))
			if String(back["role"]) != String(PARTNER_KINDS[String(parts["role"])]) \
					or String(back["partner"]).to_lower() != draft.monster_name.strip_edges().to_lower():
				out.append("%s does not name this creature as its alternate form" % partner)
	var used: Array[String] = breath_columns(draft.actions)
	for column: String in MonsterRowParser.SERIES_CATEGORIES:
		var series: Array[String] = draft.elemental if column == "Elemental" else draft.esoteric
		if not series.is_empty() and not used.has(column):
			out.append("%s is set and no picked action uses it" % column)
	if draft.level_min == 0:
		out.append(LEVEL_ZERO_NOTE)
	if draft.states.has(ConstStates.ROOTED) and bool(draft.movement.get("Walk", false)):
		out.append("%s with Walk set: the creature cannot use Walk" % ConstStates.ROOTED)
	return out


#{key, label} per damage type the breath column takes as a series type, in table order.
static func series_options(column: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for damage_name: String in ConstDamageTypes.DAMAGE_TYPES:
		if MonsterRowParser.series_type(damage_name, column) != "":
			out.append({"key": StringName(damage_name), "label": damage_name})
	return out


#The breath columns whose damage word a picked action row or set member carries, in SERIES_CATEGORIES order.
static func breath_columns(picked: Array[String]) -> Array[String]:
	var words: Array[String] = []
	for parsed: Dictionary in ActionSheet.rows():
		var key: String = ActionTokens.norm(String(parsed["action"]))
		var hit: bool = picked.any(func(entry: String) -> bool:
			return ActionTokens.norm(entry) == key or (parsed["sets"] as Array).has(ActionTokens.norm(entry)))
		if not hit:
			continue
		for packet: Dictionary in parsed["damage"]["packets"]:
			words.append(ActionTokens.norm(String(packet["type"])))
	var out: Array[String] = []
	for column: String in MonsterRowParser.SERIES_CATEGORIES:
		if words.has(ActionTokens.norm(column)):
			out.append(column)
	return out


#{key, label} per weapon type of the weapons sheet without its bracketed family, sorted.
static func pool_options() -> Array[Dictionary]:
	var names: Array[String] = []
	for weapon: Variant in DataManager.weapons.values():
		var w: WeaponData = weapon as WeaponData
		if w == null:
			continue
		var full: String = w.weapon_type.strip_edges()
		var bare: String = full.left(full.find("(")).strip_edges() if full.contains("(") else full
		if bare != "" and not names.has(bare):
			names.append(bare)
	names.sort()
	var out: Array[Dictionary] = []
	for type_name: String in names:
		out.append({"key": StringName(type_name), "label": type_name})
	return out


#{key, label} per Environments name the areas sheet weighs, then per area name, without repeats.
static func habitat_options() -> Array[Dictionary]:
	var names: Array[String] = []
	var areas: Array[String] = []
	for row: Dictionary in TsvReader.load_header_rows(areas_path):
		for entry: String in MonsterRowParser.split_list(String(row.get(ENVIRONMENTS_COLUMN, ""))):
			var env: String = entry.rstrip("0123456789").strip_edges()
			if env != "" and not names.has(env):
				names.append(env)
		var area: String = String(row.get(AREA_NAME_COLUMN, "")).strip_edges()
		if area != "" and not areas.has(area):
			areas.append(area)
	for area: String in areas:
		if not names.has(area):
			names.append(area)
	var out: Array[Dictionary] = []
	for habitat_name: String in names:
		out.append({"key": StringName(habitat_name), "label": habitat_name})
	return out


#The Form cell for a role ("", alt or of), the partner row name, the start percent (alt, 0 writes none) and harmless (of).
static func form_cell(role: String, partner: String, start: int, harmless: bool) -> String:
	var named: String = partner.strip_edges()
	if role == "" or named == "":
		return ""
	if role == "alt" and start > 0:
		return "alt:%s|%s:%d" % [named, MonsterRowParser.FORM_START, start]
	if role == "of" and harmless:
		return "of:%s|%s" % [named, MonsterRowParser.FORM_HARMLESS]
	return "%s:%s" % [role, named]


#{role, partner, start, harmless} of a Form cell as the sheet loader reads it; role "" for a blank or refused cell.
static func form_parts(cell: String) -> Dictionary:
	var def: MonsterDef = MonsterRowParser.parse({"Form": cell})["def"]
	return {"role": def.form_kind, "partner": def.form_partner, "start": maxi(0, def.form_start),
		"harmless": def.form_harmless}


#Saves the draft's row, then a copy named after its form partner whose Form links back; {error, cells} where cells
#is the copy's row. A partner already on the sheet is refused.
static func make_form_row(draft: MonsterDraft) -> Dictionary:
	var parts: Dictionary = form_parts(draft.form)
	var role: String = String(parts["role"])
	var partner: String = String(parts["partner"])
	if role == "":
		return {"error": "Form: pick a role and a partner name first", "cells": {}}
	if not row(partner).is_empty():
		return {"error": "Form: %s already has a monster named %s" % [monsters_path.get_file(), partner], "cells": {}}
	var listed: Array[String] = problems(draft)
	if not listed.is_empty():
		return {"error": listed[0], "cells": {}}
	var wrote: String = MonsterRowWriter.save(monsters_path, draft.cells(), draft.source_name)
	if wrote != "":
		return {"error": wrote, "cells": {}}
	var copy: Dictionary = draft.cells()
	copy["Name"] = partner
	copy["Form"] = form_cell(String(PARTNER_KINDS[role]), draft.monster_name, 0, false)
	wrote = MonsterRowWriter.save(monsters_path, copy, "")
	MonsterSheet.reset()
	return {"error": wrote, "cells": copy if wrote == "" else {}}
