class_name BuilderFixtures

#Sheet copies, file helpers, rows and drafts the contract builder suites (BuilderTests and the Builder*Tests) share.

const CONTRACTS_TSV := "res://TSVs/Contracts.tsv"
#The sheet writer cases write only to sheet copies in SCRATCH_DIR, never to the res:// sheets.
const SCRATCH_DIR: String = "user://builder_tests"
const FULL_NAME: String = "Caravan Watch at Rossade"
#The Checks.tsv row the check cases write, Knowledges, Tools and Opposed Check left blank, and its summary lines.
const CHECK_NAME: String = "Trial of Wit"
const CHECK_CELLS: Array[String] = ["Trial of Wit", "Cognition", "Clever (Cognition) 10", "", "", "Mage +15", "1.5",
	"120", "Yes", "", "hp -2", ""]
const CHECK_SUMMARY: Array[String] = ["Attributes: Cognition", "Circumstances: Clever (Cognition) 10",
	"Traditions: Mage +15", "Multiplier: 1.5", "Time: 120", "Opposed: same check", "Consequence: hp -2"]
#The cells of the Events.tsv Mishap row the mishap cases build, Possible Contracts left to the writer.
const MISHAP_CELLS: Array[String] = ["Brawl Two", "Mishap", "respite:wilderness", "Vigor", "Athletics (Vigor)", "Botany",
	"Brewer's", "team.escort - 10", "", "", "", "", ""]
#The creature action rows under the Actions.tsv header, for the action builder round trip cases.
const CREATURE_ACTIONS_TSV: String = "res://Scripts/Tests/Fixtures/CreatureActions.tsv"
const QUOTED_CELL := "say \"hi\""
const RESULT_KEYS: Array[String] = ["ok", "line", "error"]
const WRITTEN_KEYS: Array[String] = ["ok", "line", "replaced", "new_type", "new_org", "error"]


static func _build(row: Dictionary) -> ContractData:
	var events: Array[EventData] = []
	return ContractResourceBuilder.build_contract(row, events)


#The header and the header-keyed rows of CREATURE_ACTIONS_TSV as the sheet loader reads them.
static func creature_action_table() -> Dictionary:
	var table: Array[PackedStringArray] = TsvReader.load_tsv(CREATURE_ACTIONS_TSV)
	return {"header": TsvReader.header(table),
		"rows": TsvReader.header_rows(table, CREATURE_ACTIONS_TSV.get_file())}


static func _has_warning(warnings: Array[String], column: String, part: String) -> bool:
	for text: String in warnings:
		if text.contains("column %s: " % column) and text.contains(part):
			return true
	return false


static func _column_count(warnings: Array[String], column: String) -> int:
	var count: int = 0
	for text: String in warnings:
		if text.contains("column %s: " % column):
			count += 1
	return count


static func _warnings_of(row: Dictionary) -> Array[String]:
	return ContractDataValidator.validate_contract(_build(row), row)


#Copies the fourteen fixture sheets (SheetFixtures) to SCRATCH_DIR, points the ContractBuilderData path vars at the
#copies and runs body; the path vars end back at the res:// constants either way.
static func _scratch_case(res: Dictionary, label: String, body: Callable) -> void:
	var reason: String = SheetFixtures.copy_to_scratch(SCRATCH_DIR)
	if reason == "":
		body.call(res)
	else:
		TestFixtures.check(res, label + "_setup", false, reason)
	ContractBuilderData.reset_paths()


#Points the ContractBuilderData path vars at the fixture sheets for a read-only body, then back at the constants.
static func _fixture_case(res: Dictionary, body: Callable) -> void:
	SheetFixtures.point_at_fixtures()
	body.call(res)
	ContractBuilderData.reset_paths()


static func _store_text(path: String, text: String) -> bool:
	return SheetFixtures.store_bytes(path, text.to_utf8_buffer())


