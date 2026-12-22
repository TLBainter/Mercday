class_name SubscriptionTreeConfig extends Node

#Sets up an upgrade tree page (or a bare upgrade tree) as the Enterprise customization screen. The def (cells,
#edges and gates) comes from TreeLayout, UpgradeDefs and TreeIcons; the state is pushed again whenever the
#subscription changes, and the income meter whenever the roster or the bank moves. Raise and lower requests go to
#SubscriptionManager.

signal plans_requested

const ROOT_ID: String = "base"
const TITLE_TEXT: String = "Customize"
const NOTE_OPEN: String = "Click a block to upgrade"
const NOTE_LOCKED: String = "Available on Mercday Enterprise"
const NOTE_OPEN_COLOR: Color = GuiColors.SKY
const NOTE_LOCKED_COLOR: Color = GuiColors.AMBER
const DIALOG_HEAD: String = "Enterprise Customization"
const SUFFIX: String = "/month"
const CAT_KIND: String = "Category"
const GATE_KIND: String = "Requirement"
const MET_TEXT: String = "Requirement met"
const NEXT_LABEL: String = "Next Tier"
const EXIT_TEXT: String = "Exit"
const PLANS_TEXT: String = "Take Me There"
const INCOME_LABEL: String = "Monthly Income"
const TODAY_SUFFIX: String = " today"
const MONTH_SUFFIX: String = "/month starting "
const MAX_PREFIX: String = "Fully Upgraded   "
const TOTAL_PREFIX: String = "Total "
const SEATS_LINE: String = "Can't go below Tier %d: %d mercs are using those seats."
const BOARD_LINE: String = "Can't go below Tier %d: %d contracts are on your board."
const MASK_CAT: String = "lessLegal"
const MASK_ICON: String = "less_legal"
const TODAY_COLOR: Color = GuiColors.CREAM
const MONTH_COLOR: Color = GuiColors.RAMP_YELLOW
const MAX_COLOR: Color = GuiColors.GREEN
#How far either side of the Base centre its two bottom exits leave.
const SIDE_EXIT: float = 44.0
#How far above and below the Base centre its upper and lower left exits leave.
const LEFT_EXIT: float = 30.0
#The bottom right exit turns this far below the Base centre, then rises this far left of its box.
const BR_DROP: float = 140.0
const BR_BACK: float = 60.0
#Edge shapes: the Base line to each category box by its via, then a box to its upgrades by its side.
const ROOT_SHAPE: Dictionary = {"exit": &"left", "enter": &"right", "color": &"done", "dims": false}
const VIA_SHAPES: Dictionary = {
	"trunk": {"route": &"spine", "exit": &"right"},
	"leftHigh": {"exit_offset": -LEFT_EXIT},
	"leftLow": {"exit_offset": LEFT_EXIT},
	"top": {"exit": &"top", "enter": &"bottom"},
	"bl": {"route": &"bus", "exit": &"bottom", "exit_offset": -SIDE_EXIT, "bend": TreeLayout.BAR_LIFT},
	"br": {"exit": &"bottom", "enter": &"left", "exit_offset": SIDE_EXIT, "lane": BR_BACK,
		"bend": BR_DROP - TreeLayout.BASE_BLOCK / 2.0 - TreeLayout.LABEL_DROP}}
const SIDE_SHAPES: Dictionary = {
	"fork": {"route": &"bus", "bend": TreeLayout.BAR_LIFT},
	"up": {"exit": &"top", "enter": &"bottom"},
	"upFork": {"route": &"bus", "exit": &"top", "enter": &"bottom"}}

#The page or tree this node configures.
@export var target_path: NodePath = ^".."
#The locked page overlay; its take_me_there opens the plans.
@export var lock_path: NodePath
#The frame style a page target takes.
@export var frame_style: StyleBox

var model: UpgradeTreeModel = null
var _target: Node = null


func _ready() -> void:
	_target = get_node(target_path)
	model = _target.get(&"model") as UpgradeTreeModel
	if _target is UpgradeTreePage:
		(_target as UpgradeTreePage).frame_style = frame_style
	model.set_def(build_def())
	push()
	SubscriptionManager.changed.connect(push)
	GameState.roster_changed.connect(_push_meter)
	GameState.money_changed.connect(_push_meter.unbind(1))
	_target.connect(&"raise_requested", _on_raise)
	_target.connect(&"lower_requested", _on_lower)
	_target.connect(&"link_pressed", plans_requested.emit)
	TreeSfx.bind(_target)
	var lock: Node = null if lock_path.is_empty() else get_node_or_null(lock_path)
	if lock != null:
		lock.connect(&"take_me_there", _on_take_me_there)


func is_open() -> bool:
	return SubscriptionManager.plan() == SubscriptionManager.Plan.ENTERPRISE


