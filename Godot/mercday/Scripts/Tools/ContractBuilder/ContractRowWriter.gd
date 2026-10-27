@tool
class_name ContractRowWriter extends RefCounted

#Writes a ContractDraft as its Contracts.tsv row, then the Types.tsv CONTRACT cell of a new type, the
#Organizations.tsv row of a new organization, the Descriptions.tsv rows, which mirror draft.descriptions, and the
#Checks.tsv rows of edited checks (a rename follows into Contracts.tsv and Opposed Check) and of pending checks, and the
#Events.tsv rows of pending timeline mishaps. ContractRowCheck.check() runs first, so a refused draft writes nothing.

const KEY_COLUMN: int = 0
const ORG_ISSUER: String = "org"
const STEP_CONTRACTS: String = "Contracts.tsv row"
const STEP_TYPES: String = "Types.tsv CONTRACT cell"
const STEP_ORGANIZATIONS: String = "Organizations.tsv row"
const STEP_DESCRIPTIONS: String = "Descriptions.tsv rows"
const STEP_CHECK: String = "Checks.tsv row"
const STEP_CHECK_EDIT: String = "Checks.tsv (edit)"
const COMPLETION_TITLE: String = "Completion"
const CHECK_STYLE: String = "check"
const CHECK_PREFIX: String = "check:"
const EVENT_STYLE: String = "event"
const EVENT_PREFIX: String = "event:"
const EVENT_COMPLETION_EXPECTED: String = "Completion: expected event:<name> under Style event, got %s"
const TIMELINE_STYLE: String = "timeline"
const STEP_MISHAP: String = "Events.tsv row"
const MISHAP_KIND: String = "mishap"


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
	for check_name: String in step_names(draft, CHECK_STYLE):
		for row: Variant in draft.timeline_checks:
			if pending_name(row) == check_name:
				out.append(row)
				break
	return out


#The draft.timeline_mishaps rows Confirm appends to Events.tsv under Style timeline: per distinct name a mishap step
#names, in first-step order, a copy of the first row of that name with Possible Contracts set to the draft's type.
#A mishap step without a pending row names a sheet mishap and adds nothing.
static func pending_timeline_mishaps(draft: ContractDraft) -> Array:
	var out: Array = []
	if draft.style != TIMELINE_STYLE or draft.timeline_mishaps.is_empty():
		return out
	for mishap_name: String in step_names(draft, MISHAP_KIND):
		for row: Variant in draft.timeline_mishaps:
			if pending_name(row) == mishap_name:
				var cells: Array[String] = []
				cells.assign(row)
				if cells.size() > EventSheet.CONTRACTS:
					cells[EventSheet.CONTRACTS] = draft.contract_type.strip_edges()
				out.append(cells)
				break
	return out


#The draft.opposed_checks rows Confirm appends: per distinct Opposed Check name of an appended or edited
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
			if pending_name(row) == rival:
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
#"check", "timeline_checks", "opposed_checks", "checks_replaced", "checks_renamed", "timeline_mishaps"}: the flags, the
#organization names appended, the Contracts.tsv line (0-based), the Descriptions.tsv rows written and removed, the edited
#Checks.tsv rows replaced and renamed, whether the Style check row was appended, the pending timeline and opposed check
#rows appended and the pending Events.tsv mishap rows appended report what was written. A failed step keeps the steps
#before it and its error names them. Every Checks.tsv row written has an Opposed Check naming a renamed original pointed
#at its new name.
static func write(draft: ContractDraft) -> Dictionary:
	var out: Dictionary = {"ok": false, "error": "", "name": draft.contract_name.strip_edges(), "replaced": false,
		"new_type": false, "new_org": false, "new_orgs": [] as Array[String], "line": -1, "descriptions": 0,
		"descriptions_removed": 0, "check": false, "timeline_checks": 0, "opposed_checks": 0, "checks_replaced": 0,
		"checks_renamed": 0, "timeline_mishaps": 0}
	var reason: String = ContractRowCheck.check(draft)
	if reason != "":
		out["error"] = reason
		return out
	var new_type: bool = adds_type(draft)
	var orgs: Array[String] = new_orgs(draft)
	var done: Array[String] = []
	var renames: Dictionary = _renames(draft)
	var checks: String = ContractBuilderData.checks_path
	out["ok"] = (_write_contract(draft, out, done) and _write_type(draft, new_type, out, done)
		and _write_orgs(orgs, out, done) and _write_descriptions(draft, out, done)
		and _write_edits(draft, renames, out, done) and _write_check(draft, renames, out, done)
		and _append_rows(out, "timeline_checks", checks, STEP_CHECK, pending_timeline_checks(draft), renames, done)
		and _append_rows(out, "opposed_checks", checks, STEP_CHECK, pending_opposed_checks(draft), renames, done)
		and _append_rows(out, "timeline_mishaps", ContractBuilderData.events_path, STEP_MISHAP,
			pending_timeline_mishaps(draft), {}, done))
	return out


#The write steps below each return false once _failed has set out's error.
static func _write_contract(draft: ContractDraft, out: Dictionary, done: Array[String]) -> bool:
	var replacing: bool = replaces(draft)
	var cells: Array[String] = draft.row_cells(ContractBuilderData.header())
	var row: Dictionary = {}
	if replacing:
		row = TsvRowWriter.replace_row(ContractBuilderData.contracts_path, KEY_COLUMN, draft.source_name, cells)
	else:
		row = TsvRowWriter.append_row(ContractBuilderData.contracts_path, cells)
	if not bool(row["ok"]):
		_failed(out, STEP_CONTRACTS, String(row["error"]), done)
		return false
	out["replaced"] = replacing
	out["line"] = int(row["line"])
	done.append(STEP_CONTRACTS)
	return true


