class_name BuilderRowWriterTests

#ContractRowWriter on user:// copies of the fourteen fixture sheets (BuilderFixtures): the Min Mercs, Local and
#Unsavory cells, the Help rows, the Descriptions.tsv rows it writes; ContractRebuild, the Review page text and
#Confirm on the real scene.
#Run: godot --headless --path . -- --builder-rowwriter-tests

const BUILDER_SCENE: String = "res://Scenes/Tools/ContractBuilder.tscn"
const MERCS_LOCAL_HEADER := "\tMin Mercs\tMax Mercs\tLocal"


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var sums: Dictionary = SheetFixtures.sheet_sums()
	BuilderFixtures._scratch_case(res, "row_writer_check", _case_row_writer_check)
	BuilderFixtures._scratch_case(res, "row_writer_mercs", _case_row_writer_mercs)
	BuilderFixtures._scratch_case(res, "draft_mercs", _case_draft_mercs)
	BuilderFixtures._scratch_case(res, "draft_local", _case_draft_local)
	BuilderFixtures._scratch_case(res, "row_writer_local", _case_row_writer_local)
	_case_draft_unsavory(res)
	BuilderFixtures._scratch_case(res, "help_rows_author", _case_help_rows_author)
	BuilderFixtures._scratch_case(res, "row_writer_append", _case_row_writer_append)
	BuilderFixtures._scratch_case(res, "row_writer_replace", _case_row_writer_replace)
	BuilderFixtures._scratch_case(res, "row_writer_mapped_name", _case_row_writer_mapped_name)
	BuilderFixtures._scratch_case(res, "row_writer_new_type", _case_row_writer_new_type)
	BuilderFixtures._scratch_case(res, "row_writer_new_org", _case_row_writer_new_org)
	BuilderFixtures._scratch_case(res, "row_writer_descriptions", _case_row_writer_descriptions)
	BuilderFixtures._scratch_case(res, "row_writer_check_description", _case_row_writer_check_description)
	BuilderFixtures._scratch_case(res, "row_writer_descriptions_sheet", _case_row_writer_descriptions_sheet)
	_case_rebuild_parse(res)
	_case_rebuild_run(res)
	BuilderFixtures._scratch_case(res, "review_text", _case_review_text)
	await _case_confirm_flow(res)
	SheetFixtures.tsv_guard(res, sums)
	SheetFixtures.fixture_check(res, "fixture_untouched")
	return TestFixtures.summarize(res, "BUILDER ROW WRITER")


static func _case_row_writer_check(res: Dictionary) -> void:
	var blank: String = ContractRowCheck.check(ContractDraft.new())
	TestFixtures.check(res, "row_writer_check_blank", blank == ContractRowCheck.NAME_EMPTY, blank)
	var draft: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_pass", reason == "", reason)
	var missed: Array[String] = []
	for title: String in ["Rescue", "Res'cue", "rescue", " Rescue "]:
		draft.contract_name = title
		reason = ContractRowCheck.check(draft)
		if not reason.ends_with("the row Rescue"):
			missed.append("%s: %s" % [title, reason])
	TestFixtures.check(res, "row_writer_check_collision", missed.is_empty(), TestFixtures.detail(missed, 4, "names pass"))
	draft.contract_name = "Rescue"
	draft.source_name = "Rescue"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_source", reason == "", reason)
	draft.source_name = "Escort"
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_other_source", reason.ends_with("the row Rescue"), reason)
	var cases: Array = [["contract_name", BuilderFixtures.FULL_NAME + "x", "Contract Name is 25 characters; the limit is 24"],
		["contract_type", " ", ContractRowCheck.TYPE_EMPTY],
		["issuer_type", "guild", "Issuer Type must be person, place or org"],
		["issuer", " ", ContractRowCheck.ISSUER_EMPTY],
		["style", "", "Style must be check, event or timeline"],
		["level_min", 241, "Level Min 241 is above Level Max 240"],
		["difficulty_min", 5.5, "Difficulty Min 5.5 is above Difficulty Max 5.0"]]
	var wrong: Array[String] = []
	for item: Array in cases:
		var broken: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
		broken.set(StringName(String(item[0])), item[1])
		var got: String = ContractRowCheck.check(broken)
		if got != String(item[2]):
			wrong.append("%s: %s" % [String(item[0]), got])
	TestFixtures.check(res, "row_writer_check_reasons", wrong.is_empty(),
		TestFixtures.detail(wrong, cases.size(), "reasons off"))
	var trailing: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	trailing.issuer_type = ContractRowWriter.ORG_ISSUER
	trailing.issuer = "Guild of Lamps, "
	reason = ContractRowCheck.check(trailing)
	var trailing_orgs: Array[String] = ContractRowWriter.new_orgs(trailing)
	TestFixtures.check(res, "row_writer_check_org_trailing_comma", reason == "" and trailing_orgs == ["Guild of Lamps"],
		"%s; %s" % [reason, ", ".join(trailing_orgs)])
	trailing.issuer = "Guild of Lamps, " + BuilderFixtures.QUOTED_CELL
	reason = ContractRowCheck.check(trailing)
	TestFixtures.check(res, "row_writer_check_org_quote", reason == ContractRowCheck.ORG_INVALID % BuilderFixtures.QUOTED_CELL, reason)
	var templated: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	templated.description_template = BuilderFixtures.QUOTED_CELL
	reason = ContractRowCheck.check(templated)
	TestFixtures.check(res, "row_writer_check_template_quote", reason == "", reason)
	var staffed: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	var both: Array[String] = ["Support", "Guide"]
	staffed.roles = both
	staffed.required_roles = both.duplicate()
	reason = ContractRowCheck.check(staffed)
	var writer_header: Array[String] = ContractBuilderData.header()
	var roles_text: String = staffed.row_cells(writer_header)[writer_header.find("Roles")]
	TestFixtures.check(res, "row_writer_required_roles", reason == "" and roles_text == "Support*, Guide*",
		"%s; roles '%s'" % [reason, roles_text])
	var told: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	var said: Array[String] = ["He said " + char(34) + "no" + char(34) + "."]
	told.descriptions = said
	reason = ContractRowCheck.check(told)
	var written: Dictionary = ContractRowWriter.write(told) if reason == "" else {}
	TestFixtures.check(res, "row_writer_description_quote", reason == "" and bool(written.get("ok", false))
		and ContractBuilderData.descriptions_for("Lamp Run") == said,
		"%s; %s" % [reason, BuilderFixtures._text_of(ContractBuilderData.descriptions_path).c_escape()])
	var file_off: Array[String] = []
	var forbidden: String = "\\/:*?<>|"
	for i: int in range(forbidden.length()):
		var refused: ContractDraft = BuilderFixtures._writer_draft("Hunt%sWolves" % forbidden[i])
		var got: String = ContractRowCheck.check(refused)
		if got != "Contract Name holds %s, which a file name cannot hold" % forbidden[i]:
			file_off.append("%s: %s" % [refused.contract_name, got])
	for title: String in ["Con", "C'on", "nul", "Aux.Two", "COM0", "lpt9"]:
		var got: String = ContractRowCheck.check(BuilderFixtures._writer_draft(title))
		if not got.ends_with("which Windows reserves"):
			file_off.append("%s: %s" % [title, got])
	for title: String in ["Console", "COM10", "Mr. Fox", "Null"]:
		var got: String = ContractRowCheck.check(BuilderFixtures._writer_draft(title))
		if got != "":
			file_off.append("%s: %s" % [title, got])
	TestFixtures.check(res, "row_writer_check_file_name", file_off.is_empty(),
		TestFixtures.detail(file_off, 18, "names off"))


