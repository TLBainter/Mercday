class_name FileSelectTests
extends RefCounted
#The file select suite. Run with the file-select-tests harness flag.

const WINDOW_SCENE: String = "res://Scenes/GUI/Shared/SubWindow.tscn"
const FILE_SCENE: String = "res://Scenes/GUI/Menu/FileSelect.tscn"
const WIDTH: float = 1200.0
const HEIGHT: float = 648.0


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "suite boots under the host", host != null and host.is_inside_tree(), str(host))
	_index_rules(res)
	_text_rules(res)
	await _window_frame(host, res)
	await _list_and_bars(host, res)
	await _actions(host, res)
	await _delete(host, res)
	await _copy(host, res)
	await _copy_full(host, res)
	await _detail(host, res)
	await _save_mode(host, res)
	await _escape(host, res)
	await _empty(host, res)
	SaveIndex.source = Callable()
	return TestFixtures.summarize(res, "FileSelect")


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


#One auto row and three manual rows; slot01 and slot03 share a write time.
static func _sample() -> Array[Dictionary]:
	var now: int = _now()
	return [
		{"slot": "auto", "auto": true, "guild_name": "Iron Wolves", "plan": "pro", "minute": 1000,
			"kind": "Auto-save", "beaten": false, "playtime_s": 53 * 3600, "created_unix": now - 7200,
			"bytes": 2621440, "nation": "Aisling", "difficulty": 3, "onboarding": true, "notes": 1200, "debt": 0,
			"mercs": 6, "contracts_done": 4},
		{"slot": "slot03", "auto": false, "guild_name": "Third Guild", "plan": "free", "minute": 5000,
			"kind": "Manual save", "beaten": false, "playtime_s": 3600, "created_unix": now - 3000, "bytes": 1048576,
			"nation": "Aisling", "camera": {"x": 1}},
		{"slot": "slot01", "auto": false, "guild_name": "First Guild", "plan": "enterprise", "minute": 9000,
			"kind": "Manual save", "beaten": true, "playtime_s": 7200, "created_unix": now - 3000, "bytes": 3145728,
			"nation": "Cyfrolaef", "debt": 300},
		{"slot": "slot02", "auto": false, "guild_name": "Second Guild", "plan": "odd", "minute": 2000,
			"kind": "Manual save", "beaten": false, "playtime_s": 0, "created_unix": now - 60, "bytes": 524288},
	]


static func _use(rows: Array[Dictionary]) -> void:
	SaveIndex.source = func() -> Array[Dictionary]: return rows


static func _slots(rows: Array) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(str(row.get("slot", "")))
	return out


static func _open(host: Node, mode: StringName = &"load") -> FileSelect:
	var window: SubWindow = (load(WINDOW_SCENE) as PackedScene).instantiate()
	window.frame_h = HEIGHT
	host.add_child(window)
	var fs: FileSelect = window.open(load(FILE_SCENE) as PackedScene,
		func(node: Node) -> void: (node as FileSelect).open(mode), WIDTH)
	await TestFixtures.frames(host, 2)
	return fs


static func _close(host: Node, fs: FileSelect) -> void:
	var window: Node = fs.get_parent().get_parent() if is_instance_valid(fs) else null
	if is_instance_valid(fs) and fs.confirm_dialog().is_open():
		fs.confirm_dialog().close()
	if window is SubWindow and (window as SubWindow).is_open():
		(window as SubWindow).close()
	if window != null:
		window.queue_free()
	SaveIndex.source = Callable()
	await TestFixtures.frames(host, 2)


static func _index_rules(res: Dictionary) -> void:
	var counts: Array[int] = []
	for filled: int in [0, 1, 4, 5, 25]:
		counts.append(SaveLayout.manual_count(filled))
	TestFixtures.check(res, "manual_count at 0, 1, 4, 5, 25 filled", counts == [5, 10, 25, 25, 25], str(counts))
	SaveIndex.source = Callable()
	TestFixtures.check(res, "copy and delete with no source", SaveIndex.copy("slot01") == ""
		and not SaveIndex.delete("slot01"))
	_use(_sample())
	var order: Array[String] = _slots(SaveIndex.list())
	TestFixtures.check(res, "list: auto first, newest next, equal times by slot id",
		order == ["auto", "slot02", "slot01", "slot03"], str(order))
	TestFixtures.check(res, "has_any with rows", SaveIndex.has_any())
	TestFixtures.check(res, "latest is the newest row", str(SaveIndex.latest().get("slot", "")) == "slot02")
	TestFixtures.check(res, "copy takes the first unused slot id", SaveIndex.copy("slot01") == "slot04")
	var full: Array[Dictionary] = []
	for n: int in range(1, SaveLayout.MANUAL_MAX + 1):
		full.append({"slot": "slot%02d" % n, "auto": false, "created_unix": n})
	_use(full)
	TestFixtures.check(res, "copy at the manual cap returns nothing", SaveIndex.copy("slot01") == "")
	SaveIndex.source = Callable()
	TestFixtures.check(res, "has_any with no source is false", not SaveIndex.has_any())


