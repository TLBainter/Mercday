class_name BuilderDataTests

#TsvRowWriter, ContractDraft row loads and the issuer readers, on user:// copies of the fourteen fixture sheets
#(BuilderFixtures); the place and area row readers, ToolPixelSlider, ToolListRow and the BuilderShot headless guard;
#TsvRowWriter.replace_rows and the NPC title, creature type and tradition readers.
#Run: godot --headless --path . -- --builder-data-tests

const AREA_ROW_TYPES: Array[String] = ["Exterior", "Cavern", "Dungeon", "City", "TBD", "Interior"]
const LIST_COLUMNS: Array[String] = ["Possible Traits", "Possible Locations", "Roles"]
const TEMPLATE_LIST_COLUMNS: Array[String] = ["Possible Traits", "Possible Locations"]
const TEMPLATE_TEXT_COLUMNS: Array[String] = ["Description Template", "Target Category", "Terrain Odds"]
const TEMPLATE_KEYS: Array[String] = ["boosts", "description_template", "target_category", "possible_traits",
	"possible_locations", "terrain_odds"]
const ROWS_KEYS: Array[String] = ["ok", "line", "error", "removed"]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	BuilderFixtures._scratch_case(res, "writer_append_lf", _case_writer_append_lf)
	BuilderFixtures._scratch_case(res, "writer_append_crlf", _case_writer_append_crlf)
	BuilderFixtures._scratch_case(res, "writer_replace", _case_writer_replace)
	BuilderFixtures._scratch_case(res, "writer_refuse", _case_writer_refuse)
	BuilderFixtures._scratch_case(res, "writer_column", _case_writer_column)
	BuilderFixtures._scratch_case(res, "writer_orgs", _case_writer_orgs)
	BuilderFixtures._scratch_case(res, "draft_round_trip", _case_draft_round_trip)
	BuilderFixtures._scratch_case(res, "draft_template", _case_draft_template)
	_case_draft_name_length(res)
	BuilderFixtures._fixture_case(res, _case_data_readers)
	BuilderFixtures._fixture_case(res, _case_place_rows)
	BuilderFixtures._fixture_case(res, _case_area_rows)
	_case_reset_paths(res)
	_case_pixel_slider(res)
	await _case_tool_list_row(res)
	await _case_builder_shot_headless(res)
	BuilderFixtures._scratch_case(res, "data_npc_titles", _case_data_npc_titles)
	BuilderFixtures._fixture_case(res, _case_data_creature_types)
	BuilderFixtures._fixture_case(res, _case_data_tradition_names)
	BuilderFixtures._scratch_case(res, "writer_replace_rows_lf", _case_writer_replace_rows_lf)
	BuilderFixtures._scratch_case(res, "writer_replace_rows_crlf", _case_writer_replace_rows_crlf)
	BuilderFixtures._scratch_case(res, "writer_replace_rows_keys", _case_writer_replace_rows_keys)
	BuilderFixtures._scratch_case(res, "writer_replace_rows_refuse", _case_writer_replace_rows_refuse)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER DATA")


