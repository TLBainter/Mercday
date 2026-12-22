class_name TitleActions
extends RefCounted

#What the menu rows do once picked: the save file window, the settings window, the confirm dialog and the scene changes.
#A scene change or quit runs only while the host is the current scene, so a host added as a child keeps its own scene.
#A game starts behind a LoadingScreen; while one runs, a pick starts nothing.

const FILE_SELECT_SCENE: String = "res://Scenes/GUI/Menu/FileSelect.tscn"
const SUB_WINDOW_SCENE: String = "res://Scenes/GUI/Shared/SubWindow.tscn"
const SETTINGS_SCENE: String = "res://Scenes/GUI/Shared/SettingsDialog.tscn"
const CONFIRM_SCENE: String = "res://Scenes/GUI/Shared/ConfirmDialog.tscn"
const FILES_WIDTH: float = 1200.0
const FILES_HEIGHT: float = 648.0

var _host: Control = null
var _files_closed: Callable = Callable()
var _files: SubWindow = null
var _settings: SettingsDialog = null
var _confirm: ConfirmDialog = null
var _on_yes: Callable = Callable()


func _init(host: Control, files_closed: Callable) -> void:
	_host = host
	_files_closed = files_closed


func open_files() -> SubWindow:
	if _files == null:
		_files = (load(SUB_WINDOW_SCENE) as PackedScene).instantiate() as SubWindow
		_files.content_width = FILES_WIDTH
		_files.frame_h = FILES_HEIGHT
		_host.add_child(_files)
		_files.closed.connect(_files_closed)
	_files.open(load(FILE_SELECT_SCENE) as PackedScene, _setup_files)
	return _files


func start_new_game() -> void:
	var auto: Dictionary = _auto_row()
	if auto.is_empty():
		_begin_new()
		return
	var age: String = GuiDates.since_unix_text(int(auto.get("created_unix", 0)))
	_ask("Start a new campaign?", "The auto-save of %s, %s is replaced." % [str(auto.get("guild_name", "")), age],
		"Start", "Cancel", _begin_new)


func open_settings() -> SettingsDialog:
	if _settings == null:
		_settings = (load(SETTINGS_SCENE) as PackedScene).instantiate() as SettingsDialog
		_host.add_child(_settings)
	_settings.open_settings()
	return _settings


func ask_quit() -> void:
	_ask("Sign out?", "MercDay will close.", "Sign out", "Stay", _quit)


func confirm_dialog() -> ConfirmDialog:
	return _confirm


func _setup_files(content: Node) -> void:
	var select: FileSelect = content as FileSelect
	select.load_picked.connect(_on_load_picked)
	select.open.call_deferred(&"load")


func _on_load_picked(slot: String) -> void:
	if LoadingScreen.busy():
		return
	GameSession.request_load(slot)
	_open_game()


func _begin_new() -> void:
	if LoadingScreen.busy():
		return
	GameSession.request_new()
	_open_game()


func _quit() -> void:
	if _is_current():
		_host.get_tree().quit()


func _open_game() -> void:
	if _is_current():
		LoadingScreen.open(_host.get_tree(), LaunchRoute.GAME_SCENE)


func _is_current() -> bool:
	return _host.is_inside_tree() and _host.get_tree().current_scene == _host


static func _auto_row() -> Dictionary:
	for row: Dictionary in SaveIndex.list():
		if bool(row.get("auto", false)):
			return row
	return {}


func _ask(title_text: String, body: String, yes: String, no: String, on_yes: Callable) -> void:
	if _confirm == null:
		_confirm = (load(CONFIRM_SCENE) as PackedScene).instantiate() as ConfirmDialog
		_host.add_child(_confirm)
		_confirm.confirmed.connect(_on_confirmed)
		_confirm.cancelled.connect(_clear_yes)
	_on_yes = on_yes
	_confirm.ask(title_text, body, yes, no)


func _on_confirmed() -> void:
	var run: Callable = _on_yes
	_clear_yes()
	if run.is_valid():
		run.call()


func _clear_yes() -> void:
	_on_yes = Callable()
