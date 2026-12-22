extends RefCounted
class_name MonsterBuilderShot

#Renders every Monster Builder page at the launch window size and at 1600x900. Needs a window (not headless). Run
#through the harness: godot --path . -- --monster-builder-shot=<spec> --builder-shot-out=<dir>
#The spec is new for a blank draft or sample for one filled from the first option of each list, with Level Min 0,
#Rooted, two Elemental series and an alternate form. Nothing is written to
#Monsters.tsv, and the user's own draft is put back when the run ends.

const NEW_SPEC: String = "new"
const SAMPLE_SPEC: String = "sample"
const DEFAULT_OUT: String = "user://monsterbuildershot"
const SAMPLE_NAME: String = "Sample Gnawer"
const SAMPLE_FORM: String = "Sample Gnawer Beast"
const SAMPLE_FORM_START: int = 50
const PAGE_DETAILS: int = 0
const PAGE_DEFENSES: int = 3
const PAGE_BONUSES: int = 5


static func run(host: Node, spec: String, out: String) -> bool:
	var stash: Dictionary = BuilderShot.stash_draft(MonsterDraft.FILE_PATH)
	var err: String = await _shoot(host, spec, out if out != "" else DEFAULT_OUT)
	var put_back: String = BuilderShot.put_back_draft(MonsterDraft.FILE_PATH, stash)
	if put_back != "":
		err = put_back
	if err != "":
		print("MONSTERBUILDERSHOT FAIL " + err)
		return false
	return true


static func sample_draft() -> MonsterDraft:
	var draft: MonsterDraft = MonsterDraft.new()
	draft.monster_name = SAMPLE_NAME
	var types: Array[String] = MonsterBuilderData.creature_types()
	draft.types = types.slice(0, mini(2, types.size()))
	draft.level_min = 0
	draft.level_max = 9
	draft.description = "Gnaws through doors and the hands that hold them."
	draft.weights = {"CGN": 0, "DEX": 2, "VGR": 2, "WIL": 1}
	draft.art = "gnawer_a"
	var habitats: Array[Dictionary] = MonsterBuilderData.habitat_options()
	for entry: Dictionary in habitats.slice(0, 2):
		draft.habitat.append(String(entry["key"]))
	draft.pack_min = 2
	draft.pack_max = 4
	draft.size = 7
	draft.states = [ConstStates.ROOTED]
	draft.form = MonsterBuilderData.form_cell("alt", SAMPLE_FORM, SAMPLE_FORM_START, false)
	for entry: Dictionary in MonsterBuilderData.series_options("Elemental").slice(0, 2):
		draft.elemental.append(String(entry["key"]))
	draft.movement = {"Walk": true, "Swim": false, "Fly": false, "Climb": true, "Burrow": true}
	var resist: Array[Dictionary] = MonsterBuilderData.resist_options()
	if resist.size() >= 3:
		draft.immunities = [String(resist[0]["key"])]
		draft.susceptibilities = [String(resist[1]["key"])]
		draft.protections = [String(resist[resist.size() - 1]["key"])]
	var stats: Array[String] = MonsterBuilderData.stat_keys()
	if not stats.is_empty():
		draft.bonuses = ["stat:%s:+2" % stats[0]]
	var actions: Array[Dictionary] = MonsterBuilderData.action_options()
	for i: int in range(mini(2, actions.size())):
		draft.actions.append(String(actions[i]["key"]))
	return draft


static func _shoot(host: Node, spec: String, out: String) -> String:
	var error: String = BuilderShot.frame_error(host, out)
	if error != "":
		return error
	if spec != NEW_SPEC and spec != SAMPLE_SPEC:
		return "spec is %s or %s" % [NEW_SPEC, SAMPLE_SPEC]
	var tree: SceneTree = host.get_tree()
	var scene: PackedScene = load(MonsterBuilder.SCENE_PATH) as PackedScene
	var shell: MonsterBuilder = scene.instantiate() as MonsterBuilder if scene != null else null
	if shell == null:
		return "cannot instance the monster builder scene"
	var frame: Dictionary = BuilderShot.open_frame(host, shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if spec == SAMPLE_SPEC:
		shell.draft.from_dict(sample_draft().to_dict())
		for page: BuilderPage in shell.pages:
			page.load_draft(shell.draft)
	var failure: String = ""
	var count: int = 0
	for size: Vector2i in [frame["launch"], BuilderShot.WIDE]:
		DisplayServer.window_set_size(size)
		for i: int in range(shell.pages.size()):
			shell.show_page(i, false)
			await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
			await RenderingServer.frame_post_draw
			failure = BuilderShot.save_viewport(host, "%s/monster_%s_p%d" % [out, spec, i + 1], "MONSTERBUILDERSHOT")
			if failure != "":
				break
			count += 1
		if failure != "":
			break
	if failure == "":
		failure = await _shoot_popups(host, shell, "%s/monster_%s" % [out, spec])
	await BuilderShot.close_frame(tree, frame)
	if failure != "":
		return failure
	print("MONSTERBUILDERSHOT DONE %d" % count)
	return ""


#One shot per check popup: the page index, the picker's tab and the file suffix.
static func _shoot_popups(host: Node, shell: MonsterBuilder, prefix: String) -> String:
	var tree: SceneTree = host.get_tree()
	var defenses: MonsterDefensesPage = shell.pages[PAGE_DEFENSES] as MonsterDefensesPage
	var bonuses: MonsterBonusesPage = shell.pages[PAGE_BONUSES] as MonsterBonusesPage
	var details: MonsterDetailsPage = shell.pages[PAGE_DETAILS] as MonsterDetailsPage
	var shots: Array[Array] = [[PAGE_DEFENSES, defenses.immunity_list, "States", "immunities_states"],
		[PAGE_BONUSES, bonuses.bonus_list, "Core", "bonuses_core"], [PAGE_DETAILS, details.trait_list, "Perk", "traits_perk"]]
	DisplayServer.window_set_size(BuilderShot.WIDE)
	for shot: Array in shots:
		var pick: MonsterCheckPick = shot[1] as MonsterCheckPick
		shell.show_page(int(shot[0]), false)
		await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
		pick.open()
		pick.select_tab(String(shot[2]))
		await BuilderShot.frames(tree, BuilderShot.SETTLE_FRAMES)
		await RenderingServer.frame_post_draw
		var failure: String = BuilderShot.save_viewport(host, "%s_%s" % [prefix, shot[3]], "MONSTERBUILDERSHOT")
		pick.close()
		if failure != "":
			return failure
	return ""
