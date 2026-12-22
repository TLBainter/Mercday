class_name TitleMenu
extends Control

#The title screen over the live map: the map drifts along camera_path, the title letters pop in, a prompt blinks and a
#key or click opens the four row menu. Each action emits its signal first; a scene change or quit runs only while the
#menu is the current scene, so a host that adds the menu as a child keeps its own scene. Built by a LoadingScreen, the
#menu is deferred: the map builds in build_steps and the title starts once it has.

signal new_game_requested
signal continue_requested
signal settings_requested
signal quit_requested

const AMBIENCE_SCALE: float = 1.0
const FILE_SELECT_SCENE: String = TitleActions.FILE_SELECT_SCENE
const DIP_MENU: float = MenuCameraDrift.MENU_SHADE
const PHASE_TITLE: StringName = &"title"
const PHASE_PROMPT: StringName = &"prompt"
const PHASE_MENU: StringName = &"menu"
const TITLE_TOP: float = 190.0
const TITLE_MENU_TOP: float = 96.0
const TITLE_MOVE_S: float = 0.6
const BLINK_S: float = 1.1
const BLINK_LOW: float = 0.15
const MAP_FADE_S: float = 0.9
const DT_MAX: float = 0.1
const NO_SAVES_TIP: String = "No save files yet"
const SAVES_TIP: String = "Pick a save file"
const ROW_SAVES: StringName = &"ld_saves"

@export var camera_path: MenuCameraPath = preload("res://Scenes/GUI/Menu/TitleMenuPath.tres")
@export var map_view_path: NodePath
@export var dip_path: NodePath
@export var title_path: NodePath
@export var prompt_path: NodePath
@export var list_path: NodePath

var _map: MapView = null
var _dip: ColorRect = null
var _title: Control = null
var _prompt: Label = null
var _list: MenuList = null
var _letters: TitleLetters = TitleLetters.new()
var _drift: MenuCameraDrift = MenuCameraDrift.new()
var _actions: TitleActions = null
var _phase: StringName = PHASE_TITLE
var _age: float = 0.0
var _blink: float = 0.0
var _deferred: bool = false
var _steps_given: bool = false


func _ready() -> void:
	_map = get_node(map_view_path) as MapView
	_dip = get_node(dip_path) as ColorRect
	_title = get_node(title_path) as Control
	_prompt = get_node(prompt_path) as Label
	_list = get_node(list_path) as MenuList
	_list.picked.connect(_on_picked)
	_list.hide()
	_prompt.hide()
	_letters.build(_title)
	_title.position.y = TITLE_TOP
	_actions = TitleActions.new(self, refresh_rows)
	if _deferred:
		set_process(false)
		set_process_input(false)
		return
	LoadPace.new().run_inline(build_steps())


#Call before the menu enters the tree; the caller then runs build_steps() through a LoadPace.
func defer_build() -> void:
	_deferred = true
	(get_node(map_view_path) as MapView).defer_build()


#The map's build, then the save index read and the title start; empty before the menu is ready and after the first call.
func build_steps() -> Array[LoadStep]:
	var steps: Array[LoadStep] = []
	if _steps_given or not is_node_ready():
		return steps
	_steps_given = true
	steps.append_array(_map.build_steps())
	steps.append(LoadStep.of(ROW_SAVES, _begin))
	return steps


func _begin(_pace: LoadPace) -> void:
	_drift.setup(camera_path, _map, _dip)
	refresh_rows()
	GameSettings.set_ambience_scale(AMBIENCE_SCALE)
	_map.set_menu_open(true)
	if _deferred:
		_dip.color.a = 1.0
	else:
		_start()


#Called once the loading screen is gone: a deferred menu starts its map fade and title letters from black.
func build_done() -> void:
	if _deferred and not is_processing():
		_start()


func _start() -> void:
	_drift.begin(MAP_FADE_S)
	set_process(true)
	set_process_input(true)


func _exit_tree() -> void:
	GameSettings.set_ambience_scale(1.0)


func _process(delta: float) -> void:
	_age += delta
	_letters.step(_age)
	if _phase == PHASE_TITLE and _age >= TitleLetters.DONE_S:
		advance()
	if _phase == PHASE_PROMPT:
		_blink = fmod(_blink + delta, BLINK_S)
		_prompt.modulate.a = 1.0 if _blink < BLINK_S / 2.0 else BLINK_LOW
	_drift.step(minf(delta, DT_MAX))


func _input(event: InputEvent) -> void:
	if _phase == PHASE_MENU or not is_visible_in_tree():
		return
	var key: InputEventKey = event as InputEventKey
	var click: InputEventMouseButton = event as InputEventMouseButton
	if (key != null and key.pressed and not key.echo) or (click != null and click.pressed \
			and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]):
		advance()
		get_viewport().set_input_as_handled()


func phase() -> StringName:
	return _phase


#Title to prompt (every letter lands at once), prompt to menu; nothing once the menu shows.
func advance() -> void:
	if _phase == PHASE_TITLE:
		_age = maxf(_age, TitleLetters.DONE_S)
		_letters.step(_age)
		_phase = PHASE_PROMPT
		_blink = 0.0
		_prompt.modulate.a = 1.0
		_prompt.show()
	elif _phase == PHASE_PROMPT:
		_phase = PHASE_MENU
		_prompt.hide()
		_title.create_tween().tween_property(_title, ^"position:y", TITLE_MENU_TOP, TITLE_MOVE_S) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_list.reveal()
		_drift.menu_open = true
		_drift.fade()


func menu_list() -> MenuList:
	return _list


func map_view() -> MapView:
	return _map


func dip_rect() -> ColorRect:
	return _dip


#The alpha the dark cover fades toward: full while the camera jumps legs, a light shade under the menu, else clear.
func dip_target() -> float:
	return _drift.target()


#Sign in is open only while a save file exists.
func refresh_rows() -> void:
	var has_saves: bool = SaveIndex.has_any()
	var row: MenuRow = _list.row(&"continue")
	row.disabled = not has_saves
	row.tooltip_text = SAVES_TIP if has_saves else NO_SAVES_TIP


func open_files() -> SubWindow:
	continue_requested.emit()
	return _actions.open_files()


func start_new_game() -> void:
	new_game_requested.emit()
	_actions.start_new_game()


func open_settings() -> SettingsDialog:
	settings_requested.emit()
	return _actions.open_settings()


func ask_quit() -> void:
	quit_requested.emit()
	_actions.ask_quit()


func confirm_dialog() -> ConfirmDialog:
	return _actions.confirm_dialog()


func _on_picked(key: StringName) -> void:
	match key:
		&"continue":
			open_files()
		&"new_game":
			start_new_game()
		&"settings":
			open_settings()
		&"quit":
			ask_quit()
