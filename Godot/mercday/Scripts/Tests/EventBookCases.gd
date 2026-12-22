class_name EventBookCases

#Cases of the event sheet and its readers: the sheet file, the data cell, the line markup, the event resources, the
#click target lookup and the line length list. EventTests runs them.

const TARGETS_PATH: String = "res://Resources/Mercdave/Events/targets.tres"
const TIME_MENU_PATH: String = "res://Scenes/GUI/HUD/TimeMenu.tscn"
const HEADER: Array[String] = ["id", "step", "kind", "text", "data", "notes"]
const KINDS: Array[String] = ["say", "ask", "type", "paint", "pick", "click", "nation", "sys"]
const FACE_TAGS: Array[String] = ["Sad", "Neutral", "Smile", "Happy", "Extra happy", "Angry"]
const FACE_VALUES: Array[int] = [-3, 0, 2, 3, 5, -5]
const SPEED_IDS: Array[StringName] = [&"speed_slow", &"speed_pause", &"speed_play", &"speed_fast", &"speed_faster"]
const SHEET_ROWS: int = 151
const CLICK_ROWS: int = 41
const POS_ROWS: Array[String] = ["ob_08", "ob_09", "ob_10", "ob_45", "ob_47", "ob_48", "ob_49", "ob_51", "ob_52", "ob_53",
	"ob_60", "ob_61", "ob_63r", "ob_64", "ob_65", "ob_53x", "ob_rant01", "ob_rant02", "ob_rant03", "ob_rant04", "ob_rant05",
	"ob_rant06", "ob_rant07", "ob_rant08", "ob_rant09", "ob_rant10", "ob_rant11"]
const PLACED_KINDS: Array[String] = ["say"]
const PLACED_ASK_ROWS: Array[String] = ["ob_08"]
const OB_20_CELL: String = "cam=nation:3;pan=slow;dim=0"
const TARGET_ROWS: int = 34
const OB_04_NOTES: String = "Yes leads to the skip offer."
const OB_10_NOTES: String = "Then: map loads fully zoomed out, centered, 08:00 AM, time force-paused, no GUI."
const OB_20_NOTES: String = "Slow, gentle left > right > left pan, zoomed in."
const OB_27_NOTES: String = "No goes back to step 25."


#A button that decides for itself whether it can take a click.
class ReadyProbe extends Button:
	var answer: bool = false

	func event_ready() -> bool:
		return answer


static func run(res: Dictionary, host: Node) -> void:
	_case_sheet(res)
	_case_sheet_lines(res)
	_case_data_cell(res)
	_case_parse_line(res)
	_case_resources(res)
	await _case_targets(res, host)
	_case_copy_length(res)


