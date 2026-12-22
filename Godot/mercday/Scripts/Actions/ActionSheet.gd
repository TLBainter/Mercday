class_name ActionSheet

#Reads TSVs/Actions.tsv into parsed rows in file order and builds ActionData and MercActionSet from them.
#One ActionData per row and one MercActionSet per set id are cached, so every battler shares the instances.

const PATH: String = "res://TSVs/Actions.tsv"
const DEFAULT_SET: String = "default"
#Rows every monster carries whatever its kind.
const MONSTER_SET: String = "monster"
const COLUMNS: Array[String] = ["Action", "Engine Name", "Sets", "Enabled", "Class", "Kind", "Priority", "Cost",
	"Target", "Require", "Flags", "React To", "Threshold", "Decide", "Roll", "Damage", "Inflict", "Remove", "Notes"]
#Class cell to the ActionData subclass a row builds; "" is ActionData itself.
const CLASSES: Array[String] = ["", "MoveClose", "Draw", "Climb", "Jump", "Effect"]
#Kinds parsed into rows but never built into ActionData.
const UNBUILT_KINDS: Array[String] = ["rule"]
#Class an effect row builds; its Class cell is blank or this.
const EFFECT_CLASS: String = "Effect"
#Damage words a creature's breath series fills at run time; they pass the type check as written.
const SERIES_WORDS: Array[String] = ["elemental", "esoteric"]

static var _rows: Array[Dictionary] = []
static var _errors: Array[String] = []
static var _actions: Dictionary = {}
static var _sets: Dictionary = {}
static var _loaded: bool = false


static func reset() -> void:
	_rows.clear()
	_errors.clear()
	_actions.clear()
	_sets.clear()
	_loaded = false
	RuleRows.reset()


static func load_sheet(path: String = PATH, report: bool = true) -> bool:
	var table: Array[PackedStringArray] = TsvReader.load_tsv(path)
	return load_rows(TsvReader.header(table), TsvReader.header_rows(table, path.get_file()), path.get_file(), report)


#Parses header-keyed rows under header; with report every error is also pushed as a warning. True when nothing erred.
static func load_rows(header: Array[String], rows: Array[Dictionary], source: String = "Actions.tsv",
		report: bool = true) -> bool:
	reset()
	_loaded = true
	for column: String in TsvReader.missing_columns(header, COLUMNS):
		_add_error("%s has no %s column" % [source, column], report)
	if not _errors.is_empty():
		return false
	if rows.is_empty():
		_add_error("%s has no rows" % source, report)
		return false
	var seen: Dictionary = {}
	for raw: Dictionary in rows:
		var parsed: Dictionary = parse_row(raw)
		var key: String = String(parsed["key"])
		if seen.has(key):
			parsed["errors"].append("Action: duplicate row key '%s'" % parsed["action"])
		seen[key] = true
		if not parsed["errors"].is_empty():
			for err: String in parsed["errors"]:
				_add_error("%s row %d %s %s" % [source, int(raw.get("_row", 0)), parsed["action"], err], report)
			continue
		parsed["index"] = _rows.size()
		_rows.append(parsed)
	return _errors.is_empty()


static func _add_error(text: String, report: bool) -> void:
	_errors.append(text)
	if report:
		push_warning("ActionSheet: " + text)


static func errors() -> Array[String]:
	return _errors.duplicate()


static func rows() -> Array[Dictionary]:
	_ensure_loaded()
	return _rows.duplicate()


#The parsed row for an Action key in any case; {} when the sheet has none.
static func row(action_key: String) -> Dictionary:
	_ensure_loaded()
	var wanted: String = ActionTokens.norm(action_key)
	for parsed: Dictionary in _rows:
		if parsed["key"] == wanted:
			return parsed
	return {}


static func _ensure_loaded() -> void:
	if not _loaded:
		load_sheet()


