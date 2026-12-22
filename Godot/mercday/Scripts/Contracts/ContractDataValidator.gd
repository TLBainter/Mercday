class_name ContractDataValidator
extends RefCounted

#Checks built ContractData and EventData against the stat, circumstance, knowledge, tool, tradition,
#location, organization and penalty tables and the builder cell grammars; returns warning texts and changes nothing.

const LEVEL_CAP := 240
#The most mercs a contract takes; DispatchWindow shows this many slots.
const MERC_CAP := 5
#The most required roles a Roles cell may mark; Leader takes the fifth slot.
const REQUIRED_CAP: int = 4
const PERSON_ISSUERS: Array[String] = ["Commoner", "Aristocrat", "Mercenary", "Noble"]
const NATION_TYPE: String = "Country"
const STYLES: Array[String] = ["check", "event", "timeline"]
#Leader and Support are implied on every contract; a row may still name them; Guide is offered only when named.
const ROLES: Array[String] = ["Assassin", "Driver", "Escort", "Investigator", "Leader", "Support", "Guide"]
const TARGET_PREFIXES: Array[String] = ["npc:", "monster:", "random:"]


static func validate_contract(data: ContractData, row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var sheet_row: int = int(row.get("_row", 0))
	var stat_names: Dictionary = _stat_var_names()
	var stat_ok: Callable = _stat_ok.bind(stat_names)
	out.append_array(_boost_warnings(data.stat_boosts, stat_ok, sheet_row, "Stat", "stat"))
	out.append_array(_boost_warnings(data.circumstance_boosts, _circ_ok, sheet_row,
		"Circumstances", "circumstance"))
	out.append_array(_boost_warnings(data.knowledge_boosts, _know_ok, sheet_row, "Knowledge", "knowledge"))
	out.append_array(_boost_warnings(data.tool_boosts, _tool_prefix_exists, sheet_row, "Tool", "tool"))
	out.append_array(_boost_warnings(data.tradition_boosts, _tradition_exists, sheet_row,
		"Tradition", "tradition"))
	for entry: Dictionary in data.penalties:
		var column: String = "%d%% Penalty" % int(entry.get("percent", 0.0))
		var parsed: Dictionary = ContractPenalty.parse(String(entry.get("expr", "")))
		if not bool(parsed["ok"]):
			out.append(contract_warning(sheet_row, column, "bad penalty: %s" % String(parsed["error"])))
		elif String(parsed["kind"]) == "stat" and not stat_names.has(String(parsed["operand"])):
			out.append(contract_warning(sheet_row, column, "unknown stat %s" % String(parsed["operand"])))
		elif String(parsed["kind"]) == "tradition" and not _tradition_exists(String(parsed["value"])):
			out.append(contract_warning(sheet_row, column, "unknown tradition %s" % String(parsed["value"])))
	var contract_loc_ok: Callable = func(n: String) -> bool: return n == GenConstants.ISSUER_LOCATION or _loc_ok(n)
	out.append_array(_name_warnings(data.possible_locations, contract_loc_ok, "Contracts.tsv", sheet_row,
		"Possible Locations", "location"))
	if data.possible_locations.has(GenConstants.ISSUER_LOCATION) and data.issuer_type not in ["place", "org"]:
		out.append(contract_warning(sheet_row, "Possible Locations", "Issuer Location needs a place or organization issuer"))
	if data.difficulty > 0.0 and not half_step_ok(data.difficulty):
		out.append(contract_warning(sheet_row, "Difficulty",
			"expected 0.5 to 5 in steps of 0.5, got %s" % str(data.difficulty)))
	out.append_array(_terrain_odds_warnings(data.terrain_odds, sheet_row))
	out.append_array(_builder_warnings(data, sheet_row))
	var local_cell: String = String(row.get("Local", "")).strip_edges()
	if local_cell.to_upper() not in ["", "TRUE", "FALSE"]:
		out.append(contract_warning(sheet_row, "Local", "expected TRUE, FALSE or blank, got %s" % local_cell))
	var unsavory_cell: String = String(row.get("Unsavory", "")).strip_edges()
	if not unsavory_cell_ok(unsavory_cell):
		out.append(contract_warning(sheet_row, "Unsavory",
			"expected a number 0 to 100, TRUE, FALSE, YES, NO or blank, got %s" % unsavory_cell))
	return out


#An Unsavory cell: blank, TRUE/FALSE/YES/NO, or a number 0..100 (decimals too, as unsavory_percent reads).
static func unsavory_cell_ok(cell: String) -> bool:
	var text: String = cell.strip_edges()
	if ContractResourceBuilder.unsavory_percent(text) < 0:
		return false
	return not text.is_valid_float() or (float(text) >= 0.0 and float(text) <= 100.0)


#True for 0.5 to 5 in steps of 0.5.
static func half_step_ok(value: float) -> bool:
	var steps: float = value * 2.0
	return steps == floor(steps) and steps >= 1.0 and steps <= 10.0


#Blank, check:<name>, event:<name> or a timeline (a cell holding both "=" and ":").
static func completion_ok(cell: String) -> bool:
	if cell == "":
		return true
	for prefix: String in ["check:", "event:"]:
		if cell.begins_with(prefix):
			return cell.length() > prefix.length()
	return cell.contains("=") and cell.contains(":")


#The columns only the contract builder writes: ranges, issuer, style, roles, target, completion, time, consequence.
static func _builder_warnings(data: ContractData, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	out.append_array(_level_warnings(data, sheet_row))
	out.append_array(_merc_count_warnings(data, sheet_row))
	out.append_array(_difficulty_range_warnings(data, sheet_row))
	out.append_array(_issuer_warnings(data, sheet_row))
	if data.style != "" and not STYLES.has(data.style):
		out.append(contract_warning(sheet_row, "Style", "expected check, event or timeline, got %s" % data.style))
	for role: String in data.roles:
		if not ROLES.has(role):
			out.append(contract_warning(sheet_row, "Roles", "unknown role %s" % role))
	if data.required_roles.has("Leader"):
		out.append(contract_warning(sheet_row, "Roles", "Leader cannot be required"))
	if data.required_roles.size() > REQUIRED_CAP:
		out.append(contract_warning(sheet_row, "Roles", "at most %d required roles, got %d" % [REQUIRED_CAP,
			data.required_roles.size()]))
	if data.max_mercs > 0 and data.max_mercs < 1 + data.required_roles.size():
		out.append(contract_warning(sheet_row, "Roles", "required roles need %d mercs, Max Mercs is %d" % [
			1 + data.required_roles.size(), data.max_mercs]))
	if data.target != "" and not _has_prefix(data.target, TARGET_PREFIXES):
		out.append(contract_warning(sheet_row, "Target", "expected npc:, monster: or random:, got %s" % data.target))
	elif data.target != "":
		out.append_array(_target_warnings(data.target, sheet_row))
	if data.style == "timeline" and data.completion != "":
		var timeline: String = _timeline_reason(data.completion, data.roles)
		if timeline != "":
			out.append(contract_warning(sheet_row, "Completion", "timeline: %s" % timeline))
	elif not completion_ok(data.completion):
		out.append(contract_warning(sheet_row, "Completion",
			"expected check:<name>, event:<name> or a timeline, got %s" % data.completion))
	if data.completion.begins_with(CheckStore.PREFIX) and completion_ok(data.completion) \
			and not CheckStore.has_row(CheckStore.bare_name(data.completion)):
		out.append(contract_warning(sheet_row, "Completion",
			"no Checks.tsv row named %s" % CheckStore.bare_name(data.completion)))
	if data.time_minutes < 0:
		out.append(contract_warning(sheet_row, "Time", "expected 0 or more minutes, got %d" % data.time_minutes))
	for token: String in TsvReader.split_field(data.consequence):
		if not CheckSheet.consequence_token_ok(token):
			out.append(contract_warning(sheet_row, "Consequence", "bad token %s" % token))
	var event_name: String = ""
	if data.completion.begins_with("event:"):
		event_name = data.completion.trim_prefix("event:").strip_edges()
	if event_name != "":
		var reason: String = EventConfig.validate(event_name, data.event_config)
		if reason != "":
			out.append(contract_warning(sheet_row, "Event Config", reason))
	elif data.event_config != "":
		out.append(contract_warning(sheet_row, "Event Config", "set without an event completion"))
	return out


#A Target cell that fails to parse; for a monster cell also a creature type, pick or pick-type mismatch the
#sheets do not know, since each of those builds a merc foe with no knowledge boost.
static func _target_warnings(cell: String, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var spec: Dictionary = ContractTarget.parse(cell)
	if not bool(spec.get("ok", false)):
		out.append(contract_warning(sheet_row, "Target", str(spec.get("error", ""))))
		return out
	if str(spec.get("source", "")) != ContractTarget.SOURCE_MONSTER:
		return out
	var type_name: String = str(spec.get("type", ""))
	var pick: String = str(spec.get("pick", ""))
	var any_type: bool = type_name.to_lower() == ContractTarget.PICK_ALL
	if not any_type:
		if not _creature_type_known(type_name):
			out.append(contract_warning(sheet_row, "Target", "unknown creature type %s" % type_name))
		elif MonsterSheet.defs_of_type(type_name).is_empty():
			out.append(contract_warning(sheet_row, "Target", "no Monsters.tsv kind of type %s" % type_name))
	if pick.to_lower() == ContractTarget.PICK_ALL:
		return out
	var named: MonsterDef = MonsterSheet.def_named(pick)
	if named == null:
		out.append(contract_warning(sheet_row, "Target", "no Monsters.tsv kind named %s" % pick))
	elif not any_type and not named.has_type(type_name):
		out.append(contract_warning(sheet_row, "Target", "%s is no %s" % [named.kind, type_name]))
	return out


#True for any type while Types.tsv holds no creature type, as MonsterRowParser reads it.
static func _creature_type_known(type_name: String) -> bool:
	if DataManager.creature_types.is_empty():
		return true
	for known: String in DataManager.creature_types:
		if known.to_lower() == type_name.strip_edges().to_lower():
			return true
	return false


#The TimelineGrammar reason, else the first step role outside Leader, Support and the row's listed roles.
static func _timeline_reason(cell: String, roles: Array[String] = []) -> String:
	var reason: String = TimelineGrammar.error(cell)
	if reason != "":
		return reason
	var allowed: Array[String] = ["Leader", "Support"]
	for role: String in roles:
		if ROLES.has(role) and not allowed.has(role):
			allowed.append(role)
	for item: Variant in TimelineGrammar.parse(cell):
		var step: TimelineGrammar.Step = item
		if step.role != "" and not allowed.has(step.role):
			return "step %s role %s is not a contract role" % [step.id, step.role]
	return ""


static func _level_warnings(data: ContractData, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var ends: Dictionary = {"Level Min": data.level_min, "Level Max": data.level_max}
	for column: String in ends:
		var value: int = int(ends[column])
		if value < 0 or value > LEVEL_CAP:
			out.append(contract_warning(sheet_row, column, "expected 0 to %d, got %d" % [LEVEL_CAP, value]))
	if data.level_max > 0 and data.level_min > data.level_max:
		out.append(contract_warning(sheet_row, "Level Min", "%d is above Level Max %d" % [data.level_min, data.level_max]))
	return out


#A blank Max Mercs reads as default_max_mercs for the min check, since ContractGenerator clamps min to it.
static func _merc_count_warnings(data: ContractData, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var ends: Dictionary = {"Min Mercs": data.min_mercs, "Max Mercs": data.max_mercs}
	for column: String in ends:
		var value: int = int(ends[column])
		if value != 0 and (value < 1 or value > MERC_CAP):
			out.append(contract_warning(sheet_row, column, "expected 1 to %d, got %d" % [MERC_CAP, value]))
	var high: int = data.max_mercs if data.max_mercs > 0 else ContractLibrary.config().default_max_mercs
	if data.min_mercs > 0 and data.min_mercs > high:
		out.append(contract_warning(sheet_row, "Min Mercs", "%d is above Max Mercs %d" % [data.min_mercs, high]))
	return out


static func _difficulty_range_warnings(data: ContractData, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var ends: Dictionary = {"Difficulty Min": data.difficulty_min, "Difficulty Max": data.difficulty_max}
	for column: String in ends:
		var value: float = float(ends[column])
		if value != 0.0 and not half_step_ok(value):
			out.append(contract_warning(sheet_row, column, "expected 0.5 to 5 in steps of 0.5, got %s" % str(value)))
	if (data.difficulty_min == 0.0) != (data.difficulty_max == 0.0):
		var blank: String = "Difficulty Min" if data.difficulty_min == 0.0 else "Difficulty Max"
		out.append(contract_warning(sheet_row, blank, "blank while the other end of the range is set"))
	elif data.difficulty_min > data.difficulty_max:
		out.append(contract_warning(sheet_row, "Difficulty Min",
			"%s is above Difficulty Max %s" % [str(data.difficulty_min), str(data.difficulty_max)]))
	return out


#The Issuer cell may list several names; each is checked. A place must be a nation. An org Issuer is checked only
#once Organizations.tsv has rows.
static func _issuer_warnings(data: ContractData, sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var names: Array[String] = TsvReader.split_field(data.issuer)
	if names.is_empty():
		names.append(data.issuer)
	match data.issuer_type:
		"":
			pass
		"person":
			for name: String in names:
				if not PERSON_ISSUERS.has(name):
					out.append(contract_warning(sheet_row, "Issuer",
						"expected Commoner, Aristocrat, Mercenary or Noble, got %s" % name))
		"place":
			for name: String in names:
				if not _loc_ok(name):
					out.append(contract_warning(sheet_row, "Issuer", "unknown location %s" % name))
				elif (DataManager.locations[name] as LocationData).location_type != NATION_TYPE:
					out.append(contract_warning(sheet_row, "Issuer", "issuer %s is not a nation" % name))
		"org":
			if not DataManager.organization_rows.is_empty():
				for name: String in names:
					if not _org_ok(name):
						out.append(contract_warning(sheet_row, "Issuer", "unknown organization %s" % name))
		_:
			out.append(contract_warning(sheet_row, "Issuer Type",
				"expected person, place or org, got %s" % data.issuer_type))
	return out


static func _has_prefix(text: String, prefixes: Array[String]) -> bool:
	for prefix: String in prefixes:
		if text.begins_with(prefix):
			return true
	return false


static func _terrain_odds_warnings(odds: Array[Dictionary], sheet_row: int) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var edge: int = 0
	for entry: Dictionary in odds:
		var name: String = String(entry.get("area", ""))
		var percent: int = int(entry.get("percent", -1))
		if seen.has(name):
			out.append(contract_warning(sheet_row, "Terrain Odds", "duplicate area %s" % name))
		seen[name] = true
		var start: int = edge
		if percent >= 1:
			edge += mini(percent, 100)
		var area: Dictionary = DataManager.get_area_by_name(name)
		#A name that is no Area row but an Environments tag draws among the tagged rows.
		if area.is_empty():
			if ContractTerrain.tagged(name).is_empty():
				out.append(contract_warning(sheet_row, "Terrain Odds", "unknown area %s" % name))
				continue
		else:
			var area_type: String = String(area.get("type", ""))
			#The terrain draw skips a TBD row, so it gets no warning.
			if area_type == "TBD":
				continue
			if not ContractTerrain.odds_allowed(area):
				out.append(contract_warning(sheet_row, "Terrain Odds", "area %s of type %s cannot be forced" % [name, area_type]))
				continue
		if percent < 1 or percent > 100:
			out.append(contract_warning(sheet_row, "Terrain Odds",
				"expected 1 to 100 for %s, got %d" % [name, percent]))
		elif start >= 100:
			out.append(contract_warning(sheet_row, "Terrain Odds", "%s never draws: the entries before it fill 100" % name))
	return out


static func validate_event(data: EventData, row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var sheet_row: int = int(row.get("_row", 0))
	var stat_ok: Callable = _stat_ok.bind(_stat_var_names())
	if data.event_type != "Primary" and data.event_type != "Mishap" and data.event_type != "Secondary":
		out.append(event_warning(sheet_row, "Event Type",
			"expected Primary, Mishap or Secondary, got %s" % data.event_type))
	out.append_array(_name_warnings(data.possible_contracts, _contract_type_exists, "Events.tsv",
		sheet_row, "Possible Contracts", "contract type"))
	out.append_array(_name_warnings(data.check_stats, stat_ok, "Events.tsv", sheet_row,
		"Check Stats", "stat"))
	out.append_array(_name_warnings(data.circumstances, _circ_ok, "Events.tsv", sheet_row,
		"Circumstances", "circumstance"))
	out.append_array(_name_warnings(data.knowledges, _know_ok, "Events.tsv", sheet_row,
		"Knowledges", "knowledge"))
	out.append_array(_name_warnings(data.tools, _tool_prefix_exists, "Events.tsv", sheet_row, "Tools", "tool"))
	out.append_array(_name_warnings(data.possible_locations, _loc_ok, "Events.tsv", sheet_row,
		"Possible Locations", "location"))
	if data.is_battle():
		if data.enemy == "":
			out.append(event_warning(sheet_row, "Enemy", "Battle event has no enemy"))
		if data.enemy_counter == "":
			out.append(event_warning(sheet_row, "Enemy Counter", "Battle event has no enemy counter"))
		if data.map_rule == "":
			out.append(event_warning(sheet_row, "Map", "Battle event has no map rule"))
		elif data.map_rule != "Location" and data.map_rule != "Cavern" and data.map_rule != "Dungeon":
			var interior: bool = data.map_rule.begins_with(ContractTerrain.INTERIOR_PREFIX)
			var area_name: String = data.map_rule.substr(ContractTerrain.INTERIOR_PREFIX.length()) if interior else ""
			if not interior:
				out.append(event_warning(sheet_row, "Map", "expected Location, Cavern, Dungeon or Interior:<area>, got %s" % data.map_rule))
			elif DataManager.get_area_by_name(area_name).is_empty():
				out.append(event_warning(sheet_row, "Map", "unknown area %s" % area_name))
	return out


#One warning per name the lookup rejects, all under the same sheet column.
static func _name_warnings(names: Array, exists_fn: Callable, sheet: String, sheet_row: int,
		column: String, label: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in names:
		if not exists_fn.call(name):
			out.append(warning(sheet, sheet_row, column, "unknown %s %s" % [label, name]))
	return out


#One warning per rejected boost key; the Contracts.tsv column carries the boost percent.
static func _boost_warnings(boosts: Dictionary, exists_fn: Callable, sheet_row: int,
		column_kind: String, label: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in boosts:
		if not exists_fn.call(name):
			out.append(contract_warning(sheet_row, "%d%% %s" % [int(boosts[name]), column_kind],
				"unknown %s %s" % [label, name]))
	return out


static func warning(sheet: String, sheet_row: int, column: String, detail: String) -> String:
	return "ContractResourceBuilder: %s row %d column %s: %s" % [sheet, sheet_row, column, detail]


#Areas.tsv Environments keys and the contract-hosting Locations rows whose resolved Environments no Area row covers.
static func area_warnings() -> Array[String]:
	var out: Array[String] = []
	var known: Dictionary = {}
	for key: String in DataManager.locations:
		var loc: LocationData = DataManager.locations[key] as LocationData
		if loc != null:
			known[loc.environment.strip_edges().to_lower()] = true
	for area: Dictionary in DataManager.areas_pool:
		if not ContractTerrain.drawable(area):
			continue
		for env: String in (area.get("environments", {}) as Dictionary):
			if not known.has(env):
				out.append(area_warning("Areas.tsv row %d Environments: unknown environment %s"
					% [int(area.get("row", 0)), env]))
	for key: String in DataManager.locations:
		var loc: LocationData = DataManager.locations[key] as LocationData
		if loc == null or not loc.hosts_contracts():
			continue
		for env_name: String in ContractTerrain.terrain_environments(loc):
			if not _env_drawn(env_name):
				out.append(area_warning("Locations.tsv: %s Environment %s is named by no Areas.tsv row"
					% [loc.location_name, env_name]))
	return out


static func area_warning(detail: String) -> String:
	return "ContractResourceBuilder: %s" % detail


static func _env_drawn(env_name: String) -> bool:
	var env: String = env_name.to_lower()
	for area: Dictionary in DataManager.areas_pool:
		if ContractTerrain.drawable(area) and int((area.get("environments", {}) as Dictionary).get(env, 0)) > 0:
			return true
	return false


static func contract_warning(sheet_row: int, column: String, detail: String) -> String:
	return warning("Contracts.tsv", sheet_row, column, detail)


static func event_warning(sheet_row: int, column: String, detail: String) -> String:
	return warning("Events.tsv", sheet_row, column, detail)


#The name lookups both sheet validators share; stat_names is bound once per row.
static func _stat_ok(n: String, stat_names: Dictionary) -> bool:
	return stat_names.has(ContractModifiers.stat_key(n))


static func _circ_ok(n: String) -> bool:
	return ConstCircumstances.DATA.has(n)


static func _know_ok(n: String) -> bool:
	return DataManager.knowledges.has(n)


static func _loc_ok(n: String) -> bool:
	return DataManager.locations.has(n)


static func _org_ok(n: String) -> bool:
	for row: Dictionary in DataManager.organization_rows:
		if String(row.get("Name", "")) == n:
			return true
	return false


static func _stat_var_names() -> Dictionary:
	var out: Dictionary = {}
	for stat_def: Dictionary in DataManager.stat_definitions:
		out[String(stat_def["var_name"])] = true
	return out


static func _tool_prefix_exists(name: String) -> bool:
	if name == "":
		return false
	for key: String in DataManager.tools:
		if key.begins_with(name):
			return true
	return false


static func _tradition_exists(name: String) -> bool:
	var lower: String = name.to_lower()
	for key: String in DataManager.traditions:
		if key.to_lower() == lower:
			return true
	return false


static func _contract_type_exists(name: String) -> bool:
	for rows: Array[Dictionary] in [DataManager.contract_rows, DataManager.contract_rows_old]:
		for row: Dictionary in rows:
			if String(row.get("Contract Type", "")) == name:
				return true
	return false
