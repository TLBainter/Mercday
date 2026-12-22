class_name LoaderWatch extends RefCounted

#Records a loading screen's run from attach() until AFTER_FRAMES frames after the overlay ends: the row, process frame
#and current scene visibility of every started step, per frame the percent text and whether a current scene exists, the
#process frames where the settle step ends and finished fires, and the longest gap of the ended frame and the frames
#after it. A frame is read after the work that the frame's signal resumes, so a scene dropped inside a slice is seen.
#A step that started before attach() carries its row with frame -1 and visibility false.

const AFTER_FRAMES: int = 30
const GAP_LIMIT_MS: float = 250.0

var rows: Array[StringName] = []
var step_frames: Array[int] = []
var step_visible: Array[bool] = []
var percents: Array[int] = []
var frame_null: Array[bool] = []
var settle_end_frame: int = -1
var finished_frame: int = -1
var ended: bool = false
var done: bool = false
var gaps_ms: Array[float] = []
var _tree: SceneTree = null
var _pace: LoadPace = null
var _percent: Label = null
var _stamp: int = 0


#Attaches to the overlay that runs now; the steps already started are taken from its pace. Null when none runs.
static func find(tree: SceneTree) -> LoaderWatch:
	for child: Node in tree.root.get_children():
		if child is LoadingScreen and LoadingScreen.busy() and (child as LoadingScreen).pace != null:
			return attach(child as LoadingScreen)
	return null


static func attach(screen: LoadingScreen) -> LoaderWatch:
	var watch: LoaderWatch = LoaderWatch.new()
	watch._tree = screen.get_tree()
	watch._pace = screen.pace
	watch._percent = screen.get_node(screen.percent_path) as Label
	for timing: Dictionary in screen.pace.timings:
		watch._backfill(timing["row"])
	if screen.pace._row != &"":
		watch._backfill(screen.pace._row)
	screen.pace.step_started.connect(watch._on_step)
	screen.pace.progressed.connect(watch._on_progress)
	screen.finished.connect(watch._on_finished)
	watch._stamp = Time.get_ticks_usec()
	watch._tree.process_frame.connect(watch._on_frame, CONNECT_DEFERRED)
	return watch


#Waits until the record is whole or limit_s has passed, then stops recording.
func wait(limit_s: float) -> void:
	var end_ms: int = Time.get_ticks_msec() + int(limit_s * 1000.0)
	while not done and Time.get_ticks_msec() < end_ms:
		await _tree.process_frame
	_stop()


func after_gap_ms() -> float:
	var longest: float = 0.0
	for gap: float in gaps_ms:
		longest = maxf(longest, gap)
	return longest


func null_frames() -> int:
	return frame_null.count(true)


#Index of the first started step on row, -1 when none started.
func first_on(row: StringName) -> int:
	return rows.find(row)


func check_rows(res: Dictionary, tag: String, need: Dictionary) -> void:
	var ids: Dictionary = {}
	for row: Dictionary in TsvReader.load_header_rows(LoadingScreen.TABLE_PATH):
		ids[StringName(str(row["id"]))] = true
	var missing: Array[String] = []
	for id: Variant in need:
		if not rows.has(StringName(str(id))):
			missing.append(str(id))
	var unknown: Array[String] = []
	for row: StringName in rows:
		if not ids.has(row):
			unknown.append(String(row))
	TestFixtures.check(res, "%s: the started rows hold every map row and every row the route needs" % tag,
		not need.is_empty() and missing.is_empty(),
		"missing %s of %d" % [missing, need.size()])
	TestFixtures.check(res, "%s: every started row is in the loading table" % tag, not rows.is_empty() and unknown.is_empty(),
		"unknown %s of %d steps" % [unknown, rows.size()])


