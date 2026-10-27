@tool
class_name ContractRowCheck extends RefCounted

#The rules a ContractDraft must pass before ContractRowWriter.write writes any row; check() names the first refusal.

const ORG_ISSUER: String = ContractRowWriter.ORG_ISSUER
const CHECK_STYLE: String = ContractRowWriter.CHECK_STYLE
const CHECK_PREFIX: String = ContractRowWriter.CHECK_PREFIX
const EVENT_STYLE: String = ContractRowWriter.EVENT_STYLE
const EVENT_PREFIX: String = ContractRowWriter.EVENT_PREFIX
const EVENT_COMPLETION_EXPECTED: String = ContractRowWriter.EVENT_COMPLETION_EXPECTED
const TIMELINE_STYLE: String = ContractRowWriter.TIMELINE_STYLE
const CHECK_GONE: String = "Check %s is no longer in Checks.tsv"
const CHECK_EXISTS: String = "Check %s already exists in Checks.tsv"
const NAME_EMPTY: String = "Contract Name is empty"
const TYPE_EMPTY: String = "Contract Type is empty"
const ISSUER_EMPTY: String = "Issuer is empty"
const ORG_INVALID: String = "Issuer %s is not a valid organization name"
const COMPLETION_EMPTY: String = "Completion is empty: Style check needs a check"
const CHECK_NAME_EMPTY: String = "Check Name is empty"
const CHECK_COMPLETION_EXPECTED: String = "Completion: expected check:<name> under Style check, got %s"
const EVENT_COMPLETION_EMPTY: String = "Completion is empty: Style event needs an event"
const TIME_NEGATIVE: String = "Time must be 0 or more minutes"
const TIMELINE_COMPLETION_EMPTY: String = "Completion is empty: Style timeline needs at least 2 steps"
const TIMELINE_ROLE: String = "Completion: step %s role %s is not a role of this contract"
const TIMELINE_TIME: String = "Time is set but Style is timeline"
const TIMELINE_CONSEQUENCE: String = "Consequence is set but Style is timeline"
const CHECK_BUILT_TWICE: String = "Check %s is built twice"
const MISHAP_EXISTS: String = "Mishap %s already exists in Events.tsv"
const MISHAP_BUILT_TWICE: String = "Mishap %s is built twice"
#Every contract may name these two roles; the others come from draft.roles.
const IMPLIED_ROLES: Array[String] = ["Leader", "Support"]
#The contract .tres takes the name's file stem, and Windows refuses these characters and these device names in it.
const FILE_NAME_FORBIDDEN: String = "\\/:*?<>|"
const RESERVED_STEM: String = "(?i)^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$"


