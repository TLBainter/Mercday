class_name GuildTreeConfig extends Node

#Sets up an upgrade tree page as the guild hall build tree: levels, jobs and requirements from GuildBuild, wording
#from GuildBuildText. Banned travel parts leave the column and the rest close up; a requirement on a banned part
#passes through to its own. The def is rebuilt whenever the set of shown parts changes.

const TITLE_TEXT: String = "Guild Hall"
const NEXT_TEXT: String = "Next Level"
const DIALOG_HEAD: String = "Guild Hall"
const CANCEL_LABEL: String = "Cancel"
const EXIT_TEXT: String = "Exit"
const REQUIRES_PREFIX: String = "Requires"
const PITCH: float = 170.0
const LEFT: float = 140.0
const ROOT_Y: float = 120.0
const SPINE_Y: float = 250.0
const CAT_Y: float = 300.0
#Category boxes sit halfway between the top row and the first part row.
const CAT_ROW: float = 0.5
const BUS_Y: float = 400.0
const ROW_Y: float = 480.0
const ROW_STEP: float = 200.0
const WORLD: Vector2 = Vector2(1640.0, 1260.0)
const HOME_TOP: float = 24.0
const BRANCH_DROP: float = 20.0
const TRAVEL_COL: float = 2.0
const JOB_TICK: float = 0.25
const LINE: Color = GuiColors.ORANGE
const TRAVEL_ORDER: Array[StringName] = [&"stables", &"station", &"skydocks", &"teleport"]
#Part id -> grid column and row; travel parts take TRAVEL_COL and stack from row 1.
const PLACE: Dictionary = {
	&"main": Vector2(4.0, 0.0), &"renovate": Vector2(5.0, 0.0),
	&"tavern": Vector2(0.5, 1.0), &"stage": Vector2(0.0, 2.0), &"beds": Vector2(1.0, 2.0), &"bedq": Vector2(1.0, 3.0),
	&"library": Vector2(3.0, 1.0), &"gym": Vector2(4.0, 1.0), &"barracks": Vector2(5.0, 1.0),
	&"obstacle": Vector2(4.0, 2.0), &"sparring": Vector2(5.0, 2.0),
	&"statue": Vector2(6.0, 1.0), &"sauna": Vector2(7.0, 1.0), &"rec": Vector2(8.0, 1.0)}
#Category id -> grid column, the sections it counts, the parts it feeds and its icon.
const CATS: Dictionary = {
	&"hall": {"col": 0.5, "sections": [&"hall", &"bedroom"], "items": [&"tavern"], "icon": "g_tavern"},
	&"travel": {"col": 2.0, "sections": [&"travel"], "items": [], "icon": "g_stables"},
	&"training": {"col": 4.0, "sections": [&"training"], "items": [&"library", &"gym", &"barracks"], "icon": "g_gym"},
	&"leisure": {"col": 7.0, "sections": [&"leisure"], "items": [&"statue", &"sauna", &"rec"], "icon": "g_sauna"}}
const CAT_ORDER: Array[StringName] = [&"hall", &"travel", &"training", &"leisure"]
const TOP_ROW: Array[StringName] = [&"main", &"renovate"]
const CAT_BEND: float = CAT_Y - TreeMetrics.DEFAULT_CAT_BOX.y / 2.0 - SPINE_Y
const ITEM_BEND: float = ROW_Y - TreeMetrics.DEFAULT_BLOCK / 2.0 - BUS_Y
#Library to Teleport runs between the columns into Teleport's right side; Barracks to Obstacle branches under the
#barracks caption and enters Obstacle from the right.
const REQ_SHAPES: Dictionary = {
	"library>teleport": {"exit": &"left", "enter": &"right"},
	"barracks>obstacle": {"enter": &"right", "bend": BRANCH_DROP}}

@export var target_path: NodePath = ^".."
#The frame style the page takes.
@export var frame_style: StyleBox