static func _write_type(draft: ContractDraft, new_type: bool, out: Dictionary, done: Array[String]) -> bool:
	if not new_type:
		return true
	var cell: Dictionary = TsvRowWriter.set_column_cell(ContractBuilderData.types_path,
		ContractBuilderData.TYPES_COLUMN, draft.contract_type)
	if not bool(cell["ok"]):
		_failed(out, STEP_TYPES, String(cell["error"]), done)
		return false
	out["new_type"] = true
	done.append(STEP_TYPES)
	return true


static func _write_orgs(orgs: Array[String], out: Dictionary, done: Array[String]) -> bool:
	var written: Array[String] = []
	for title: String in orgs:
		var org_cells: Array[String] = [title]
		while org_cells.size() < ContractBuilderData.ORGANIZATIONS_WIDTH:
			org_cells.append("")
		var org: Dictionary = TsvRowWriter.append_row(ContractBuilderData.organizations_path, org_cells)
		if not bool(org["ok"]):
			_failed(out, STEP_ORGANIZATIONS, String(org["error"]), done)
			return false
		written.append(title)
		out["new_org"] = true
		out["new_orgs"] = written
	if not written.is_empty():
		done.append(STEP_ORGANIZATIONS)
	return true


static func _write_descriptions(draft: ContractDraft, out: Dictionary, done: Array[String]) -> bool:
	var rows: Array[PackedStringArray] = _description_rows(draft)
	var described: Dictionary = TsvRowWriter.replace_rows(ContractBuilderData.descriptions_path,
		ContractBuilderData.DESCRIPTIONS_KEY_COLUMN, _description_keys(draft), rows)
	if not bool(described["ok"]):
		_failed(out, STEP_DESCRIPTIONS, String(described["error"]), done)
		return false
	out["descriptions"] = rows.size()
	out["descriptions_removed"] = int(described["removed"])
	#replace_rows writes nothing when it has no rows and removes none.
	if rows.size() > 0 or int(described["removed"]) > 0:
		done.append(STEP_DESCRIPTIONS)
	return true


static func _write_edits(draft: ContractDraft, renames: Dictionary, out: Dictionary, done: Array[String]) -> bool:
	var originals: Array = draft.edited_checks.keys()
	originals.sort()
	for original: Variant in originals:
		var edited: Array[String] = _renamed_rival(draft.edited_checks[original], renames)
		var step: String = STEP_CHECK_EDIT + " " + String(original)
		var swapped: Dictionary = TsvRowWriter.replace_row(ContractBuilderData.checks_path, CheckSheet.NAME, String(original),
			edited)
		if not bool(swapped["ok"]):
			_failed(out, step, String(swapped["error"]), done)
			return false
		out["checks_replaced"] = int(out["checks_replaced"]) + 1
		var new_name: String = edited[CheckSheet.NAME].strip_edges()
		if new_name != String(original):
			var renamed: Dictionary = _rename_check(String(original), new_name)
			if not bool(renamed["ok"]):
				_failed(out, step, String(renamed["error"]), done)
				return false
			out["checks_renamed"] = int(out["checks_renamed"]) + 1
		if not done.has(STEP_CHECK_EDIT):
			done.append(STEP_CHECK_EDIT)
	return true


static func _write_check(draft: ContractDraft, renames: Dictionary, out: Dictionary, done: Array[String]) -> bool:
	if not pending_check(draft):
		return true
	var appended: Dictionary = TsvRowWriter.append_row(ContractBuilderData.checks_path,
		_renamed_rival(draft.check_row, renames))
	if not bool(appended["ok"]):
		_failed(out, STEP_CHECK, String(appended["error"]), done)
		return false
	out["check"] = true
	done.append(STEP_CHECK)
	return true


#Appends each pending row to path with its Opposed Check renamed, counting the rows in out[key].
static func _append_rows(out: Dictionary, key: String, path: String, step: String, rows: Array, renames: Dictionary,
		done: Array[String]) -> bool:
	for pending: Variant in rows:
		var added: Dictionary = TsvRowWriter.append_row(path, _renamed_rival(pending, renames))
		if not bool(added["ok"]):
			_failed(out, step + " " + pending_name(pending), String(added["error"]), done)
			return false
		out[key] = int(out[key]) + 1
	if not rows.is_empty() and not done.has(step):
		done.append(step)
	return true


#Lower-case original -> new name for every edited check the draft renames.
static func _renames(draft: ContractDraft) -> Dictionary:
	var out: Dictionary = {}
	for original: Variant in draft.edited_checks:
		var new_name: String = pending_name(draft.edited_checks[original])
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


#The distinct names of the kind steps of a parsed Completion, in step order; [] for a cell that does not parse.
static func step_names(draft: ContractDraft, kind: String) -> Array[String]:
	var out: Array[String] = []
	for item: Variant in TimelineGrammar.parse(draft.completion):
		var step: TimelineGrammar.Step = item
		if step.kind == kind and step.name != "" and not out.has(step.name):
			out.append(step.name)
	return out


#The trimmed first cell of a pending row; "" for an entry that is not a non-empty Array.
static func pending_name(row: Variant) -> String:
	if not (row is Array) or (row as Array).is_empty():
		return ""
	return str((row as Array)[CheckSheet.NAME]).strip_edges()


static func _failed(out: Dictionary, step: String, error: String, done: Array[String]) -> Dictionary:
	var text: String = "%s: %s" % [step, error]
	if not done.is_empty():
		text += "; already written, not rolled back: %s" % ", ".join(PackedStringArray(done))
	out["error"] = text
	return out
