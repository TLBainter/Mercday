@tool
class_name ContractRowWriter extends RefCounted

#Writes a ContractDraft as its Contracts.tsv row, then the Types.tsv CONTRACT cell of a new type, the
#Organizations.tsv row of a new organization, the Descriptions.tsv rows, which mirror draft.descriptions, and the
#Checks.tsv rows of edited checks (a rename follows into Contracts.tsv and Opposed Check) and of pending checks.
#check() runs first, so a refused draft writes nothing.

const KEY_COLUMN: int = 0
const ORG_ISSUER: String = "org"
const STEP_CONTRACTS: String = "Contracts.tsv row"
const STEP_TYPES: String = "Types.tsv CONTRACT cell"
const STEP_ORGANIZATIONS: String = "Organizations.tsv row"
const STEP_DESCRIPTIONS: String = "Descriptions.tsv rows"
const STEP_CHECK: String = "Checks.tsv row"
const STEP_CHECK_EDIT: String = "Checks.tsv (edit)"
const CHECK_GONE: String = "Check %s is no longer in Checks.tsv"
const CHECK_EXISTS: String = "Check %s already exists in Checks.tsv"
const COMPLETION_TITLE: String = "Completion"
const NAME_EMPTY: String = "Contract Name is empty"
const TYPE_EMPTY: String = "Contract Type is empty"
const ISSUER_EMPTY: String = "Issuer is empty"
const ORG_INVALID: String = "Issuer %s is not a valid organization name"
const CHECK_STYLE: String = "check"
const CHECK_PREFIX: String = "check:"
const COMPLETION_EMPTY: String = "Completion is empty: Style check needs a check"
const CHECK_NAME_EMPTY: String = "Check Name is empty"
const CHECK_COMPLETION_EXPECTED: String = "Completion: expected check:<name> under Style check, got %s"
const EVENT_STYLE: String = "event"
const EVENT_PREFIX: String = "event:"
const EVENT_COMPLETION_EMPTY: String = "Completion is empty: Style event needs an event"
const EVENT_COMPLETION_EXPECTED: String = "Completion: expected event:<name> under Style event, got %s"
const TIME_NEGATIVE: String = "Time must be 0 or more minutes"
const TIMELINE_STYLE: String = "timeline"
const TIMELINE_COMPLETION_EMPTY: String = "Completion is empty: Style timeline needs at least 2 steps"
const TIMELINE_ROLE: String = "Completion: step %s role %s is not a role of this contract"
const TIMELINE_TIME: String = "Time is set but Style is timeline"
const TIMELINE_CONSEQUENCE: String = "Consequence is set but Style is timeline"
const CHECK_BUILT_TWICE: String = "Check %s is built twice"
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
			if not OverviewPage.org_name_valid(org):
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
	if sheet_reason == "" and (pending_check(draft) or not pending_timeline_checks(draft).is_empty()
			or not pending_opposed_checks(draft).is_empty()):
		sheet_reason = _sheet_reason(ContractBuilderData.checks_path, CheckSheet.HEADER)
	if sheet_reason == "" and not draft.edited_checks.is_empty():
		sheet_reason = _sheet_reason(ContractBuilderData.checks_path, CheckSheet.HEADER)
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
	return _timeline_reason(draft)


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


#True when Confirm replaces the row named source_name; a source row gone from the sheet makes the write an append.
static func replaces(draft: ContractDraft) -> bool:
	return draft.source_name != "" and TsvRowWriter.find_row(ContractBuilderData.contracts_path, KEY_COLUMN,
		draft.source_name) >= 0


static func adds_type(draft: ContractDraft) -> bool:
	var type_name: String = draft.contract_type.strip_edges()
	return type_name != "" and not ContractBuilderData.type_exists(type_name)


static func adds_org(draft: ContractDraft) -> bool:
	return not new_orgs(draft).is_empty()


#The org issuer names Organizations.tsv lacks, in Issuer cell order.
static func new_orgs(draft: ContractDraft) -> Array[String]:
	var out: Array[String] = []
	if draft.issuer_type != ORG_ISSUER:
		return out
	for org: String in ContractDraft.issuer_list(draft.issuer):
		if not ContractBuilderData.organization_exists(org):
			out.append(org)
	return out


