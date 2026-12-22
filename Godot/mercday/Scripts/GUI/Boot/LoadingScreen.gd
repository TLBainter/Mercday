class_name LoadingScreen
extends CanvasLayer

#The overlay a scene is built behind. open() puts it over the running scene: it loads the target scene on a thread,
#instantiates it, calls its defer_build before it enters the tree, puts it in place of the current scene under the
#overlay and drives its build_steps one slice a frame. The bar is the weighted progress of the steps and the label names
#the row of the running step. After the last step and two frames drawn under the overlay, the finish plays, the overlay
#fades out over the built scene and frees itself. As the main scene it opens the scene LaunchRoute names; a flagged
#launch with no pending request goes straight to its scene. While one runs, open() starts nothing and input stops here.

signal finished

const TABLE_PATH: String = "res://TSVs/Loading.tsv"
const ROW_SCENE: StringName = &"ld_boot"
const ROW_READY: StringName = &"ld_ready"
const SETTLE_FRAMES: int = 2
const CHECK_PX: int = 2
const EASE_TIME: float = 0.18
const FLASH_COUNT: int = 2
const FLASH_TIME: float = 0.5
const FLASH_BRIGHTNESS: float = 2.4
const FADE_TIME: float = 0.9
const SPIN_TIME: float = 1.3
const SPIN_DEGREES: float = 720.0
const GROW_AT: float = 0.6
const GROW_MID: float = 1.6
const GROW_END: float = 3.2

@export var screen_path: NodePath
@export var logo_path: NodePath
@export var meter_path: NodePath
@export var checker_path: NodePath
@export var groove_path: NodePath
@export var fill_path: NodePath
@export var label_path: NodePath
@export var percent_path: NodePath

static var _running: LoadingScreen = null

#The scene to build; empty on the main scene, which takes it from LaunchRoute.
var target_path: String = ""
#The pace of the run; its timings and progress stay readable after the overlay ends.
var pace: LoadPace = null
var _packed: PackedScene = null
var _target: Node = null
var _loading: bool = false
var _hidden: bool = false
var _old: Node = null
var _labels: Dictionary = {}
var _screen: Control = null
var _logo: Control = null
var _meter: Control = null
var _groove: Control = null
var _fill: Control = null
var _label: Label = null
var _percent: Label = null
var _live_total: float = 0.0
var _goal: float = 0.0
var _shown: float = 0.0


#Builds the scene at path behind a new overlay; null while another overlay runs.
static func open(tree: SceneTree, path: String) -> LoadingScreen:
	if busy():
		return null
	var screen: LoadingScreen = (load(LaunchRoute.LOADING_SCENE) as PackedScene).instantiate() as LoadingScreen
	screen.target_path = path
	tree.root.add_child(screen)
	return screen


#open() from the scene tree of the main loop, for a caller that holds only a path.
static func go(path: String) -> void:
	open(Engine.get_main_loop() as SceneTree, path)


static func busy() -> bool:
	return _running != null and is_instance_valid(_running) and _running.is_inside_tree()


func _checker_texture() -> ImageTexture:
	var side: int = CHECK_PX * 2
	var image: Image = Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	image.fill(GuiColors.BLUE_LO)
	image.fill_rect(Rect2i(0, 0, CHECK_PX, CHECK_PX), GuiColors.BLUE)
	image.fill_rect(Rect2i(CHECK_PX, CHECK_PX, CHECK_PX, CHECK_PX), GuiColors.BLUE)
	return ImageTexture.create_from_image(image)


func _ready() -> void:
	set_process(false)
	if target_path == "":
		target_path = LaunchRoute.first_scene()
		if LaunchRoute.direct():
			visible = false
			get_tree().change_scene_to_file.call_deferred(target_path)
			return
	_running = self
	_screen = get_node(screen_path) as Control
	_logo = get_node(logo_path) as Control
	_meter = get_node(meter_path) as Control
	_groove = get_node(groove_path) as Control
	_fill = get_node(fill_path) as Control
	_label = get_node(label_path) as Label
	_percent = get_node(percent_path) as Label
	(get_node(checker_path) as TextureRect).texture = _checker_texture()
	pace = LoadPace.new(get_tree())
	for row: Dictionary in TsvReader.load_header_rows(TABLE_PATH):
		pace.weights[StringName(str(row["id"]))] = float(row["weight"])
		_labels[StringName(str(row["id"]))] = str(row.get("label", ""))
		if str(row["live"]) == "1":
			_live_total += float(row["weight"])
	pace.step_started.connect(_on_step)
	pace.progressed.connect(_on_progress)
	_paint(0.0)
	set_process(true)
	_run()


func _run() -> void:
	var head: Array[LoadStep] = [LoadStep.of(ROW_SCENE, _load_scene), LoadStep.of(ROW_SCENE, _make),
		LoadStep.of(ROW_SCENE, _place), LoadStep.of(ROW_SCENE, _drop), LoadStep.of(ROW_SCENE, _show)]
	var tail: Array[LoadStep] = [LoadStep.of(ROW_READY, _settle)]
	pace.expect(head)
	pace.expect(tail)
	pace.floor_total = _live_total
	await pace.run(head)
	if pace.stopped:
		return
	if _target == null:
		_fail()
		return
	var steps: Array[LoadStep] = []
	if _target.has_method(&"build_steps"):
		steps.assign(_target.call(&"build_steps"))
	pace.expect(steps)
	pace.floor_total = 0.0
	await pace.run(steps)
	if pace.stopped:
		return
	await pace.run(tail)
	if not pace.stopped:
		_finish()