static func _text_rules(res: Dictionary) -> void:
	var ages: Array[String] = []
	for minutes: int in [0, 1, 59, 60, 1440]:
		ages.append(GuiDates.minutes_ago_text(minutes))
	TestFixtures.check(res, "minutes_ago_text at 0, 1, 59, 60, 1440",
		ages == ["Just now", "1 Minute Ago", "59 Minutes Ago", "1 Hour Ago", "1 Day Ago"], str(ages))
	var played: String = SaveBar.played_text({"playtime_s": 53 * 3600})
	TestFixtures.check(res, "Played text of 53 hours", played == "2 Days, 5 Hours", played)
	var created: String = SaveBar.created_text({"created_unix": _now() - 7200})
	TestFixtures.check(res, "Created text two hours back", created == "2 Hours Ago", created)
	TestFixtures.check(res, "size reads MB with one decimal", SaveBar.size_text(2621440) == "2.5 MB")
	TestFixtures.check(res, "star icon follows beaten", SaveBar.star_id({"beaten": true}) == "star_set"
		and SaveBar.star_id({}) == "star_unused")
	TestFixtures.check(res, "unknown plan reads as free", SaveBar.plan_name("odd") == SaveBar.plan_name("free"))
	TestFixtures.check(res, "header count text", FileSelect.count_text(3) == "3 files, 1 auto-save slot"
		and FileSelect.count_text(1) == "1 file, 1 auto-save slot", FileSelect.count_text(3))


