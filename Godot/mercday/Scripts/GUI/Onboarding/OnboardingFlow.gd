class_name OnboardingFlow extends Node

#Runs the new-game walkthrough script on the MercDave runner: starts the campaign on route new, owns the tour,
#painter and pick parts, serves the camera keys of the script, marks a save at each chapter label and puts the HUD
#back when the script ends.

const SCRIPT_PATH: String = "res://Resources/Mercdave/Events/onboarding.tres"
const CAPTION_SCENE: PackedScene = preload("res://Scenes/GUI/Onboarding/TourCaption.tscn")
const POPUP_SCENE: PackedScene = preload("res://Scenes/GUI/Onboarding/NationPopup.tscn")
const PAINTER_SCENE: PackedScene = preload("res://Scenes/GUI/Onboarding/LogoPainter.tscn")
const HINTS_SCENE: PackedScene = preload("res://Scenes/GUI/Onboarding/MapHints.tscn")
const LOGO_SCENE: PackedScene = preload("res://Scenes/GUI/Onboarding/LogoReveal.tscn")
const LOGO_TARGET: StringName = &"onb_logo"
const SAVE_ID: StringName = &"onboarding"
const CHAPTER_PREFIX: String = "ch_"
const NAME_LABEL: StringName = &"logo"
const SKIP_ROW: StringName = &"ob_04yy"
const SKIP_FLAG: StringName = &"no_onboarding"
const NEW_GAME_OPTS: Dictionary = {"mercs": 0, "bank": 0}
const CAM_OVERVIEW: StringName = &"overview"
const CAM_NATION: String = "nation:"
const PAN_SLOW: StringName = &"slow"
const COVERED_CHAPTERS: Array[StringName] = [&"ch_intro", &"ch_name"]
const HIRED_VAR: StringName = &"hired_merc_firstName"
#A lit_tile value that names no tile: every tile is dimmed.
const NO_TILE: StringName = &"no_tile"
const TILE_OF: Dictionary = {
	&"ob_35": &"finance", &"ob_54a": &"finance", &"ob_55b": NO_TILE, &"ob_56": NO_TILE, &"ob_58b": &"contracts",
}
const RELEASED_FLAGS: Dictionary = {
	&"hide_chrome": false, &"hide_labels": false, &"map_locked": false, &"map_live": false, &"lit_tile": &"",
	&"instant_loan": false, &"fixed_salary": false, &"solo_contracts": false, &"foot_only": false,
	&"sure_first": false,
}

#The runner position read from a save, applied by the next flow that enters the tree.
static var pending_runner: Dictionary = {}
static var _live: OnboardingFlow = null

@export var hud_path: NodePath = ^".."
@export var map_view_path: NodePath = ^"../Root/MapView"

var hud: GameHUD = null
var view: MapView = null
var runner: DialogueRunner = null
var caption: TourCaption = null
var popup: NationPopup = null
var painter: LogoPainter = null
var hints: MapHints = null
var logo: LogoReveal = null
var logo_frame: MarginContainer = null
var cycle: NationCycle = null
var nation: int = -1
var site_id: String = ""
var first_result: ContractResultData = null
var last_stop: int = -1
var painted: bool = false
var chapter: StringName = &""
var tour_step_s: float = OnboardingFx.TOUR_STEP_S
var _layer: Control = null
var _layer_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _cover: ColorRect = null
var _fading: ColorRect = null
var _window: DispatchWindow = null
var _lit_find: Array[StringName] = []


static func register_parts() -> void:
	SaveParts.register(SAVE_ID, _write, _read)


static func _write(_ctx: SaveContext) -> Dictionary:
	var out: Dictionary = Onboarding.to_dict()
	out["runner"] = _live.runner_state() if _live != null and is_instance_valid(_live) else {}
	return out


static func _read(data: Dictionary, _ctx: SaveContext) -> void:
	Onboarding.from_dict(data)
	pending_runner = (data.get("runner", {}) as Dictionary).duplicate(true)


#Route new: the one start_new_game call, the clock held at its paused start and the walkthrough flags on.
func start_game() -> void:
	LoadPace.new().run_inline(start_steps())