#"" when the draft can be written, else the first reason. Names, types and issuers are read trimmed, as TsvReader
#reads the cells back.
static func check(draft: ContractDraft) -> String:
	var title: String = draft.contract_name.strip_edges()
	if title == "":
		return NAME_EMPTY
	var length: int = ContractDraft.name_length(title)
	if length > ContractDraft.NAME_MAX:
		return "Contract Name is %d characters; the limit is %d" % [length, ContractDraft.NAME_MAX]
	var file_reason: String = _file_name_reason(title)
	if file_reason != "":
		return file_reason
	if draft.contract_type.strip_edges() == "":
		return TYPE_EMPTY
	if not ContractBuilderData.ISSUER_TYPES.has(draft.issuer_type):
		return "Issuer Type must be %s" % _choices(ContractBuilderData.ISSUER_TYPES)
	var issuers: Array[String] = ContractDraft.issuer_list(draft.issuer)
	if issuers.is_empty():
		return ISSUER_EMPTY
	if draft.issuer_type == ORG_ISSUER:
		for org: String in issuers:
			if not ContractDraft.org_name_valid(org):
				return ORG_INVALID % org
	if not ContractDataValidator.STYLES.has(draft.style):
		return "Style must be %s" % _choices(ContractDataValidator.STYLES)
	if draft.level_min > draft.level_max:
		return "Level Min %d is above Level Max %d" % [draft.level_min, draft.level_max]
	if draft.difficulty_min > draft.difficulty_max:
		return "Difficulty Min %.1f is above Difficulty Max %.1f" % [draft.difficulty_min, draft.difficulty_max]
	var merc_reason: String = _merc_reason(draft)
	if merc_reason != "":
		return merc_reason
	var other: String = collision(draft)
	if other != "":
		return "Contract Name %s has the same file name as the row %s" % [title, other]
	var header: Array[String] = ContractBuilderData.header()
	if header.is_empty():
		return "cannot read the header of %s" % ContractBuilderData.contracts_path
	var cells: Array[String] = draft.row_cells(header)
	for i: int in range(cells.size()):
		var one: Array[String] = [cells[i]]
		var bad: String = TsvRowWriter.check_cells(one, 1)
		if bad != "":
			return "%s %s" % [header[i], bad.trim_prefix("cell 0 ")]
	for i: int in range(draft.descriptions.size()):
		var text: String = draft.descriptions[i]
		if text.strip_edges() == "":
			continue
		var pair: Array[String] = [title, text]
		var bad: String = TsvRowWriter.check_cells(pair, 2)
		if bad != "":
			return "Description %d %s" % [i + 1, bad.trim_prefix("cell 1 ")]
	var sheet_reason: String = _sheet_reason(ContractBuilderData.descriptions_path,
		ContractBuilderData.DESCRIPTIONS_HEADER)
	if sheet_reason == "" and (ContractRowWriter.pending_check(draft)
			or not ContractRowWriter.pending_timeline_checks(draft).is_empty()
			or not ContractRowWriter.pending_opposed_checks(draft).is_empty() or not draft.edited_checks.is_empty()):
		sheet_reason = _sheet_reason(ContractBuilderData.checks_path, CheckSheet.HEADER)
	if sheet_reason == "" and not ContractRowWriter.pending_timeline_mishaps(draft).is_empty():
		sheet_reason = _sheet_reason(ContractBuilderData.events_path, EventSheet.HEADER)
	if sheet_reason != "":
		return sheet_reason
	var rule_reason: String = _check_reason(draft)
	if rule_reason != "":
		return rule_reason
	rule_reason = _edit_reason(draft)
	if rule_reason != "":
		return rule_reason
	rule_reason = _opposed_reason(draft)
	if rule_reason != "":
		return rule_reason
	rule_reason = _event_reason(draft)
	if rule_reason != "" or draft.style != TIMELINE_STYLE:
		return rule_reason
	rule_reason = _timeline_reason(draft)
	if rule_reason != "":
		return rule_reason
	return _mishap_reason(draft)


#A set Min Mercs or Max Mercs must be 1..MERC_CAP, and min may not pass max when both are set; 0 is blank.
static func _merc_reason(draft: ContractDraft) -> String:
	var cap: int = ContractDataValidator.MERC_CAP
	var ends: Dictionary = {"Min Mercs": draft.merc_min, "Max Mercs": draft.merc_max}
	for column: String in ends:
		var value: int = int(ends[column])
		if value != 0 and (value < 1 or value > cap):
			return "%s must be 1 to %d, got %d" % [column, cap, value]
	var high: int = draft.merc_max if draft.merc_max > 0 else ContractLibrary.config().default_max_mercs
	if draft.merc_min > high:
		return "Min Mercs %d is above Max Mercs %d" % [draft.merc_min, high]
	return ""


#The first row other than the source row whose file stem matches the draft name's, compared without case as
#ContractResourceBuilder.build_all compares them; "" when there is none.
static func collision(draft: ContractDraft) -> String:
	var stem: String = _stem(draft.contract_name)
	var skipped: bool = draft.source_name == ""
	for row: Dictionary in ContractBuilderData.contract_rows():
		if not skipped and String(row.get("Contract Name", "")) == draft.source_name:
			skipped = true
			continue
		var other: String = ContractResourceBuilder.row_name(row)
		if _stem(other) == stem:
			return other
	return ""


#The Descriptions, Checks and Events writes place cells by column position, so check() refuses a sheet one of them
#cannot write, or one whose trimmed header is not exactly header, before the Contracts.tsv row is written.
static func _sheet_reason(path: String, header: Array[String]) -> String:
	var table: Dictionary = TsvRowWriter.read_table(path)
	if not bool(table["ok"]):
		return "cannot write %s: %s" % [path.get_file(), String(table["error"])]
	var lines: PackedStringArray = table["lines"]
	var titles: Array[String] = []
	for cell: String in lines[0].split(TsvRowWriter.TAB):
		titles.append(cell.strip_edges())
	if titles != header:
		return "cannot write %s: its header must be exactly %s" % [path.get_file(), ", ".join(PackedStringArray(header))]
	return ""


