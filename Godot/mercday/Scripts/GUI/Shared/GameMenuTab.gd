class_name GameMenuTab extends VBoxContainer
#The Game Menu page of the settings window in game: Save, Load, Quit to main menu and Quit to desktop, each with a
#one-line description, over the last-save line. Save and Load open the save file window and pass its pick on; the
#tab only emits, and the owner saves, loads, asks and leaves.

signal save_requested(slot: String)
signal load_requested(slot: String)
signal quit_menu_requested
signal quit_desktop_requested
signal files_opened
signal files_closed

const BUTTON_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/BevelButton.tscn")
const BUTTON_SIZE: Vector2 = Vector2(240, 40)
const SAVE_OFF_TIP: String = "Saving arrives with save files"
const ENTRIES: Array[Dictionary] = [
	{key = &"save", label = "Save", kind = &"go", desc = "Save to a new file or overwrite an old one."},
	{key = &"load", label = "Load", kind = &"blue", desc = "Load another save. Unsaved progress is lost."},
	{key = &"quit_menu", label = "Quit to main menu", kind = &"orange",
		desc = "Back to the title screen. Unsaved progress is lost."},
	{key = &"quit_desktop", label = "Quit to desktop", kind = &"danger",
		desc = "Close MercDay. Unsaved progress is lost."},
]

@export var save_enabled: bool = false

var _buttons: Dictionary = {}
var _descs: Dictionary = {}
var _last_save: Label = null
var _files: SubWindow = null


func _ready() -> void:
	add_theme_constant_override(&"separation", 12)
	for entry: Dictionary in ENTRIES:
		var line := VBoxContainer.new()
		line.add_theme_constant_override(&"separation", 4)
		add_child(line)
		var b: BevelButton = BUTTON_SCENE.instantiate() as BevelButton
		b.name = String(entry.key)
		b.text = entry.label
		b.kind = entry.kind
		b.custom_minimum_size = BUTTON_SIZE
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		line.add_child(b)
		var desc := Label.new()
		desc.theme_type_variation = &"CaptionLabel"
		desc.text = entry.desc
		line.add_child(desc)
		_buttons[entry.key] = b
		_descs[entry.key] = desc
	_last_save = Label.new()
	_last_save.theme_type_variation = &"CaptionLabel"
	add_child(_last_save)
	(_buttons[&"save"] as BevelButton).pressed.connect(open_files.bind(&"save"))
	(_buttons[&"load"] as BevelButton).pressed.connect(open_files.bind(&"load"))
	(_buttons[&"quit_menu"] as BevelButton).pressed.connect(quit_menu_requested.emit)
	(_buttons[&"quit_desktop"] as BevelButton).pressed.connect(quit_desktop_requested.emit)
	refresh()


#Re-reads SaveIndex for the last-save line and sets the Save and Load states.
func refresh() -> void:
	for k: StringName in [&"save", &"load"]:
		var b: BevelButton = _buttons[k] as BevelButton
		b.disabled = not save_enabled
		b.tooltip_text = "" if save_enabled else SAVE_OFF_TIP
	_last_save.text = last_save_text()


#Opens the save file window in a mode; a pick closes it and goes out as save_requested or load_requested.
func open_files(mode: StringName) -> void:
	var made: bool = _files == null
	_files = FileSelect.open_window(self, mode, true, _files)
	if made:
		_files.closed.connect(files_closed.emit)
	var select: FileSelect = file_select()
	if mode == &"save":
		select.save_picked.connect(_on_picked.bind(save_requested))
	else:
		select.load_picked.connect(_on_picked.bind(load_requested))
	files_opened.emit()


func _exit_tree() -> void:
	if _files != null and _files.is_open():
		files_closed.emit()


func files_window() -> SubWindow:
	return _files


func file_select() -> FileSelect:
	return _files.current() as FileSelect if _files != null else null


static func last_save_text() -> String:
	return GuiDates.last_save_line(SaveIndex.last_save())


func button(k: StringName) -> BevelButton:
	return _buttons.get(k) as BevelButton


func description(k: StringName) -> String:
	var desc: Label = _descs.get(k) as Label
	return desc.text if desc != null else ""


func last_save_label() -> Label:
	return _last_save


func _on_picked(slot: String, request: Signal) -> void:
	_files.close()
	request.emit(slot)
