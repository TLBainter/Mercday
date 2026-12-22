class_name FileSelect extends Control

#The save file list framed by a SubWindow: a SaveBar per SaveIndex row beside the SaveDetail pane.
#Load mode lists the saves and opens Copy, Load and Delete on a click. Save mode lists the auto row
#shown but not pickable, the filled manual rows, then empty rows up to SaveLayout.manual_count(); a
#pickable row emits save_picked, with "" for an empty row. A list opened over a running game names the first
#free slot for an empty row and asks before a pick overwrites a save or a load replaces the game.

signal load_picked(slot: String)
signal save_picked(slot: String)
signal closed

const BAR_SCENE: PackedScene = preload("res://Scenes/GUI/Menu/SaveBar.tscn")
const SELECT_SCENE: String = "res://Scenes/GUI/Menu/FileSelect.tscn"
const WINDOW_SCENE: String = "res://Scenes/GUI/Shared/SubWindow.tscn"
const WINDOW_WIDTH: float = 1200.0
const WINDOW_HEIGHT: float = 648.0
const COPIED_MANUAL: String = "Copied to the next free slot"
const COPIED_AUTO: String = "Auto-save copied to a manual save"
const LIST_CAPTION: String = "Save files"
const DELETE_TITLE: String = "Delete this save?"
const DELETE_YES: String = "Delete"
const DELETE_NO: String = "Keep it"
const OVERWRITE_TITLE: String = "Overwrite this save?"
const OVERWRITE_YES: String = "Overwrite"
const LOAD_TITLE: String = "Load this save?"
const LOAD_TEXT: String = "Unsaved progress since the last save is lost."
const LOAD_YES: String = "Load"
const CANCEL_TEXT: String = "Cancel"
const KICKERS: Dictionary = {&"load": "Sign in", &"save": "Save game"}
const TITLES: Dictionary = {&"load": "Choose a save file", &"save": "Choose a slot"}

@export var back_path: NodePath
@export var kicker_path: NodePath
@export var title_path: NodePath
@export var count_path: NodePath
@export var banner_path: NodePath
@export var list_path: NodePath
@export var detail_path: NodePath
@export var confirm_path: NodePath

var mode: StringName = &"load"
var in_game: bool = false
var _bars: Array[SaveBar] = []
var _selected: SaveBar = null
var _hovered: SaveBar = null
var _pending: Callable = Callable()


func _ready() -> void:
	(get_node(back_path) as BaseButton).pressed.connect(close)
	var list: ListPanel = get_node(list_path)
	list.head.caption = LIST_CAPTION
	list.scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var confirm: ConfirmDialog = confirm_dialog()
	confirm.confirmed.connect(_on_confirmed)
	confirm.cancelled.connect(func() -> void: _pending = Callable())
	var window: GuiModal = _window()
	if window != null:
		window.closed.connect(closed.emit, CONNECT_ONE_SHOT)
	_render()


#Opens a list in a mode inside a SubWindow of the file window size: a new window under host, or the given window
#again. The list is window.current().
static func open_window(host: Node, mode: StringName, running: bool, window: SubWindow = null) -> SubWindow:
	if window == null:
		window = (load(WINDOW_SCENE) as PackedScene).instantiate() as SubWindow
		window.content_width = WINDOW_WIDTH
		window.frame_h = WINDOW_HEIGHT
		host.add_child(window)
	window.open(load(SELECT_SCENE) as PackedScene, func(node: Node) -> void: (node as FileSelect).open(mode, running))
	return window


#Safe to call from a SubWindow setup callable, before the list enters the tree. running marks a list opened over
#a running game.
func open(new_mode: StringName, running: bool = false) -> void:
	mode = new_mode if KICKERS.has(new_mode) else &"load"
	in_game = running
	if is_node_ready():
		_render()


func _render() -> void:
	(get_node(kicker_path) as Label).text = str(KICKERS[mode])
	(get_node(title_path) as Label).text = str(TITLES[mode])
	refill()


#Closes the window that frames this list, or reports the close when no window holds it.
func close() -> void:
	var window: GuiModal = _window()
	if window != null and window.is_open():
		window.close()
	else:
		closed.emit()


func refill() -> void:
	var list: ListPanel = get_node(list_path)
	list.clear_items()
	_bars.clear()
	_selected = null
	_hovered = null
	var rows: Array[Dictionary] = SaveIndex.list()
	var filled: int = 0
	for meta: Dictionary in rows:
		if not bool(meta.get("auto", false)):
			filled += 1
	var copy_allowed: bool = filled < SaveLayout.MANUAL_MAX
	for meta: Dictionary in rows:
		_add_bar(list, meta, copy_allowed)
	if mode == &"save":
		for _i: int in SaveLayout.manual_count(filled) - filled:
			_add_bar(list, {}, false)
	(get_node(count_path) as Label).text = count_text(filled)
	_show_detail()


func bars() -> Array[SaveBar]:
	return _bars