#The percent text never falls, shows at least three values and reads at least 99 on the last frame before the end.
func check_bar(res: Dictionary, tag: String) -> void:
	var falls: Array[String] = []
	var seen: Dictionary = {}
	for i: int in percents.size():
		seen[percents[i]] = true
		if i > 0 and percents[i] < percents[i - 1]:
			falls.append("%d after %d" % [percents[i], percents[i - 1]])
	var last: int = -1 if percents.is_empty() else percents[-1]
	TestFixtures.check(res, "%s: the percent never falls from one frame to the next" % tag,
		not percents.is_empty() and falls.is_empty(), "; ".join(falls.slice(0, 3)))
	TestFixtures.check(res, "%s: the percent shows at least three values" % tag, seen.size() >= 3,
		"%d values over %d frames" % [seen.size(), percents.size()])
	TestFixtures.check(res, "%s: the percent reads at least 99 on the last frame before the end" % tag, ended and last >= 99,
		"%d%%" % last)


#The current scene is visible at the start of every step after the loader's show step, the settle step among them, and
#the settle step spans at least SETTLE_FRAMES process frames. The show step is found in the run's timings.
func check_shown(res: Dictionary, tag: String) -> void:
	var show_at: int = -1
	for i: int in _pace.timings.size():
		if str(_pace.timings[i]["work"]).ends_with(":_show"):
			show_at = i
	var settle_at: int = first_on(LoadingScreen.ROW_READY)
	var hidden: Array[String] = []
	var unseen: Array[String] = []
	for i: int in range(show_at + 1, rows.size()):
		if step_frames[i] < 0:
			unseen.append(_work(i))
		elif not step_visible[i]:
			hidden.append(_work(i))
	TestFixtures.check(res, "%s: the target is visible at every step after the show step" % tag, show_at >= 0
		and rows.size() == _pace.timings.size() and settle_at > show_at and hidden.is_empty() and unseen.is_empty(),
		"show %d settle %d of %d, hidden at %s, started before attach %s" % [show_at, settle_at, rows.size(), hidden,
		unseen])
	var settle_frames: int = -1
	if settle_at >= 0 and step_frames[settle_at] >= 0 and settle_end_frame >= 0:
		settle_frames = settle_end_frame - step_frames[settle_at]
	TestFixtures.check(res, "%s: the settle step spans at least %d process frames" % [tag, LoadingScreen.SETTLE_FRAMES],
		settle_frames >= LoadingScreen.SETTLE_FRAMES, "%d frames" % settle_frames)


func shown_at_settle() -> bool:
	var settle_at: int = first_on(LoadingScreen.ROW_READY)
	return settle_at >= 0 and step_visible[settle_at]


func _work(index: int) -> String:
	var work: String = str(_pace.timings[index]["work"]) if index < _pace.timings.size() else "running"
	return "%d %s" % [index, work]


func _backfill(row: StringName) -> void:
	rows.append(row)
	step_frames.append(-1)
	step_visible.append(false)


func _on_step(_index: int, _count: int, row: StringName) -> void:
	var scene: Node = _tree.current_scene
	rows.append(row)
	step_frames.append(Engine.get_process_frames())
	step_visible.append(_shown(scene))


#The settle step has ended when the pace holds a timing for every started step and the last one is the settle row.
func _on_progress(_fraction: float) -> void:
	if (settle_end_frame < 0 and not rows.is_empty() and rows[-1] == LoadingScreen.ROW_READY
			and _pace.timings.size() == rows.size()):
		settle_end_frame = Engine.get_process_frames()


func _on_finished() -> void:
	ended = true
	finished_frame = Engine.get_process_frames()


func _on_frame() -> void:
	var now: int = Time.get_ticks_usec()
	var scene: Node = _tree.current_scene
	frame_null.append(scene == null)
	if ended:
		gaps_ms.append(float(now - _stamp) / 1000.0)
		if gaps_ms.size() > AFTER_FRAMES:
			done = true
			_stop()
	elif is_instance_valid(_percent):
		percents.append(_percent.text.to_int())
	_stamp = now


func _stop() -> void:
	if _tree != null and _tree.process_frame.is_connected(_on_frame):
		_tree.process_frame.disconnect(_on_frame)


static func _shown(scene: Node) -> bool:
	return scene != null and &"visible" in scene and bool(scene.get(&"visible"))