#The row writer refuses a merc end outside 1..5 and Min Mercs above Max Mercs; 0 is a blank cell.
static func _case_row_writer_mercs(res: Dictionary) -> void:
	var cases: Array = [["solo", 1, 1, ""], ["range", 2, 5, ""], ["blank", 0, 0, ""],
		["min_above_max", 4, 2, "Min Mercs 4 is above Max Mercs 2"], ["min_above_default", 4, 0, "Min Mercs 4 is above Max Mercs 3"],
		["max_7", 0, 7, "Max Mercs must be 1 to 5, got 7"],
		["min_7", 7, 0, "Min Mercs must be 1 to 5, got 7"], ["min_negative", -1, 3, "Min Mercs must be 1 to 5, got -1"]]
	for item: Array in cases:
		var draft: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
		draft.merc_min = int(item[1])
		draft.merc_max = int(item[2])
		var got: String = ContractRowCheck.check(draft)
		TestFixtures.check(res, "row_writer_mercs_" + String(item[0]), got == String(item[3]), got)


#Min Mercs and Max Mercs survive from_row, cell, to_dict and from_dict; a 0 writes a blank cell.
static func _case_draft_mercs(res: Dictionary) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row({"Contract Name": "TEST Mercs", "Min Mercs": "2", "Max Mercs": "4"})
	var header: Array[String] = ["Contract Name", "Min Mercs", "Max Mercs"]
	var cells: Array[String] = draft.row_cells(header)
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(draft.to_dict())
	var blank: Array[String] = ContractDraft.new().row_cells(header)
	TestFixtures.check(res, "draft_round_trip", ", ".join(cells) == "TEST Mercs, 2, 4" and copy.merc_min == 2
		and copy.merc_max == 4 and blank[1] == "" and blank[2] == "",
		"cells %s, copy %d to %d" % [", ".join(cells), copy.merc_min, copy.merc_max])


#Local survives from_row, cell, to_dict and from_dict; TRUE in any case sets it, anything else clears it.
static func _case_draft_local(res: Dictionary) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row({"Contract Name": "TEST Local", "Local": " true "})
	var header: Array[String] = ["Contract Name", "Local"]
	var cells: Array[String] = draft.row_cells(header)
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(draft.to_dict())
	var off: Array[String] = []
	for raw: String in ["", "FALSE", "yes"]:
		var other: ContractDraft = ContractDraft.new()
		other.from_row({"Contract Name": "TEST Away", "Local": raw})
		if other.local or other.row_cells(header)[1] != "":
			off.append(raw)
	TestFixtures.check(res, "draft_local_round_trip", draft.local and ", ".join(cells) == "TEST Local, TRUE"
		and copy.local and bool(draft.to_dict()["local"]) and off.is_empty(),
		"cells %s, copy %s, off %s" % [", ".join(cells), str(copy.local), ", ".join(PackedStringArray(off))])