#start_game as steps: the new campaign's steps between the reset of the saved chapter and the paused clock.
func start_steps() -> Array[LoadStep]:
	var steps: Array[LoadStep] = [LoadStep.of(GameState.ROW_CAMPAIGN, _start_clear)]
	steps.append_array(GameState.new_game_steps(NEW_GAME_OPTS))
	steps.append(LoadStep.of(GameState.ROW_CAMPAIGN, _start_paused))
	return steps


func _start_clear(_pace: LoadPace) -> void:
	pending_runner = {}


func _start_paused(_pace: LoadPace) -> void:
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	Onboarding.begin(true)


#Builds the parts and plays the script, from its start or from the chapter a save left in pending_runner.
func run() -> void:
	set_process(false)
	_live = self
	hud = get_node_or_null(hud_path) as GameHUD
	view = get_node_or_null(map_view_path) as MapView
	_build_parts()
	var layer: MercdaveLayer = MercdaveLayer.live()
	runner = layer.runner() if layer != null else null
	if runner == null:
		return
	runner.finished.connect(_on_finished)
	runner.label_reached.connect(_on_label)
	runner.line_shown.connect(_on_line)
	runner.camera_wanted.connect(_on_camera)
	PromotionsManager.applicant_hired.connect(_on_hired)
	OnboardingFx.register(self, runner)
	_apply_flags()
	var script: EventScript = load(SCRIPT_PATH) as EventScript
	if not pending_runner.is_empty():
		var saved: Dictionary = pending_runner.duplicate(true)
		pending_runner = {}
		saved["script"] = SCRIPT_PATH
		nation = int(saved.get("nation", -1))
		site_id = String(saved.get("site_id", ""))
		chapter = runner.open_label(script, StringName(String(saved.get("label", ""))))
		saved["label"] = chapter
		_restore_view()
		runner.restore_state(saved)
		return
	runner.set_var(&"mode", "onb")
	runner.play(script, &"")


#Held, the MercDave layer stops processing: the card stays drawn but waits, untyped, until hold(false).
func hold(on: bool) -> void:
	var layer: MercdaveLayer = MercdaveLayer.live()
	if layer == null or (layer.process_mode == PROCESS_MODE_DISABLED) == on:
		return
	if on:
		_layer_mode = layer.process_mode
	layer.process_mode = PROCESS_MODE_DISABLED if on else _layer_mode


func _exit_tree() -> void:
	hold(false)
	if _live == self:
		_live = null
	if PromotionsManager.applicant_hired.is_connected(_on_hired):
		PromotionsManager.applicant_hired.disconnect(_on_hired)
	if runner == null or not runner.is_running():
		Mercdave.hints_suppressed = false
	if is_instance_valid(_layer) and _layer.get_parent() != self:
		_layer.queue_free()


func runner_state() -> Dictionary:
	if runner == null:
		return {}
	var state: Dictionary = runner.save_state()
	state["label"] = chapter
	state["nation"] = nation
	state["site_id"] = site_id
	return state


func mode() -> String:
	return String((runner.save_state()["vars"] as Dictionary).get(&"mode", "")) if runner != null else ""


func alive() -> bool:
	return is_inside_tree() and runner != null and runner.is_running()


func guild_hud() -> GuildHud:
	return hud.guild_hud() if hud != null else null


func dispatch_window() -> DispatchWindow:
	if is_instance_valid(_window) and _window.is_visible_in_tree():
		return _window
	_window = null
	var base: Node = hud if hud != null else get_tree().root
	for found: Node in base.find_children("*", "DispatchWindow", true, false):
		if (found as DispatchWindow).is_visible_in_tree() and not found.is_queued_for_deletion():
			_window = found as DispatchWindow
	return _window


func on_site_chosen(id: String) -> void:
	site_id = id


func cover(color: Color) -> void:
	if _cover == null:
		_cover = ColorRect.new()
		_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_cover)
		_layer.move_child(_cover, 0)
	_cover.color = color
	if view != null:
		view.set_quiet(true)


#Fades the cover out over seconds; the tween, or null when nothing covers the map.
func uncover(seconds: float) -> Tween:
	if _cover == null:
		return null
	var rect: ColorRect = _cover
	_cover = null
	_fading = rect
	var tween: Tween = rect.create_tween()
	tween.tween_property(rect, "modulate:a", 0.0, seconds)
	tween.tween_callback(rect.queue_free)
	return tween


