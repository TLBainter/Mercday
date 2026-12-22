class_name EventBuilderCases

#Cases of the event builder over the scratch copies: loading, the graph, the node form, sheet writes, the script
#check, save and revert, the preview arguments and the plugin registration.

const SCENE_PATH: String = "res://addons/event_builder/EventBuilder.tscn"
const PLUGIN_CFG: String = "res://addons/event_builder/plugin.cfg"
const DEMO: String = "event_demo"
const NODE_COUNT: int = 11
const TARGET_ROWS: int = 34
const NODE_FIELDS: Array[StringName] = [&"id", &"label", &"fx", &"branches", &"go", &"to", &"only", &"cam",
	&"scold", &"resume", &"good", &"mid", &"low", &"ok", &"fail", &"once", &"last"]


static func run(res: Dictionary, host: Control, scratch: String) -> void:
	var builder: EventBuilder = (load(SCENE_PATH) as PackedScene).instantiate() as EventBuilder
	TestFixtures.check(res, "load_instances", builder != null, SCENE_PATH)
	if builder == null:
		return
	builder.events_dir = scratch
	builder.sheet_path = scratch.path_join(EventBook.TSV_PATH.get_file())
	builder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(builder)
	builder.reload()
	_load_cases(res, builder)
	builder.open_script(DEMO)
	await _graph_cases(res, builder)
	builder.revert()
	await _form_cases(res, builder)
	_sheet_cases(res, builder)
	_deselect_cases(res, builder)
	builder.revert()
	_check_cases(res, builder.targets)
	_save_cases(res, builder, scratch)
	_preview_cases(res)
	_registration_cases(res)
	builder.queue_free()


static func _load_cases(res: Dictionary, builder: EventBuilder) -> void:
	TestFixtures.check(res, "load_lists_demo", builder.script_names.has(DEMO), str(builder.script_names))
	var listed: int = -1
	for i: int in range(builder.script_list.item_count):
		if builder.script_list.get_item_text(i).begins_with("targets"):
			listed = i
	var read_only: bool = listed >= 0 and not builder.script_list.is_item_selectable(listed)
	var rows: int = builder.targets.rows.size() if builder.targets != null else -1
	TestFixtures.check(res, "load_targets_read_only", read_only and rows == TARGET_ROWS, "rows %d" % rows)
	TestFixtures.check(res, "load_new_refuses_existing", builder.new_script(DEMO) != "", DEMO)
	TestFixtures.check(res, "load_new_refuses_charset", builder.new_script("Bad-Name") != "", "Bad-Name")
	var made: String = builder.new_script("fresh_event")
	TestFixtures.check(res, "load_new_makes_script", made == "" and builder.script_names.has("fresh_event")
		and builder.edit_script != null and builder.edit_script.nodes.is_empty(), made)


static func _graph_cases(res: Dictionary, builder: EventBuilder) -> void:
	var graph: EventGraphView = builder.graph
	var boxes: int = 0
	for child: Node in graph.get_children():
		if child is GraphNode:
			boxes += 1
	TestFixtures.check(res, "graph_box_per_node", boxes == NODE_COUNT, "%d boxes" % boxes)
	var titles: bool = graph.box(0) != null and graph.box(0).title == "start" and graph.box(1).title == "ob_02"
	TestFixtures.check(res, "graph_titles", titles, "label first, else row id")
	TestFixtures.check(res, "graph_next_link", _linked(graph, 0, EventGraphView.PORT_NEXT, 1), "n0 to n1")
	var go_ok: bool = _linked(graph, 5, EventGraphView.PORT_GO, 7) and not _linked(graph, 5, EventGraphView.PORT_NEXT, 6)
	TestFixtures.check(res, "graph_go_link", go_ok, "yes goes to join")
	builder.edit_script.nodes[2].to = &"end"
	graph.refresh()
	TestFixtures.check(res, "graph_to_link", _linked(graph, 2, EventGraphView.PORT_TO, 10), "n2 to end")
	var both: bool = _linked(graph, 4, EventGraphView.PORT_BRANCH, 6) and _linked(graph, 4, EventGraphView.PORT_BRANCH + 1, 5)
	TestFixtures.check(res, "graph_branch_links", both, "No to no, Yes to yes")
	graph.connection_request.emit(graph.box_name(1), EventGraphView.PORT_GO, graph.box_name(10), 0)
	var drawn: StringName = builder.edit_script.nodes[1].go
	TestFixtures.check(res, "graph_draw_sets_go", drawn == &"end" and builder.dirty, String(drawn))
	graph.disconnection_request.emit(graph.box_name(1), EventGraphView.PORT_GO, graph.box_name(10), 0)
	var cleared: StringName = builder.edit_script.nodes[1].go
	TestFixtures.check(res, "graph_remove_clears_go", cleared == &"" and not _linked(graph, 1, EventGraphView.PORT_GO, 10),
		String(cleared))