static func _case_sheet(res: Dictionary) -> void:
	var entries: Array[Dictionary] = TsvReader.load_header_rows(EventBook.TSV_PATH)
	var known: int = 0
	var counts: Dictionary = {}
	var seen: Dictionary = {}
	var unlisted: Array[String] = []
	var mercday: Array[String] = []
	for entry: Dictionary in entries:
		var id: StringName = StringName(String(entry["id"]))
		seen[id] = true
		if not EventBook.row(id).is_empty():
			known += 1
		var kind_name: String = String(EventBook.kind(id))
		counts[kind_name] = int(counts.get(kind_name, 0)) + 1
		if not KINDS.has(kind_name):
			unlisted.append("%s %s" % [id, kind_name])
		if String(entry["text"]).contains("Mercday"):
			mercday.append(String(id))
	TestFixtures.check(res, "sheet loads every row", entries.size() == SHEET_ROWS and known == SHEET_ROWS,
		"%d rows, %d in the book" % [entries.size(), known])
	var header: Array[String] = TsvReader.header(TsvReader.load_tsv(EventBook.TSV_PATH))
	TestFixtures.check(res, "sheet header is id step kind text data notes", header == HEADER, ", ".join(header))
	var top: int = 0
	for b: int in FileAccess.get_file_as_bytes(EventBook.TSV_PATH):
		top = maxi(top, b)
	TestFixtures.check(res, "sheet bytes are all under 128", top > 0 and top < 128, "highest byte %d" % top)
	TestFixtures.check(res, "sheet ids are unique", seen.size() == entries.size(),
		"%d distinct of %d" % [seen.size(), entries.size()])
	TestFixtures.check(res, "sheet kinds are the eight", unlisted.is_empty(),
		TestFixtures.detail(unlisted, entries.size(), "rows"))
	TestFixtures.check(res, "sheet has 78 say rows and 41 click rows",
		int(counts.get("say", 0)) == 78 and int(counts.get("click", 0)) == CLICK_ROWS, str(counts))
	TestFixtures.check(res, "sheet row of an unknown id is empty", EventBook.row(&"ob_none").is_empty(),
		"%d keys" % EventBook.row(&"ob_none").size())
	var ob_20: Dictionary = EventBook.row(&"ob_20")
	TestFixtures.check(res, "sheet ob_20 text ends It's...", String(ob_20.get("text", "")).ends_with("It's..."),
		String(ob_20.get("text", "")))
	TestFixtures.check(res, "sheet ob_20 notes read left > right > left", String(ob_20.get("notes", "")) == OB_20_NOTES,
		String(ob_20.get("notes", "")))
	TestFixtures.check(res, "sheet ob_10 notes read 08:00 AM", String(EventBook.row(&"ob_10").get("notes", "")) == OB_10_NOTES,
		String(EventBook.row(&"ob_10").get("notes", "")))
	var plain_notes: Dictionary = {&"ob_04": OB_04_NOTES, &"ob_27": OB_27_NOTES, &"ob_68": "", &"ob_69": ""}
	var stale: Array[String] = []
	for key: Variant in plain_notes:
		var id: StringName = key
		var found: String = String(EventBook.row(id).get("notes", "?"))
		if found != String(plain_notes[id]):
			stale.append("%s %s" % [id, found])
	TestFixtures.check(res, "sheet ob_04 ob_27 ob_68 ob_69 notes state the behaviour only", stale.is_empty(),
		TestFixtures.detail(stale, plain_notes.size(), "rows"))
	TestFixtures.check(res, "sheet ob_36 and ob_37 say MercDay",
		EventBook.text(&"ob_36").contains("MercDay") and EventBook.text(&"ob_37").contains("MercDay"),
		EventBook.text(&"ob_36") + " | " + EventBook.text(&"ob_37"))
	TestFixtures.check(res, "sheet text never says Mercday", mercday.is_empty(),
		TestFixtures.detail(mercday, entries.size(), "rows"))
	var dotted: bool = true
	for id: StringName in [&"ob_30", &"ob_31"]:
		var shown: String = EventBook.text(id)
		dotted = dotted and shown.contains("...") and not shown.contains(String.chr(0x2026))
	TestFixtures.check(res, "sheet ob_30 and ob_31 use three periods", dotted,
		EventBook.text(&"ob_30") + " | " + EventBook.text(&"ob_31"))


static func _case_sheet_lines(res: Dictionary) -> void:
	var stray: Array[String] = []
	var no_input: Array[String] = []
	var clicks: int = 0
	var total: int = 0
	for entry: Dictionary in TsvReader.load_header_rows(EventBook.TSV_PATH):
		var id: StringName = StringName(String(entry["id"]))
		var line: EventLine = EventBook.parse_line(EventBook.text(id))
		var shown: String = line.plain()
		total += 1
		if shown.contains("[") or shown.contains("]"):
			stray.append(String(id))
		var missing: bool = false
		match String(EventBook.kind(id)):
			"click":
				clicks += 1
				missing = line.click == &""
			"ask":
				missing = line.choices.size() < 2
			"pick":
				missing = line.pick == &""
			"type":
				missing = line.type_var == &"" or line.type_rule == ""
		if missing:
			no_input.append(String(id))
	TestFixtures.check(res, "sheet lines leave no markup in the shown text", stray.is_empty(),
		TestFixtures.detail(stray, total, "rows"))
	TestFixtures.check(res, "sheet click, ask, pick and type rows carry their input",
		no_input.is_empty() and clicks == CLICK_ROWS, TestFixtures.detail(no_input, total, "rows"))