var model: UpgradeTreeModel = null
var _target: Node = null
var _shown: Array[String] = []
var _hook: Callable = Callable()
var _done_hook: Callable = Callable()
var _tick: float = 0.0


func _ready() -> void:
	_target = get_node(target_path)
	model = _target.get(&"model") as UpgradeTreeModel
	if _target is UpgradeTreePage:
		(_target as UpgradeTreePage).frame_style = frame_style
	push()
	_hook = push
	_done_hook = push.unbind(2)
	GuildBuild.changed_hooks.append(_hook)
	GuildConstruction.completed_hooks.append(_done_hook)
	_target.connect(&"raise_requested", _on_raise)
	TreeSfx.bind(_target)


func _exit_tree() -> void:
	GuildBuild.changed_hooks.erase(_hook)
	GuildConstruction.completed_hooks.erase(_done_hook)


#Running jobs move their bars, so the state is pushed again a few times a second while any job runs.
func _process(delta: float) -> void:
	_tick += delta
	if _tick < JOB_TICK:
		return
	_tick = 0.0
	push()


#Part id -> block centre for the parts shown in the hall nation's tree.
static func positions() -> Dictionary:
	var def: UpgradeTreeDef = build_def()
	def.layout()
	var out: Dictionary = {}
	for n: TreeNodeDef in def.nodes:
		out[StringName(n.id)] = n.center
	return out


static func block_ids() -> Array[String]:
	var shown: Array[StringName] = GuildBuild.tree_parts()
	var out: Array[String] = []
	for id: StringName in shown:
		if PLACE.has(id):
			out.append(String(id))
	for id: StringName in TRAVEL_ORDER:
		if shown.has(id):
			out.append(String(id))
	return out


static func _cat(cat: String) -> Dictionary:
	return CATS.get(StringName(cat), {}) as Dictionary


static func build_def() -> UpgradeTreeDef:
	var def: UpgradeTreeDef = UpgradeTreeDef.new()
	def.world_size = WORLD
	def.lowers = false
	def.next_label = NEXT_TEXT
	def.dialog_head = DIALOG_HEAD
	def.close_tip = EXIT_TEXT
	def.cat_kind = SubscriptionTreeConfig.CAT_KIND
	def.owned_suffix = TreeLayout.OWNED_SUFFIX
	def.grid_origin = Vector2(LEFT, ROOT_Y)
	def.grid_pitch = Vector2(PITCH, ROW_STEP)
	def.row_ys = PackedFloat32Array([ROOT_Y, ROW_Y])
	var ids: Array[String] = block_ids()
	for id: String in ids:
		def.nodes.append(_node_def(id))
	for cat: StringName in CAT_ORDER:
		var c: Dictionary = _cat(String(cat))
		def.add_category(String(cat), str(GuildBuildText.SECTION_NAMES.get(cat, String(cat))), cat_desc(String(cat)),
			String(c["icon"]), Vector2(float(c["col"]), CAT_ROW))
	_add_edges(def, ids)
	def.home_center = Vector2(WORLD.x / 2.0, ROOT_Y - TreeMetrics.DEFAULT_BLOCK / 2.0)
	def.home_top = HOME_TOP
	return def


#Main to Renovate and to every category box, each box to the parts it feeds, then every requirement.
static func _add_edges(def: UpgradeTreeDef, ids: Array[String]) -> void:
	def.chain(TOP_ROW, {"exit": &"right", "enter": &"left", "color": &"lit"})
	def.fan(String(TOP_ROW[0]), CAT_ORDER, {"route": &"bus", "color": &"lit", "bend": CAT_BEND})
	for cat: StringName in CAT_ORDER:
		def.fan(String(cat), cat_items(String(cat), ids), {"route": &"bus", "bend": ITEM_BEND})
	for id: String in ids:
		for req: StringName in GuildBuild.effective_requirements(StringName(id)):
			if ids.has(String(req)) and not TOP_ROW.has(req):
				def.link(String(req), id, REQ_SHAPES.get(String(req) + ">" + id, {}))