static func _form_cases(res: Dictionary, builder: EventBuilder) -> void:
	var tree: SceneTree = builder.get_tree()
	builder.select_node(0)
	var form: EventNodeForm = builder.form
	var node: EventNode = builder.edit_script.nodes[0]
	_type(form.fx_edit, "sparkle")
	TestFixtures.check(res, "form_fx", node.fx == &"sparkle", String(node.fx))
	_type(form.fx_edit, "")
	var label_field: LineEdit = form.label_edit
	_type(form.label_edit, "begin")
	TestFixtures.check(res, "form_label", node.label == &"begin", String(node.label))
	TestFixtures.check(res, "form_kept_on_edit", form.label_edit == label_field, "the field outlives an edit")
	form.id_pick.select(&"ob_02", true)
	await tree.process_frame
	var shown: String = String(builder.rows["ob_02"]["text"])
	var picked: bool = node.id == &"ob_02" and form.text_edit != null and form.text_edit.text == shown
	form.id_pick.select(&"ob_01", true)
	await tree.process_frame
	TestFixtures.check(res, "form_row_id", picked and node.id == &"ob_01", String(node.id))
	form.shake_slider.value = 5.0
	form.shake_slider.value_changed.emit(5.0)
	var data: String = String(builder.rows["ob_01"]["data"])
	TestFixtures.check(res, "form_shake", data == "shake=5" and builder.changed_rows.has("ob_01"), data)
	form.only_pick.select(&"onb", true)
	TestFixtures.check(res, "form_only", node.only == &"onb", String(node.only))
	form.only_pick.select(&"", true)
	form.pos_pick.select(&"tr", true)
	data = String(builder.rows["ob_01"]["data"])
	var wanted: String = EventCell.format({"shake": 5, "pos": "tr"}, EventDevPanel.DEFAULTS)
	TestFixtures.check(res, "form_data_format", data == wanted and data == "shake=5;pos=tr", data)
	var before: String = form.text_edit.text
	_type(form.text_edit, before + " caf" + char(233))
	var kept: bool = form.text_edit.text == before and String(builder.rows["ob_01"]["text"]) == before
	var outlined: bool = form.text_edit.has_theme_stylebox_override(&"normal")
	TestFixtures.check(res, "form_ascii_refused", kept and outlined, form.text_edit.text)
	_type(form.key_edit, "cam")
	_type(form.value_edit, "desk")
	form.add_key()
	data = String(builder.rows["ob_01"]["data"])
	TestFixtures.check(res, "form_data_add_key", data == "shake=5;pos=tr;cam=desk" and form.data_edits.has("cam"), data)
	var cam: LineEdit = form.data_edits.get("cam") as LineEdit
	if cam != null:
		_type(cam, "desk;x=1")
	data = String(builder.rows["ob_01"]["data"])
	TestFixtures.check(res, "form_data_value_semicolon", cam != null and data == "shake=5;pos=tr;cam=desk", data)
	TestFixtures.check(res, "form_data_value_message", builder.status.text == EventNodeForm.VALUE_REFUSED,
		builder.status.text)
	builder.rows["ob_01"]["data"] = "shake=5;pos=tr"