#Unsavory survives to_dict, from_dict and cell; a blank cell reads 0; old TRUE cells read 100 in both readers.
static func _case_draft_unsavory(res: Dictionary) -> void:
	var draft: ContractDraft = ContractDraft.new()
	draft.unsavory = 35
	var copy: ContractDraft = ContractDraft.new()
	copy.from_dict(draft.to_dict())
	var header: Array[String] = ["Contract Name", "Unsavory"]
	var cell: String = copy.row_cells(header)[1]
	TestFixtures.check(res, "draft_unsavory_round_trip", copy.unsavory == 35 and cell == "35",
		"copy %d cell %s" % [copy.unsavory, cell])
	var blank: ContractDraft = ContractDraft.new()
	blank.from_row({"Contract Name": "TEST Clean", "Unsavory": ""})
	var missing: ContractDraft = ContractDraft.new()
	missing.from_row({"Contract Name": "TEST Old"})
	TestFixtures.check(res, "draft_unsavory_blank", blank.unsavory == 0 and missing.unsavory == 0
		and blank.row_cells(header)[1] == "", "blank %d missing %d" % [blank.unsavory, missing.unsavory])
	var marked: ContractDraft = ContractDraft.new()
	marked.from_row({"Contract Name": "TEST Vile", "Unsavory": "true"})
	var data: ContractData = BuilderFixtures._build({"Contract Name": "TEST Vile", "Contract Type": "Escort", "Unsavory": "true"})
	TestFixtures.check(res, "unsavory_true_reads_100", marked.unsavory == 100 and data != null
		and data.unsavory == 100, "draft %d data %s" % [marked.unsavory, str(data.unsavory) if data != null else "null"])
	var reads: Array[int] = []
	for raw: String in ["150", "-5", "42.4", "no"]:
		reads.append(ContractResourceBuilder.unsavory_percent(raw))
	var before: int = ContractResourceBuilder.last_warnings.size()
	var odd: ContractData = BuilderFixtures._build({"Contract Name": "TEST Odd", "Contract Type": "Escort", "Unsavory": "vile"})
	var warned: int = ContractResourceBuilder.last_warnings.size() - before
	TestFixtures.check(res, "unsavory_cell_reader", str(reads) == "[100, 0, 42, 0]" and odd != null
		and odd.unsavory == 0 and warned == 1, "reads %s, odd warnings %d" % [str(reads), warned])