#True when Confirm appends draft.check_row to Checks.tsv: Style check, a full row and a Completion naming that row.
static func pending_check(draft: ContractDraft) -> bool:
	if draft.style != CHECK_STYLE or draft.check_row.size() != CheckSheet.WIDTH:
		return false
	return draft.completion.strip_edges() == CHECK_PREFIX + draft.check_row[CheckSheet.NAME].strip_edges()


#The draft.timeline_checks rows Confirm appends under Style timeline: per distinct name a check step names, in
#first-step order, the first row of that name (exact compare, names trimmed).
static func pending_timeline_checks(draft: ContractDraft) -> Array:
	var out: Array = []
	if draft.style != TIMELINE_STYLE or draft.timeline_checks.is_empty():
		return out
	for check_name: String in _step_check_names(draft):
		for row: Variant in draft.timeline_checks:
			if _pending_name(row) == check_name:
				out.append(row)
				break
	return out


#The draft.opposed_checks rows Confirm appends (card 896): per distinct Opposed Check name of an appended or edited
#row, the first opposed row of that name, followed on through the opposed rows' own Opposed Check names.
static func pending_opposed_checks(draft: ContractDraft) -> Array:
	var out: Array = []
	if draft.opposed_checks.is_empty():
		return out
	var queue: Array[String] = []
	if pending_check(draft):
		_queue_rival(draft.check_row, queue)
	for row: Variant in pending_timeline_checks(draft):
		_queue_rival(row, queue)
	var originals: Array = draft.edited_checks.keys()
	originals.sort()
	for original: Variant in originals:
		_queue_rival(draft.edited_checks[original], queue)
	var i: int = 0
	while i < queue.size():
		var rival: String = queue[i]
		i += 1
		for row: Variant in draft.opposed_checks:
			if _pending_name(row) == rival:
				out.append(row)
				_queue_rival(row, queue)
				break
	return out


static func _queue_rival(row: Variant, queue: Array[String]) -> void:
	if not (row is Array) or (row as Array).size() <= CheckSheet.OPPOSED_CHECK:
		return
	if not CheckSheet.parse_opposed(str((row as Array)[CheckSheet.OPPOSED])):
		return
	var rival: String = str((row as Array)[CheckSheet.OPPOSED_CHECK]).strip_edges()
	if rival != "" and not queue.has(rival):
		queue.append(rival)


