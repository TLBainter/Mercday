extends RefCounted
class_name BuilderShot

#Renders the Contract Builder shell as the window shows it: one PNG per page at the launch window size and at 1600x900.
#Needs a window (not headless). Run through the harness: godot --path . -- --builder-shot=<spec> --builder-shot-out=<dir>
#The spec is <page>[+mishap][:<draft>] or all. The page counts from 1; the draft is a user:// or res:// path in
#DRAFT_PATH format. +mishap is for page 4 only: it opens the mishap builder on the first mishap step before the shot.
#The user's own draft is put back when the run ends.

const WIDE: Vector2i = Vector2i(1600, 900)
const SETTLE_FRAMES: int = 2
const DEFAULT_OUT: String = "user://buildershot"
const TOP_LAYER: int = 4096
const MISHAP_FLAG: String = "+mishap"
const COMPLETION_PAGE: int = 4


static func run(host: Node, spec: String, out: String) -> bool:
	var err: String = await _shoot_all(host, spec, out if out != "" else DEFAULT_OUT)
	if err != "":
		print("BUILDERSHOT FAIL " + err)
		return false
	return true


static func _shoot_all(host: Node, spec: String, out: String) -> String:
	var error: String = frame_error(host, out)
	if error != "":
		return error
	var tree: SceneTree = host.get_tree()
	var draft_path: String = ""
	var page_spec: String = spec
	var cut: int = spec.find(":")
	if cut >= 0:
		page_spec = spec.substr(0, cut)
		draft_path = spec.substr(cut + 1)
	var with_mishap: bool = page_spec.ends_with(MISHAP_FLAG)
	if with_mishap:
		page_spec = page_spec.left(page_spec.length() - MISHAP_FLAG.length())
	if draft_path != "" and not FileAccess.file_exists(draft_path):
		return "no draft at " + draft_path
	var scene: PackedScene = load("res://Scenes/Tools/ContractBuilder.tscn") as PackedScene
	var shell: ContractBuilder = scene.instantiate() as ContractBuilder if scene != null else null
	if shell == null:
		return "cannot instance the Contract Builder scene"
	var seed_bytes: PackedByteArray = FileAccess.get_file_as_bytes(draft_path) if draft_path != "" else PackedByteArray()
	var stash: Dictionary = stash_draft(ContractBuilder.DRAFT_PATH)
	if draft_path != "":
		var seeded: FileAccess = FileAccess.open(ContractBuilder.DRAFT_PATH, FileAccess.WRITE)
		if seeded == null:
			shell.free()
			put_back_draft(ContractBuilder.DRAFT_PATH, stash)
			return "cannot write " + ContractBuilder.DRAFT_PATH
		seeded.store_buffer(seed_bytes)
		seeded.close()
	shell.hosted = true
	shell.rebuild_on_confirm = false
	var frame: Dictionary = open_frame(host, shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frames(tree, SETTLE_FRAMES)
	var count: int = 0
	var failure: String = _page_error(page_spec, shell.pages.size(), with_mishap)
	if failure == "":
		var wanted: Array[int] = _pages_of(page_spec, shell.pages.size())
		for size: Vector2i in [frame["launch"], WIDE]:
			DisplayServer.window_set_size(size)
			await frames(tree, SETTLE_FRAMES)
			for page: int in wanted:
				shell.show_page(page - 1, false)
				await frames(tree, 1)
				if with_mishap:
					var completion: CompletionPage = shell.pages[page - 1] as CompletionPage
					if completion == null or not completion.open_first_mishap_builder():
						failure = "no mishap step to open on page %d" % page
						break
					await frames(tree, SETTLE_FRAMES)
				await RenderingServer.frame_post_draw
				failure = save_viewport(host, "%s/page%d" % [out, page], "BUILDERSHOT")
				if failure != "":
					break
				count += 1
			if failure != "":
				break
	await close_frame(tree, frame)
	put_back_draft(ContractBuilder.DRAFT_PATH, stash)
	if failure != "":
		return failure
	print("BUILDERSHOT DONE %d" % count)
	return ""


#Empty when the host can render shots into out; else why it cannot.
static func frame_error(host: Node, out: String) -> String:
	if host == null or host.get_tree() == null:
		return "host is not in the scene tree"
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if DirAccess.make_dir_recursive_absolute(out) != OK and not DirAccess.dir_exists_absolute(out):
		return "cannot create out dir " + out
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	return ""


#Hides the other overlays and puts the control on a top canvas layer under the host.
#Returns the frame close_frame takes: the layer, the hidden nodes and the launch window size.
static func open_frame(host: Node, control: Control) -> Dictionary:
	var hidden: Array[Node] = hide_others(host.get_tree(), host)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = TOP_LAYER
	host.add_child(layer)
	layer.add_child(control)
	return {"layer": layer, "hidden": hidden, "launch": DisplayServer.window_get_size()}


#Restores the launch window size, frees the layer with its control and shows the hidden nodes again.
static func close_frame(tree: SceneTree, frame: Dictionary) -> void:
	DisplayServer.window_set_size(frame["launch"])
	(frame["layer"] as CanvasLayer).queue_free()
	for node: Node in frame["hidden"]:
		node.set("visible", true)
	await frames(tree, 1)


#The HUD and autoload overlays would draw over the shell, so the visible canvas children of the root and the host are hidden.
static func hide_others(tree: SceneTree, host: Node) -> Array[Node]:
	var hidden: Array[Node] = []
	for parent: Node in [tree.root, host]:
		for child: Node in parent.get_children():
			if (child is CanvasLayer or child is CanvasItem) and child != host and bool(child.get("visible")):
				child.set("visible", false)
				hidden.append(child)
	return hidden


static func frames(tree: SceneTree, count: int) -> void:
	for _i: int in count:
		await tree.process_frame


static func _pages_of(page_spec: String, count: int) -> Array[int]:
	var out: Array[int] = []
	if page_spec == "all":
		for p: int in range(1, count + 1):
			out.append(p)
	else:
		out.append(page_spec.to_int())
	return out


static func _page_error(page_spec: String, count: int, with_mishap: bool = false) -> String:
	if with_mishap and page_spec != str(COMPLETION_PAGE):
		return "+mishap needs page %d, got '%s'" % [COMPLETION_PAGE, page_spec]
	if page_spec == "all":
		return ""
	if not page_spec.is_valid_int() or page_spec.to_int() < 1 or page_spec.to_int() > count:
		return "page must be all or 1 to %d, got '%s'" % [count, page_spec]
	return ""


#Saves the viewport as <stem>_<width>x<height>.png and prints the prefix and the saved path; returns any error.
static func save_viewport(host: Node, stem: String, prefix: String) -> String:
	var image: Image = host.get_viewport().get_texture().get_image()
	var path: String = "%s_%dx%d.png" % [stem, image.get_width(), image.get_height()]
	var err: Error = image.save_png(path)
	if err != OK:
		return "cannot save %s (%s)" % [path, error_string(err)]
	print(prefix + " " + ProjectSettings.globalize_path(path))
	return ""


#Moves a builder draft aside so a shot run starts from its own draft; put_back_draft restores it.
static func stash_draft(path: String) -> Dictionary:
	var had: bool = FileAccess.file_exists(path)
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	if had:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return {"had": had, "kept": kept}


#Drops the run's draft and writes back the stashed one; returns an error when it cannot be written.
static func put_back_draft(path: String, stash: Dictionary) -> String:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not bool(stash["had"]):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot put back " + path
	file.store_buffer(stash["kept"])
	file.close()
	return ""