func selected() -> SaveBar:
	return _selected


func detail() -> SaveDetail:
	return get_node(detail_path)


func banner() -> NoticeBanner:
	return get_node(banner_path)


func confirm_dialog() -> ConfirmDialog:
	return get_node(confirm_path)


func count_text_shown() -> String:
	return (get_node(count_path) as Label).text


static func count_text(files: int) -> String:
	return "%s, 1 auto-save slot" % GuiDates.plural(files, "file")


func pickable(bar: SaveBar) -> bool:
	return not (mode == &"save" and bar.is_auto())


func press_bar(bar: SaveBar) -> void:
	if not pickable(bar):
		return
	if mode == &"save":
		_pick_slot(bar)
		return
	var reopen: bool = bar != _selected or not bar.actions_open()
	for other: SaveBar in _bars:
		other.selected = other == bar
		other.show_actions(other == bar and reopen)
	_selected = bar
	_show_detail()


func hover_bar(bar: SaveBar, inside: bool) -> void:
	if inside:
		_hovered = bar
	elif _hovered == bar:
		_hovered = null
	_show_detail()


#The meta row the detail pane shows: the hovered bar, else the selected bar, else the first bar.
func detail_meta() -> Dictionary:
	for bar: SaveBar in [_hovered, _selected]:
		if bar != null and not bar.is_empty():
			return bar.meta
	if not _bars.is_empty():
		return _bars[0].meta
	return {}


func ask_delete(slot: String) -> void:
	var meta: Dictionary = _meta_of(slot)
	if meta.is_empty() or bool(meta.get("auto", false)):
		return
	_ask(DELETE_TITLE, _line_of(meta), DELETE_YES, DELETE_NO, ConfirmDialog.Severity.RED, ConfirmDialog.Kind.BAD,
		_delete.bind(slot))


func copy_save(slot: String) -> void:
	var auto: bool = bool(_meta_of(slot).get("auto", false))
	if SaveIndex.copy(slot) == "":
		return
	refill()
	banner().flash(COPIED_AUTO if auto else COPIED_MANUAL, GuiColors.GREEN)


func _add_bar(list: ListPanel, meta: Dictionary, copy_allowed: bool) -> void:
	var bar: SaveBar = BAR_SCENE.instantiate()
	list.items().add_child(bar)
	bar.fill_row(meta)
	bar.set_copy_allowed(copy_allowed)
	bar.disabled = not pickable(bar)
	bar.pressed.connect(press_bar.bind(bar))
	bar.mouse_entered.connect(hover_bar.bind(bar, true))
	bar.mouse_exited.connect(hover_bar.bind(bar, false))
	bar.copy_requested.connect(copy_save)
	bar.load_requested.connect(_request_load)
	bar.delete_requested.connect(ask_delete)
	_bars.append(bar)


func _show_detail() -> void:
	var meta: Dictionary = detail_meta()
	var pane: SaveDetail = detail()
	pane.visible = not meta.is_empty()
	pane.fill(meta)


func _meta_of(slot: String) -> Dictionary:
	for bar: SaveBar in _bars:
		if not bar.is_empty() and bar.slot() == slot:
			return bar.meta
	return {}


func _pick_slot(bar: SaveBar) -> void:
	var slot: String = bar.slot()
	if not in_game:
		save_picked.emit(slot)
	elif bar.is_empty():
		save_picked.emit(SaveLayout.free_slot())
	else:
		_ask(OVERWRITE_TITLE, _line_of(bar.meta), OVERWRITE_YES, CANCEL_TEXT, ConfirmDialog.Severity.ORANGE,
			ConfirmDialog.Kind.BAD, save_picked.emit.bind(slot))


func _request_load(slot: String) -> void:
	if not in_game:
		load_picked.emit(slot)
		return
	_ask(LOAD_TITLE, LOAD_TEXT, LOAD_YES, CANCEL_TEXT, ConfirmDialog.Severity.ORANGE, ConfirmDialog.Kind.GO,
		load_picked.emit.bind(slot))


func _ask(title: String, line: String, yes: String, no: String, severity: int, kind: int, action: Callable) -> void:
	_pending = action
	confirm_dialog().ask(title, line, yes, no, severity, kind)


func _on_confirmed() -> void:
	var action: Callable = _pending
	_pending = Callable()
	if action.is_valid():
		action.call()


func _delete(slot: String) -> void:
	if SaveIndex.delete(slot):
		refill()


static func _line_of(meta: Dictionary) -> String:
	if bool(meta.get("damaged", false)):
		return "%s, %s" % [SaveBar.DAMAGED_TEXT, SaveBar.size_text(int(meta.get("bytes", 0)))]
	return "%s, %s" % [str(meta.get("guild_name", "")), SaveBar.when_text(int(meta.get("minute", 0)))]


func _window() -> GuiModal:
	var node: Node = get_parent()
	while node != null and not (node is GuiModal):
		node = node.get_parent()
	return node as GuiModal
