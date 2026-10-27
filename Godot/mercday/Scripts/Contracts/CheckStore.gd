class_name CheckStore
extends RefCounted

#Checks.tsv rows for Style check contracts: lookup, parsing and stand-in events.

const PREFIX := "check:"

#Test hook: test_rows replaces DataManager.check_rows while non-empty.
static var test_rows: Array[Dictionary] = []


static func rows() -> Array[Dictionary]:
	if not test_rows.is_empty():
		return test_rows
	return DataManager.check_rows


static func bare_name(name: String) -> String:
	return name.strip_edges().trim_prefix(PREFIX).strip_edges()


#Exact Check Name first, then case-insensitive; the first row in file order wins. Callers must not write to it.
static func find(name: String) -> Dictionary:
	var bare: String = bare_name(name)
	if bare == "":
		return {}
	var all: Array[Dictionary] = rows()
	for row: Dictionary in all:
		if _cell(row, CheckSheet.NAME) == bare:
			return row
	var lower: String = bare.to_lower()
	for row: Dictionary in all:
		if _cell(row, CheckSheet.NAME).to_lower() == lower:
			return row
	return {}


static func has_row(name: String) -> bool:
	return not find(name).is_empty()


static func is_check_name(name: String) -> bool:
	return name.begins_with(PREFIX) and has_row(name)


static func parse(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	var time: int = CheckSheet.parse_time(_cell(row, CheckSheet.TIME))
	return {
		"name": _cell(row, CheckSheet.NAME),
		"attributes": TsvReader.split_field(_cell(row, CheckSheet.ATTRIBUTES)),
		"circumstances": CheckSheet.parse_entries(_cell(row, CheckSheet.CIRCUMSTANCES)),
		"knowledges": CheckSheet.parse_entries(_cell(row, CheckSheet.KNOWLEDGES)),
		"tools": CheckSheet.parse_entries(_cell(row, CheckSheet.TOOLS)),
		"traditions": CheckSheet.parse_entries(_cell(row, CheckSheet.TRADITIONS), "value"),
		"multiplier": CheckSheet.parse_multiplier(_cell(row, CheckSheet.MULTIPLIER)),
		"time": time,
		"minutes": time if time > 0 else CheckSheet.TIME_DEFAULT,
		"opposed": CheckSheet.parse_opposed(_cell(row, CheckSheet.OPPOSED)),
		"opposed_check": _cell(row, CheckSheet.OPPOSED_CHECK),
		"consequence": CheckSheet.parse_consequence(_cell(row, CheckSheet.CONSEQUENCE)),
		"consequence_scopes": CheckSheet.parse_consequence_scopes(_cell(row, CheckSheet.CONSEQUENCE)),
		"unsavory": CheckSheet.parse_unsavory(_cell(row, CheckSheet.UNSAVORY)),
	}


#"" unless the row is opposed by a named check that known (name -> bool) does not find; a name on an unopposed row
#is ignored.
static func opposed_reason(parsed: Dictionary, known: Callable) -> String:
	var rival: String = String(parsed.get("opposed_check", "")).strip_edges()
	if not bool(parsed.get("opposed", false)) or rival in ["", CheckSheet.MODE_NO, CheckSheet.MODE_SAME]:
		return ""
	return "" if bool(known.call(rival)) else "no Checks.tsv row named %s" % rival


#The Unsavory percent a check runs under: the highest of the contract's, the row's and the timeline step's.
static func effective_unsavory(parsed: Dictionary, contract: ContractData, step: int = 0) -> int:
	var own: int = int(parsed.get("unsavory", 0))
	return maxi(maxi(own, contract.unsavory if contract != null else 0), step)


#The rival's check name for the log: the Opposed Check row it rolls, "same" for a blank name, or the opposed_reason
#text naming a missing row (the rival then rolls the same check).
static func rival_name(parsed: Dictionary) -> String:
	var reason: String = opposed_reason(parsed, has_row)
	if reason != "":
		return reason
	var other: Dictionary = find(String(parsed.get("opposed_check", "")))
	return _cell(other, CheckSheet.NAME) if not other.is_empty() else CheckSheet.MODE_SAME


#A fresh Primary EventData named as passed (prefix added when missing); null when no row has the name.
static func stand_in(name: String) -> EventData:
	var parsed: Dictionary = parse(find(name))
	if parsed.is_empty():
		return null
	var event := EventData.new()
	event.event_name = name if name.begins_with(PREFIX) else PREFIX + name
	event.event_type = "Primary"
	event.check_stats.assign(parsed["attributes"])
	event.circumstances.assign(entry_names(parsed["circumstances"]))
	event.knowledges.assign(entry_names(parsed["knowledges"]))
	event.tools.assign(entry_names(parsed["tools"]))
	event.success_formula = ""
	event.fail_ends_contract = false
	return event


static func reset() -> void:
	test_rows = []
	CheckMath.forced_rival = null


static func _cell(row: Dictionary, column: int) -> String:
	return str(row.get(CheckSheet.HEADER[column], "")).strip_edges()


static func entry_names(entries: Array) -> Array:
	var out: Array = []
	for entry: Dictionary in entries:
		out.append(String(entry.get("name", "")))
	return out