static func _node_def(id: String) -> TreeNodeDef:
	var key: StringName = StringName(id)
	var n: TreeNodeDef = TreeNodeDef.new()
	n.id = id
	n.title = GuildBuildText.part_label(key)
	n.kind = GuildBuildText.category_name(key)
	var p: GuildPartData = GuildBuild.part(key)
	n.desc = p.description if p != null else ""
	n.icon_id = GuildBuildText.icon_id(key)
	n.side = TreeMetrics.DEFAULT_BLOCK
	if TRAVEL_ORDER.has(key):
		n.cell = Vector2(TRAVEL_COL, 1.0)
		n.stack = &"travel"
	else:
		n.cell = PLACE[key] as Vector2
	n.fill_levels(maxi(1, GuildBuild.max_level(key)), func(lv: int) -> String: return GuildBuildText.level_text(key, lv),
		func(lv: int) -> String: return row_name(id, lv))
	return n


#The parts the box counts, by name.
static func cat_desc(cat: String) -> String:
	var names: PackedStringArray = PackedStringArray()
	var sections: Array = _cat(cat).get("sections", [])
	for id: StringName in GuildBuild.tree_parts():
		var p: GuildPartData = GuildBuild.part(id)
		if p != null and sections.has(p.section):
			names.append(GuildBuildText.part_label(id))
	return ", ".join(names)


#Pushes every block and box and the page words; rebuilds the def first when the shown parts changed.
func push() -> void:
	if model == null:
		return
	var ids: Array[String] = block_ids()
	if ids != _shown:
		_shown = ids
		model.set_def(build_def())
	var busy: bool = false
	for id: String in ids:
		model.set_node(id, _node_state(id))
		busy = busy or GuildBuild.is_busy(StringName(id))
	for cat: StringName in CAT_ORDER:
		var s: TreeCategoryState = TreeCategoryState.new()
		var counts: Vector2i = cat_counts(String(cat))
		s.have = counts.x
		s.total = counts.y
		s.progress = cat_progress(String(cat))
		s.total_text = SubscriptionTreeConfig.TOTAL_PREFIX + str(cat_spent(String(cat)))
		s.total_cost = true
		model.set_cat(String(cat), s)
	model.open = true
	model.locked = false
	model.title = TITLE_TEXT
	model.note = SubscriptionTreeConfig.NOTE_OPEN
	model.note_color = SubscriptionTreeConfig.NOTE_OPEN_COLOR
	model.lit = LINE
	model.link_shown = false
	set_process(busy)
	model.commit()


func _node_state(id: String) -> TreeNodeState:
	var key: StringName = StringName(id)
	var check: Dictionary = GuildBuild.can_upgrade(key)
	var why: String = String(check["why"])
	var s: TreeNodeState = TreeNodeState.new()
	s.level = GuildBuild.level(key)
	s.max_level = maxi(1, GuildBuild.max_level(key))
	s.gated = s.level < 1 and why.begins_with(REQUIRES_PREFIX)
	s.icon_color = Color.WHITE if GuildBuild.is_built(key) else GuiColors.GREY_TINT
	s.cost = spent(id)
	s.progress = progress(id)
	s.tip_stat = tip_stat_text(id)
	s.tip_stat_cost = true
	s.tip_next_cost = "+" + str(int(check["cost"]))
	s.tip_next_glyph = true
	s.requirement_text = why if why.begins_with(REQUIRES_PREFIX) else ""
	s.tip_note = _tip_note(key, check)
	s.level_line = "Level %d / %d" % [s.level, s.max_level]
	s.plain_lines = plain_lines(id)
	s.in_use_text = "" if bool(check["ok"]) or bool(check["max"]) else why
	s.confirm = confirm_for(id)
	s.can_raise = bool(check["ok"])
	return s


static func _tip_note(key: StringName, check: Dictionary) -> String:
	if GuildBuild.is_busy(key):
		return GuildBuildText.job_line(key)
	if bool(check["ok"]) or bool(check["max"]):
		return ""
	return String(check["why"])