static func _bytes_of(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


static func _text_of(path: String) -> String:
	return FileAccess.get_file_as_bytes(path).get_string_from_utf8()


#A row of width blank cells whose first cell is first.
static func _cells(width: int, first: String) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(width):
		out.append(first if i == 0 else "")
	return out


static func _joined(cells: Array[String]) -> String:
	return "\t".join(PackedStringArray(cells))


#"key value" for each key of a writer result, for check details.
static func _dict_text(d: Dictionary, keys: Array[String]) -> String:
	var pairs: PackedStringArray = []
	for key: String in keys:
		pairs.append("%s %s" % [key, str(d.get(key, ""))])
	return ", ".join(pairs)


static func _repeats(values: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(values.size()):
		if values.find(values[i]) < i:
			out.append(values[i])
	return out


#The person issuer, style and Completion that check() needs, naming CHECK_NAME.
static func _fill_check_issuer(draft: ContractDraft) -> void:
	draft.issuer_type = "person"
	draft.issuer = "Noble"
	draft.style = "check"
	draft.completion = "check:" + CHECK_NAME


#A draft check() passes: a new Escort contract with every field page 1 requires and a Completion naming CHECK_NAME,
#with no pending check row.
static func _writer_draft(title: String) -> ContractDraft:
	var draft: ContractDraft = ContractDraft.new()
	draft.contract_name = title
	draft.contract_type = "Escort"
	_fill_check_issuer(draft)
	draft.level_min = 0
	draft.level_max = 240
	draft.difficulty_min = 0.5
	draft.difficulty_max = 5.0
	return draft


#The lines of after that differ from before, where line want must read row instead.
static func _lines_off(before: PackedStringArray, after: PackedStringArray, want: int, row: String) -> Array[String]:
	var off: Array[String] = []
	if after.size() != before.size():
		off.append("%d lines, was %d" % [after.size(), before.size()])
		return off
	for i: int in range(after.size()):
		var expected: String = row if i == want else before[i]
		if after[i] != expected:
			off.append("line %d" % i)
	return off


#A writable copy of CHECK_CELLS; a const array is read-only.
static func _check_cells() -> Array[String]:
	var out: Array[String] = []
	out.assign(CHECK_CELLS)
	return out


#A _writer_draft under Style timeline whose Completion passes the timeline rules, with no pending timeline row.
static func _timeline_draft(title: String) -> ContractDraft:
	var draft: ContractDraft = _writer_draft(title)
	draft.style = "timeline"
	draft.completion = "a=event:Fight Bandits ; b=check:" + CHECK_NAME + " fail"
	return draft


#_check_cells() with the name cell set to check_name.
static func _timeline_row(check_name: String) -> Array[String]:
	var cells: Array[String] = _check_cells()
	cells[CheckSheet.NAME] = check_name
	return cells


#The two rows of field survive to_dict, from_dict and JSON, and the dict holds its own rows; returns the from_dict copy.
static func _draft_rows_round_trip(res: Dictionary, draft: ContractDraft, field: String, first_want: String) -> ContractDraft:
	var d: Dictionary = draft.to_dict()
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(d)
	var parsed: Variant = JSON.parse_string(JSON.stringify(d))
	var loaded: ContractDraft = ContractDraft.new()
	if parsed is Dictionary:
		loaded.from_dict(parsed as Dictionary)
	var inner: Array = (d[field] as Array)[0]
	inner[0] = "Changed"
	var rows: Array = draft.get(field)
	var first: String = String((rows[0] as Array)[0])
	TestFixtures.check(res, "draft_%s_round_trip" % field, str(copy.get(field)) == str(rows)
		and str(loaded.get(field)) == str(rows) and (copy.get(field) as Array).size() == 2
		and first == first_want, "%s; first %s" % [str(loaded.get(field)), first])
	return copy


#A writable copy of MISHAP_CELLS; a const array is read-only.
static func _mishap_cells() -> Array[String]:
	var out: Array[String] = []
	out.assign(MISHAP_CELLS)
	return out
