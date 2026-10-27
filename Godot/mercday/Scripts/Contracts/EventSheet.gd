class_name EventSheet extends RefCounted

#The Events.tsv cell grammar the contract builder writes a new Mishap row with; the twin of CheckSheet.

const NAME := 0
const TYPE := 1
const TRIGGER := 2
const STATS := 3
const CIRCUMSTANCES := 4
const KNOWLEDGES := 5
const TOOLS := 6
const FORMULA := 7
const CONTRACTS := 8
const LOCATIONS := 9
const ENEMY := 10
const COUNTER := 11
const MAP := 12
const WIDTH := 13
const HEADER: Array[String] = ["Event Name", "Event Type", "Trigger", "Check Stats", "Circumstances", "Knowledges",
	"Tools", "Success Formula", "Possible Contracts", "Possible Locations", "Enemy", "Enemy Counter", "Map"]
const LIST_SEP := ", "
const TYPE_MISHAP := "Mishap"
const TRIGGER_RESPITE: String = RestSystem.KIND_RESPITE + ":" + EventTrigger.WILDERNESS
const FORMULA_BATTLE := "Battle"
const RESOLVER_NAMES: Array[String] = ["Battle", "Chase", "Competition"]
const RESERVED_PREFIXES: Array[String] = ["check:", "timeline:"]
const NAME_MAX := 40
const NONE_TEXT := "(none)"
const FORMULA_TOKEN := "(team|target|location)\\.([a-z_]+)"


static func blank_row() -> Array[String]:
	var out: Array[String] = []
	for _i: int in range(WIDTH):
		out.append("")
	return out


static func format_names(names: Array[String]) -> String:
	var parts: PackedStringArray = []
	for entry: String in names:
		var trimmed: String = entry.strip_edges()
		if trimmed != "":
			parts.append(trimmed)
	return LIST_SEP.join(parts)


#Circumstance entries arrive as "Name (Stat)"; Possible Contracts is filled from the draft at write time.
static func mishap_row(event_name: String, respite: bool, stats: Array[String], circumstances: Array[String],
		knowledges: Array[String], tools: Array[String], formula: String) -> Array[String]:
	var out: Array[String] = blank_row()
	out[NAME] = event_name.strip_edges()
	out[TYPE] = TYPE_MISHAP
	out[TRIGGER] = TRIGGER_RESPITE if respite else ""
	out[STATS] = format_names(stats)
	out[CIRCUMSTANCES] = format_names(circumstances)
	out[KNOWLEDGES] = format_names(knowledges)
	out[TOOLS] = format_names(tools)
	out[FORMULA] = formula.strip_edges()
	return out


static func name_reason(event_name: String) -> String:
	var trimmed: String = event_name.strip_edges()
	if trimmed == "":
		return "Mishap Name is empty"
	for i: int in range(trimmed.length()):
		var code: int = trimmed.unicode_at(i)
		if code < 32 or code > 126:
			return "Mishap Name must be ASCII"
	if trimmed.length() > NAME_MAX:
		return "Mishap Name is longer than %d" % NAME_MAX
	var lowered: String = trimmed.to_lower()
	for prefix: String in RESERVED_PREFIXES:
		if lowered.begins_with(prefix):
			return "Mishap Name %s is reserved" % trimmed
	return ""


#Parse only: the team, target and location tokens read as numbers, and any other identifier still parses.
static func formula_reason(formula: String) -> String:
	var trimmed: String = formula.strip_edges()
	if trimmed == "":
		return ""
	for resolver: String in RESOLVER_NAMES:
		if trimmed.to_lower() == resolver.to_lower():
			return "Success Formula %s is a resolver name" % trimmed
	var tokens: RegEx = RegEx.create_from_string(FORMULA_TOKEN)
	var probe: Expression = Expression.new()
	if probe.parse(tokens.sub(trimmed, "0.0", true)) != OK:
		return "Success Formula does not parse: %s" % probe.get_error_text()
	return ""


static func summary(cells: Array[String]) -> Array[String]:
	var out: Array[String] = ["Type: %s" % _cell(cells, TYPE)]
	var trigger: String = _cell(cells, TRIGGER)
	if trigger != "":
		out.append("Trigger: %s" % trigger)
	var stats: String = _cell(cells, STATS)
	out.append("Stats: %s" % (stats if stats != "" else NONE_TEXT))
	var optional: Dictionary = {CIRCUMSTANCES: "Circumstances", KNOWLEDGES: "Knowledges", TOOLS: "Tools",
		FORMULA: "Formula"}
	for column: int in optional:
		var cell: String = _cell(cells, column)
		if cell != "":
			out.append("%s: %s" % [String(optional[column]), cell])
	var contracts: String = _cell(cells, CONTRACTS)
	out.append("Contracts: %s" % (contracts if contracts != "" else NONE_TEXT))
	return out


static func _cell(cells: Array[String], column: int) -> String:
	return cells[column].strip_edges() if column < cells.size() else ""