static func build_def() -> UpgradeTreeDef:
	var def: UpgradeTreeDef = UpgradeTreeDef.new()
	def.world_size = TreeLayout.WORLD
	def.lift = TreeLayout.OY
	def.root_id = ROOT_ID
	def.lowers = true
	def.cost_suffix = SUFFIX
	def.cat_kind = CAT_KIND
	def.gate_kind = GATE_KIND
	def.owned_suffix = TreeLayout.OWNED_SUFFIX
	def.next_label = NEXT_LABEL
	def.dialog_head = DIALOG_HEAD
	def.close_tip = EXIT_TEXT
	def.link_label = PLANS_TEXT
	def.meter_label = INCOME_LABEL
	def.grid_origin = Vector2(TreeLayout.BASE_X, TreeLayout.ROW0)
	def.grid_pitch = Vector2(TreeLayout.GX, TreeLayout.GY)
	var home: PackedStringArray = PackedStringArray([ROOT_ID])
	home.append_array(PackedStringArray(TreeLayout.cat_ids()))
	def.home_ids = home
	def.metrics = TreeLayout.metrics()
	for id: String in TreeLayout.block_ids():
		def.nodes.append(_node_def(id))
	for c: Dictionary in TreeLayout.CATS:
		var cat: String = String(c["id"])
		def.add_category(cat, String(c.get("name", cat)), String(c.get("desc", "")), TreeIcons.id_of(cat), c["at"])
	for c: Dictionary in TreeLayout.CATS:
		def.link(ROOT_ID, String(c["id"]), ROOT_SHAPE.merged(VIA_SHAPES.get(String(c["via"]), {}), true))
	for c: Dictionary in TreeLayout.CATS:
		var side: String = String(c["side"])
		if side == "right" or side == "left":
			def.lane(String(c["id"]), c["kids"], StringName(side))
		else:
			def.fan(String(c["id"]), c["kids"], SIDE_SHAPES.get(side, {}))
	for id: String in TreeLayout.upgrade_ids():
		var req: Dictionary = UpgradeDefs.req_of(id)
		if not (req.get("ids", []) as Array).is_empty():
			var gate: TreeGateDef = def.add_gate(id, UpgradeDefs.requirement_need(id), req["ids"])
			gate.top_exit = PackedStringArray(req.get("top_exit", []) as Array)
			gate.side_exit = PackedStringArray(req.get("side_exit", []) as Array)
			gate.exit_dy = req.get("exit_dy", {}) as Dictionary
	return def


static func _node_def(id: String) -> TreeNodeDef:
	var n: TreeNodeDef = TreeNodeDef.new()
	n.id = id
	n.icon_id = TreeIcons.id_of(id)
	n.cell = TreeLayout.PLACE[id] as Vector2
	n.side = TreeLayout.block_size(id)
	if id == ROOT_ID:
		n.title = TreeLayout.BASE_NAME
		n.kind = TreeLayout.BASE_KIND
		n.desc = TreeLayout.BASE_DESC
		return n
	n.title = UpgradeDefs.name_of(id)
	n.kind = TreeLayout.cat_label(UpgradeDefs.category_of(id))
	n.desc = String(UpgradeDefs.of(id).get("desc", ""))
	n.fill_levels(UpgradeDefs.tier_count(id), func(t: int) -> String: return UpgradeDefs.tier_text(id, t),
		func(t: int) -> String: return "Tier " + SubscriptionManager.roman(t))
	return n


#A model of the tree at the given tiers: levels, category boxes, gates and line colours, no words.
static func state_model(tiers: Dictionary, open: bool) -> UpgradeTreeModel:
	var model: UpgradeTreeModel = UpgradeTreeModel.new()
	model.set_def(build_def())
	for id: String in model.def.node_ids():
		var s: TreeNodeState = TreeNodeState.new()
		if id != ROOT_ID:
			s.level = int(tiers.get(id, 0))
			s.max_level = UpgradeDefs.tier_count(id)
		model.set_node(id, s)
	fill_shared(model, tiers, open)
	return model


#The category boxes, the gates and the line colours of one state.
static func fill_shared(model: UpgradeTreeModel, tiers: Dictionary, open: bool) -> void:
	for g: TreeGateDef in model.def.gates:
		model.set_gate_have(g.id, mini(UpgradeDefs.requirement_have(g.id, tiers), g.need))
	for cat: String in model.def.cat_ids():
		var s: TreeCategoryState = TreeCategoryState.new()
		var counts: Vector2i = TreeProgress.category_counts(cat, tiers)
		s.have = counts.x
		s.total = counts.y
		s.progress = TreeProgress.category_progress(cat, tiers)
		s.total_text = TOTAL_PREFIX + str(TreeProgress.category_fee(cat, tiers))
		s.total_cost = true
		model.set_cat(cat, s)
	model.open = open
	model.lit = TreeLayout.base_line_color(open)