#Every cell of one sheet row parsed; "errors" holds "<Column>: <reason>" for each unreadable cell.
static func parse_row(raw: Dictionary) -> Dictionary:
	var action: String = String(raw.get("Action", "")).strip_edges()
	var engine: String = String(raw.get("Engine Name", "")).strip_edges()
	var out: Dictionary = {"action": action, "key": ActionTokens.norm(action), "engine": engine if engine != "" else action,
		"sets": ActionTokens.parse_sets(String(raw.get("Sets", ""))), "class": String(raw.get("Class", "")).strip_edges(),
		"notes": String(raw.get("Notes", "")), "errors": []}
	var errors: Array = out["errors"]
	if action == "":
		errors.append("Action: blank row key")
	if not CLASSES.has(out["class"]):
		errors.append("Class: unknown class '%s'" % out["class"])
	var cells: Dictionary = {
		"enabled": ["Enabled", ActionTokens.parse_enabled(String(raw.get("Enabled", "")))],
		"kind": ["Kind", ActionTokens.parse_kind(String(raw.get("Kind", "")))],
		"priority": ["Priority", ActionTokens.parse_priority(String(raw.get("Priority", "")))],
		"cost": ["Cost", ActionTokens.parse_cost(String(raw.get("Cost", "")))],
		"target": ["Target", ActionTokens.parse_target(String(raw.get("Target", "")))],
		"require": ["Require", ActionTokens.parse_require(String(raw.get("Require", "")))],
		"flags": ["Flags", ActionTokens.parse_flags(String(raw.get("Flags", "")))],
		"react": ["React To", ActionTokens.parse_react(String(raw.get("React To", "")))],
		"threshold": ["Threshold", ActionTokens.parse_threshold(String(raw.get("Threshold", "")))],
		"decide": ["Decide", ActionTokens.parse_facets(String(raw.get("Decide", "")))],
		"roll": ["Roll", ActionTokens.parse_roll(String(raw.get("Roll", "")))],
		"damage": ["Damage", ActionTokens.parse_damage(String(raw.get("Damage", "")))],
		"inflict": ["Inflict", ActionTokens.parse_inflict(String(raw.get("Inflict", "")))],
		"remove": ["Remove", ActionTokens.parse_remove(String(raw.get("Remove", "")))],
	}
	for field: String in cells:
		var column: String = cells[field][0]
		var parsed: Dictionary = cells[field][1]
		for err: String in parsed["errors"]:
			errors.append("%s: %s" % [column, err])
		out[field] = parsed
	_check_names(out, errors)
	var kind: String = String(out["kind"]["value"])
	if UNBUILT_KINDS.has(kind) and out["class"] != "":
		errors.append("Class: a %s row takes no class" % kind)
	var trigger: String = String(out["react"]["trigger"])
	if not UNBUILT_KINDS.has(kind) and ActionTokens.RULE_TRIGGERS.has(trigger):
		errors.append("React To: '%s' is a rule row trigger the engine never fires" % trigger)
	var kinds: Array = ActionTokens.TRIGGER_KINDS.get(trigger, [])
	if not UNBUILT_KINDS.has(kind) and not kinds.is_empty() and not kinds.has(kind):
		errors.append("React To: trigger '%s' cannot run a %s row" % [trigger, kind])
	if kind == "effect" and out["class"] != "" and out["class"] != EFFECT_CLASS:
		errors.append("Class: an effect row takes class %s or none" % EFFECT_CLASS)
	if kind != "effect" and out["class"] == EFFECT_CLASS:
		errors.append("Class: class %s needs kind effect" % EFFECT_CLASS)
	if kind == "effect":
		_check_effect_row(out, errors)
	else:
		if not (out["inflict"]["inflicts"] as Array).is_empty():
			errors.append("Inflict: only an effect row inflicts")
		if not (out["inflict"]["pushes"] as Array).is_empty():
			errors.append("Inflict: only an effect row pushes")
		if not (out["inflict"]["zones"] as Array).is_empty():
			errors.append("Inflict: only an effect row leaves a zone")
		if not (out["remove"]["removes"] as Array).is_empty():
			errors.append("Remove: only an effect row removes")
	if kind == "multi":
		_check_multi_row(out, errors)
	if kind == "effect" and (out["decide"]["facets"] as Array).is_empty():
		out["decide"]["facets"] = effect_default_facets(out["target"])
	if not UNBUILT_KINDS.has(kind):
		for facet_spec: Dictionary in out["decide"]["facets"]:
			var built: Dictionary = FacetFactory.build(facet_spec)
			for err: String in built["errors"]:
				errors.append("Decide: %s" % err)
			_check_facet_states(built["facet"], errors)
	return out


#Cells an effect row cannot run without: a pick, a roll mode, and a cost the executor can price.
static func _check_effect_row(out: Dictionary, errors: Array) -> void:
	if String(out["target"]["pick"]) == "":
		errors.append("Target: an effect row needs a pick (self, point, enemy:<n>, ally:<n> or creature:<n>)")
	if String(out["target"]["mode"]) != "none":
		errors.append("Target: an effect row takes no engine mode")
	if String(out["roll"]["mode"]) == "":
		errors.append("Roll: an effect row needs weapon, auto, natural, check or vs")
	if String(out["cost"]["ap_cost_mode"]) == "move_base":
		errors.append("Cost: an effect row takes ap:<n> or ap:<n>:attack")