static func _deselect_cases(res: Dictionary, builder: EventBuilder) -> void:
	builder.select_node(3)
	builder.select_node(5)
	var moved: bool = builder.selected == 5 and builder.form.node == builder.edit_script.nodes[5] \
		and not builder.graph.box(3).selected and builder.graph.box(5).selected
	TestFixtures.check(res, "deselect_reselect_keeps", moved, "selected %d" % builder.selected)
	_type(builder.form.cam_edit, "desk")
	var kept: bool = builder.selected == 5 and builder.form.node == builder.edit_script.nodes[5] \
		and builder.graph.box(5).selected
	TestFixtures.check(res, "deselect_redraw_keeps", kept, "selected %d" % builder.selected)
	builder.graph.box(5).selected = false
	var dropped: bool = builder.selected == -1 and builder.form.node == null and builder.form.get_child_count() == 0
	TestFixtures.check(res, "deselect_clears_form", dropped, "selected %d" % builder.selected)


static func _sheet_cases(res: Dictionary, builder: EventBuilder) -> void:
	var path: String = builder.sheet_path
	var before: Dictionary = TsvRowWriter.read_table(path)
	var saved: bool = builder.save()
	var after: Dictionary = TsvRowWriter.read_table(path)
	var diff: Array[Vector2i] = _cell_diff(before, after)
	var one_cell: bool = saved and diff.size() == 1 and diff[0].y == _column(after, "data")
	TestFixtures.check(res, "sheet_one_cell", one_cell, str(diff))
	TestFixtures.check(res, "sheet_line_endings", before.get("eol") == after.get("eol"), "eol kept")
	var counts: bool = (before["lines"] as PackedStringArray).size() == (after["lines"] as PackedStringArray).size()
	TestFixtures.check(res, "sheet_row_count", counts, "line count kept")
	var cells: Array[String] = builder.row_cells("ob_02")
	cells[_column(after, "text")] = "a\tb"
	var tab: Dictionary = TsvRowWriter.replace_row(path, 0, "ob_02", cells)
	var same_cells: bool = _cell_diff(after, TsvRowWriter.read_table(path)).is_empty()
	TestFixtures.check(res, "sheet_tab_refused", not bool(tab["ok"]) and same_cells and not EventNodeForm.ascii_ok("a\tb"),
		String(tab.get("error", "")))
	builder.select_node(1)
	_type(builder.form.notes_edit, "Notes from the builder.")
	_type(builder.form.text_edit, builder.form.text_edit.text + " Hm.")
	builder.save()
	var edited: Array[int] = [_column(after, "text"), _column(after, "data"), _column(after, "notes")]
	var others: bool = true
	var changes: Array[Vector2i] = _cell_diff(after, TsvRowWriter.read_table(path))
	for change: Vector2i in changes:
		others = others and edited.has(change.y)
	TestFixtures.check(res, "sheet_only_row_cells", others and changes.size() == 2, str(changes))


static func _check_cases(res: Dictionary, targets: EventTargetSet) -> void:
	var rows: Dictionary = {
		"s1": {"kind": "say", "text": "One."},
		"s2": {"kind": "say", "text": "Two."},
		"c1": {"kind": "click", "text": "Press it. [Click]no_such_target[/Click]"},
		"c2": {"kind": "click", "text": "Press it. [Click]menu_open[/Click]"},
		"long": {"kind": "say", "text": "x".repeat(EventBook.LINE_LIMIT + 1)},
	}
	var clean: EventScript = _script([_node(&"s1"), _node(&"s2"), _node(&"c2")])
	var found: Array[Dictionary] = EventScriptCheck.check(clean, rows, targets)
	TestFixtures.check(res, "check_clean", found.is_empty(), str(found))
	var jump: EventNode = _node(&"s1")
	jump.go = &"nowhere"
	_expect(res, "check_unknown_label", _script([jump]), rows, targets, &"error", "nowhere")
	var twin_a: EventNode = _node(&"s1", &"same")
	var twin_b: EventNode = _node(&"s2", &"same")
	_expect(res, "check_duplicate_label", _script([twin_a, twin_b]), rows, targets, &"error", "also on")
	_expect(res, "check_absent_row", _script([_node(&"ob_none")]), rows, targets, &"error", "not in the sheet")
	_expect(res, "check_click_target", _script([_node(&"c1")]), rows, targets, &"error", "no_such_target")
	var wrong_fx: EventNode = _node(&"s1")
	wrong_fx.fx = &"pick"
	_expect(res, "check_row_fx", _script([wrong_fx]), rows, targets, &"error", "fx pick")
	var rowless_fx: EventNode = _node(&"")
	rowless_fx.fx = &"paint"
	_expect(res, "check_rowless_fx", _script([rowless_fx]), rows, targets, &"error", "fx paint")
	var skip: EventNode = _node(&"s1")
	skip.go = &"far"
	_expect(res, "check_unreached", _script([skip, _node(&"s2"), _node(&"c2", &"far")]), rows, targets, &"warn",
		"no link reaches")
	_expect(res, "check_long_row", _script([_node(&"long")]), rows, targets, &"warn", "longer than")