#On a 42 column sheet the row writer puts TRUE in the Local column for a local draft and leaves it blank
#otherwise. The scratch fixture has 39 columns, so its header gains the three tail columns first.
static func _case_row_writer_local(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var lines: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	lines[0] += MERCS_LOCAL_HEADER
	var stored: bool = BuilderFixtures._store_text(path, "\n".join(lines))
	var header: Array[String] = ContractBuilderData.header()
	TestFixtures.check(res, "row_writer_local_header", stored and header.size() == 42
		and header[41] == "Local", "%d cells, stored %s" % [header.size(), str(stored)])
	var near: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	near.local = true
	var away: ContractDraft = BuilderFixtures._writer_draft("Lamp Watch")
	var first: Dictionary = ContractRowWriter.write(near)
	var second: Dictionary = ContractRowWriter.write(away)
	var rows: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var near_cells: PackedStringArray = rows[int(first["line"])].split("\t") if bool(first["ok"]) else PackedStringArray()
	var away_cells: PackedStringArray = rows[int(second["line"])].split("\t") if bool(second["ok"]) else PackedStringArray()
	TestFixtures.check(res, "row_writer_local_true", near_cells.size() == 42 and near_cells[41] == "TRUE"
		and near_cells[0] == "Caravan Watch", "%s; %d cells" % [BuilderFixtures._dict_text(first, BuilderFixtures.WRITTEN_KEYS), near_cells.size()])
	TestFixtures.check(res, "row_writer_local_blank", away_cells.size() == 42 and away_cells[41] == ""
		and away_cells[0] == "Lamp Watch", "%s; %d cells" % [BuilderFixtures._dict_text(second, BuilderFixtures.WRITTEN_KEYS), away_cells.size()])


#HelpRowsAuthor writes five Cat-copy rows, their checks and descriptions, then skips them all on a rerun.
#The scratch Types.tsv gains Help first, as the live sheet has it, so the writer adds no type.
static func _case_help_rows_author(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var lines: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	lines[0] += MERCS_LOCAL_HEADER
	var stored: bool = BuilderFixtures._store_text(path, "\n".join(lines))
	var typed: Dictionary = TsvRowWriter.set_column_cell(ContractBuilderData.types_path,
		ContractBuilderData.TYPES_COLUMN, "Help")
	var header: Array[String] = ContractBuilderData.header()
	TestFixtures.check(res, "help_setup", stored and bool(typed["ok"]) and header.size() == 42,
		"stored %s, typed %s, %d header cells" % [str(stored), str(typed["ok"]), header.size()])
	var watched: Array[String] = [path, ContractBuilderData.checks_path, ContractBuilderData.descriptions_path,
		ContractBuilderData.types_path, ContractBuilderData.organizations_path]
	var before: Array[PackedByteArray] = []
	for sheet: String in watched:
		before.append(BuilderFixtures._bytes_of(sheet))
	var rows_before: int = BuilderFixtures._text_of(path).split("\n").size()
	var checks_before: int = BuilderFixtures._text_of(ContractBuilderData.checks_path).split("\n").size()
	var descriptions_before: int = BuilderFixtures._text_of(ContractBuilderData.descriptions_path).split("\n").size()
	var records: Array[Dictionary] = HelpRowsAuthor.author()
	var bad: Array[String] = []
	for record: Dictionary in records:
		if not bool(record["ok"]) or not bool(record["check"]) or bool(record["exists"]):
			bad.append("%s %s" % [String(record["name"]), String(record["error"])])
	TestFixtures.check(res, "help_records", records.size() == 5 and bad.is_empty(),
		"%d records; off %s" % [records.size(), "; ".join(PackedStringArray(bad))])
	var after: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var want: Array[String] = _help_expected_cells(header)
	var completion: int = header.find("Completion")
	var off: Array[String] = []
	var completions: Array[String] = []
	for i: int in range(rows_before, after.size()):
		var cells: PackedStringArray = after[i].split("\t")
		if cells.size() != 42:
			off.append("line %d has %d cells" % [i, cells.size()])
			continue
		completions.append(cells[completion].trim_prefix(ContractRowWriter.CHECK_PREFIX))
		for c: int in range(42):
			if c != 0 and c != completion and cells[c] != want[c]:
				off.append("line %d %s %s" % [i, header[c], cells[c]])
	TestFixtures.check(res, "help_contract_rows", after.size() == rows_before + 5 and off.is_empty(),
		"%d lines, was %d; %s" % [after.size(), rows_before, "; ".join(PackedStringArray(off))])
	var cat: Dictionary = {}
	for row: Dictionary in TsvReader.load_header_rows(ContractBuilderData.CONTRACTS_PATH):
		if String(row.get("Contract Name", "")) == "Cat Stuck in Tree!":
			cat = row
	var cat_off: Array[String] = []
	for c: int in range(42):
		if not cat.is_empty() and c != 0 and c != completion and String(cat.get(header[c], "")).strip_edges() != want[c]:
			cat_off.append(header[c])
	TestFixtures.check(res, "help_matches_cat", not cat.is_empty() and cat_off.is_empty(),
		"live Cat row %s; differs at %s" % ["found" if not cat.is_empty() else "absent", ", ".join(PackedStringArray(cat_off))])
	var checks: PackedStringArray = BuilderFixtures._text_of(ContractBuilderData.checks_path).split("\n")
	var names: Array[String] = []
	var widths: Array[int] = []
	for i: int in range(checks_before, checks.size()):
		var cells: PackedStringArray = checks[i].split("\t")
		names.append(cells[0])
		widths.append(cells.size())
	TestFixtures.check(res, "help_check_rows", checks.size() == checks_before + 5
		and widths.count(CheckSheet.WIDTH) == 5 and names == completions,
		"names %s, completions %s" % [", ".join(PackedStringArray(names)), ", ".join(PackedStringArray(completions))])
	var descriptions: int = BuilderFixtures._text_of(ContractBuilderData.descriptions_path).split("\n").size()
	TestFixtures.check(res, "help_descriptions", descriptions == descriptions_before + 10,
		"%d lines, was %d" % [descriptions, descriptions_before])
	TestFixtures.check(res, "help_other_sheets", BuilderFixtures._bytes_of(watched[3]) == before[3]
		and BuilderFixtures._bytes_of(watched[4]) == before[4], "the Types and Organizations copies keep their bytes")
	var written: Array[PackedByteArray] = []
	for sheet: String in watched:
		written.append(BuilderFixtures._bytes_of(sheet))
	var again: Array[Dictionary] = HelpRowsAuthor.author()
	var fresh: int = again.filter(func(r: Dictionary) -> bool: return not bool(r["exists"])).size()
	var changed: Array[String] = []
	for k: int in range(watched.size()):
		if BuilderFixtures._bytes_of(watched[k]) != written[k]:
			changed.append(watched[k].get_file())
	TestFixtures.check(res, "help_rerun_exists", again.size() == 5 and fresh == 0 and changed.is_empty(),
		"%d records, %d not existing, changed %s" % [again.size(), fresh, ", ".join(PackedStringArray(changed))])


#The Cat Stuck in Tree! row cells every Help row repeats; Contract Name and Completion are left blank.
static func _help_expected_cells(header: Array[String]) -> Array[String]:
	var known: Dictionary = {"Contract Type": "Help", "Possible Locations": ", ".join(PackedStringArray(
		HelpRowsAuthor.LOCATIONS)), "Terrain Odds": "Urban 70, Forest 30", "Level Max": "4", "Issuer Type": "person",
		"Issuer": "Commoner", "Difficulty Min": "0.5", "Difficulty Max": "0.5", "Style": "check", "Min Mercs": "1",
		"Max Mercs": "1", "Local": "TRUE"}
	var out: Array[String] = []
	for column: String in header:
		out.append(String(known.get(column, "")))
	return out


static func _case_row_writer_append(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var header: Array[String] = ContractBuilderData.header()
	var draft: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	var written: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_append_ok", bool(written["ok"]) and int(written["line"]) == 9
		and not bool(written["replaced"]) and not bool(written["new_type"]) and not bool(written["new_org"])
		and String(written["name"]) == "Caravan Watch", BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS))
	var lines: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var rows: int = ContractBuilderData.contract_rows().size()
	TestFixtures.check(res, "row_writer_append_cells", rows == 9 and lines.size() == 10
		and lines[lines.size() - 1] == BuilderFixtures._joined(draft.row_cells(header)), "%d rows, %d lines" % [rows, lines.size()])
	TestFixtures.check(res, "row_writer_append_sheets",
		BuilderFixtures._bytes_of(ContractBuilderData.types_path) == BuilderFixtures._bytes_of(SheetFixtures.path(ContractBuilderData.TYPES_PATH))
		and BuilderFixtures._bytes_of(ContractBuilderData.organizations_path)
		== BuilderFixtures._bytes_of(SheetFixtures.path(ContractBuilderData.ORGANIZATIONS_PATH)),
		"the Types and Organizations copies keep their bytes")
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	var again: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_append_collision", not bool(again["ok"]) and int(again["line"]) == -1
		and String(again["error"]).ends_with("the row Caravan Watch") and BuilderFixtures._bytes_of(path) == bytes, BuilderFixtures._dict_text(again, BuilderFixtures.WRITTEN_KEYS))


static func _case_row_writer_replace(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var header: Array[String] = ContractBuilderData.header()
	var before: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var want: int = TsvRowWriter.find_row(path, 0, "Rescue")
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row(ContractBuilderData.contract_row("Rescue"))
	#The sheet's Rescue row leaves Issuer Type, Issuer, Style and Completion blank, and check() refuses those.
	BuilderFixtures._fill_check_issuer(draft)
	draft.difficulty_min = 2.0
	draft.difficulty_max = 4.0
	var written: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_replace_ok", want > 0 and bool(written["ok"]) and bool(written["replaced"])
		and int(written["line"]) == want and not bool(written["new_type"]) and not bool(written["new_org"]),
		BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS))
	var cells: Array[String] = draft.row_cells(header)
	var off: Array[String] = BuilderFixtures._lines_off(before, BuilderFixtures._text_of(path).split("\n"), want, BuilderFixtures._joined(cells))
	var rows: int = ContractBuilderData.contract_rows().size()
	TestFixtures.check(res, "row_writer_replace_lines", rows == 8 and off.is_empty() and cells.has("2.0")
		and cells.has("4.0"), "%d rows; %s" % [rows, TestFixtures.detail(off, before.size(), "lines off")])
	draft.contract_name = "Rescue Caravan"
	written = ContractRowWriter.write(draft)
	off = BuilderFixtures._lines_off(before, BuilderFixtures._text_of(path).split("\n"), want, BuilderFixtures._joined(draft.row_cells(header)))
	rows = ContractBuilderData.contract_rows().size()
	TestFixtures.check(res, "row_writer_rename", bool(written["ok"]) and bool(written["replaced"])
		and int(written["line"]) == want and String(written["name"]) == "Rescue Caravan" and off.is_empty() and rows == 8
		and ContractBuilderData.contract_row("Rescue").is_empty()
		and not ContractBuilderData.contract_row("Rescue Caravan").is_empty(),
		"%s; %d rows; %s" % [BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS), rows, TestFixtures.detail(off, before.size(), "lines off")])