#The check rules after the others: Style check needs a Completion, a check Completion needs Style check, and a
#check row needs CheckSheet.WIDTH writable cells and a name Checks.tsv does not hold yet, compared without letter case.
static func _check_reason(draft: ContractDraft) -> String:
	var completion: String = draft.completion.strip_edges()
	if draft.style == CHECK_STYLE and completion == "":
		return COMPLETION_EMPTY
	#An event: Completion under Style check is left to the event rules.
	if draft.style == CHECK_STYLE and not completion.begins_with(EVENT_PREFIX):
		if not completion.begins_with(CHECK_PREFIX):
			return CHECK_COMPLETION_EXPECTED % completion
		if completion.trim_prefix(CHECK_PREFIX).strip_edges() == "":
			return COMPLETION_EMPTY
	if completion.begins_with(CHECK_PREFIX) and draft.style != CHECK_STYLE:
		return "Completion names a check but Style is %s" % (draft.style if draft.style != "" else "blank")
	if draft.check_row.is_empty():
		return ""
	var bad: String = TsvRowWriter.check_cells(draft.check_row, CheckSheet.WIDTH)
	if bad != "":
		return "Check row: %s" % bad
	var check_name: String = draft.check_row[CheckSheet.NAME].strip_edges()
	if check_name == "":
		return CHECK_NAME_EMPTY
	if _taken_names(draft).has(check_name.to_lower()):
		return CHECK_EXISTS % check_name
	return ""


#The event rules after the check rules: Style event needs an event:<name> Completion, an event Completion needs Style
#event, and Event Config must suit the event; an event name Events.tsv does not hold yet passes.
static func _event_reason(draft: ContractDraft) -> String:
	var completion: String = draft.completion.strip_edges()
	var style: String = draft.style if draft.style != "" else "blank"
	if draft.style == EVENT_STYLE:
		if completion != "" and not completion.begins_with(EVENT_PREFIX):
			return EVENT_COMPLETION_EXPECTED % completion
		var event: String = completion.trim_prefix(EVENT_PREFIX).strip_edges()
		if event == "":
			return EVENT_COMPLETION_EMPTY
		var config_reason: String = EventConfig.validate(event, draft.event_config)
		if config_reason != "":
			return "Event Config: %s" % config_reason
	elif completion.begins_with(EVENT_PREFIX):
		return "Completion names an event but Style is %s" % style
	elif draft.event_config.strip_edges() != "":
		return "Event Config is set but Style is %s" % style
	if draft.time < 0:
		return TIME_NEGATIVE
	for token: String in TsvReader.split_field(draft.consequence):
		if not CheckSheet.consequence_token_ok(token):
			return "Consequence: bad token %s" % token
	return ""


#The timeline rules after the event rules: a Completion that TimelineGrammar accepts, step roles of this contract,
#blank row Time and Consequence, and pending rows a step names that are writable, new to Checks.tsv and built once.
#Unknown event and check names pass, as under Style event.
static func _timeline_reason(draft: ContractDraft) -> String:
	if draft.completion.strip_edges() == "":
		return TIMELINE_COMPLETION_EMPTY
	var grammar: String = TimelineGrammar.error(draft.completion)
	if grammar != "":
		return "Completion: %s" % grammar
	var allowed: Array[String] = IMPLIED_ROLES.duplicate()
	for role: String in draft.roles:
		if ContractDataValidator.ROLES.has(role) and not allowed.has(role):
			allowed.append(role)
	for item: Variant in TimelineGrammar.parse(draft.completion):
		var step: TimelineGrammar.Step = item
		if step.role != "" and not allowed.has(step.role):
			return TIMELINE_ROLE % [step.id, step.role]
	if draft.time > 0:
		return TIMELINE_TIME
	if draft.consequence.strip_edges() != "":
		return TIMELINE_CONSEQUENCE
	var named: Array[String] = ContractRowWriter.step_names(draft, CHECK_STYLE)
	var rows: Array = draft.timeline_checks.filter(func(row: Variant) -> bool:
		return named.has(ContractRowWriter.pending_name(row)))
	var built: Array[String] = []
	return _rows_reason(rows, CheckSheet.WIDTH, "Check", CHECK_EXISTS, CHECK_BUILT_TWICE, _taken_names(draft), built)


#The mishap rules after the timeline rules: each pending Events.tsv row is writable, new to Events.tsv under any Event
#Type and built once, compared without letter case. A mishap step without a pending row passes.
static func _mishap_reason(draft: ContractDraft) -> String:
	var pending: Array = ContractRowWriter.pending_timeline_mishaps(draft)
	if pending.is_empty():
		return ""
	var sheet: Array[String] = []
	for event_name: String in ContractBuilderData.event_names_all():
		sheet.append(event_name.to_lower())
	var built: Array[String] = []
	return _rows_reason(pending, EventSheet.WIDTH, "Mishap", MISHAP_EXISTS, MISHAP_BUILT_TWICE, sheet, built)