static func _case_data_cell(res: Dictionary) -> void:
	var pair: Dictionary = {"pos": "tr", "shake": "4"}
	TestFixtures.check(res, "cell parses two keys", EventCell.parse("pos=tr;shake=4") == pair,
		str(EventCell.parse("pos=tr;shake=4")))
	TestFixtures.check(res, "cell trims spaces around keys and values", EventCell.parse(" pos = tr ;  shake= 4 ") == pair,
		str(EventCell.parse(" pos = tr ;  shake= 4 ")))
	var equals: Dictionary = EventCell.parse("cam=nation:3;note=a=b")
	TestFixtures.check(res, "cell value may hold an equals sign", equals.size() == 2 and equals.get("note") == "a=b",
		str(equals))
	TestFixtures.check(res, "cell drops a part without an equals sign", EventCell.parse("pos=tr;stray;shake=4") == pair,
		str(EventCell.parse("pos=tr;stray;shake=4")))
	TestFixtures.check(res, "cell of nothing gives an empty dictionary", EventCell.parse("").is_empty(), "")
	var with_pos: Array[String] = []
	var unstable: Array[String] = []
	var misplaced: Array[String] = []
	var total: int = 0
	for entry: Dictionary in TsvReader.load_header_rows(EventBook.TSV_PATH):
		var id: StringName = StringName(String(entry["id"]))
		var cell: String = String(entry["data"])
		total += 1
		if EventBook.data(id).has("pos"):
			with_pos.append(String(id))
			var placed: bool = PLACED_KINDS.has(String(entry["kind"]))
			if not placed and not (entry["kind"] == "ask" and PLACED_ASK_ROWS.has(String(id))):
				misplaced.append("%s %s" % [id, entry["kind"]])
		if EventCell.format(EventCell.parse(cell)) != cell:
			unstable.append("%s %s" % [id, cell])
	TestFixtures.check(res, "cell pos is on the named say rows and the logo question", with_pos == POS_ROWS,
		", ".join(with_pos))
	TestFixtures.check(res, "no click, nation, pick, type, paint or sys row carries a pos key; say rows and ob_08 may",
		misplaced.is_empty(), ", ".join(misplaced))
	TestFixtures.check(res, "cell format joins keys in order", EventCell.format({"pos": "tr", "shake": 4}) == "pos=tr;shake=4",
		EventCell.format({"pos": "tr", "shake": 4}))
	TestFixtures.check(res, "cell format leaves out a key equal to its default",
		EventCell.format({"pos": "tr", "shake": "0"}, {"shake": 0}) == "pos=tr",
		EventCell.format({"pos": "tr", "shake": "0"}, {"shake": 0}))
	TestFixtures.check(res, "cell format of the ob_20 data cell round trips",
		EventCell.format(EventBook.data(&"ob_20")) == OB_20_CELL, EventCell.format(EventBook.data(&"ob_20")))
	TestFixtures.check(res, "cell format of every sheet data cell round trips", unstable.is_empty(),
		TestFixtures.detail(unstable, total, "rows"))