#True while the cover is up or still fading out.
func is_covered() -> bool:
	return _cover != null or is_instance_valid(_fading)


#The painted logo, without the grid, at the centre of the screen; the card keeps clear of it as its target.
func show_logo() -> void:
	if logo == null:
		return
	logo.set_identity(GuildIdentity.guild_name, GuildIdentity.logo)
	logo_frame.modulate.a = 1.0
	logo_frame.show()
	_centre_logo()


#Fades the logo out over fade_s; the tween, or null when the logo is already hidden.
func hide_logo(fade_s: float) -> Tween:
	if logo == null or not logo_frame.visible:
		return null
	if fade_s <= 0.0:
		logo_frame.hide()
		return null
	var tween: Tween = logo_frame.create_tween()
	tween.tween_property(logo_frame, "modulate:a", 0.0, fade_s)
	tween.tween_callback(logo_frame.hide)
	return tween


func _centre_logo() -> void:
	if logo == null or not logo_frame.visible:
		return
	logo_frame.reset_size()
	logo_frame.position = ((_layer.size - logo_frame.size) / 2.0).floor()


func frame(rect: Rect2, slow: bool) -> void:
	var cam: MapCamera = view.camera() if view != null else null
	if cam == null or not rect.has_area():
		return
	if cam.is_sweeping():
		cam.stop_sweep()
	if slow:
		cam.sweep_rect(rect)
	else:
		cam.frame_rect(rect)


#Every flag but active off, every tile lit and the map free.
func release_flags() -> void:
	for key: StringName in RELEASED_FLAGS:
		Onboarding.set_flag(key, RELEASED_FLAGS[key])
	_light(&"")
	if view != null:
		view.set_locked(false)
		view.live_paused = false
		view.set_quiet(false)
		view.set_labels_shown(true)
		if view.labels() != null:
			view.labels().nations_only = false
		view.nation_pick = false
		if view.camera() != null:
			view.camera().set_bounds(Rect2i())


func _build_parts() -> void:
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer: MercdaveLayer = MercdaveLayer.live()
	if layer != null and layer.get_parent() != null:
		layer.get_parent().add_child(_layer)
		layer.get_parent().move_child(_layer, layer.get_index())
	else:
		add_child(_layer)
	caption = CAPTION_SCENE.instantiate() as TourCaption
	caption.visible = false
	_layer.add_child(caption)
	hints = HINTS_SCENE.instantiate() as MapHints
	_layer.add_child(hints)
	painter = PAINTER_SCENE.instantiate() as LogoPainter
	painter.visible = false
	_layer.add_child(painter)
	painter.confirmed.connect(_on_painted)
	logo_frame = MarginContainer.new()
	logo_frame.visible = false
	logo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo = LOGO_SCENE.instantiate() as LogoReveal
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_frame.add_child(logo)
	_layer.add_child(logo_frame)
	#The margin equals the gap between logo and name, so the name sits centred between the logo and the target box.
	var gap: int = logo.get_theme_constant(&"separation")
	for side: String in ["left", "top", "right", "bottom"]:
		logo_frame.add_theme_constant_override("margin_" + side, gap)
	EventTargets.tag(logo_frame, LOGO_TARGET)
	_layer.resized.connect(_centre_logo)
	popup = POPUP_SCENE.instantiate() as NationPopup
	_layer.add_child(popup)
	popup.picked.connect(_on_nation_picked)
	popup.visibility_changed.connect(_on_popup_shown)
	cycle = NationCycle.new()
	add_child(cycle)
	cycle.bind(self)
	if view != null:
		view.nation_pressed.connect(_on_nation_pressed)


#Puts the saved flags back on the HUD and map after a load.
func _apply_flags() -> void:
	if hud != null:
		hud.set_chrome_shown(not bool(Onboarding.flag(&"hide_chrome", false)))
	_light(StringName(String(Onboarding.flag(&"lit_tile", ""))))
	if view != null:
		var live: bool = bool(Onboarding.flag(&"map_live", false))
		view.set_locked(bool(Onboarding.flag(&"map_locked", false)), not live)
		view.live_paused = live
		view.set_labels_shown(not bool(Onboarding.flag(&"hide_labels", false)))