#A sheet name holding a character AsciiNormalizer maps loads in its ASCII form, and Confirm still replaces that row.
static func _case_row_writer_mapped_name(res: Dictionary) -> void:
	var path: String = ContractBuilderData.contracts_path
	var want: int = TsvRowWriter.find_row(path, 0, "Rescue")
	var before: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	if want < 0 or not before[want].begins_with("Rescue\t"):
		TestFixtures.check(res, "row_writer_mapped_setup", false, "no Rescue line at %d" % want)
		return
	before[want] = "Res" + char(0x2019) + "cue Two" + before[want].trim_prefix("Rescue")
	if not BuilderFixtures._store_text(path, "\n".join(before)):
		TestFixtures.check(res, "row_writer_mapped_setup", false, "cannot write %s" % path)
		return
	var found: int = TsvRowWriter.find_row(path, 0, "Res'cue Two")
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row(ContractBuilderData.contract_row("Res'cue Two"))
	BuilderFixtures._fill_check_issuer(draft)
	var replacing: bool = ContractRowWriter.replaces(draft)
	var written: Dictionary = ContractRowWriter.write(draft)
	var row: String = BuilderFixtures._joined(draft.row_cells(ContractBuilderData.header()))
	var off: Array[String] = BuilderFixtures._lines_off(before, BuilderFixtures._text_of(path).split("\n"), want, row)
	var rows: int = ContractBuilderData.contract_rows().size()
	TestFixtures.check(res, "row_writer_mapped_name", found == want and draft.source_name == "Res'cue Two"
		and replacing and bool(written["ok"]) and bool(written["replaced"]) and int(written["line"]) == want
		and rows == 8 and off.is_empty(), "found %d at line %d, source %s, replaces %s; %s; %d rows; %s" % [found,
		want, draft.source_name, str(replacing), BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS), rows,
		TestFixtures.detail(off, before.size(), "lines off")])


static func _case_row_writer_new_type(res: Dictionary) -> void:
	var path: String = ContractBuilderData.types_path
	var crlf: String = char(13) + char(10)
	var before_text: String = BuilderFixtures._text_of(path)
	var before: PackedStringArray = before_text.split(crlf)
	var column: int = before[0].split("\t").find(ContractBuilderData.TYPES_COLUMN)
	var draft: ContractDraft = BuilderFixtures._writer_draft("Night Heist")
	draft.contract_type = "Heist"
	var written: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_new_type_ok", bool(written["ok"]) and bool(written["new_type"])
		and not bool(written["new_org"]) and int(written["line"]) == 9, BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS))
	var after_text: String = BuilderFixtures._text_of(path)
	var cells: PackedStringArray = before[9].split("\t") if before.size() > 9 else PackedStringArray()
	while cells.size() < before[0].split("\t").size():
		cells.append("")
	if column >= 0:
		cells[column] = "Heist"
	var off: Array[String] = BuilderFixtures._lines_off(before, after_text.split(crlf), 9, "\t".join(cells))
	TestFixtures.check(res, "row_writer_new_type_cell", column >= 0 and off.is_empty(),
		"column %d; %s" % [column, TestFixtures.detail(off, before.size(), "lines off")])
	var bare: int = after_text.count("\n") - after_text.count(crlf)
	TestFixtures.check(res, "row_writer_new_type_crlf", after_text.count(crlf) == before_text.count(crlf) and bare == 0
		and not after_text.ends_with("\n"), "%d CRLF, was %d; %d bare LF" % [after_text.count(crlf),
		before_text.count(crlf), bare])
	var second: ContractDraft = BuilderFixtures._writer_draft("Day Heist")
	second.contract_type = "Heist"
	var again: Dictionary = ContractRowWriter.write(second)
	TestFixtures.check(res, "row_writer_known_type", bool(again["ok"]) and not bool(again["new_type"])
		and int(again["line"]) == 10 and BuilderFixtures._text_of(path) == after_text, BuilderFixtures._dict_text(again, BuilderFixtures.WRITTEN_KEYS))


static func _case_row_writer_new_org(res: Dictionary) -> void:
	var path: String = ContractBuilderData.organizations_path
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Watch")
	draft.issuer_type = "org"
	draft.issuer = "Guild of Lamps, Guild of Ropes"
	var written: Dictionary = ContractRowWriter.write(draft)
	var text: String = BuilderFixtures._text_of(path)
	var names: Array[String] = ["Guild of Lamps", "Guild of Ropes"]
	TestFixtures.check(res, "row_writer_new_org_ok", bool(written["ok"]) and bool(written["new_org"])
		and not bool(written["new_type"]) and text == "Name\tType\tHome\nGuild of Lamps\t\t\nGuild of Ropes\t\t"
		and written["new_orgs"] == names, "%s; %s" % [BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS), text.c_escape()])
	var second: ContractDraft = BuilderFixtures._writer_draft("Lamp Guard")
	second.issuer_type = "org"
	second.issuer = "Guild of Lamps, Guild of Ropes"
	var again: Dictionary = ContractRowWriter.write(second)
	TestFixtures.check(res, "row_writer_known_org", bool(again["ok"]) and not bool(again["new_org"])
		and BuilderFixtures._text_of(path) == text, BuilderFixtures._dict_text(again, BuilderFixtures.WRITTEN_KEYS))