static func _case_parse_line(res: Dictionary) -> void:
	var plain: EventLine = EventBook.parse_line("Hello there.")
	TestFixtures.check(res, "parse plain text is one unglitched segment",
		plain.segments.size() == 1 and plain.plain() == "Hello there." and plain.segments[0]["glitch"] == &"",
		_show(plain))
	for i: int in range(FACE_TAGS.size()):
		var faced: EventLine = EventBook.parse_line("[%s]Hi" % FACE_TAGS[i])
		TestFixtures.check(res, "parse face tag %s" % FACE_TAGS[i], faced.face == FACE_VALUES[i] and faced.plain() == "Hi",
			_show(faced))
	var upper: EventLine = EventBook.parse_line("[EXTRA HAPPY] Hi")
	TestFixtures.check(res, "parse face tag name is compared in lower case", upper.face == 5 and upper.plain() == "Hi",
		_show(upper))
	var unfaced: EventLine = EventBook.parse_line("Hi")
	TestFixtures.check(res, "parse default face is 2", unfaced.face == 2, _show(unfaced))
	var closed: EventLine = EventBook.parse_line("[Happy]Hi[/Sad]")
	TestFixtures.check(res, "parse close face tag is ignored", closed.face == 3 and closed.plain() == "Hi", _show(closed))
	var brief: EventLine = EventBook.parse_line("a [Glitch]b[/Glitch] c")
	TestFixtures.check(res, "parse brief glitch run",
		brief.segments.size() == 3 and brief.segments[1]["text"] == "b" and brief.segments[1]["glitch"] == &"brief"
		and brief.plain() == "a b c", _show(brief))
	var continuous: EventLine = EventBook.parse_line("[Glitched, Continuous]x[/Glitched, Continuous]")
	TestFixtures.check(res, "parse continuous glitch run",
		continuous.segments.size() == 1 and continuous.segments[0]["glitch"] == &"continuous", _show(continuous))
	var toggled: EventLine = EventBook.parse_line("[Glitch]a[Glitch]b")
	TestFixtures.check(res, "parse glitch ended by a second glitch tag",
		toggled.segments.size() == 2 and toggled.segments[0]["glitch"] == &"brief" and toggled.segments[1]["glitch"] == &"",
		_show(toggled))
	var twice: EventLine = EventBook.parse_line("[Glitch]a[/Glitch] b [Glitch]c[/Glitch]")
	TestFixtures.check(res, "parse two glitch runs",
		twice.segments.size() == 3 and twice.segments[0]["glitch"] == &"brief" and twice.segments[2]["glitch"] == &"brief"
		and twice.plain() == "a b c", _show(twice))
	var choose: EventLine = EventBook.parse_line("Pick one [Choose] Yes | No [/Choose]")
	TestFixtures.check(res, "parse choose gives trimmed choices",
		choose.choices == PackedStringArray(["Yes", "No"]) and choose.pick == &"" and choose.plain() == "Pick one",
		_show(choose) + " " + ", ".join(choose.choices))
	var pick: EventLine = EventBook.parse_line("Where? [Choose]Nation[/Choose]")
	TestFixtures.check(res, "parse choose without a bar sets pick in lower case",
		pick.pick == &"nation" and pick.choices.is_empty() and pick.plain() == "Where?", _show(pick) + " " + pick.pick)
	var typed: EventLine = EventBook.parse_line("Name? [Type]{guild_name}|1-24 characters[/Type]")
	TestFixtures.check(res, "parse type gives the variable and the rule",
		typed.type_var == &"guild_name" and typed.type_rule == "1-24 characters" and typed.plain() == "Name?",
		"%s | %s | %s" % [typed.type_var, typed.type_rule, typed.plain()])
	var click: EventLine = EventBook.parse_line("Press it [Click]bell[/Click]")
	TestFixtures.check(res, "parse click gives the target", click.click == &"bell" and click.plain() == "Press it",
		_show(click) + " " + click.click)
	var unclosed: EventLine = EventBook.parse_line("Pick [Choose]a|b")
	TestFixtures.check(res, "parse input tag without a close tag takes the rest",
		unclosed.choices == PackedStringArray(["a", "b"]) and unclosed.plain() == "Pick", _show(unclosed))
	var by_string: EventLine = EventBook.parse_line("Hi {guild_name}!", {"guild_name": "Reds"})
	TestFixtures.check(res, "parse fills a variable keyed by String", by_string.plain() == "Hi Reds!", by_string.plain())
	var by_name: EventLine = EventBook.parse_line("Hi {guild_name}!", {&"guild_name": "Reds"})
	TestFixtures.check(res, "parse fills a variable keyed by StringName", by_name.plain() == "Hi Reds!", by_name.plain())
	var empty_var: EventLine = EventBook.parse_line("Hi {guild_name}!", {"guild_name": ""})
	var absent_var: EventLine = EventBook.parse_line("Hi {guild_name}!")
	TestFixtures.check(res, "parse leaves an empty or absent variable as written",
		empty_var.plain() == "Hi {guild_name}!" and absent_var.plain() == "Hi {guild_name}!",
		empty_var.plain() + " | " + absent_var.plain())
	var null_var: EventLine = EventBook.parse_line("Hi {guild_name}!", {"guild_name": null})
	TestFixtures.check(res, "parse leaves a null variable as written", null_var.plain() == "Hi {guild_name}!",
		null_var.plain())
	var unknown: EventLine = EventBook.parse_line("a [Foo] b [/Choose] c")
	TestFixtures.check(res, "parse keeps unknown and stray close tags in one segment",
		unknown.segments.size() == 1 and unknown.plain() == "a [Foo] b [/Choose] c", _show(unknown))
	var spaced: EventLine = EventBook.parse_line("a   b\t\n c")
	TestFixtures.check(res, "parse collapses whitespace runs", spaced.plain() == "a b c", spaced.plain())
	var trimmed: EventLine = EventBook.parse_line("  hi  ")
	TestFixtures.check(res, "parse trims both ends of the line", trimmed.segments.size() == 1 and trimmed.plain() == "hi",
		_show(trimmed))
	var mixed: EventLine = EventBook.parse_line("[Happy] Hi [Glitch]there[/Glitch] you [Click]bell[/Click]")
	TestFixtures.check(res, "parse plain equals the joined segments",
		mixed.plain() == "Hi there you" and "".join(_texts(mixed)) == mixed.plain(), _show(mixed))


