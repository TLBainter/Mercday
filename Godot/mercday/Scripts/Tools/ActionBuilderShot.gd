extends RefCounted
class_name ActionBuilderShot

#Renders the action builder as the window shows it: the form scrolled to its top and its bottom, at the launch window
#size and at 1600x900. Needs a window (not headless). Run through the harness:
#godot --path . -- --action-builder-shot=<spec> --builder-shot-out=<dir>
#The spec is an Actions.tsv action name, new, sample (a monster grip row that fills every builder), a CREATURE_SPECS
#key (one creature sheet row) or filter (the creature sheet with Creature actions set). +entries adds one blank entry
#of every kind. A CREATURE_SPECS key and filter read the creature action sheet named after @, for example
#--action-builder-shot=area+entries@res://<dir>/CreatureActions.tsv

const ENTRIES_FLAG: String = "+entries"
const SHEET_MARK: String = "@"
const NEW_SPEC: String = "new"
const SAMPLE_SPEC: String = "sample"
const FILTER_SPEC: String = "filter"
const SAMPLE_ROW: Dictionary = {"Action": "Crushing Grip", "Sets": "monster", "Kind": "effect", "Cost": "ap:1|mp:2",
	"Target": "enemy:1|reach:1|held:yes", "Require": "holds_grapple:yes", "Threshold": "0.5",
	"Decide": "TargetLacksState:states=Grappled", "Roll": "check:vigor:melee_accuracy", "Damage": "dmg:1d6+VGR:Strike",
	"Inflict": "inflict:Grappled:on:fail"}
#Spec to the creature sheet row it shows.
const CREATURE_SPECS: Dictionary = {"area": "Slash", "trade": "Bite", "push": "Brute Force", "zone": "Noxious Cloud",
	"multi": "Multistrike", "flags": "Dive Bomb", "breath": "Breath Weapon (Elemental)"}
const DEFAULT_OUT: String = "user://actionbuildershot"


static func run(host: Node, spec: String, out: String) -> bool:
	var err: String = await _shoot(host, spec, out if out != "" else DEFAULT_OUT)
	ActionBuilderData.reset_paths()
	if err != "":
		print("ACTIONBUILDERSHOT FAIL " + err)
		return false
	return true


#The row of sheet named action_name; {} when the sheet has none.
static func creature_row(sheet: String, action_name: String) -> Dictionary:
	for row: Dictionary in TsvReader.load_header_rows(sheet):
		if String(row.get("Action", "")).strip_edges() == action_name:
			return row
	return {}


#"" once the builder holds what spec names, else the reason it cannot.
static func _fill(builder: ActionBuilder, action_name: String, sheet: String) -> String:
	if (action_name == FILTER_SPEC or CREATURE_SPECS.has(action_name)) and not FileAccess.file_exists(sheet):
		return "spec %s needs a creature action sheet: %s<sheet> (got '%s')" % [action_name, SHEET_MARK, sheet]
	if action_name == FILTER_SPEC:
		ActionBuilderData.actions_path = sheet
	builder.load_sheets()
	if action_name == FILTER_SPEC:
		var creature_only: ToolFilterCheckRow = builder.field("creature_only") as ToolFilterCheckRow
		creature_only.on = true
		creature_only.button_pressed = true
	elif action_name == SAMPLE_SPEC:
		builder.load_row(SAMPLE_ROW)
	elif CREATURE_SPECS.has(action_name):
		var row: Dictionary = creature_row(sheet, String(CREATURE_SPECS[action_name]))
		if row.is_empty():
			return "no row %s in %s" % [CREATURE_SPECS[action_name], sheet.get_file()]
		builder.load_row(row)
	elif action_name != NEW_SPEC and not builder.load_action(action_name):
		return "no action %s in Actions.tsv" % action_name
	return ""


static func _shoot(host: Node, spec: String, out: String) -> String:
	var error: String = BuilderShot.frame_error(host, out)
	if error != "":
		return error
	var tree: SceneTree = host.get_tree()
	var at: int = spec.find(SHEET_MARK)
	var sheet: String = spec.substr(at + SHEET_MARK.length()) if at >= 0 else ""
	var head: String = spec.substr(0, at) if at >= 0 else spec
	var with_entries: bool = head.ends_with(ENTRIES_FLAG)
	var action_name: String = head.trim_suffix(ENTRIES_FLAG)
	var scene: PackedScene = load(ActionBuilder.SCENE_PATH) as PackedScene
	var builder: ActionBuilder = scene.instantiate() as ActionBuilder if scene != null else null
	if builder == null:
		return "cannot instance the action builder scene"
	error = _fill(builder, action_name, sheet)
	if error != "":
		builder.free()
		return error
	if with_entries:
		for kind: String in ActionBuilderEntry.KINDS:
			builder.add_entry(kind)
	var stem: String = action_name.to_lower().validate_filename().replace(" ", "_")
	var frame: Dictionary = BuilderShot.open_frame(host, builder)
	builder.present()
	await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
	var failure: String = ""
	var count: int = 0
	for size: Vector2i in [frame["launch"], BuilderShot.WIDE]:
		DisplayServer.window_set_size(size)
		await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
		for end: String in ["top", "bottom"]:
			var bar: VScrollBar = builder.items.get_v_scroll_bar()
			builder.items.scroll_vertical = 0 if end == "top" else int(bar.max_value)
			await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
			await RenderingServer.frame_post_draw
			failure = BuilderShot.save_viewport(host, "%s/action_%s_%s" % [out, stem, end], "ACTIONBUILDERSHOT")
			if failure != "":
				break
			count += 1
		if failure != "":
			break
	await BuilderShot.close_frame(tree, frame)
	if failure != "":
		return failure
	print("ACTIONBUILDERSHOT DONE %d" % count)
	return ""
