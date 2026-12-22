class_name EventBuilderTests

#The event builder addon headless: the builder scene in a host control over user:// copies of the demo script,
#targets.tres and Onboarding.tsv; the shipped files must keep their bytes.
#Run: godot --headless --path . -- --event-builder-tests

const SCRATCH_DIR: String = "user://event_builder_tests"
const EVENTS_DIR: String = "res://Resources/Mercdave/Events"
const COPIED: Array[String] = ["event_demo.tres", "targets.tres"]
const HOST_SIZE: Vector2 = Vector2(1280.0, 720.0)


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var shipped: Array[String] = [EventBook.TSV_PATH]
	for file: String in COPIED:
		shipped.append(EVENTS_DIR.path_join(file))
	var sums: Dictionary = {}
	for path: String in shipped:
		sums[path] = FileAccess.get_md5(path)
	var reason: String = _scratch()
	if reason == "":
		await _hosted(res)
	else:
		TestFixtures.check(res, "scratch_setup", false, reason)
	for path: String in shipped:
		TestFixtures.check(res, "shipped_kept_%s" % path.get_file(), FileAccess.get_md5(path) == sums[path], path)
	return TestFixtures.summarize(res, "EVENT BUILDER")


static func _hosted(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var host: Control = Control.new()
	host.name = "EventBuilderHost"
	host.size = HOST_SIZE
	tree.root.add_child(host)
	await EventBuilderCases.run(res, host, SCRATCH_DIR)
	host.queue_free()
	await tree.process_frame


#Empties the scratch folder and copies the files the builder edits into it; "" when done, else the reason.
static func _scratch() -> String:
	DirAccess.make_dir_recursive_absolute(SCRATCH_DIR)
	var dir: DirAccess = DirAccess.open(SCRATCH_DIR)
	if dir == null:
		return "cannot open %s" % SCRATCH_DIR
	for file: String in dir.get_files():
		dir.remove(file)
	var pairs: Dictionary = {EventBook.TSV_PATH: SCRATCH_DIR.path_join(EventBook.TSV_PATH.get_file())}
	for file: String in COPIED:
		pairs[EVENTS_DIR.path_join(file)] = SCRATCH_DIR.path_join(file)
	for from: String in pairs:
		var out: FileAccess = FileAccess.open(String(pairs[from]), FileAccess.WRITE)
		if out == null:
			return "cannot write %s" % pairs[from]
		out.store_buffer(FileAccess.get_file_as_bytes(from))
		out.close()
	return ""