static func _case_resources(res: Dictionary) -> void:
	var sample: EventScript = EventScript.new()
	for label: String in ["intro", "mid", "intro"]:
		var node: EventNode = EventNode.new()
		node.label = StringName(label)
		sample.nodes.append(node)
	TestFixtures.check(res, "event script finds the index of a label", sample.index_of(&"mid") == 1,
		"index %d" % sample.index_of(&"mid"))
	TestFixtures.check(res, "event script gives -1 for a missing or empty label",
		sample.index_of(&"none") == -1 and sample.index_of(&"") == -1,
		"%d, %d" % [sample.index_of(&"none"), sample.index_of(&"")])
	TestFixtures.check(res, "event script takes the first of two equal labels", sample.index_of(&"intro") == 0,
		"index %d" % sample.index_of(&"intro"))
	var targets: EventTargetSet = load(TARGETS_PATH) as EventTargetSet
	TestFixtures.check(res, "targets.tres loads 34 rows", targets != null and targets.rows.size() == TARGET_ROWS,
		"%d rows" % (targets.rows.size() if targets != null else -1))
	if targets == null:
		return
	var bell: EventTargetRow = targets.row(&"bell")
	TestFixtures.check(res, "targets row finds a row by id",
		bell != null and bell.find.size() == 1 and bell.find[0] == &"hud_bell" and bell.until == &"bell",
		"%s" % [bell.find if bell != null else "none"])
	TestFixtures.check(res, "targets row gives null for an unknown id", targets.row(&"no_such_target") == null, "")
	var speeds: Array[int] = []
	var fast_others: int = 0
	var unpaired: Array[String] = []
	for entry: EventTargetRow in targets.rows:
		if SPEED_IDS.has(entry.id):
			speeds.append(entry.speed)
		elif entry.speed != -1:
			fast_others += 1
		if entry.until != entry.id:
			unpaired.append(String(entry.id))
	TestFixtures.check(res, "targets speed rows carry the clock speeds 0 to 4", speeds == [0, 1, 2, 3, 4], str(speeds))
	TestFixtures.check(res, "targets other rows carry no speed", fast_others == 0, "%d rows" % fast_others)
	TestFixtures.check(res, "targets until names the row id on every row", unpaired.is_empty(),
		TestFixtures.detail(unpaired, targets.rows.size(), "rows"))
	var missing: Array[String] = []
	var named: int = 0
	for entry: Dictionary in TsvReader.load_header_rows(EventBook.TSV_PATH):
		var id: StringName = StringName(String(entry["id"]))
		if EventBook.kind(id) != &"click":
			continue
		named += 1
		var target: StringName = EventBook.parse_line(EventBook.text(id)).click
		if targets.row(target) == null and not missing.has(String(target)):
			missing.append(String(target))
	TestFixtures.check(res, "targets cover every click target of the sheet", named == CLICK_ROWS and missing.is_empty(),
		TestFixtures.detail(missing, named, "click rows"))