#The first refusal among rows: cells that are not width writable cells, or a name sheet or built already holds
#(lower case); built gains each name in turn. label opens the cell refusal.
static func _rows_reason(rows: Array, width: int, label: String, exists: String, twice: String, sheet: Array[String],
		built: Array[String]) -> String:
	for row: Variant in rows:
		var row_name: String = ContractRowWriter.pending_name(row)
		var cells: Array[String] = []
		cells.assign(row)
		var bad: String = TsvRowWriter.check_cells(cells, width)
		if bad != "":
			return "%s row %s: %s" % [label, row_name, bad]
		if sheet.has(row_name.to_lower()):
			return exists % row_name
		if built.has(row_name.to_lower()):
			return twice % row_name
		built.append(row_name.to_lower())
	return ""


#The edit rules: writable cells, a name, an original Checks.tsv still holds, and a new name no other sheet row, other
#edit or pending check of this draft takes (compared without letter case).
static func _edit_reason(draft: ContractDraft) -> String:
	if draft.edited_checks.is_empty():
		return ""
	var sheet: Array[String] = ContractBuilderData.check_names()
	var originals: Array = draft.edited_checks.keys()
	originals.sort()
	var news: Array[String] = []
	for original: Variant in originals:
		var cells: Array[String] = []
		cells.assign(draft.edited_checks[original])
		var bad: String = TsvRowWriter.check_cells(cells, CheckSheet.WIDTH)
		if bad != "":
			return "Check row %s: %s" % [original, bad]
		var new_name: String = cells[CheckSheet.NAME].strip_edges()
		if new_name == "":
			return CHECK_NAME_EMPTY
		if not sheet.has(String(original)):
			return CHECK_GONE % original
		for known: String in sheet:
			if known != String(original) and known.to_lower() == new_name.to_lower():
				return CHECK_EXISTS % new_name
		if news.has(new_name.to_lower()):
			return CHECK_BUILT_TWICE % new_name
		news.append(new_name.to_lower())
	for check_name: String in _pending_names(draft):
		if news.has(check_name.to_lower()):
			return CHECK_BUILT_TWICE % check_name
	return ""


#The opposed rules after the edit rules: each pending opposed row has writable cells, a name, and a name no sheet row,
#edit, pending check or other opposed row takes (compared without letter case).
static func _opposed_reason(draft: ContractDraft) -> String:
	var rows: Array = ContractRowWriter.pending_opposed_checks(draft)
	if rows.is_empty():
		return ""
	var built: Array[String] = []
	for check_name: String in _pending_names(draft):
		built.append(check_name.to_lower())
	return _rows_reason(rows, CheckSheet.WIDTH, "Check", CHECK_EXISTS, CHECK_BUILT_TWICE, _taken_names(draft), built)


#The trimmed names of the Style check row and the timeline check rows Confirm appends.
static func _pending_names(draft: ContractDraft) -> Array[String]:
	var out: Array[String] = []
	if ContractRowWriter.pending_check(draft):
		out.append(draft.check_row[CheckSheet.NAME].strip_edges())
	for row: Variant in ContractRowWriter.pending_timeline_checks(draft):
		out.append(ContractRowWriter.pending_name(row))
	return out


#The lower-case names a new check may not take: the Checks.tsv names an edit does not rename away, and every edit's
#new name.
static func _taken_names(draft: ContractDraft) -> Array[String]:
	var gone: Array[String] = []
	var out: Array[String] = []
	for original: Variant in draft.edited_checks:
		var new_name: String = ContractRowWriter.pending_name(draft.edited_checks[original]).to_lower()
		if new_name != String(original).to_lower():
			gone.append(String(original).to_lower())
		out.append(new_name)
	for known: String in ContractBuilderData.check_names():
		if not gone.has(known.to_lower()):
			out.append(known.to_lower())
	return out


static func _stem(title: String) -> String:
	return ContractResourceBuilder.file_stem(title.strip_edges()).to_lower()


#Windows reads the part of a file name before its first dot as the device name.
static func _file_name_reason(title: String) -> String:
	for i: int in range(title.length()):
		if FILE_NAME_FORBIDDEN.contains(title[i]):
			return "Contract Name holds %s, which a file name cannot hold" % title[i]
	var stem: String = ContractResourceBuilder.file_stem(title)
	if RegEx.create_from_string(RESERVED_STEM).search(stem.get_slice(".", 0)) != null:
		return "Contract Name %s gives the file name %s, which Windows reserves" % [title, stem]
	return ""


#"a, b or c".
static func _choices(options: Array[String]) -> String:
	if options.size() < 2:
		return ", ".join(PackedStringArray(options))
	return "%s or %s" % [", ".join(PackedStringArray(options.slice(0, options.size() - 1))), options.back()]