static func _save_cases(res: Dictionary, builder: EventBuilder, scratch: String) -> void:
	builder.open_script(DEMO)
	builder.edit_script.nodes[1].go = &"nowhere"
	builder.graph.edited.emit()
	TestFixtures.check(res, "save_disabled_on_error", builder.save_button.disabled and not builder.save(), "go nowhere")
	builder.edit_script.nodes[1].go = &"end"
	builder.graph.edited.emit()
	var wrote: bool = builder.save()
	var disk: EventScript = ResourceLoader.load(scratch.path_join(DEMO + ".tres"), "",
		ResourceLoader.CACHE_MODE_IGNORE) as EventScript
	TestFixtures.check(res, "save_writes_equal", wrote and _same(disk, builder.edit_script)
		and disk.nodes[1].go == &"end", "saved script loads equal")
	var saved_label: StringName = builder.edit_script.nodes[0].label
	builder.edit_script.nodes[0].label = &"changed"
	builder.graph.edited.emit()
	var was_dirty: bool = builder.dirty
	builder.revert()
	var back: StringName = builder.edit_script.nodes[0].label
	TestFixtures.check(res, "save_revert_drops", was_dirty and not builder.dirty and back == saved_label
		and builder.changed_rows.is_empty(), String(back))
	builder.edit_script.nodes[0].label = &"changed"
	builder.graph.edited.emit()
	var closed: Array[bool] = [false]
	builder.close_ready.connect(func() -> void: closed[0] = true)
	builder.request_close()
	var dialog: ToolModalDialog = builder.close_dialog
	var order: bool = dialog != null and dialog.cancel_button.text == "Discard" and dialog.confirm_button.text == "Save" \
		and dialog.cancel_button.get_index() < dialog.confirm_button.get_index() and not closed[0]
	if dialog != null:
		dialog.press_close()
	var kept: bool = builder.dirty and not closed[0] and builder.edit_script.nodes[0].label == &"changed"
	TestFixtures.check(res, "save_dismiss_keeps_edits", kept, "Esc closes the dialog only")
	builder.request_close()
	if dialog != null:
		dialog.cancel_button.pressed.emit()
	TestFixtures.check(res, "save_close_dialog_order", order and closed[0] and not builder.dirty, "Discard left, Save right")
	builder.edit_script.nodes[0].label = &"changed"
	builder.graph.edited.emit()
	var other: int = -1
	for i: int in range(builder.script_list.item_count):
		if builder.script_list.get_item_text(i) == "fresh_event":
			other = i
	if other >= 0:
		builder.script_list.item_selected.emit(other)
	var asked: bool = builder.open_name == DEMO and builder.dirty and dialog != null and dialog.is_open()
	if dialog != null:
		dialog.press_close()
	TestFixtures.check(res, "save_pick_asks_first", asked and builder.open_name == DEMO and builder.dirty, builder.open_name)
	var marked: PackedInt32Array = builder.script_list.get_selected_items()
	var on_open: bool = marked.size() == 1 and builder.script_list.get_item_text(marked[0]) == DEMO
	TestFixtures.check(res, "save_pick_list_kept", on_open, str(marked))
	builder.name_edit.text = "Bad Name"
	builder.new_button.pressed.emit()
	var held: bool = builder.dirty and builder.open_name == DEMO and dialog != null and not dialog.is_open()
	TestFixtures.check(res, "save_new_refused_name", held, builder.status.text)
	builder.revert()
	builder.edit_script.nodes[2].cam = &"desk"
	builder.graph.edited.emit()
	builder.select_node(10)
	var label: StringName = builder.edit_script.nodes[10].label
	var args: PackedStringArray = builder.play_args()
	var started: bool = label != &"" and args.has("--event-from=%s" % label) and not builder.dirty
	TestFixtures.check(res, "save_play_keeps_from", started and builder.selected == 10, str(args))
	builder.edit_script.nodes[2].cam = &""
	builder.graph.edited.emit()
	var saved: bool = builder.save()
	var shown: bool = builder.selected == 10 and builder.form.node == builder.edit_script.nodes[10] \
		and builder.form.label_edit != null and builder.form.label_edit.text == String(label)
	TestFixtures.check(res, "save_keeps_selection", saved and shown, "selected %d" % builder.selected)