static func _case_targets(res: Dictionary, host: Node) -> void:
	var holder: Control = Control.new()
	host.add_child(holder)
	var via_help: Button = Button.new()
	holder.add_child(via_help)
	var help: HelpTarget = HelpTarget.new()
	help.hint = MercdaveHint.new()
	help.event_id = &"probe_help"
	via_help.add_child(help)
	var quiet: HelpTarget = HelpTarget.new()
	quiet.hint = MercdaveHint.new()
	via_help.add_child(quiet)
	TestFixtures.check(res, "targets find goes through a help target with an event id",
		EventTargets.find(&"probe_help") == via_help, "%s" % [EventTargets.find(&"probe_help")])
	TestFixtures.check(res, "targets help target joins the group only with an event id",
		help.is_in_group(EventTargets.GROUP) and not quiet.is_in_group(EventTargets.GROUP)
		and quiet.is_in_group(HelpTarget.GROUP), "%s %s" % [help.get_groups(), quiet.get_groups()])
	var plain: Control = Control.new()
	plain.set_meta(&"event_id", &"probe_meta")
	plain.add_to_group(EventTargets.GROUP)
	holder.add_child(plain)
	TestFixtures.check(res, "targets find goes through event_id meta on a plain control",
		EventTargets.find(&"probe_meta") == plain, "%s" % [EventTargets.find(&"probe_meta")])
	TestFixtures.check(res, "targets find gives null for an unknown or empty id",
		EventTargets.find(&"probe_none") == null and EventTargets.find(&"") == null, "")
	plain.visible = false
	var hidden_self: bool = EventTargets.find(&"probe_meta") == null
	plain.visible = true
	holder.visible = false
	var hidden_parent: bool = EventTargets.find(&"probe_meta") == null
	holder.visible = true
	TestFixtures.check(res, "targets find skips a control that is hidden or under a hidden parent",
		hidden_self and hidden_parent, "self %s parent %s" % [hidden_self, hidden_parent])
	var second: Control = Control.new()
	second.set_meta(&"event_id", &"probe_meta")
	second.add_to_group(EventTargets.GROUP)
	holder.add_child(second)
	var first_wins: bool = EventTargets.find(&"probe_meta") == plain
	plain.visible = false
	var next_wins: bool = EventTargets.find(&"probe_meta") == second
	plain.visible = true
	TestFixtures.check(res, "targets find takes the first visible match in tree order", first_wins and next_wins,
		"first %s next %s" % [first_wins, next_wins])
	var button: Button = Button.new()
	holder.add_child(button)
	TestFixtures.check(res, "targets is_ready is true for a shown enabled opaque button", EventTargets.is_ready(button), "")
	button.disabled = true
	TestFixtures.check(res, "targets is_ready is false for a disabled button", not EventTargets.is_ready(button), "")
	button.disabled = false
	button.modulate.a = 0.5
	TestFixtures.check(res, "targets is_ready is false at modulate alpha 0.5", not EventTargets.is_ready(button), "")
	button.modulate.a = 1.0
	button.visible = false
	TestFixtures.check(res, "targets is_ready is false for a hidden control and for null",
		not EventTargets.is_ready(button) and not EventTargets.is_ready(null), "")
	var probe: ReadyProbe = ReadyProbe.new()
	holder.add_child(probe)
	var refused: bool = not EventTargets.is_ready(probe)
	probe.answer = true
	TestFixtures.check(res, "targets is_ready follows an event_ready method", refused and EventTargets.is_ready(probe),
		"refused %s" % refused)
	var menu: Control = (load(TIME_MENU_PATH) as PackedScene).instantiate() as Control
	host.add_child(menu)
	await TestFixtures.frames(host, 2)
	var speed_target: HelpTarget = menu.get_node_or_null("DateLabel/SpeedTarget") as HelpTarget
	TestFixtures.check(res, "targets time menu speed target carries the id time",
		speed_target != null and speed_target.event_id == &"time"
		and speed_target.control() == menu.get_node_or_null("SpeedRow"), "%s" % [speed_target])
	var speed_row: Control = EventTargets.find(&"time")
	TestFixtures.check(res, "targets find reaches the speed row of a time menu by the id time",
		speed_row != null and speed_row.name == &"SpeedRow" and speed_row.get_parent() is TimeMenu, "%s" % [speed_row])
	menu.queue_free()
	holder.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_copy_length(res: Dictionary) -> void:
	EventBook.ensure_loaded()
	EventBook._rows[&"t_fit"] = {"kind": "say", "text": "a".repeat(88)}
	EventBook._rows[&"t_long"] = {"kind": "ask", "text": "a".repeat(89)}
	EventBook._rows[&"t_click"] = {"kind": "click", "text": "a".repeat(200)}
	var listed: Array[StringName] = EventBook.long_rows()
	TestFixtures.check(res, "long rows lists 89 characters and not 88",
		EventBook.LINE_LIMIT == 88 and listed.has(&"t_long") and not listed.has(&"t_fit"), "%d listed" % listed.size())
	TestFixtures.check(res, "long rows never lists a click row", not listed.has(&"t_click"), "%d listed" % listed.size())
	for id: StringName in [&"t_fit", &"t_long", &"t_click"]:
		EventBook._rows.erase(id)


static func _texts(line: EventLine) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for segment: Dictionary in line.segments:
		out.append(String(segment["text"]))
	return out


static func _show(line: EventLine) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for segment: Dictionary in line.segments:
		parts.append("%s{%s}" % [segment["text"], segment["glitch"]])
	return "face %d %s" % [line.face, " ".join(parts)]