func _load_scene(step: LoadPace) -> void:
	if ResourceLoader.load_threaded_request(target_path) != OK:
		return
	_loading = true
	var progress: Array = []
	while ResourceLoader.load_threaded_get_status(target_path, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		step.report(float(progress[0]))
		await step.frame()
		if step.stopped:
			return
	_loading = false
	_packed = ResourceLoader.load_threaded_get(target_path) as PackedScene


func _make(_step: LoadPace) -> void:
	if _packed == null:
		return
	_target = _packed.instantiate()
	if _target.has_method(&"defer_build"):
		_target.call(&"defer_build")
	_hidden = &"visible" in _target and bool(_target.get(&"visible"))
	if _hidden:
		_target.set(&"visible", false)


#The target becomes the current scene in one frame, so every frame has a current scene; the overlay stays on top. The
#old scene stops and goes a step later, and the target enters the tree hidden and shows a step after that, so its tree
#entry, the old scene's release and its first draw fall in different frames.
func _place(_step: LoadPace) -> void:
	if _target == null:
		return
	var tree: SceneTree = get_tree()
	var old: Node = tree.current_scene
	if old != null and old != self:
		old.process_mode = Node.PROCESS_MODE_DISABLED
		_old = old
	tree.root.add_child(_target)
	tree.root.move_child(self, -1)
	tree.current_scene = _target


func _drop(_step: LoadPace) -> void:
	if is_instance_valid(_old):
		_old.get_parent().remove_child(_old)
		_old.queue_free()
	_old = null


func _show(_step: LoadPace) -> void:
	if _hidden and is_instance_valid(_target):
		_target.set(&"visible", true)


#The first draws of the built scene, and the compiles they start, happen under the overlay.
func _settle(step: LoadPace) -> void:
	for i: int in SETTLE_FRAMES:
		await step.drawn()


func _input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_equal_approx(_shown, _goal):
		_paint(lerpf(_shown, _goal, 1.0 - exp(-delta / EASE_TIME)) if _goal - _shown > 0.001 else _goal)


#A run cut short by the tree closing stops at once; a load still running is read to its end, so the loader never
#compiles scripts during shutdown, and a target built but never placed is freed.
func _exit_tree() -> void:
	if pace != null:
		pace.stop()
	if is_instance_valid(_target) and not _target.is_inside_tree():
		_target.free()
	if is_instance_valid(_old):
		_old.queue_free()
	if _loading:
		ResourceLoader.load_threaded_get(target_path)
	if _running == self:
		_running = null


func _on_step(_index: int, _count: int, row: StringName) -> void:
	_label.text = str(_labels.get(row, ""))


func _on_progress(_fraction: float) -> void:
	_goal = pace.progress()


func _paint(value: float) -> void:
	_shown = value
	_fill.offset_right = _groove.size.x * value
	_percent.text = "%d%%" % floori(value * 100.0)


func _finish() -> void:
	set_process(false)
	_paint(1.0)
	_logo.pivot_offset = _logo.size * 0.5
	var beat: float = FLASH_TIME / float(FLASH_COUNT * 2)
	var tween: Tween = create_tween().set_parallel(true)
	for i: int in FLASH_COUNT * 2:
		tween.tween_callback(_flash.bind(i % 2 == 0)).set_delay(beat * i)
	tween.tween_property(_meter, "modulate:a", 0.0, FADE_TIME).set_delay(FLASH_TIME)
	tween.tween_property(_screen, "modulate:a", 0.0, SPIN_TIME * (1.0 - GROW_AT)).set_delay(SPIN_TIME * GROW_AT)
	tween.tween_method(_spin, 0.0, 1.0, SPIN_TIME)
	tween.finished.connect(_leave)


func _flash(lit: bool) -> void:
	var level: float = FLASH_BRIGHTNESS if lit else 1.0
	_meter.modulate = Color(level, level, level, _meter.modulate.a)


#The logo turns about its vertical axis while it grows and, after GROW_AT of the turn, fades out.
func _spin(turn: float) -> void:
	var grow: float = lerpf(1.0, GROW_MID, turn / GROW_AT)
	var alpha: float = 1.0
	if turn >= GROW_AT:
		var late: float = (turn - GROW_AT) / (1.0 - GROW_AT)
		grow = lerpf(GROW_MID, GROW_END, late)
		alpha = 1.0 - late
	_logo.scale = Vector2(grow * cos(deg_to_rad(turn * SPIN_DEGREES)), grow)
	_logo.modulate.a = alpha


#The target hears build_done() once the overlay is gone, before finished.
func _leave() -> void:
	visible = false
	_running = null
	if is_instance_valid(_target) and _target.has_method(&"build_done"):
		_target.call(&"build_done")
	finished.emit()
	queue_free()


func _fail() -> void:
	set_process(false)
	_running = null
	push_error("LoadingScreen: could not load %s" % target_path)
	get_tree().change_scene_to_file(target_path)
	queue_free()