#A multi row runs component rows found by rule, so it carries no class, roll, damage or reaction of its own.
static func _check_multi_row(out: Dictionary, errors: Array) -> void:
	if out["class"] != "":
		errors.append("Class: a multi row takes no class")
	if String(out["roll"]["mode"]) != "":
		errors.append("Roll: a multi row takes no roll")
	if not (out["damage"]["packets"] as Array).is_empty():
		errors.append("Damage: a multi row takes no damage")
	if bool(out["react"]["is_reactive"]):
		errors.append("React To: a multi row cannot react")
	if String(out["target"]["mode"]) != "none":
		errors.append("Target: a multi row takes no engine mode")


#A facet state list against States.tsv and the engine-set states; skipped while the state table is empty.
static func _check_facet_states(facet: DecisionFacet, errors: Array) -> void:
	if facet == null or ConstStates.ALL.is_empty() or typeof(facet.get("states")) != TYPE_PACKED_STRING_ARRAY:
		return
	for entry: String in facet.get("states") as PackedStringArray:
		if ConstStates.state_from_token(entry) == "" and not ConstStates.ENGINE_STATES.has(entry):
			errors.append("Decide: unknown state '%s'" % entry)


#State, circumstance and damage type names against the loaded tables; skipped while a table is empty.
static func _check_names(out: Dictionary, errors: Array) -> void:
	if not ConstCircumstances.ALL.is_empty():
		for circ_name: String in out["roll"]["circ"]:
			if not ConstCircumstances.ALL.has(circ_name):
				errors.append("Roll: unknown circumstance '%s'" % circ_name)
	var states: Array[Dictionary] = []
	states.append_array(out["inflict"]["inflicts"])
	states.append_array(out["remove"]["removes"])
	if not ConstStates.ALL.is_empty():
		for spec: Dictionary in states:
			var named: String = ConstStates.state_from_token(String(spec["state"]))
			if named == "":
				errors.append("%s: unknown state '%s'" % ["Inflict" if spec.has("sev") else "Remove", spec["state"]])
			else:
				spec["state"] = named
	var damage_types: Array = DataManager.type_columns.get("DAMAGES", [])
	if damage_types.is_empty():
		return
	for packet: Dictionary in out["damage"]["packets"]:
		if packet["type"] == "weapon" or SERIES_WORDS.has(String(packet["type"]).to_lower()):
			continue
		var found: String = ""
		for type_name: String in damage_types:
			if type_name.to_lower() == String(packet["type"]).to_lower():
				found = type_name
		if found == "":
			errors.append("Damage: unknown damage type '%s'" % packet["type"])
		else:
			packet["type"] = found


#Decide facets of an effect row whose Decide cell is blank: the row's own pick inside its range or reach, and the
#area payoff when the Target cell holds an area.
static func effect_default_facets(target: Dictionary = {}) -> Array:
	var facets: Array = [{"class": "ActionRange", "required": true, "invert": false, "weight": 1.0, "exports": {}}]
	if not (target.get("areas", []) as Array).is_empty():
		facets.append({"class": "AreaPayoff", "required": true, "invert": false, "weight": 1.0, "exports": {}})
	return facets


#The ActionData of one parsed row, cached by row key; null for rule rows.
static func build_action(parsed: Dictionary) -> ActionData:
	var key: String = String(parsed["key"])
	if _actions.has(key):
		return _actions[key]
	var kind: String = String(parsed["kind"]["value"])
	if UNBUILT_KINDS.has(kind):
		return null
	var action: ActionData = null
	if kind == "effect":
		action = EffectAction.new()
	elif kind == "multi":
		action = MultiAction.new()
	else:
		action = _new_action(String(parsed["class"]))
	action.sheet_index = int(parsed.get("index", -1))
	action.action_name = String(parsed["engine"])
	action.enabled = bool(parsed["enabled"]["value"])
	action.ap_cost = int(parsed["cost"]["ap_cost"])
	action.ep_cost = int(parsed["cost"]["ep_cost"])
	action.mp_cost = int(parsed["cost"]["mp_cost"])
	action.ap_cost_mode = String(parsed["cost"]["ap_cost_mode"])
	action.priority = int(parsed["priority"]["value"])
	action.is_reactive = bool(parsed["react"]["is_reactive"])
	action.trigger = String(parsed["react"]["trigger"])
	action.execution_type = kind
	action.target_mode = String(parsed["target"]["mode"])
	for flag: String in ActionTokens.FLAGS:
		action.set(flag, bool(parsed["flags"][flag]))
	action.snap_require = (parsed["require"]["require"] as Dictionary).duplicate()
	var decision := DecisionData.new()
	decision.threshold = float(parsed["threshold"]["value"])
	for facet_spec: Dictionary in parsed["decide"]["facets"]:
		var facet: DecisionFacet = FacetFactory.build(facet_spec)["facet"] as DecisionFacet
		if kind == "effect":
			_fill_from_target(facet, facet_spec.get("exports", {}), parsed["target"])
		decision.facets.append(facet)
	action.decision = decision
	if action is EffectAction:
		_fill_effect(action as EffectAction, parsed)
	elif action is MultiAction:
		(action as MultiAction).target_spec = _target_spec(parsed)
	_actions[key] = action
	return action