static func _window_frame(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var window: SubWindow = fs.get_parent().get_parent() as SubWindow
	TestFixtures.check(res, "SubWindow frames a 1200x648 content scene", window != null
		and window.content_size() == Vector2(WIDTH, HEIGHT) and fs.size == Vector2(WIDTH, HEIGHT), str(fs.size))
	await _close(host, fs)


static func _list_and_bars(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var bars: Array[SaveBar] = fs.bars()
	TestFixtures.check(res, "load mode lists the SaveIndex rows in order", _slots(_metas(bars)) == ["auto",
		"slot02", "slot01", "slot03"], str(_slots(_metas(bars))))
	TestFixtures.check(res, "header shows the manual file count",
		fs.count_text_shown() == "3 files, 1 auto-save slot", fs.count_text_shown())
	var auto: SaveBar = bars[0]
	TestFixtures.check(res, "SaveBar is a ListRow", auto is ListRow)
	TestFixtures.check(res, "auto row carries the tag and the stripe", auto.is_auto()
		and (auto.get_node(auto.tag_path) as Label).text == "AUTO-SAVE"
		and (auto.get_node(auto.stripe_path) as CanvasItem).visible
		and not (bars[1].get_node(bars[1].stripe_path) as CanvasItem).visible)
	var cells_ok: bool = auto.guild_label().text == "Iron Wolves" and auto.cell_text(&"size") == "2.5 MB" \
		and auto.cell_text(&"played") == "Played 2 Days, 5 Hours" \
		and auto.cell_text(&"created") == "Created 2 Hours Ago" and auto.cell_text(&"kind") == "Auto-save" \
		and auto.cell_text(&"plan") == SaveBar.plan_name("pro") and auto.cell_text(&"when") == SaveBar.when_text(1000)
	TestFixtures.check(res, "bar cells", cells_ok, auto.cell_text(&"when"))
	var star_ok: bool = (bars[2].get_node(bars[2].star_path) as IconRect).icon_id == "star_set" \
		and (auto.get_node(auto.star_path) as IconRect).icon_id == "star_unused" \
		and (auto.get_node(auto.star_path) as IconRect).tint == GuiColors.DIM_TEXT \
		and (bars[2].get_node(bars[2].star_path) as IconRect).tint == Color.WHITE
	TestFixtures.check(res, "star cell by beaten", star_ok)
	var star_rect: Rect2 = (auto.get_node(auto.star_path) as Control).get_global_rect()
	TestFixtures.check(res, "star cell lies inside the bar", auto.get_global_rect().encloses(star_rect)
		and star_rect.size.x >= 32.0, str(star_rect) + " in " + str(auto.get_global_rect()))
	var picked: Array[String] = []
	fs.load_picked.connect(func(slot: String) -> void: picked.append(slot))
	fs.press_bar(bars[2])
	bars[2].load_button().pressed.emit()
	TestFixtures.check(res, "load_picked carries the slot", picked == ["slot01"], str(picked))
	await _close(host, fs)


static func _metas(bars: Array[SaveBar]) -> Array:
	var out: Array = []
	for bar: SaveBar in bars:
		out.append(bar.meta)
	return out


static func _actions(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var bar: SaveBar = fs.bars()[1]
	TestFixtures.check(res, "action row starts closed", not bar.actions_open())
	fs.press_bar(bar)
	TestFixtures.check(res, "a click opens the action row and selects the bar", bar.actions_open() and bar.selected
		and fs.selected() == bar)
	fs.press_bar(bar)
	TestFixtures.check(res, "a second click closes the action row", not bar.actions_open())
	fs.press_bar(bar)
	var order: Array[String] = []
	for child: Node in bar.copy_button().get_parent().get_children():
		order.append((child as Button).text)
	TestFixtures.check(res, "button order Copy, Load, Delete", order == ["Copy", "Load", "Delete"], str(order))
	var auto: SaveBar = fs.bars()[0]
	fs.press_bar(auto)
	TestFixtures.check(res, "Delete disabled on the auto row with its tooltip", auto.delete_button().disabled
		and auto.delete_button().tooltip_text == "The auto-save can't be deleted" and not bar.delete_button().disabled
		and not bar.actions_open())
	var trash: AtlasTexture = Icons.tex("trash")
	TestFixtures.check(res, "Delete shows the trash icon on every row and the disabled one fades with its label",
		trash != null and auto.delete_button().icon == trash and bar.delete_button().icon == trash
		and auto.delete_button().icon_tint().a < 1.0 and bar.delete_button().icon_tint() == Color.WHITE,
		"auto %s bar %s" % [auto.delete_button().icon_tint(), bar.delete_button().icon_tint()])
	await _close(host, fs)


static func _delete(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var bar: SaveBar = fs.bars()[2]
	fs.press_bar(bar)
	bar.delete_button().pressed.emit()
	var confirm: ConfirmDialog = fs.confirm_dialog()
	TestFixtures.check(res, "Delete asks with Keep it left and Delete right", confirm.is_open()
		and confirm.title == "Delete this save?" and confirm.button_labels() == ["Keep it", "Delete"]
		and confirm.severity() == ConfirmDialog.Severity.RED and confirm.button_kind(1) == ConfirmDialog.Kind.BAD,
		str(confirm.button_labels()))
	TestFixtures.check(res, "confirm message names guild and date",
		confirm.message == "First Guild, %s" % SaveBar.when_text(9000), confirm.message)
	confirm.press(0)
	TestFixtures.check(res, "Keep it leaves the row", fs.bars().size() == 4 and SaveIndex.list().size() == 4)
	fs.bars()[2].delete_button().pressed.emit()
	confirm.press(1)
	TestFixtures.check(res, "confirm removes the row", not _slots(SaveIndex.list()).has("slot01")
		and fs.bars().size() == 3, str(_slots(SaveIndex.list())))
	await _close(host, fs)


static func _copy(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	fs.bars()[1].copy_button().pressed.emit()
	TestFixtures.check(res, "Copy adds a row and shows the manual line", fs.bars().size() == 5
		and fs.banner().text() == "Copied to the next free slot", fs.banner().text())
	fs.bars()[0].copy_button().pressed.emit()
	TestFixtures.check(res, "Copy on the auto row shows the auto line", fs.bars().size() == 6
		and fs.banner().text() == "Auto-save copied to a manual save", fs.banner().text())
	await _close(host, fs)


static func _copy_full(host: Node, res: Dictionary) -> void:
	var rows: Array[Dictionary] = [{"slot": "auto", "auto": true, "created_unix": 100}]
	for n: int in range(1, SaveLayout.MANUAL_MAX + 1):
		rows.append({"slot": "slot%02d" % n, "auto": false, "created_unix": n})
	_use(rows)
	var fs: FileSelect = await _open(host)
	var copy: BevelButton = fs.bars()[1].copy_button()
	TestFixtures.check(res, "Copy disabled with its tooltip at the manual cap", copy.disabled
		and copy.tooltip_text == "No free slot")
	await _close(host, fs)


static func _detail(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var pane: SaveDetail = fs.detail()
	var all_value_rows: bool = true
	for line: Array in SaveDetail.LINES:
		all_value_rows = all_value_rows and pane.row(str(line[0])) is ValueRow
	TestFixtures.check(res, "each detail line is a ValueRow", all_value_rows)
	TestFixtures.check(res, "detail shows the first row by default", pane.visible
		and str(fs.detail_meta().get("slot", "")) == "auto")
	var auto_lines: bool = pane.row("nation").value_text == "Aisling" and pane.row("notes").use_notes \
		and pane.row("notes").notes == 1200 and pane.row("playtime_s").value_text == "2 Days, 5 Hours" \
		and pane.row("debt").value_color == GuiColors.CREAM
	TestFixtures.check(res, "detail lines of the auto row", auto_lines)
	fs.press_bar(fs.bars()[2])
	TestFixtures.check(res, "detail follows the selection", str(fs.detail_meta().get("slot", "")) == "slot01"
		and pane.row("debt").visible and pane.row("debt").value_color == GuiColors.RED)
	fs.hover_bar(fs.bars()[1], true)
	TestFixtures.check(res, "detail follows the hover first", str(fs.detail_meta().get("slot", "")) == "slot02")
	TestFixtures.check(res, "detail hides rows for absent keys", not pane.row("nation").visible
		and not pane.row("mercs").visible and pane.row("playtime_s").visible)
	fs.hover_bar(fs.bars()[1], false)
	TestFixtures.check(res, "hover off goes back to the selection",
		str(fs.detail_meta().get("slot", "")) == "slot01")
	var thumb: TextureRect = pane.get_node(pane.thumb_path)
	var no_camera_hidden: bool = not thumb.visible
	fs.press_bar(fs.bars()[3])
	var blank_hidden: bool = not thumb.visible
	thumb.texture = PlaceholderTexture2D.new()
	pane.fill(fs.detail_meta())
	var shown: bool = thumb.visible
	thumb.texture = null
	pane.fill(fs.bars()[1].meta)
	TestFixtures.check(res, "thumbnail only with a camera and a texture", no_camera_hidden and blank_hidden
		and shown and not thumb.visible)
	await _close(host, fs)


static func _save_mode(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host, &"save")
	var bars: Array[SaveBar] = fs.bars()
	var empty: int = 0
	for bar: SaveBar in bars:
		if bar.is_empty():
			empty += 1
	TestFixtures.check(res, "save mode lists the rows then empty rows up to manual_count",
		bars.size() == 1 + SaveLayout.manual_count(3) and empty == SaveLayout.manual_count(3) - 3
		and bars[0].is_auto() and not bars[1].is_empty() and bars[4].is_empty(), "%d bars" % bars.size())
	var picked: Array[String] = []
	fs.save_picked.connect(func(slot: String) -> void: picked.append(slot))
	fs.press_bar(bars[0])
	TestFixtures.check(res, "save mode auto row is shown and not pickable", bars[0].disabled and picked.is_empty())
	fs.press_bar(bars[2])
	fs.press_bar(bars[4])
	TestFixtures.check(res, "save mode emits save_picked for a pickable row", picked == ["slot01", ""], str(picked))
	await _close(host, fs)


static func _escape(host: Node, res: Dictionary) -> void:
	_use(_sample())
	var fs: FileSelect = await _open(host)
	var window: SubWindow = fs.get_parent().get_parent() as SubWindow
	var closes: Array[int] = [0]
	fs.closed.connect(func() -> void: closes[0] += 1)
	fs.ask_delete("slot01")
	await TestFixtures.frames(host, 1)
	TestFixtures.push_cancel(host)
	await TestFixtures.frames(host, 2)
	var first: bool = not fs.confirm_dialog().is_open() and window.is_open()
	TestFixtures.push_cancel(host)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "Esc closes the confirm, then the window", first and not window.is_open()
		and closes[0] == 1, "first %s" % first)
	window.queue_free()
	SaveIndex.source = Callable()
	await TestFixtures.frames(host, 2)


static func _empty(host: Node, res: Dictionary) -> void:
	SaveIndex.source = Callable()
	var fs: FileSelect = await _open(host)
	TestFixtures.check(res, "empty source shows an empty list and no detail", fs.bars().is_empty()
		and not fs.detail().visible)
	var closes: Array[int] = [0]
	fs.closed.connect(func() -> void: closes[0] += 1)
	(fs.get_node(fs.back_path) as BaseButton).pressed.emit()
	TestFixtures.check(res, "Back closes the window", closes[0] == 1)
	await _close(host, fs)