static func _preview_cases(res: Dictionary) -> void:
	var args: PackedStringArray = EventBuilder.preview_args(DEMO, &"ask")
	var from_ok: bool = args.has("--event-from=ask") and args.has("--event-play=%s" % DEMO) and args.has("--event-dev") \
		and args[0] == "--path"
	TestFixtures.check(res, "preview_from_label", from_ok, " ".join(args))
	var bare: PackedStringArray = EventBuilder.preview_args(DEMO, &"")
	var play_ok: bool = bare.has("--play") == HarnessHook.GUI_FLAGS.has("--play") and not " ".join(bare).contains("--event-from")
	TestFixtures.check(res, "preview_play_flag", play_ok, " ".join(bare))


static func _registration_cases(res: Dictionary) -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var read: Error = cfg.load(PLUGIN_CFG)
	TestFixtures.check(res, "registration_cfg", read == OK and cfg.get_value("plugin", "script", "") == "EventBuilderPlugin.gd",
		error_string(read))
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	TestFixtures.check(res, "registration_project", enabled.has(PLUGIN_CFG), "editor_plugins enabled")


static func _expect(res: Dictionary, label: String, script: EventScript, rows: Dictionary, targets: EventTargetSet,
		level: StringName, words: String) -> void:
	var found: Array[Dictionary] = EventScriptCheck.check(script, rows, targets)
	var hit: bool = false
	for finding: Dictionary in found:
		hit = hit or (finding["level"] == level and String(finding["text"]).contains(words))
	TestFixtures.check(res, label, hit, str(found))


static func _script(nodes: Array[EventNode]) -> EventScript:
	var script: EventScript = EventScript.new()
	script.nodes = nodes
	return script


static func _node(id: StringName, label: StringName = &"") -> EventNode:
	var node: EventNode = EventNode.new()
	node.id = id
	node.label = label
	return node


static func _type(edit: LineEdit, text: String) -> void:
	edit.text = text
	edit.text_changed.emit(text)


static func _linked(graph: EventGraphView, from: int, port: int, to: int) -> bool:
	for link: Dictionary in graph.links():
		if link["from_node"] == graph.box_name(from) and int(link["from_port"]) == port \
				and link["to_node"] == graph.box_name(to):
			return true
	return false


static func _column(table: Dictionary, title: String) -> int:
	var lines: PackedStringArray = table.get("lines", PackedStringArray())
	return Array(lines[0].split("\t")).find(title) if lines.size() > 0 else -1


#Every (line, column) whose cell differs between two reads of one sheet.
static func _cell_diff(a: Dictionary, b: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var left: PackedStringArray = a.get("lines", PackedStringArray())
	var right: PackedStringArray = b.get("lines", PackedStringArray())
	for i: int in range(maxi(left.size(), right.size())):
		var x: PackedStringArray = left[i].split("\t") if i < left.size() else PackedStringArray()
		var y: PackedStringArray = right[i].split("\t") if i < right.size() else PackedStringArray()
		for c: int in range(maxi(x.size(), y.size())):
			if (x[c] if c < x.size() else "") != (y[c] if c < y.size() else ""):
				out.append(Vector2i(i, c))
	return out


static func _same(a: EventScript, b: EventScript) -> bool:
	if a == null or b == null or a.nodes.size() != b.nodes.size():
		return false
	for i: int in range(a.nodes.size()):
		for field: StringName in NODE_FIELDS:
			if a.nodes[i].get(field) != b.nodes[i].get(field):
				return false
	return true