#{"ok", "error", "name", "replaced", "new_type", "new_org", "new_orgs", "line", "descriptions", "descriptions_removed",
#"check", "timeline_checks", "opposed_checks", "checks_replaced", "checks_renamed"}: the flags, the organization names
#appended, the Contracts.tsv line (0-based), the Descriptions.tsv rows written and removed, the edited Checks.tsv rows
#replaced and renamed, whether the Style check row was appended and the pending timeline and opposed check rows appended
#report what was written. A failed step keeps the steps before it and its error names them. Every Checks.tsv row
#written has an Opposed Check naming a renamed original pointed at its new name.
static func write(draft: ContractDraft) -> Dictionary:
	var out: Dictionary = {"ok": false, "error": "", "name": draft.contract_name.strip_edges(), "replaced": false,
		"new_type": false, "new_org": false, "new_orgs": [] as Array[String], "line": -1, "descriptions": 0,
		"descriptions_removed": 0, "check": false, "timeline_checks": 0, "opposed_checks": 0, "checks_replaced": 0,
		"checks_renamed": 0}
	var reason: String = check(draft)
	if reason != "":
		out["error"] = reason
		return out
	var replacing: bool = replaces(draft)
	var new_type: bool = adds_type(draft)
	var orgs: Array[String] = new_orgs(draft)
	var done: Array[String] = []
	var cells: Array[String] = draft.row_cells(ContractBuilderData.header())
	var row: Dictionary = {}
	if replacing:
		row = TsvRowWriter.replace_row(ContractBuilderData.contracts_path, KEY_COLUMN, draft.source_name, cells)
	else:
		row = TsvRowWriter.append_row(ContractBuilderData.contracts_path, cells)
	if not bool(row["ok"]):
		return _failed(out, STEP_CONTRACTS, String(row["error"]), done)
	out["replaced"] = replacing
	out["line"] = int(row["line"])
	done.append(STEP_CONTRACTS)
	if new_type:
		var cell: Dictionary = TsvRowWriter.set_column_cell(ContractBuilderData.types_path,
			ContractBuilderData.TYPES_COLUMN, draft.contract_type)
		if not bool(cell["ok"]):
			return _failed(out, STEP_TYPES, String(cell["error"]), done)
		out["new_type"] = true
		done.append(STEP_TYPES)
	var written: Array[String] = []
	for title: String in orgs:
		var org_cells: Array[String] = [title]
		while org_cells.size() < ContractBuilderData.ORGANIZATIONS_WIDTH:
			org_cells.append("")
		var org: Dictionary = TsvRowWriter.append_row(ContractBuilderData.organizations_path, org_cells)
		if not bool(org["ok"]):
			return _failed(out, STEP_ORGANIZATIONS, String(org["error"]), done)
		written.append(title)
		out["new_org"] = true
		out["new_orgs"] = written
	if not written.is_empty():
		done.append(STEP_ORGANIZATIONS)
	var rows: Array[PackedStringArray] = _description_rows(draft)
	var described: Dictionary = TsvRowWriter.replace_rows(ContractBuilderData.descriptions_path,
		ContractBuilderData.DESCRIPTIONS_KEY_COLUMN, _description_keys(draft), rows)
	if not bool(described["ok"]):
		return _failed(out, STEP_DESCRIPTIONS, String(described["error"]), done)
	out["descriptions"] = rows.size()
	out["descriptions_removed"] = int(described["removed"])
	#replace_rows writes nothing when it has no rows and removes none.
	if rows.size() > 0 or int(described["removed"]) > 0:
		done.append(STEP_DESCRIPTIONS)
	var renames: Dictionary = _renames(draft)
	var originals: Array = draft.edited_checks.keys()
	originals.sort()
	for original: Variant in originals:
		var edited: Array[String] = _renamed_rival(draft.edited_checks[original], renames)
		var step: String = STEP_CHECK_EDIT + " " + String(original)
		var swapped: Dictionary = TsvRowWriter.replace_row(ContractBuilderData.checks_path, CheckSheet.NAME, String(original),
			edited)
		if not bool(swapped["ok"]):
			return _failed(out, step, String(swapped["error"]), done)
		out["checks_replaced"] = int(out["checks_replaced"]) + 1
		var new_name: String = edited[CheckSheet.NAME].strip_edges()
		if new_name != String(original):
			var renamed: Dictionary = _rename_check(String(original), new_name)
			if not bool(renamed["ok"]):
				return _failed(out, step, String(renamed["error"]), done)
			out["checks_renamed"] = int(out["checks_renamed"]) + 1
		if not done.has(STEP_CHECK_EDIT):
			done.append(STEP_CHECK_EDIT)
	if pending_check(draft):
		var appended: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path,
			_renamed_rival(draft.check_row, renames))
		if not bool(appended["ok"]):
			return _failed(out, STEP_CHECK, String(appended["error"]), done)
		out["check"] = true
		done.append(STEP_CHECK)
	var timeline_rows: Array = pending_timeline_checks(draft)
	for pending: Variant in timeline_rows:
		var check_cells: Array[String] = _renamed_rival(pending, renames)
		var added: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path, check_cells)
		if not bool(added["ok"]):
			return _failed(out, STEP_CHECK + " " + _pending_name(pending), String(added["error"]), done)
		out["timeline_checks"] = int(out["timeline_checks"]) + 1
	if not timeline_rows.is_empty():
		done.append(STEP_CHECK)
	var opposed_rows: Array = pending_opposed_checks(draft)
	for pending: Variant in opposed_rows:
		var rival_cells: Array[String] = _renamed_rival(pending, renames)
		var put: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path, rival_cells)
		if not bool(put["ok"]):
			return _failed(out, STEP_CHECK + " " + _pending_name(pending), String(put["error"]), done)
		out["opposed_checks"] = int(out["opposed_checks"]) + 1
	if not opposed_rows.is_empty() and not done.has(STEP_CHECK):
		done.append(STEP_CHECK)
	out["ok"] = true
	return out