static func _case_row_writer_descriptions(res: Dictionary) -> void:
	var path: String = ContractBuilderData.descriptions_path
	var header: String = "Contract Name\tDescription"
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	var texts: Array[String] = ["First %target%", " ", "Second"]
	draft.descriptions = texts
	var written: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_descriptions_ok", bool(written["ok"]) and int(written["descriptions"]) == 2
		and int(written["descriptions_removed"]) == 0, _described_text(written))
	TestFixtures.check(res, "row_writer_descriptions_rows", BuilderFixtures._bytes_of(path)
		== (header + "\nLamp Run\tFirst %target%\nLamp Run\tSecond").to_ascii_buffer(), BuilderFixtures._text_of(path).c_escape())
	draft.source_name = "Lamp Run"
	draft.contract_name = "Lamp Run Two"
	var only: Array[String] = ["Only"]
	draft.descriptions = only
	written = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_descriptions_rename", bool(written["ok"]) and bool(written["replaced"])
		and int(written["descriptions"]) == 1 and int(written["descriptions_removed"]) == 2
		and ContractBuilderData.descriptions_for("Lamp Run").is_empty()
		and ContractBuilderData.descriptions_for("Lamp Run Two") == only
		and BuilderFixtures._bytes_of(path) == (header + "\nLamp Run Two\tOnly").to_ascii_buffer(),
		"%s; %s" % [_described_text(written), BuilderFixtures._text_of(path).c_escape()])
	#Loading the renamed row again sets source_name to the new name, as from_row does.
	draft.source_name = "Lamp Run Two"
	var empty: Array[String] = []
	draft.descriptions = empty
	written = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_descriptions_cleared", bool(written["ok"]) and int(written["descriptions"]) == 0
		and int(written["descriptions_removed"]) == 1 and BuilderFixtures._bytes_of(path) == header.to_ascii_buffer()
		and not ContractBuilderData.contract_row("Lamp Run Two").is_empty()
		and ContractBuilderData.contract_row("Lamp Run").is_empty(),
		"%s; %s" % [_described_text(written), BuilderFixtures._text_of(path).c_escape()])


static func _case_row_writer_check_description(res: Dictionary) -> void:
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	var bad: Array[String] = ["ok", "bad" + char(233)]
	draft.descriptions = bad
	var reason: String = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_description", reason.begins_with("Description 2 "), reason)
	var blank_first: Array[String] = ["", "fine"]
	draft.descriptions = blank_first
	reason = ContractRowCheck.check(draft)
	TestFixtures.check(res, "row_writer_check_description_blank", reason == "", reason)


#A Descriptions copy the row writer cannot write (a third column, mixed line endings, swapped columns, a byte order mark)
#refuses the draft in check(), with or without descriptions, so write() keeps both copies' bytes; the same draft writes
#once the copy is put back.
static func _case_row_writer_descriptions_sheet(res: Dictionary) -> void:
	var path: String = ContractBuilderData.descriptions_path
	var refusal: String = "cannot write Descriptions.tsv: "
	var good: PackedByteArray = BuilderFixtures._bytes_of(path)
	var contracts: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilderData.contracts_path)
	var draft: ContractDraft = BuilderFixtures._writer_draft("Lamp Run")
	var texts: Array[String] = ["A"]
	var empty: Array[String] = []
	var sheets: Array = [["width", "Contract Name\tDescription\tNotes".to_utf8_buffer()],
		["mixed", "Contract Name\tDescription\r\nOld Run\tx\nOld Run\ty".to_utf8_buffer()],
		["order", "Description\tContract Name\nOld text\tLamp Run".to_utf8_buffer()],
		["bom", PackedByteArray([239, 187, 191]) + "Contract Name\tDescription".to_utf8_buffer()]]
	for item: Array in sheets:
		var bytes: PackedByteArray = item[1]
		var off: Array[String] = []
		if not SheetFixtures.store_bytes(path, bytes):
			off.append("cannot write the copy")
		var reason: String = ""
		for count: int in [1, 0]:
			draft.descriptions = texts if count == 1 else empty
			reason = ContractRowCheck.check(draft)
			var written: Dictionary = ContractRowWriter.write(draft)
			if not reason.begins_with(refusal) or bool(written["ok"]) or String(written["error"]) != reason:
				off.append("%d descriptions: %s; %s" % [count, reason, _described_text(written)])
		if BuilderFixtures._bytes_of(path) != bytes or BuilderFixtures._bytes_of(ContractBuilderData.contracts_path) != contracts:
			off.append("a copy changed")
		TestFixtures.check(res, "row_writer_descriptions_sheet_" + String(item[0]), off.is_empty(),
			reason if off.is_empty() else "; ".join(PackedStringArray(off)))
	draft.descriptions = texts
	var restored: bool = SheetFixtures.store_bytes(path, good)
	var retried: Dictionary = ContractRowWriter.write(draft)
	TestFixtures.check(res, "row_writer_descriptions_sheet_retry", restored and bool(retried["ok"])
		and int(retried["descriptions"]) == 1 and ContractBuilderData.descriptions_for("Lamp Run") == texts,
		_described_text(retried))


static func _described_text(written: Dictionary) -> String:
	return "%s, descriptions %d, removed %d" % [BuilderFixtures._dict_text(written, BuilderFixtures.WRITTEN_KEYS), int(written.get("descriptions", -1)),
		int(written.get("descriptions_removed", -1))]