static func _case_writer_append_lf(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var before: String = BuilderFixtures._text_of(path)
	var cells: Array[String] = BuilderFixtures._cells(39, "TEST Append")
	cells[1] = "Escort"
	var result: Dictionary = TsvRowWriter.append_row(path, cells)
	TestFixtures.check(res, "writer_append_lf_ok", bool(result["ok"]) and int(result["line"]) == 9,
		BuilderFixtures._dict_text(result, BuilderFixtures.RESULT_KEYS))
	var after: String = BuilderFixtures._text_of(path)
	TestFixtures.check(res, "writer_append_lf_text", after == before + "\n" + BuilderFixtures._joined(cells),
		"%d characters, was %d" % [after.length(), before.length()])
	TestFixtures.check(res, "writer_append_lf_ending", not after.ends_with("\n") and not after.contains("\r"),
		"%d LF, %d CR" % [after.count("\n"), after.count("\r")])
	var rows: Array[Dictionary] = TsvReader.load_header_rows(path)
	var last: String = String(rows[rows.size() - 1].get("Contract Name", "")) if not rows.is_empty() else ""
	TestFixtures.check(res, "writer_append_lf_rows", rows.size() == 9 and last == "TEST Append",
		"%d rows, last %s" % [rows.size(), last])


static func _case_writer_append_crlf(res: Dictionary) -> void:
	var path: String = ContractBuilderData.types_path
	var before: String = BuilderFixtures._text_of(path)
	var cells: Array[String] = BuilderFixtures._cells(33, "TEST Creature")
	var result: Dictionary = TsvRowWriter.append_row(path, cells)
	TestFixtures.check(res, "writer_append_crlf_ok", bool(result["ok"]) and int(result["line"]) == 37,
		BuilderFixtures._dict_text(result, BuilderFixtures.RESULT_KEYS))
	var after: String = BuilderFixtures._text_of(path)
	TestFixtures.check(res, "writer_append_crlf_text", after == before + "\r\n" + BuilderFixtures._joined(cells),
		"%d characters, was %d" % [after.length(), before.length()])
	TestFixtures.check(res, "writer_append_crlf_endings", after.count("\r\n") == 37 and after.count("\n") == 37
		and not after.ends_with("\n"), "%d CRLF, %d LF" % [after.count("\r\n"), after.count("\n")])


static func _case_writer_replace(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var before: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var want: int = -1
	for i: int in range(1, before.size()):
		if before[i].get_slice("\t", 0) == "Rescue":
			want = i
			break
	var found: int = TsvRowWriter.find_row(path, 0, "Rescue")
	TestFixtures.check(res, "writer_find_row", want > 0 and found == want and TsvRowWriter.find_row(path, 0, "Nope") == -1
		and TsvRowWriter.find_row(path, 0, "") == -1, "Rescue at %d, sheet line %d" % [found, want])
	var cells: Array[String] = BuilderFixtures._cells(39, "Rescue")
	cells[1] = "Rescue"
	cells[38] = "TEST Consequence"
	var result: Dictionary = TsvRowWriter.replace_row(path, 0, "Rescue", cells)
	TestFixtures.check(res, "writer_replace_ok", bool(result["ok"]) and int(result["line"]) == want,
		BuilderFixtures._dict_text(result, BuilderFixtures.RESULT_KEYS))
	var after: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var changed: Array[String] = BuilderFixtures._lines_off(before, after, want, BuilderFixtures._joined(cells))
	TestFixtures.check(res, "writer_replace_lines", changed.is_empty(),
		"%d lines, was %d; %s" % [after.size(), before.size(), TestFixtures.detail(changed, after.size(), "lines off")])
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	var miss: Dictionary = TsvRowWriter.replace_row(path, 0, "Nope", cells)
	TestFixtures.check(res, "writer_replace_missing", not bool(miss["ok"])
		and String(miss["error"]) == "no row whose column 0 is Nope" and BuilderFixtures._bytes_of(path) == bytes, BuilderFixtures._dict_text(miss, BuilderFixtures.RESULT_KEYS))


static func _case_writer_refuse(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	_refused(res, "writer_refuse_width", path, BuilderFixtures._cells(38, "Rescue"), "expected 39 cells, got 38")
	_refused(res, "writer_refuse_tab", path, _bad_row("a\tb"), "cell 2 holds a tab")
	_refused(res, "writer_refuse_cr", path, _bad_row("a\rb"), "cell 2 holds a CR")
	_refused(res, "writer_refuse_lf", path, _bad_row("a\nb"), "cell 2 holds an LF")
	_refused(res, "writer_refuse_ascii", path, _bad_row("caf" + char(233)),
		"cell 2 holds a character outside ASCII 32 to 126")
	_refused(res, "writer_refuse_control", path, _bad_row("a" + char(7)),
		"cell 2 holds a character outside ASCII 32 to 126")
	var odd: String = BuilderFixtures.SCRATCH_DIR + "/odd.tsv"
	_table_refused(res, "writer_refuse_bare_cr", odd, "A\tB\rC\nx\ty".to_utf8_buffer(),
		"holds a CR outside a CRLF line ending")
	_table_refused(res, "writer_refuse_mixed", odd, "A\tB\r\nx\ty\nz\tw".to_utf8_buffer(),
		"mixes CRLF and LF line endings")
	_table_refused(res, "writer_refuse_empty", odd, PackedByteArray(), "has no header line")
	_table_refused(res, "writer_refuse_bom", odd, PackedByteArray([239, 187, 191]) + "A\tB".to_utf8_buffer(),
		"is not plain UTF-8 text")
	var said: String = BuilderFixtures.SCRATCH_DIR + "/quote.tsv"
	var kept: Dictionary = {}
	if BuilderFixtures._store_text(said, "A\tB\tC"):
		var row: Array[String] = ["x", "y", BuilderFixtures.QUOTED_CELL]
		kept = TsvRowWriter.append_row(said, row)
	var back: Array[PackedStringArray] = TsvReader.load_tsv(said)
	TestFixtures.check(res, "writer_accepts_quote", bool(kept.get("ok", false)) and back.size() > 1
		and TsvReader.row_get(back[1], 2) == BuilderFixtures.QUOTED_CELL, "%s; %s" % [BuilderFixtures._dict_text(kept, BuilderFixtures.RESULT_KEYS), BuilderFixtures._text_of(said).c_escape()])
	var missing: String = BuilderFixtures.SCRATCH_DIR + "/missing.tsv"
	if FileAccess.file_exists(missing):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(missing))
	var lost: Dictionary = TsvRowWriter.append_row(missing, BuilderFixtures._cells(2, "x"))
	TestFixtures.check(res, "writer_refuse_missing", not bool(lost["ok"]) and String(lost["error"]).begins_with("cannot read")
		and TsvRowWriter.find_row(missing, 0, "x") == -1 and not FileAccess.file_exists(missing), BuilderFixtures._dict_text(lost, BuilderFixtures.RESULT_KEYS))


#A Contracts row keyed Rescue whose cell 2 holds text.
static func _bad_row(text: String) -> Array[String]:
	var cells: Array[String] = BuilderFixtures._cells(39, "Rescue")
	cells[2] = text
	return cells


#check_cells, append_row and replace_row all give reason and the file stays byte-identical.
static func _refused(res: Dictionary, label: String, path: String, cells: Array[String], reason: String) -> void:
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	var checked: String = TsvRowWriter.check_cells(cells, int(TsvRowWriter.read_table(path)["width"]))
	var appended: Dictionary = TsvRowWriter.append_row(path, cells)
	var replaced: Dictionary = TsvRowWriter.replace_row(path, 0, "Rescue", cells)
	TestFixtures.check(res, label, checked == reason and not bool(appended["ok"]) and not bool(replaced["ok"])
		and String(appended["error"]) == reason and String(replaced["error"]) == reason and int(appended["line"]) == -1
		and BuilderFixtures._bytes_of(path) == bytes, "check %s; append %s; replace %s" % [checked, BuilderFixtures._dict_text(appended, BuilderFixtures.RESULT_KEYS),
		BuilderFixtures._dict_text(replaced, BuilderFixtures.RESULT_KEYS)])


#read_table refuses the file with a reason holding part; append_row and set_column_cell refuse it unchanged.
static func _table_refused(res: Dictionary, label: String, path: String, bytes: PackedByteArray, part: String) -> void:
	if not SheetFixtures.store_bytes(path, bytes):
		TestFixtures.check(res, label, false, "cannot write %s" % path)
		return
	var table: Dictionary = TsvRowWriter.read_table(path)
	var appended: Dictionary = TsvRowWriter.append_row(path, BuilderFixtures._cells(2, "x"))
	var column: Dictionary = TsvRowWriter.set_column_cell(path, "A", "v")
	TestFixtures.check(res, label, not bool(table["ok"]) and String(table["error"]).contains(part)
		and not bool(appended["ok"]) and String(appended["error"]).contains(part) and not bool(column["ok"])
		and BuilderFixtures._bytes_of(path) == bytes, "read %s; append %s" % [String(table["error"]), BuilderFixtures._dict_text(appended, BuilderFixtures.RESULT_KEYS)])


static func _case_writer_column(res: Dictionary) -> void:
	var path: String = ContractBuilderData.types_path
	var title: String = ContractBuilderData.TYPES_COLUMN
	var before: PackedStringArray = BuilderFixtures._text_of(path).split("\r\n")
	var column: int = before[0].split("\t").find(title)
	var first: Dictionary = TsvRowWriter.set_column_cell(path, title, "Heist")
	TestFixtures.check(res, "writer_column_ok", bool(first["ok"]) and int(first["line"]) == 9, BuilderFixtures._dict_text(first, BuilderFixtures.RESULT_KEYS))
	var text: String = BuilderFixtures._text_of(path)
	var lines: PackedStringArray = text.split("\r\n")
	var changed: Array[String] = []
	for i: int in range(mini(before.size(), lines.size())):
		if i != 9 and lines[i] != before[i]:
			changed.append("line %d" % i)
	TestFixtures.check(res, "writer_column_lines", lines.size() == 37 and changed.is_empty() and text.count("\r\n") == 36
		and text.count("\n") == 36 and text.ends_with("\t"), "%d lines, %d CRLF, %d LF; %s" % [lines.size(),
		text.count("\r\n"), text.count("\n"), TestFixtures.detail(changed, lines.size(), "lines changed")])
	var cells: PackedStringArray = lines[9].split("\t") if lines.size() > 9 else PackedStringArray()
	var was: PackedStringArray = before[9].split("\t")
	var moved: Array[String] = []
	for c: int in range(mini(cells.size(), was.size())):
		if c != column and cells[c] != was[c]:
			moved.append("cell %d" % c)
	TestFixtures.check(res, "writer_column_cells", column == 17 and cells.size() == 33 and cells[column] == "Heist"
		and moved.is_empty(), "%d cells, column %d; %s" % [cells.size(), column, ", ".join(moved)])
	var second: Dictionary = TsvRowWriter.set_column_cell(path, title, "Smuggle")
	TestFixtures.check(res, "writer_column_second", bool(second["ok"]) and int(second["line"]) == 10,
		BuilderFixtures._dict_text(second, BuilderFixtures.RESULT_KEYS))
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	var taken: Dictionary = TsvRowWriter.set_column_cell(path, title, "Rescue")
	TestFixtures.check(res, "writer_column_duplicate", not bool(taken["ok"])
		and String(taken["error"]) == "Rescue is already in column CONTRACT" and BuilderFixtures._bytes_of(path) == bytes,
		BuilderFixtures._dict_text(taken, BuilderFixtures.RESULT_KEYS))
	var refusals: Array[String] = []
	_column_refusal(refusals, path, title, "Heist", "Heist is already in column CONTRACT")
	_column_refusal(refusals, path, "NOPE", "Caper", "no column NOPE in Types.tsv")
	_column_refusal(refusals, path, title, "", "empty value")
	_column_refusal(refusals, path, title, "  ", "empty value")
	_column_refusal(refusals, path, title, "a\tb", "value holds a tab")
	_column_refusal(refusals, path, title, "a\rb", "value holds a CR")
	_column_refusal(refusals, path, title, "caf" + char(233), "value holds a character outside ASCII 32 to 126")
	TestFixtures.check(res, "writer_column_refusals", refusals.is_empty() and BuilderFixtures._bytes_of(path) == bytes,
		"%d refusals off: %s" % [refusals.size(), "; ".join(refusals)])
	var misses: Array[String] = []
	for i: int in range(11, 37):
		var fill: Dictionary = TsvRowWriter.set_column_cell(path, title, "TEST Fill %d" % i)
		if not bool(fill["ok"]) or int(fill["line"]) != i:
			misses.append("value %d: %s" % [i, BuilderFixtures._dict_text(fill, BuilderFixtures.RESULT_KEYS)])
	TestFixtures.check(res, "writer_column_fill", misses.is_empty(), TestFixtures.detail(misses, 26, "fills missed"))
	var over: Dictionary = TsvRowWriter.set_column_cell(path, title, "TEST Overflow")
	var full: String = BuilderFixtures._text_of(path)
	var full_lines: PackedStringArray = full.split("\r\n")
	var expected: Array[String] = BuilderFixtures._cells(33, "")
	expected[17] = "TEST Overflow"
	TestFixtures.check(res, "writer_column_overflow", bool(over["ok"]) and int(over["line"]) == 37
		and full_lines.size() == 38 and full_lines[full_lines.size() - 1] == BuilderFixtures._joined(expected)
		and full.count("\r\n") == 37 and full.count("\n") == 37 and not full.ends_with("\n"),
		"%s; %d lines, %d CRLF" % [BuilderFixtures._dict_text(over, BuilderFixtures.RESULT_KEYS), full_lines.size(), full.count("\r\n")])
	TestFixtures.check(res, "writer_column_type_exists", ContractBuilderData.type_exists("Heist")
		and ContractBuilderData.contract_type_names().has("Smuggle"), "the redirected Types copy names Heist and Smuggle")
	var short: String = BuilderFixtures.SCRATCH_DIR + "/short.tsv"
	var padded: Dictionary = {}
	if BuilderFixtures._store_text(short, "A\tB\tC\nx"):
		padded = TsvRowWriter.set_column_cell(short, "C", " v ")
	TestFixtures.check(res, "writer_column_pads", bool(padded.get("ok", false)) and int(padded.get("line", -1)) == 1
		and BuilderFixtures._text_of(short) == "A\tB\tC\nx\t\tv", "%s; %s" % [BuilderFixtures._dict_text(padded, BuilderFixtures.RESULT_KEYS), BuilderFixtures._text_of(short).c_escape()])
	var said: Dictionary = TsvRowWriter.set_column_cell(short, "B", BuilderFixtures.QUOTED_CELL)
	var back: Array[PackedStringArray] = TsvReader.load_tsv(short)
	TestFixtures.check(res, "writer_column_accepts_quote", bool(said["ok"]) and back.size() > 1
		and TsvReader.row_get(back[1], 1) == BuilderFixtures.QUOTED_CELL, "%s; %s" % [BuilderFixtures._dict_text(said, BuilderFixtures.RESULT_KEYS), BuilderFixtures._text_of(short).c_escape()])


static func _column_refusal(out: Array[String], path: String, title: String, value: String, reason: String) -> void:
	var result: Dictionary = TsvRowWriter.set_column_cell(path, title, value)
	if bool(result["ok"]) or String(result["error"]) != reason:
		out.append("%s: %s" % [value.c_escape(), BuilderFixtures._dict_text(result, BuilderFixtures.RESULT_KEYS)])


static func _case_writer_orgs(res: Dictionary) -> void:
	var path: String = ContractBuilderData.organizations_path
	var cells: Array[String] = ["Guild of Lamps", "", ""]
	var result: Dictionary = TsvRowWriter.append_row(path, cells)
	TestFixtures.check(res, "writer_orgs_ok", bool(result["ok"]) and int(result["line"]) == 1, BuilderFixtures._dict_text(result, BuilderFixtures.RESULT_KEYS))
	var text: String = BuilderFixtures._text_of(path)
	TestFixtures.check(res, "writer_orgs_text", text == "Name\tType\tHome\nGuild of Lamps\t\t", text.c_escape())
	var names: Array[String] = ContractBuilderData.organization_names()
	TestFixtures.check(res, "writer_orgs_names", names.size() == 1 and names[0] == "Guild of Lamps"
		and ContractBuilderData.organization_exists("Guild of Lamps") and ContractBuilderData.issuer_options("org") == names,
		", ".join(names))


static func _case_draft_round_trip(res: Dictionary) -> void:
	var header: Array[String] = ContractBuilderData.header()
	var rows: Array[Dictionary] = ContractBuilderData.contract_rows()
	var bad: Array[String] = []
	for row: Dictionary in rows:
		var loaded: ContractDraft = ContractDraft.new()
		loaded.from_row(row)
		var loaded_cells: Array[String] = loaded.row_cells(header)
		for c: int in range(header.size()):
			var want: String = String(row.get(header[c], ""))
			var same: bool = loaded_cells[c] == want
			if LIST_COLUMNS.has(header[c]):
				same = TsvReader.split_field(loaded_cells[c]) == TsvReader.split_field(want)
			if not same:
				bad.append("%s %s: %s, want %s" % [loaded.contract_name, header[c], loaded_cells[c], want])
	TestFixtures.check(res, "draft_rows_round_trip", rows.size() == 8 and bad.is_empty(),
		"%d rows; %s" % [rows.size(), TestFixtures.detail(bad, rows.size() * header.size(), "cells differ")])
	var synthetic: Dictionary = _synthetic_row(header)
	var draft: ContractDraft = ContractDraft.new()
	draft.page = 2
	draft.from_row(synthetic)
	var cells: Array[String] = draft.row_cells(header)
	var off: Array[String] = []
	for c: int in range(header.size()):
		if cells[c] != String(synthetic[header[c]]):
			off.append("%s: %s, want %s" % [header[c], cells[c], String(synthetic[header[c]])])
	TestFixtures.check(res, "draft_synthetic_round_trip", header.size() == 39 and off.is_empty(),
		TestFixtures.detail(off, header.size(), "cells differ"))
	var fields: Array[String] = []
	if draft.level_min != 3 or draft.level_max != 40 or draft.time != 90:
		fields.append("levels %d to %d, time %d" % [draft.level_min, draft.level_max, draft.time])
	if not is_equal_approx(draft.difficulty_min, 1.5) or not is_equal_approx(draft.difficulty_max, 4.0):
		fields.append("difficulty %.2f to %.2f" % [draft.difficulty_min, draft.difficulty_max])
	if not draft.story or ", ".join(draft.roles) != "Driver, Guide" or ", ".join(draft.possible_traits) != "A, B":
		fields.append("story %s, roles %s, traits %s" % [str(draft.story), ", ".join(draft.roles),
			", ".join(draft.possible_traits)])
	if draft.boosts.size() != ContractDraft.BOOST_HEADERS.size() or draft.page != 2:
		fields.append("%d boosts, page %d" % [draft.boosts.size(), draft.page])
	TestFixtures.check(res, "draft_synthetic_fields", fields.is_empty(), "; ".join(fields))
	var role_off: Array[String] = []
	for text: String in ["Support*, Guide*, Driver", "Driver, Guide*"]:
		var roled: ContractDraft = ContractDraft.new()
		roled.from_row({"Roles": text})
		if roled.cell("Roles") != text:
			role_off.append("%s came back %s" % [text, roled.cell("Roles")])
	TestFixtures.check(res, "draft_required_roles_round_trip", role_off.is_empty(), "; ".join(role_off))
	TestFixtures.check(res, "draft_source_name", draft.source_name == "TEST Synthetic" and not draft.is_new(),
		"source_name %s" % draft.source_name)
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(draft.to_dict())
	TestFixtures.check(res, "draft_dict_source_name", copy.source_name == "TEST Synthetic"
		and copy.to_dict() == draft.to_dict(), "source_name %s" % copy.source_name)
	draft.clear()
	TestFixtures.check(res, "draft_clear_is_new", draft.is_new() and draft.source_name == "" and draft.contract_name == "",
		"source_name %s" % draft.source_name)
	var stored: bool = BuilderFixtures._store_text(ContractBuilderData.descriptions_path,
		"Contract Name\tDescription\nRescue\tFirst\nEscort\tOther\nRescue\t\nRescue\tSecond")
	var rescue: ContractDraft = ContractDraft.new()
	rescue.from_row(ContractBuilderData.contract_row("Rescue"))
	TestFixtures.check(res, "draft_descriptions", stored and ", ".join(rescue.descriptions) == "First, Second"
		and rescue.source_name == "Rescue", ", ".join(rescue.descriptions))


#Every column set: boosts and lists "A, B", numbers in the form ContractDraft writes back.
static func _synthetic_row(header: Array[String]) -> Dictionary:
	var row: Dictionary = {}
	for column: String in header:
		row[column] = "A, B"
	row["Contract Name"] = "TEST Synthetic"
	row["Contract Type"] = "Escort"
	row["Description Template"] = "Guard the %target% on the road to %location%"
	row["Target Category"] = "Cargo"
	row["Terrain Odds"] = "Urban 50, Tavern 25"
	row["Level Min"] = "3"
	row["Level Max"] = "40"
	row["Issuer Type"] = "person"
	row["Issuer"] = "Noble"
	row["Difficulty Min"] = "1.5"
	row["Difficulty Max"] = "4.0"
	row["Story"] = "TRUE"
	row["Style"] = "timeline"
	row["Roles"] = "Driver, Guide"
	row["Target"] = "Caravan"
	row["Completion"] = "Arrive"
	row["Event Config"] = "Ambush"
	row["Time"] = "90"
	row["Consequence"] = "Reputation"
	return row


static func _case_draft_template(res: Dictionary) -> void:
	var template: Dictionary = ContractBuilderData.template_row("Rescue")
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row(_synthetic_row(ContractBuilderData.header()))
	draft.page = 3
	var before: Dictionary = draft.to_dict()
	draft.apply_template(template)
	var off: Array[String] = []
	for column: String in ContractDraft.BOOST_HEADERS + TEMPLATE_TEXT_COLUMNS:
		if draft.cell(column) != String(template.get(column, "")):
			off.append(column)
	for column: String in TEMPLATE_LIST_COLUMNS:
		if TsvReader.split_field(draft.cell(column)) != TsvReader.split_field(String(template.get(column, ""))):
			off.append(column)
	TestFixtures.check(res, "draft_template_copies", not template.is_empty() and off.is_empty(),
		"columns off: %s" % ", ".join(off))
	var kept: Array[String] = _changed_keys(before, draft.to_dict())
	TestFixtures.check(res, "draft_template_keeps", kept.is_empty(), "changed: %s" % ", ".join(kept))
	draft.apply_template({})
	var left: Array[String] = []
	for column: String in ContractDraft.BOOST_HEADERS + TEMPLATE_TEXT_COLUMNS:
		if draft.cell(column) != "":
			left.append(column)
	if not draft.possible_traits.is_empty() or not draft.possible_locations.is_empty():
		left.append("lists")
	left.append_array(_changed_keys(before, draft.to_dict()))
	TestFixtures.check(res, "draft_template_clears", left.is_empty(), "left or changed: %s" % ", ".join(left))


#to_dict keys outside TEMPLATE_KEYS whose value differs.
static func _changed_keys(before: Dictionary, after: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: String in before.keys():
		if not TEMPLATE_KEYS.has(key) and before[key] != after.get(key):
			out.append(key)
	return out


static func _case_draft_name_length(res: Dictionary) -> void:
	var tagged: int = ContractDraft.name_length("Rescue %target%")
	TestFixtures.check(res, "draft_name_tagged", tagged == 7, "%d characters" % tagged)
	var tags_only: int = ContractDraft.name_length("%target%%location%%requestor%")
	TestFixtures.check(res, "draft_name_tags_only", tags_only == 0, "%d characters" % tags_only)
	var full: int = ContractDraft.name_length(BuilderFixtures.FULL_NAME)
	TestFixtures.check(res, "draft_name_full", BuilderFixtures.FULL_NAME.length() == ContractDraft.NAME_MAX
		and full == ContractDraft.NAME_MAX, "%d characters" % full)


static func _case_data_readers(res: Dictionary) -> void:
	var people: Array[String] = ContractBuilderData.person_issuers()
	TestFixtures.check(res, "data_person_issuers", people == ContractDataValidator.PERSON_ISSUERS
		and ContractBuilderData.issuer_options("person") == people, ", ".join(people))
	var places: Array[String] = ContractBuilderData.place_names()
	var other_types: Array[String] = ["Domain", "Area"]
	var others: Array[String] = _location_names(other_types)
	var wrong: Array[String] = []
	for place: String in places:
		if place == "" or others.has(place):
			wrong.append(place)
	var country: Array[String] = ["Country"]
	TestFixtures.check(res, "data_place_names", places.size() == 11 and wrong.is_empty() and not others.is_empty()
		and places == _location_names(country) and not places.has("Cathistii")
		and ContractBuilderData.issuer_options("place") == places, "%d places, %d Domain or Area names; wrong: %s"
		% [places.size(), others.size(), ", ".join(wrong)])
	var orgs: Array[String] = ContractBuilderData.organization_names()
	TestFixtures.check(res, "data_organizations_empty", orgs.is_empty() and ContractBuilderData.issuer_options("org") == orgs
		and not ContractBuilderData.organization_exists("Guild of Lamps"), "%d names" % orgs.size())
	TestFixtures.check(res, "data_issuer_unknown", ContractBuilderData.issuer_options("nope").is_empty()
		and ContractBuilderData.issuer_options("").is_empty(), "an unknown issuer type lists nothing")
	var template: Dictionary = ContractBuilderData.template_row("Rescue")
	TestFixtures.check(res, "data_template_row", String(template.get("Contract Type", "")) == "Rescue"
		and ContractBuilderData.template_row("Nope").is_empty(), "type %s" % String(template.get("Contract Type", "")))
	var named: Dictionary = ContractBuilderData.contract_row("Rescue")
	TestFixtures.check(res, "data_contract_row", ContractBuilderData.contract_row("Nope").is_empty()
		and String(named.get("Contract Name", "")) == "Rescue", "name %s" % String(named.get("Contract Name", "")))
	TestFixtures.check(res, "data_type_exists", ContractBuilderData.type_exists("Rescue")
		and not ContractBuilderData.type_exists("Heist") and not ContractBuilderData.type_exists("rescue")
		and not ContractBuilderData.type_exists(""), "only the exact Types.tsv names count")
	var lines: Array[String] = ContractBuilderData.descriptions_for("Rescue")
	TestFixtures.check(res, "data_descriptions_empty", lines.is_empty(), "%d lines" % lines.size())


#Locations.tsv names whose Location Type is one of types.
static func _location_names(types: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var rows: Array[PackedStringArray] = TsvReader.load_tsv(ContractBuilderData.locations_path)
	for i: int in range(1, rows.size()):
		if types.has(TsvReader.row_get(rows[i], ContractBuilderData.LOCATIONS_TYPE_COLUMN)):
			out.append(TsvReader.row_get(rows[i], ContractBuilderData.LOCATIONS_NAME_COLUMN))
	return out


static func _case_place_rows(res: Dictionary) -> void:
	var rows: Array[Dictionary] = ContractBuilderData.place_rows()
	var names: Array[String] = _row_values(rows, "name")
	var types: Array[String] = _row_values(rows, "type")
	TestFixtures.check(res, "place_rows_count", rows.size() == 25, "%d rows" % rows.size())
	TestFixtures.check(res, "place_rows_nations", types.slice(0, 11).count("Country") == 11 and names[0] == "Aerdis"
		and names[10] == "Cyfrolaef", ", ".join(names.slice(0, 11)))
	TestFixtures.check(res, "place_rows_settlements", rows.size() == 25 and types.slice(11, 22).count("Settlement") == 11
		and names[11] == "Cathistii" and names[21] == "Undercity", ", ".join(names.slice(11, 22)))
	TestFixtures.check(res, "place_rows_regions", rows.size() == 25 and types.slice(22).count("Area") == 3
		and ", ".join(names.slice(22)) == "Gledd Sea, Marric Sea, Halen Ocean"
		and not names.has("Kahfald Dungeons") and not names.has("Austyg Catacombs"), ", ".join(names.slice(22)))
	var repeats: Array[String] = BuilderFixtures._repeats(names)
	TestFixtures.check(res, "place_rows_distinct", repeats.is_empty(),
		TestFixtures.detail(repeats, names.size(), "names repeat"))
	var places: Array[String] = ContractBuilderData.place_names()
	TestFixtures.check(res, "place_rows_place_names", places.size() == 11, "%d names" % places.size())


static func _case_area_rows(res: Dictionary) -> void:
	var rows: Array[Dictionary] = ContractBuilderData.area_rows()
	var names: Array[String] = _row_values(rows, "name")
	var types: Array[String] = _row_values(rows, "type")
	TestFixtures.check(res, "area_rows_count", rows.size() == 42, "%d rows" % rows.size())
	var first: Dictionary = rows[0] if rows.size() > 0 else {}
	TestFixtures.check(res, "area_rows_first", first == {"name": "Desert Plain", "type": "Exterior"}, str(first))
	var off: Array[String] = []
	for pair: Array in [["Cavern", "Cavern"], ["Dungeon", "Dungeon"], ["Urban", "City"], ["Forest", "TBD"]]:
		var at: int = names.find(String(pair[0]))
		if at < 0 or types[at] != String(pair[1]):
			off.append("%s %s" % [String(pair[0]), "missing" if at < 0 else types[at]])
	TestFixtures.check(res, "area_rows_types", off.is_empty(), TestFixtures.detail(off, 4, "areas off"))
	var market: Dictionary = rows[16] if rows.size() > 16 else {}
	var last: Dictionary = rows[rows.size() - 1] if rows.size() > 0 else {}
	TestFixtures.check(res, "area_rows_buildings", market == {"name": "Market Stall", "type": "Interior"}
		and last == {"name": "Tavern", "type": "Interior"}, "row 17 %s, last %s" % [str(market), str(last)])
	var repeats: Array[String] = BuilderFixtures._repeats(names)
	TestFixtures.check(res, "area_rows_distinct", repeats.is_empty(),
		TestFixtures.detail(repeats, names.size(), "names repeat"))
	var odd: Array[String] = []
	for i: int in range(rows.size()):
		if not AREA_ROW_TYPES.has(types[i]):
			odd.append("%s %s" % [names[i], types[i]])
	TestFixtures.check(res, "area_rows_known_types", odd.is_empty(),
		TestFixtures.detail(odd, rows.size(), "rows of another type"))


#With every path var on a fixture sheet, reset_paths puts all fourteen back at the res:// constants.
static func _case_reset_paths(res: Dictionary) -> void:
	SheetFixtures.point_at_fixtures()
	ContractBuilderData.reset_paths()
	var paths: Array[String] = [ContractBuilderData.contracts_path, ContractBuilderData.types_path,
		ContractBuilderData.organizations_path, ContractBuilderData.locations_path, ContractBuilderData.descriptions_path,
		ContractBuilderData.areas_path, ContractBuilderData.buildings_path, ContractBuilderData.npcs_path,
		ContractBuilderData.traditions_path, ContractBuilderData.checks_path, ContractBuilderData.stats_path,
		ContractBuilderData.circumstances_path, ContractBuilderData.knowledges_path, ContractBuilderData.events_path]
	TestFixtures.check(res, "data_reset_paths", paths == SheetFixtures.sheet_paths(), ", ".join(paths))


#A duplicate Taverngoer line and a copy of it with the Title cell blanked add no title. TsvReader drops a line whose
#column 0 is blank, so a sheet with Title in column 1 tests the blank skip. The copy is put back after.
static func _case_data_npc_titles(res: Dictionary) -> void:
	var want: Array[String] = ["Taverngoer", "Bandit Melee", "Bandit Ranged", "Bandit Leader"]
	var titles: Array[String] = ContractBuilderData.npc_titles()
	TestFixtures.check(res, "data_npc_titles", titles == want, ", ".join(titles))
	var path: String = ContractBuilderData.npcs_path
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	var text: String = BuilderFixtures._text_of(path)
	var eol: String = "\r\n" if text.contains("\r\n") else "\n"
	var lines: PackedStringArray = text.replace("\r", "").split("\n")
	var column: int = lines[0].split("\t").find(ContractBuilderData.NPCS_TITLE_COLUMN)
	var first: String = lines[1] if lines.size() > 1 else ""
	var blanked: PackedStringArray = first.split("\t")
	if column >= 0 and column < blanked.size():
		blanked[column] = ""
	var stored: bool = BuilderFixtures._store_text(path, text + eol + first + eol + "\t".join(blanked))
	var again: Array[String] = ContractBuilderData.npc_titles()
	var rows: int = TsvReader.load_tsv(path).size()
	TestFixtures.check(res, "data_npc_titles_distinct", stored and column >= 0 and rows == lines.size() + 2
		and again == want, "column %d, %d rows; %s" % [column, rows, ", ".join(again)])
	var keyed: Array[String] = ["Taverngoer"]
	stored = BuilderFixtures._store_text(path, "Key\tTitle\r\nk1\tTaverngoer\r\nk2\t \r\nk3\tTaverngoer")
	var second: Array[String] = ContractBuilderData.npc_titles()
	TestFixtures.check(res, "data_npc_titles_blank_title", stored and second == keyed, ", ".join(second))
	TestFixtures.check(res, "data_npc_titles_restore", SheetFixtures.store_bytes(path, bytes) and BuilderFixtures._bytes_of(path) == bytes
		and ContractBuilderData.npc_titles() == want, "%d bytes" % BuilderFixtures._bytes_of(path).size())


static func _case_data_creature_types(res: Dictionary) -> void:
	var want: Array[String] = ["Assembly", "Beast", "Daemon", "Elemental", "Ethereal", "Fey", "Hominid", "Immortal",
		"Mire", "Myth", "Plant", "Undead"]
	var types: Array[String] = ContractBuilderData.creature_types()
	var ends: bool = types.size() == 12 and types[0] == "Assembly" and types[11] == "Undead"
	TestFixtures.check(res, "data_creature_types", ends and BuilderFixtures._repeats(types).is_empty() and types == want,
		", ".join(types))


static func _case_data_tradition_names(res: Dictionary) -> void:
	var want: Array[String] = ["Brave", "Chymist", "Divine", "Hellion", "Honorable", "Mage", "Mystech", "Performer",
		"Sorcerer", "Warrior"]
	var names: Array[String] = ContractBuilderData.tradition_names()
	TestFixtures.check(res, "data_tradition_names", names == want, ", ".join(names))


static func _rows_ok(result: Dictionary, removed: int, line: int) -> bool:
	return bool(result["ok"]) and int(result.get("removed", -1)) == removed and int(result["line"]) == line


static func _case_writer_replace_rows_lf(res: Dictionary) -> void:
	var path: String = ContractBuilderData.descriptions_path
	var header: String = "Contract Name\tDescription"
	var keys: Array[String] = ["Lamp Run"]
	var two: Array[PackedStringArray] = [PackedStringArray(["Lamp Run", "A"]), PackedStringArray(["Lamp Run", "B"])]
	var added: Dictionary = TsvRowWriter.replace_rows(path, 0, keys, two)
	TestFixtures.check(res, "writer_replace_rows_lf_add", _rows_ok(added, 0, 1)
		and BuilderFixtures._bytes_of(path) == (header + "\nLamp Run\tA\nLamp Run\tB").to_ascii_buffer(), BuilderFixtures._dict_text(added, ROWS_KEYS))
	var one: Array[PackedStringArray] = [PackedStringArray(["Lamp Run", "C"])]
	var replaced: Dictionary = TsvRowWriter.replace_rows(path, 0, keys, one)
	TestFixtures.check(res, "writer_replace_rows_lf_replace", _rows_ok(replaced, 2, 1)
		and BuilderFixtures._bytes_of(path) == (header + "\nLamp Run\tC").to_ascii_buffer(), BuilderFixtures._dict_text(replaced, ROWS_KEYS))
	var none: Array[PackedStringArray] = []
	var removed: Dictionary = TsvRowWriter.replace_rows(path, 0, keys, none)
	TestFixtures.check(res, "writer_replace_rows_lf_remove", _rows_ok(removed, 1, -1)
		and BuilderFixtures._bytes_of(path) == header.to_ascii_buffer(), BuilderFixtures._dict_text(removed, ROWS_KEYS))
	var nobody: Array[String] = ["Nobody"]
	var nothing: Dictionary = TsvRowWriter.replace_rows(path, 0, nobody, none)
	TestFixtures.check(res, "writer_replace_rows_lf_nothing", _rows_ok(nothing, 0, -1)
		and BuilderFixtures._bytes_of(path) == header.to_ascii_buffer(), BuilderFixtures._dict_text(nothing, ROWS_KEYS))


static func _case_writer_replace_rows_crlf(res: Dictionary) -> void:
	var path: String = BuilderFixtures.SCRATCH_DIR + "/rows_crlf.tsv"
	if not BuilderFixtures._store_text(path, "H1\tH2\r\nx\t1\r\ny\t2\r\nx\t3"):
		TestFixtures.check(res, "writer_replace_rows_crlf_setup", false, "cannot write %s" % path)
		return
	var x: Array[String] = ["x"]
	var nine: Array[PackedStringArray] = [PackedStringArray(["x", "9"])]
	var first: Dictionary = TsvRowWriter.replace_rows(path, 0, x, nine)
	TestFixtures.check(res, "writer_replace_rows_crlf_first", _rows_ok(first, 2, 1)
		and BuilderFixtures._bytes_of(path) == "H1\tH2\r\nx\t9\r\ny\t2".to_ascii_buffer(), BuilderFixtures._dict_text(first, ROWS_KEYS))
	var y: Array[String] = ["y"]
	var pair: Array[PackedStringArray] = [PackedStringArray(["y", "7"]), PackedStringArray(["z", "8"])]
	var second: Dictionary = TsvRowWriter.replace_rows(path, 0, y, pair)
	TestFixtures.check(res, "writer_replace_rows_crlf_second", _rows_ok(second, 1, 2)
		and BuilderFixtures._bytes_of(path) == "H1\tH2\r\nx\t9\r\ny\t7\r\nz\t8".to_ascii_buffer(), BuilderFixtures._dict_text(second, ROWS_KEYS))


#The CRLF shape plus a line whose key cell is blank, which the blank key must leave alone.
static func _case_writer_replace_rows_keys(res: Dictionary) -> void:
	var path: String = BuilderFixtures.SCRATCH_DIR + "/rows_keys.tsv"
	var none: Array[PackedStringArray] = []
	var blank_and_x: Array[String] = ["", "x"]
	var stored: bool = BuilderFixtures._store_text(path, "H1\tH2\r\nx\t1\r\ny\t2\r\nx\t3\r\n\t4")
	var blank: Dictionary = TsvRowWriter.replace_rows(path, 0, blank_and_x, none)
	TestFixtures.check(res, "writer_replace_rows_keys_blank", stored and _rows_ok(blank, 2, -1)
		and BuilderFixtures._bytes_of(path) == "H1\tH2\r\ny\t2\r\n\t4".to_ascii_buffer(), BuilderFixtures._dict_text(blank, ROWS_KEYS))
	var padded: Array[String] = [" x "]
	stored = BuilderFixtures._store_text(path, "H1\tH2\r\nx\t1\r\ny\t2")
	var trimmed: Dictionary = TsvRowWriter.replace_rows(path, 0, padded, none)
	TestFixtures.check(res, "writer_replace_rows_keys_trim", stored and _rows_ok(trimmed, 1, -1)
		and BuilderFixtures._bytes_of(path) == "H1\tH2\r\ny\t2".to_ascii_buffer(), BuilderFixtures._dict_text(trimmed, ROWS_KEYS))


#A bad row after a good one refuses the whole call and the file keeps its bytes.
static func _case_writer_replace_rows_refuse(res: Dictionary) -> void:
	var path: String = BuilderFixtures.SCRATCH_DIR + "/rows_refuse.tsv"
	var shape: String = "H1\tH2\r\nx\t1\r\ny\t2\r\nx\t3"
	var keys: Array[String] = ["x"]
	var cases: Array = [["ascii", PackedStringArray(["x", "caf" + char(233)])],
		["tab", PackedStringArray(["x", "a\tb"])], ["width", PackedStringArray(["x", "1", "2"])]]
	for item: Array in cases:
		var stored: bool = BuilderFixtures._store_text(path, shape)
		var rows: Array[PackedStringArray] = [PackedStringArray(["x", "fine"]), item[1] as PackedStringArray]
		var refused: Dictionary = TsvRowWriter.replace_rows(path, 0, keys, rows)
		TestFixtures.check(res, "writer_replace_rows_refuse_" + String(item[0]), stored and not bool(refused["ok"])
			and String(refused["error"]) != "" and int(refused["line"]) == -1 and int(refused["removed"]) == 0
			and BuilderFixtures._bytes_of(path) == shape.to_ascii_buffer(), BuilderFixtures._dict_text(refused, ROWS_KEYS))


#Game mode, so _apply takes the PixelSlider path; the slider never enters the tree.
static func _case_pixel_slider(res: Dictionary) -> void:
	var slider: ToolPixelSlider = ToolPixelSlider.make()
	TestFixtures.check(res, "pixel_slider_make", slider.custom_minimum_size == Vector2(120, 21)
		and slider.size_flags_horizontal == Control.SIZE_EXPAND_FILL and slider.mouse_filter == Control.MOUSE_FILTER_PASS,
		"size %s, flags %d, mouse %d" % [str(slider.custom_minimum_size), slider.size_flags_horizontal, slider.mouse_filter])
	slider.min_value = 1.0
	slider.max_value = 100.0
	var heard: Array[float] = []
	slider.value_changed.connect(func(v: float) -> void: heard.append(v))
	slider._apply(15.0)
	TestFixtures.check(res, "pixel_slider_apply", heard.size() == 1 and is_equal_approx(heard[0], 15.0)
		and is_equal_approx(slider.value, 15.0), "value %.1f, heard %s" % [slider.value, str(heard)])
	slider.set_value_silent(40.0)
	TestFixtures.check(res, "pixel_slider_silent", heard.size() == 1 and is_equal_approx(slider.value, 40.0),
		"value %.1f, heard %s" % [slider.value, str(heard)])
	slider.free()


#ToolListRow: made from its scene, the selected frame colors, the strip and the row height.
static func _case_tool_list_row(res: Dictionary) -> void:
	var row: ToolListRow = ToolListRow.make_row()
	TestFixtures.check(res, "tl_toollistrow_make", row != null and row is ListRow, "make_row() gave %s" % str(row))
	if row == null:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	#run() starts inside the main scene's _ready, where the root refuses add_child until a frame passes.
	await tree.process_frame
	tree.root.add_child(row)
	row.size = Vector2(200.0, ToolListRow.ROW_HEIGHT)
	TestFixtures.check(res, "tl_toollistrow_height", is_equal_approx(row.custom_minimum_size.y, 34.0),
		"min height %.1f" % row.custom_minimum_size.y)
	var plain: ListRow = ListRow.new()
	var idle_hi: Color = row.hi
	var idle_lo: Color = row.lo
	TestFixtures.check(res, "tl_toollistrow_look", idle_hi == plain.hi and idle_lo == plain.lo and row.fill == plain.fill,
		"hi %s vs %s" % [str(idle_hi), str(plain.hi)])
	plain.free()
	row.selected = true
	TestFixtures.check(res, "tl_toollistrow_selected", row.hi == ListRow.PICKED_EDGE and row.lo == ListRow.PICKED_EDGE,
		"hi %s, lo %s" % [str(row.hi), str(row.lo)])
	row.selected = false
	TestFixtures.check(res, "tl_toollistrow_unselected", row.hi == idle_hi and row.lo == idle_lo,
		"hi %s, lo %s" % [str(row.hi), str(row.lo)])
	await TestFixtures.frames(row)
	TestFixtures.check(res, "tl_toollistrow_strip_off", row.strip_color.a == 0.0 and row.is_inside_tree(),
		"strip alpha %.2f" % row.strip_color.a)
	row.strip_color = Color.RED
	await TestFixtures.frames(row)
	TestFixtures.check(res, "tl_toollistrow_strip_on", row.strip_color == Color.RED and row.is_inside_tree(),
		"strip %s" % str(row.strip_color))
	row.queue_free()
	await tree.process_frame


#BuilderShot refuses to run without a window, and this suite runs headless.
static func _case_builder_shot_headless(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ran: bool = await BuilderShot.run(tree.root, "1", "")
	var headless: bool = DisplayServer.get_name() == "headless"
	TestFixtures.check(res, "tl_buildershot_headless", not headless or not ran,
		"run returned %s under %s" % [str(ran), DisplayServer.get_name()])


static func _row_values(rows: Array[Dictionary], key: String) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(String(row.get(key, "")))
	return out