#The share of the running job done, or -1 while the part is idle.
static func progress(id: String) -> float:
	var job: Dictionary = GuildBuild.job(StringName(id))
	if job.is_empty():
		return -1.0
	var start: int = int(job.get("start_min", 0))
	var span: int = maxi(1, int(job.get("end_min", start)) - start)
	return clampf(float(CampaignClock.now() - start) / float(span), 0.0, 1.0)


#What the owned levels of a part cost, printed under its block.
static func spent(id: String) -> int:
	var key: StringName = StringName(id)
	var p: GuildPartData = GuildBuild.part(key)
	var total: int = 0
	if p != null:
		for lv: int in range(1, GuildBuild.level(key) + 1):
			total += p.cost_to(lv)
	return total


#The hover card line for the owned levels: the count and what they cost.
static func tip_stat_text(id: String) -> String:
	var key: StringName = StringName(id)
	return "%d/%d   %d" % [GuildBuild.level(key), maxi(1, GuildBuild.max_level(key)), spent(id)]


static func row_name(id: String, n: int) -> String:
	var key: StringName = StringName(id)
	if key == GuildBuild.KEY_BEDS:
		return "Bedroom %d" % n
	if key == GuildBuild.KEY_RENOVATE:
		return "Stage %d" % n
	return "Level %d" % n


#The cost and build time of the next level, the running job, or the fully upgraded line.
static func plain_lines(id: String) -> PackedStringArray:
	var key: StringName = StringName(id)
	if GuildBuild.is_busy(key):
		return PackedStringArray([GuildBuildText.job_line(key)])
	var check: Dictionary = GuildBuild.can_upgrade(key)
	if bool(check["max"]):
		return PackedStringArray([GuildBuildText.FULLY_UPGRADED])
	return PackedStringArray(["Cost: %s" % check["cost_text"], GuildBuildText.time_line(key, int(check["minutes"]))])


static func confirm_for(id: String) -> Dictionary:
	var key: StringName = StringName(id)
	var check: Dictionary = GuildBuild.can_upgrade(key)
	var rows: Array[Dictionary] = [
		{"label": "Cost", "value": str(check["cost_text"]), "glyph": false},
		{"label": "Build Time", "value": GuildBuildText.duration(int(check["minutes"])), "glyph": false}]
	var labels: Array[String] = [CANCEL_LABEL, GuildBuildText.confirm_verb(key)]
	return {"title": GuildBuildText.confirm_title(key), "body": GuildBuildText.confirm_body(key), "rows": rows,
		"labels": labels}


static func cat_counts(cat: String) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for section: StringName in _cat(cat).get("sections", []):
		out += GuildBuild.section_levels(section)
	return out


#What the owned levels of every part the box counts cost.
static func cat_spent(cat: String) -> int:
	var sections: Array = _cat(cat).get("sections", [])
	var total: int = 0
	for id: StringName in GuildBuild.tree_parts():
		var p: GuildPartData = GuildBuild.part(id)
		if p != null and sections.has(p.section):
			total += spent(String(id))
	return total


static func cat_progress(cat: String) -> float:
	var counts: Vector2i = cat_counts(cat)
	return 0.0 if counts.y <= 0 else float(counts.x) / float(counts.y)


#Parts a category feeds that stand in the tree; travel feeds its first present part.
static func cat_items(cat: String, ids: Array[String]) -> Array[StringName]:
	var out: Array[StringName] = []
	if StringName(cat) == GuildBuild.SECTION_TRAVEL:
		for id: StringName in TRAVEL_ORDER:
			if ids.has(String(id)):
				out.append(id)
				return out
		return out
	for id: StringName in _cat(cat).get("items", []):
		if ids.has(String(id)):
			out.append(id)
	return out


func _on_raise(id: String) -> void:
	var key: StringName = StringName(id)
	if bool(GuildBuild.can_upgrade(key)["ok"]) and GuildBuild.start_upgrade(key):
		return
	_target.call(&"refuse", String(GuildBuild.can_upgrade(key)["why"]), false)