static func _case_rebuild_parse(res: Dictionary) -> void:
	var good: Dictionary = ContractRebuild.parse_summary("x\nCONTRACT BUILDER: 8 contracts, 19 events, 0 warnings\ny")
	TestFixtures.check(res, "rebuild_parse_line", bool(good["ok"]) and int(good["contracts"]) == 8
		and int(good["events"]) == 19 and int(good["warnings"]) == 0, str(good))
	var crlf: Dictionary = ContractRebuild.parse_summary("a\r\nCONTRACT BUILDER: 1 contracts, 2 events, 3 warnings\r\n")
	TestFixtures.check(res, "rebuild_parse_crlf", bool(crlf["ok"]) and int(crlf["contracts"]) == 1
		and int(crlf["events"]) == 2 and int(crlf["warnings"]) == 3, str(crlf))
	var texts: Array[String] = ["nothing", "", "CONTRACT BUILDER: many contracts, 1 events, 0 warnings",
		"CONTRACT BUILDER: 1 contracts\nCONTRACT BUILDER: 8 contracts, 19 events, 0 warnings",
		"x CONTRACT BUILDER: 8 contracts, 19 events, 0 warnings"]
	var parsed: Array[String] = []
	for text: String in texts:
		if bool(ContractRebuild.parse_summary(text)["ok"]):
			parsed.append(text.c_escape())
	TestFixtures.check(res, "rebuild_parse_refused", parsed.is_empty(),
		TestFixtures.detail(parsed, texts.size(), "texts parse"))
	var done: String = ContractRebuild.summary_text({"ok": true, "contracts": 8, "events": 19, "warnings": 0})
	var failed: String = ContractRebuild.summary_text({"ok": false, "error": "exit code 1"})
	TestFixtures.check(res, "rebuild_summary_text", done == "rebuild: 8 contracts, 19 events, 0 warnings"
		and failed == "rebuild failed: exit code 1", "%s | %s" % [done, failed])


#Spawns the headless --contract-build child; DRY_BUILD_ENV keeps it from writing the tracked .tres files.
static func _case_rebuild_run(res: Dictionary) -> void:
	var started: int = Time.get_ticks_msec()
	OS.set_environment(HarnessEntry.DRY_BUILD_ENV, "1")
	var result: Dictionary = ContractRebuild.run()
	OS.unset_environment(HarnessEntry.DRY_BUILD_ENV)
	var seconds: float = float(Time.get_ticks_msec() - started) / 1000.0
	#The child is not a harness run, so it builds the live sheet rows only.
	var live: int = DataManager.contract_rows_from(TsvReader.load_tsv(BuilderFixtures.CONTRACTS_TSV)).size()
	TestFixtures.check(res, "rebuild_run", bool(result["ok"]) and int(result["contracts"]) == live and live >= 1
		and int(result["exit_code"]) == 0 and String(result["error"]) == ""
		and String(result["output"]).length() <= ContractRebuild.OUTPUT_TAIL,
		"%s in %.1f s" % [ContractRebuild.summary_text(result), seconds])


static func _case_review_text(res: Dictionary) -> void:
	var blank: String = ReviewPage.review_text(ContractDraft.new())
	TestFixtures.check(res, "review_text_blank", blank == "%s\n\n%s" % [ReviewPage.WRITE_NEW, ReviewPage.EMPTY_TEXT],
		blank.c_escape())
	var plain: PackedStringArray = ReviewPage.review_text(BuilderFixtures._writer_draft("Caravan Watch")).split("\n")
	TestFixtures.check(res, "review_text_new", plain[0] == ReviewPage.WRITE_NEW and plain[1] == ""
		and plain.has("Contract Name: Caravan Watch") and plain.has("Issuer: Noble") and not plain.has(ReviewPage.FOLLOW_UPS),
		" | ".join(plain))
	var draft: ContractDraft = ContractDraft.new()
	draft.from_row(ContractBuilderData.contract_row("Rescue"))
	var loaded: PackedStringArray = ReviewPage.review_text(draft).split("\n")
	TestFixtures.check(res, "review_text_replace", loaded[0] == "Write: replace row Rescue" and loaded[1] == ""
		and loaded.has("Contract Name: Rescue") and not loaded.has(ReviewPage.FOLLOW_UPS), " | ".join(loaded))
	draft.contract_name = "Rescue Caravan"
	var renamed: PackedStringArray = ReviewPage.review_text(draft).split("\n")
	TestFixtures.check(res, "review_text_rename", renamed[0] == "Write: replace row Rescue"
		and renamed[1] == "Rename: Rescue to Rescue Caravan" and renamed[2] == ""
		and renamed.has("Contract Name: Rescue Caravan"), " | ".join(renamed))
	draft.source_name = "Gone"
	var gone: String = ReviewPage.review_text(draft)
	TestFixtures.check(res, "review_text_missing_source", gone.begins_with(ReviewPage.WRITE_NEW + "\n\n"),
		gone.left(60).c_escape())
	var fresh: ContractDraft = BuilderFixtures._writer_draft("Night Heist")
	fresh.contract_type = "Heist"
	fresh.issuer_type = "org"
	fresh.issuer = "Guild of Lamps, Guild of Ropes"
	var lines: PackedStringArray = ReviewPage.review_text(fresh).split("\n")
	var want: PackedStringArray = PackedStringArray([ReviewPage.FOLLOW_UPS, "Stats.tsv derived stat for Heist",
		"Events.tsv event pool for Heist", "New organization Guild of Lamps: fill Type and Home in Organizations.tsv",
		"New organization Guild of Ropes: fill Type and Home in Organizations.tsv"])
	var tail: PackedStringArray = lines.slice(lines.size() - want.size())
	TestFixtures.check(res, "review_text_follow_ups", tail == want and lines[lines.size() - want.size() - 1] == ""
		and lines.has("Issuer: Guild of Lamps, Guild of Ropes"), " | ".join(tail))