#Lower-case original -> new name for every edited check the draft renames.
static func _renames(draft: ContractDraft) -> Dictionary:
	var out: Dictionary = {}
	for original: Variant in draft.edited_checks:
		var new_name: String = _pending_name(draft.edited_checks[original])
		if new_name != "" and new_name != String(original):
			out[String(original).to_lower()] = new_name
	return out


#The row's cells with an Opposed Check naming a renamed original (any letter case) set to the new name.
static func _renamed_rival(row: Variant, renames: Dictionary) -> Array[String]:
	var cells: Array[String] = []
	cells.assign(row)
	if cells.size() > CheckSheet.OPPOSED_CHECK:
		var key: String = cells[CheckSheet.OPPOSED_CHECK].strip_edges().to_lower()
		if key != "" and renames.has(key):
			cells[CheckSheet.OPPOSED_CHECK] = String(renames[key])
	return cells


#The Descriptions.tsv keys a write replaces: source_name and the trimmed name, blank entries dropped.
static func _description_keys(draft: ContractDraft) -> Array[String]:
	var out: Array[String] = []
	for key: String in [draft.source_name, draft.contract_name.strip_edges()]:
		if key.strip_edges() != "":
			out.append(key)
	return out


#One [trimmed name, text] row per non-blank description, in draft order.
static func _description_rows(draft: ContractDraft) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var title: String = draft.contract_name.strip_edges()
	for text: String in draft.descriptions:
		if text.strip_edges() != "":
			out.append(PackedStringArray([title, text]))
	return out


#Step 4 (every write) and step 5 (a pending check) place cells by column position, so check() refuses a sheet either
#step cannot write, or one whose trimmed header is not exactly header, before the Contracts.tsv row is written.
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
		if not ContractDataValidator.consequence_token_ok(token):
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
	var named: Array[String] = _step_check_names(draft)
	var sheet: Array[String] = _taken_names(draft)
	var built: Array[String] = []
	for row: Variant in draft.timeline_checks:
		var check_name: String = _pending_name(row)
		if not named.has(check_name):
			continue
		var cells: Array[String] = []
		cells.assign(row)
		var bad: String = TsvRowWriter.check_cells(cells, CheckSheet.WIDTH)
		if bad != "":
			return "Check row %s: %s" % [check_name, bad]
		if sheet.has(check_name.to_lower()):
			return CHECK_EXISTS % check_name
		if built.has(check_name.to_lower()):
			return CHECK_BUILT_TWICE % check_name
		built.append(check_name.to_lower())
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
	var pending: Array[String] = []
	if pending_check(draft):
		pending.append(draft.check_row[CheckSheet.NAME].strip_edges())
	for row: Variant in pending_timeline_checks(draft):
		pending.append(_pending_name(row))
	for check_name: String in pending:
		if news.has(check_name.to_lower()):
			return CHECK_BUILT_TWICE % check_name
	return ""


#The opposed rules after the edit rules: each pending opposed row has writable cells, a name, and a name no sheet row,
#edit, pending check or other opposed row takes (compared without letter case).
static func _opposed_reason(draft: ContractDraft) -> String:
	var rows: Array = pending_opposed_checks(draft)
	if rows.is_empty():
		return ""
	var sheet: Array[String] = _taken_names(draft)
	var built: Array[String] = []
	if pending_check(draft):
		built.append(draft.check_row[CheckSheet.NAME].strip_edges().to_lower())
	for row: Variant in pending_timeline_checks(draft):
		built.append(_pending_name(row).to_lower())
	for row: Variant in rows:
		var check_name: String = _pending_name(row)
		var cells: Array[String] = []
		cells.assign(row)
		var bad: String = TsvRowWriter.check_cells(cells, CheckSheet.WIDTH)
		if bad != "":
			return "Check row %s: %s" % [check_name, bad]
		if check_name == "":
			return CHECK_NAME_EMPTY
		if sheet.has(check_name.to_lower()):
			return CHECK_EXISTS % check_name
		if built.has(check_name.to_lower()):
			return CHECK_BUILT_TWICE % check_name
		built.append(check_name.to_lower())
	return ""