#Pushes every block, box and gate, then the page words and the meter.
func push() -> void:
	if model == null:
		return
	var tiers: Dictionary = SubscriptionManager.tiers()
	var open: bool = is_open()
	for id: String in model.def.node_ids():
		model.set_node(id, _node_state(id, tiers))
	fill_shared(model, tiers, open)
	model.locked = not open
	model.title = TITLE_TEXT
	model.note = NOTE_OPEN if open else NOTE_LOCKED
	model.note_color = NOTE_OPEN_COLOR if open else NOTE_LOCKED_COLOR
	model.link_shown = not open
	_fill_meter()
	model.commit()


func _node_state(id: String, tiers: Dictionary) -> TreeNodeState:
	var s: TreeNodeState = TreeNodeState.new()
	s.icon_color = TreeLayout.block_color(id, tiers)
	if id == ROOT_ID:
		s.cost = SubscriptionManager.service_fee(SubscriptionManager.Plan.ENTERPRISE)
		return s
	var tier: int = SubscriptionManager.tier_of(id)
	var top: int = SubscriptionManager.max_tier(id)
	var maxed: bool = tier >= top
	s.level = tier
	s.max_level = top
	s.gated = not UpgradeDefs.requirement_met(id, tiers)
	s.cost = UpgradeDefs.monthly_of(id, clampi(tier, 0, maxi(1, top)))
	s.corner_icon = corner_icon(id)
	s.tip_stat = str(tier) + "/" + str(top) + "   " + str(SubscriptionManager.upgrade_fee(id))
	s.tip_stat_cost = true
	s.tip_next_cost = "+" + str(SubscriptionManager.tier_price(id, tier + 1))
	s.tip_next_glyph = true
	s.requirement_text = requirement_text(id, tiers)
	s.level_line = "Tier " + str(tier) + " / " + str(top)
	s.in_use_text = in_use_text(id)
	s.can_raise = SubscriptionManager.can_raise(id)
	if not maxed:
		s.cost_lines.append({"key": "Today", "text": str(TreeProgress.charge_today(id)), "suffix": TODAY_SUFFIX,
			"size": 13, "color": TODAY_COLOR})
		s.cost_lines.append({"key": "Monthly", "text": "+" + str(TreeProgress.next_fee(id)),
			"suffix": MONTH_SUFFIX + TreeProgress.bill_date_text(), "size": 11, "color": MONTH_COLOR})
	else:
		s.cost_lines.append({"key": "MaxNote", "text": str(SubscriptionManager.upgrade_fee(id)),
			"prefix": MAX_PREFIX, "suffix": SUFFIX, "size": 14, "color": MAX_COLOR})
	return s


#Upgrades that also sit in Less Legal carry the bandit mask.
static func corner_icon(id: String) -> String:
	if not UpgradeDefs.in_category(id, MASK_CAT) or UpgradeDefs.category_of(id) == MASK_CAT:
		return ""
	return MASK_ICON


#"N prior upgrade(s) still required" until the gate opens.
static func requirement_text(id: String, tiers: Dictionary) -> String:
	var short: int = maxi(0, UpgradeDefs.requirement_need(id) - UpgradeDefs.requirement_have(id, tiers))
	if short == 0:
		return MET_TEXT
	return "%d prior upgrade%s still required" % [short, "" if short == 1 else "s"]


#Seats keep the mercs on the roster and contracts the board; the line shows whenever a floor exists.
static func in_use_text(id: String) -> String:
	var floor_tier: int = SubscriptionManager.min_tier(id)
	if floor_tier <= 0:
		return ""
	if id == "seats":
		return SEATS_LINE % [floor_tier, SubscriptionManager.employed()]
	if id == "contracts":
		return BOARD_LINE % [floor_tier, SubscriptionManager.board_count()]
	return ""


func _fill_meter() -> void:
	model.meter_text = str(TreeProgress.income_value())
	model.meter_color = TreeProgress.income_color()


func _push_meter() -> void:
	if model == null:
		return
	var text: String = model.meter_text
	var color: Color = model.meter_color
	_fill_meter()
	if text != model.meter_text or color != model.meter_color:
		model.commit()


func _on_raise(id: String) -> void:
	if SubscriptionManager.can_raise(id) and SubscriptionManager.buy_tier(id):
		return
	var reason: String = SubscriptionManager.raise_reason(id)
	_target.call(&"refuse", reason, reason == SubscriptionManager.INCOME_REASON)


func _on_lower(id: String) -> void:
	if SubscriptionManager.can_lower(id) and SubscriptionManager.lower_tier(id):
		return
	_target.call(&"refuse", SubscriptionManager.lower_reason(id), false)


func _on_take_me_there(_target_row: Dictionary) -> void:
	plans_requested.emit()