static func _fill_effect(action: EffectAction, parsed: Dictionary) -> void:
	action.target_spec = _target_spec(parsed)
	action.roll_spec = (parsed["roll"] as Dictionary).duplicate(true)
	action.roll_spec.erase("errors")
	action.damage_packets = (parsed["damage"]["packets"] as Array).duplicate(true)
	action.inflicts = (parsed["inflict"]["inflicts"] as Array).duplicate(true)
	action.pushes = (parsed["inflict"]["pushes"] as Array).duplicate(true)
	action.zones = (parsed["inflict"]["zones"] as Array).duplicate(true)
	action.removes = (parsed["remove"]["removes"] as Array).duplicate(true)


static func _target_spec(parsed: Dictionary) -> Dictionary:
	var spec: Dictionary = (parsed["target"] as Dictionary).duplicate(true)
	spec.erase("errors")
	return spec


#ActionRange, AreaPayoff and TargetLacksState read the row's Target cell for every export their Decide token leaves unset.
static func _fill_from_target(facet: DecisionFacet, given: Dictionary, target: Dictionary) -> void:
	var values: Dictionary = {}
	if facet is ActionRangeFacet:
		values = {"pick": String(target["pick"]), "max_range": int(target["range"]),
			"min_range": int(target.get("min_range", 0)), "reach": String(target["reach"]), "seen": bool(target["seen"])}
	elif facet is AreaPayoffFacet:
		values = {"diameter": float((target["area"] as Dictionary).get("diameter", 0.0)),
			"max_range": int(target["range"]), "seen": bool(target["seen"]), "allies_hit": bool(target["allies_hit"]),
			"from_self": String(target["area_from"]) == "self", "areas": (target["areas"] as Array).duplicate(true),
			"area_through": bool(target["area_through"]), "pick": String(target["pick"]),
			"reach": String(target["reach"]), "range_pace": int(target["range_pace"])}
	elif facet is TargetLacksStateFacet:
		var spec: Dictionary = target.duplicate(true)
		spec.erase("errors")
		values = {"target_spec": spec}
	for key: String in values:
		if not given.has(key):
			facet.set(key, values[key])


static func _new_action(class_cell: String) -> ActionData:
	match class_cell:
		"MoveClose":
			return MoveCloseAction.new()
		"Draw":
			return DrawAction.new()
		"Climb":
			return ClimbAction.new()
		"Jump":
			return JumpAction.new()
	return ActionData.new()


static func build_set(set_id: String) -> MercActionSet:
	var ids: Array[String] = [set_id]
	return set_for(ids)


static func default_set() -> MercActionSet:
	return build_set(DEFAULT_SET)


#The built ActionData of one row by Action key; null when the sheet has no such row or the row builds none.
static func action(action_key: String) -> ActionData:
	var parsed: Dictionary = row(action_key)
	if parsed.is_empty():
		return null
	return build_action(parsed)


#True when some row's Sets cell names set_id.
static func has_set(set_id: String) -> bool:
	_ensure_loaded()
	var wanted: String = ActionTokens.norm(set_id)
	for parsed: Dictionary in _rows:
		if (parsed["sets"] as Array).has(wanted):
			return true
	return false


#Rows that join any of the set ids or carry one of the row keys, in sheet order; one cached set per id and key list.
static func set_for(set_ids: Array[String], row_keys: Array[String] = []) -> MercActionSet:
	_ensure_loaded()
	var wanted: Array[String] = []
	for set_id: String in set_ids:
		wanted.append(ActionTokens.norm(set_id))
	var keys: Array[String] = []
	for row_key: String in row_keys:
		keys.append(ActionTokens.norm(row_key))
	var cache_key: String = ",".join(wanted)
	if not keys.is_empty():
		cache_key += "|" + ",".join(keys)
	if _sets.has(cache_key):
		return _sets[cache_key]
	var action_set := MercActionSet.new()
	for parsed: Dictionary in _rows:
		if keys.has(String(parsed["key"])) \
				or (parsed["sets"] as Array).any(func(s: String) -> bool: return wanted.has(s)):
			var action: ActionData = build_action(parsed)
			if action != null:
				action_set.actions.append(action)
	_sets[cache_key] = action_set
	return action_set