#Confirm on the real scene, paths on the copies. The body awaits frames, so it sets and resets the paths itself;
#a draft already in DRAFT_PATH is put back afterwards.
static func _case_confirm_flow(res: Dictionary) -> void:
	var reason: String = SheetFixtures.copy_to_scratch(BuilderFixtures.SCRATCH_DIR)
	if reason != "":
		TestFixtures.check(res, "confirm_flow_setup", false, reason)
		ContractBuilderData.reset_paths()
		return
	var had_draft: bool = FileAccess.file_exists(ContractBuilder.DRAFT_PATH)
	var saved: PackedByteArray = BuilderFixtures._bytes_of(ContractBuilder.DRAFT_PATH) if had_draft else PackedByteArray()
	if had_draft:
		DirAccess.remove_absolute(ContractBuilder.DRAFT_PATH)
	var scene: PackedScene = load(BUILDER_SCENE) as PackedScene
	var node: Node = null
	if scene != null:
		node = scene.instantiate()
	var shell: ContractBuilder = node as ContractBuilder
	if shell == null:
		TestFixtures.check(res, "confirm_flow_scene", false, "cannot instance %s as ContractBuilder" % BUILDER_SCENE)
		if node != null:
			node.free()
	else:
		shell.hosted = true
		shell.rebuild_on_confirm = false
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		#run() starts inside the main scene's _ready, where the root refuses add_child until a frame passes.
		await tree.process_frame
		tree.root.add_child(shell)
		if shell.is_inside_tree():
			await TestFixtures.frames(shell)
			_confirm_checks(res, shell)
			shell.queue_free()
			await tree.process_frame
		else:
			TestFixtures.check(res, "confirm_flow_tree", false, "the root did not take the shell")
			shell.free()
	if FileAccess.file_exists(ContractBuilder.DRAFT_PATH):
		DirAccess.remove_absolute(ContractBuilder.DRAFT_PATH)
	if had_draft and not SheetFixtures.store_bytes(ContractBuilder.DRAFT_PATH, saved):
		TestFixtures.check(res, "confirm_flow_draft_restore", false, "cannot put back %s" % ContractBuilder.DRAFT_PATH)
	ContractBuilderData.reset_paths()


static func _confirm_checks(res: Dictionary, shell: ContractBuilder) -> void:
	var status: Label = shell.get_node("Margin/Column/BottomBar/Status") as Label
	var path: String = ContractBuilderData.contracts_path
	var last: int = shell.pages.size() - 1
	var draft: ContractDraft = BuilderFixtures._writer_draft("Caravan Watch")
	var texts: Array[String] = ["Guard the caravan to %location%", "Keep %target% from the road"]
	draft.descriptions = texts
	draft.check_row = BuilderFixtures._check_cells()
	shell.draft.from_dict(draft.to_dict())
	shell.show_page(last)
	shell.confirm()
	var lines: PackedStringArray = BuilderFixtures._text_of(path).split("\n")
	var said: String = status.text if status != null else ""
	TestFixtures.check(res, "confirm_flow_write", lines.size() == 10
		and lines[lines.size() - 1] == BuilderFixtures._joined(draft.row_cells(ContractBuilderData.header())), "%d lines" % lines.size())
	var kept: bool = FileAccess.file_exists(ContractBuilder.DRAFT_PATH)
	TestFixtures.check(res, "confirm_flow_cleared", shell.draft.is_new() and shell.draft.contract_name == ""
		and shell.index == 0 and not kept, "index %d, name %s, draft file %s" % [shell.index,
		shell.draft.contract_name, str(kept)])
	TestFixtures.check(res, "confirm_flow_status", said == "Wrote Caravan Watch; rebuild skipped", said)
	var described: Array[String] = ContractBuilderData.descriptions_for("Caravan Watch")
	var described_lines: int = BuilderFixtures._text_of(ContractBuilderData.descriptions_path).split("\n").size()
	TestFixtures.check(res, "confirm_flow_descriptions", described.size() == 2 and described == draft.descriptions
		and described_lines == 3, "%d rows, %d lines: %s" % [described.size(), described_lines, " | ".join(described)])
	var checks: Array[String] = ContractBuilderData.check_names()
	var checked: Array[String] = [BuilderFixtures.CHECK_NAME]
	var check_rows: int = ContractBuilderData.check_rows().size()
	TestFixtures.check(res, "confirm_flow_check", check_rows == 1 and checks == checked,
		"%d rows: %s" % [check_rows, ", ".join(checks)])
	var bytes: PackedByteArray = BuilderFixtures._bytes_of(path)
	shell.draft.from_dict(BuilderFixtures._writer_draft("Rescue").to_dict())
	shell.show_page(last)
	shell.confirm()
	said = status.text if status != null else ""
	TestFixtures.check(res, "confirm_flow_refused", said.ends_with("the row Rescue") and BuilderFixtures._bytes_of(path) == bytes
		and shell.draft.contract_name == "Rescue" and shell.draft.issuer == "Noble" and shell.index == last
		and FileAccess.file_exists(ContractBuilder.DRAFT_PATH), "%s; index %d" % [said, shell.index])
	shell.draft.from_row(ContractBuilderData.contract_row("Rescue"))
	BuilderFixtures._fill_check_issuer(shell.draft)
	shell.show_page(last)
	shell.confirm()
	said = status.text if status != null else ""
	var rows: int = ContractBuilderData.contract_rows().size()
	TestFixtures.check(res, "confirm_flow_replace", said == "Replaced Rescue; rebuild skipped" and rows == 9
		and shell.draft.is_new() and shell.index == 0, "%s; %d rows" % [said, rows])
	check_rows = ContractBuilderData.check_rows().size()
	TestFixtures.check(res, "confirm_flow_check_once", check_rows == 1, "%d Checks.tsv rows" % check_rows)