#The intro cover and the nation clamp of a resumed chapter, which the fx of earlier chapters set.
func _restore_view() -> void:
	if COVERED_CHAPTERS.has(chapter):
		cover(OnboardingFx.INTRO_COLOR)
	var cam: MapCamera = view.camera() if view != null else null
	if cam != null and nation >= 0 and GuildBuild.level(GuildBuild.PART_MAIN) < 1:
		cam.set_bounds(Rect2i(MapNations.rect_of(nation)))


func _light(tile: StringName) -> void:
	Onboarding.set_flag(&"lit_tile", tile)
	if hud != null:
		var lit: Array[StringName] = []
		if tile != &"":
			lit.append(tile)
		hud.menu_grid.set_lit(lit)


func _on_label(label: StringName) -> void:
	if label == NAME_LABEL:
		GuildIdentity.set_guild_name(String((runner.save_state()["vars"] as Dictionary).get(&"guild_name",
			GuildIdentity.guild_name)))
	if String(label).begins_with(CHAPTER_PREFIX):
		chapter = label
		SaveGame.mark(SAVE_ID)


#A row with a flag key sets that onboarding flag; the skip flag, or the skip row without one, sets only the skip mode.
func _on_line(id: StringName) -> void:
	_lit_find = _click_find(id)
	set_process(not _lit_find.is_empty())
	var flag: StringName = StringName(String(EventBook.data(id).get("flag", "")))
	if flag == SKIP_FLAG or (flag == &"" and id == SKIP_ROW):
		runner.set_var(&"mode", "skip")
		return
	if flag != &"":
		Onboarding.set_flag(flag, true)
	if TILE_OF.has(id):
		_light(TILE_OF[id])


#The find ids of the click target of line id; empty for a line that is no click row.
func _click_find(id: StringName) -> Array[StringName]:
	var click: StringName = EventBook.parse_line(EventBook.text(id), {}).click
	var row: EventTargetRow = runner.targets.row(click) if click != &"" and runner.targets != null else null
	if row == null:
		var none: Array[StringName] = []
		return none
	return row.find


#While a click row lights its target, a target inside a scroll list stays scrolled into view; a stopped runner ends it.
func _process(_delta: float) -> void:
	if runner == null or not runner.is_running():
		_end_lit()
		return
	var layer: MercdaveLayer = MercdaveLayer.live()
	if layer == null or not layer.focus.outline.visible:
		return
	var lit: Control = OnboardingFx.lit_control(_lit_find)
	if lit != null:
		HintFocus.reveal(lit)


func _on_camera(cam: StringName, pan: StringName) -> void:
	if cam == CAM_OVERVIEW:
		frame(Rect2(MapConst.PLAY_RECT), false)
	elif String(cam).begins_with(CAM_NATION):
		frame(MapNations.rect_of(String(cam).trim_prefix(CAM_NATION).to_int()), pan == PAN_SLOW)
	else:
		push_warning("OnboardingFlow: unknown camera key %s" % cam)


#Opens the card of the pressed nation; only while the map takes a nation pick.
func _on_nation_pressed(id: int) -> void:
	if popup == null or view == null or not view.nation_pick:
		return
	popup.open_for(id, get_viewport().get_mouse_position())
	view.mark_nation(id)


#A closed card leaves no nation lit.
func _on_popup_shown() -> void:
	if view != null and not popup.visible:
		view.mark_nation(0)


func _on_nation_picked(id: int) -> void:
	nation = id
	if popup != null and popup.is_open():
		popup.close()


func _on_hired(applicant: ApplicantData, _salary: int, _delta: int) -> void:
	if runner != null:
		runner.set_var(HIRED_VAR, applicant.name.get_slice(" ", 0))


func _on_painted(pixels: PackedByteArray) -> void:
	GuildIdentity.set_logo(pixels)
	painted = true


func _end_lit() -> void:
	_lit_find = []
	set_process(false)


func _on_finished() -> void:
	_end_lit()
	release_flags()
	Onboarding.end()
	Mercdave.hints_suppressed = false
	if hud != null:
		hud.set_chrome_shown(true)
	queue_free()