#The lower-case names a new check may not take: the Checks.tsv names an edit does not rename away, and every edit's
#new name.
static func _taken_names(draft: ContractDraft) -> Array[String]:
	var gone: Array[String] = []
	var out: Array[String] = []
	for original: Variant in draft.edited_checks:
		var new_name: String = _pending_name(draft.edited_checks[original]).to_lower()
		if new_name != String(original).to_lower():
			gone.append(String(original).to_lower())
		out.append(new_name)
	for known: String in ContractBuilderData.check_names():
		if not gone.has(known.to_lower()):
			out.append(known.to_lower())
	return out


#{"ok", "error", "contracts", "opposed"}: points every Contracts.tsv Completion and Checks.tsv Opposed Check cell that
#names original at new_name; contracts and opposed count the cells changed.
static func _rename_check(original: String, new_name: String) -> Dictionary:
	var out: Dictionary = {"ok": false, "error": "", "contracts": 0, "opposed": 0}
	var column: int = ContractBuilderData.header().find(COMPLETION_TITLE)
	if column < 0:
		out["error"] = "no %s column in %s" % [COMPLETION_TITLE, ContractBuilderData.contracts_path.get_file()]
		return out
	var contracts: Dictionary = TsvRowWriter.map_column(ContractBuilderData.contracts_path, column,
		func(cell: String) -> String: return renamed_completion(cell, original, new_name))
	if not bool(contracts["ok"]):
		out["error"] = String(contracts["error"])
		return out
	out["contracts"] = int(contracts["changed"])
	var opposed: Dictionary = TsvRowWriter.map_column(ContractBuilderData.checks_path, CheckSheet.OPPOSED_CHECK,
		func(cell: String) -> String: return new_name if cell.strip_edges().to_lower() == original.to_lower() else cell)
	if not bool(opposed["ok"]):
		out["error"] = String(opposed["error"])
		return out
	out["opposed"] = int(opposed["changed"])
	out["ok"] = true
	return out


#A check:<original> cell (any letter case) as check:<new_name>; a timeline cell with every check step named original
#(exact) renamed, re-formatted by TimelineGrammar.format only when a step changed; any other cell as it is.
static func renamed_completion(cell: String, original: String, new_name: String) -> String:
	var text: String = cell.strip_edges()
	if text.begins_with(CHECK_PREFIX):
		if text.trim_prefix(CHECK_PREFIX).strip_edges().to_lower() == original.to_lower():
			return CHECK_PREFIX + new_name
		return cell
	if text == "" or text.begins_with(EVENT_PREFIX) or TimelineGrammar.syntax_error(text) != "":
		return cell
	var steps: Array = TimelineGrammar.parse(text)
	var renamed: bool = false
	for item: Variant in steps:
		var step: TimelineGrammar.Step = item
		if step.kind == CHECK_STYLE and step.name == original:
			step.name = new_name
			renamed = true
	return TimelineGrammar.format(steps) if renamed else cell


#The distinct names of the check steps of a parsed Completion, in step order; [] for a cell that does not parse.
static func _step_check_names(draft: ContractDraft) -> Array[String]:
	var out: Array[String] = []
	for item: Variant in TimelineGrammar.parse(draft.completion):
		var step: TimelineGrammar.Step = item
		if step.kind == CHECK_STYLE and step.name != "" and not out.has(step.name):
			out.append(step.name)
	return out


#The trimmed first cell of a pending row; "" for an entry that is not a non-empty Array.
static func _pending_name(row: Variant) -> String:
	if not (row is Array) or (row as Array).is_empty():
		return ""
	return str((row as Array)[CheckSheet.NAME]).strip_edges()


static func _failed(out: Dictionary, step: String, error: String, done: Array[String]) -> Dictionary:
	var text: String = "%s: %s" % [step, error]
	if not done.is_empty():
		text += "; already written, not rolled back: %s" % ", ".join(PackedStringArray(done))
	out["error"] = text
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
