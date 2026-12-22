class_name TreeNodeTile extends Control

#One block of an upgrade tree: the icon in its level colour, the level chunks in an inset tube, and the name and
#cost under the square. A block that takes no click dims to 0.45; a fully owned one glows on the tree pulse and
#its chunks shine left to right. The root block carries its icon in grey and never takes a click.

signal pressed_block(id: String)
#cue is disabled_press or disabled_hover.
signal sound(cue: StringName, control: Control, value: float)

const BG: Color = GuiColors.BLUE
const BG_MAX: Color = GuiColors.BLUE_LO
const HI: Color = GuiColors.BLUE_HI
const HI_MAX: Color = GuiColors.BLUE
const LO: Color = GuiColors.EDGE_LO
const BASE_BG: Color = GuiColors.INK
const BASE_HI: Color = GuiColors.BOX_BG
const BASE_LO: Color = Color.BLACK
const RING: Color = GuiColors.ORANGE
const RING_MAX: Color = GuiColors.RAMP_YELLOW
const RING_OFF: Color = GuiColors.BLUE_LO
const RING_BASE_OFF: Color = GuiColors.BLUE_HI
const NAME_COLOR: Color = GuiColors.CREAM
const COST_COLOR: Color = GuiColors.CREAM
const COST_OFF: Color = GuiColors.MUTED
const TUBE_BG: Color = GuiColors.TUBE_BG
const TUBE_HI: Color = GuiColors.BLUE_HI
const TUBE_LO: Color = GuiColors.BLUE_LO
const CHUNK_BG: Color = GuiColors.ROW_HOVER
const CHUNK_HI: Color = GuiColors.BLUE_LO
const CHUNK_LO: Color = GuiColors.ROW_FILL
const LL_COLOR: Color = GuiColors.RED
const DIM_ALPHA: float = 0.45
const BEVEL: float = 3.0
const RING_WIDTH: float = 2.0
const ICON_SCALE: int = 3
const ICON_TOP: float = 12.0
const MASK_SCALE: int = 1
const PIP_H: float = 8.0
const PIP_W: float = 7.0
const PIP_W_TIGHT: float = 6.0
const PIP_GAP: float = 2.0
const PIP_PAD_X: float = 3.0
const PIP_PAD_Y: float = 2.0
const PIP_LIFT: float = 8.0
const TUBE_TIGHT_MAX: int = 8
const BADGE_FONT: FontVariation = GuiStyle.SILK_BOLD
const BADGE_SIZE: int = 10
const JOB_COLOR: Color = GuiColors.AMBER
const JOB_H: float = 4.0
const JOB_PAD: float = 2.0
#Caption: a name wraps inside LABEL_WIDTH onto at most NAME_MAX_LINES lines NAME_PITCH apart, and COST_SPACE keeps the cost
#tile clear of the last line. The block is centred by its ink: capitals rise CAP_RISE_EM of the em above the baseline
#and the cost tile hangs COST_TILE_DROP below its baseline (NoteIcon.draw_run).
const LABEL_WIDTH: float = 144.0
const NAME_MAX_LINES: int = 2
const NAME_PITCH: float = 10.0
const COST_SPACE: float = 6.0
const CAP_RISE_EM: float = 0.625
const COST_TILE_DROP: float = 1.0
const NAME_FONT: FontVariation = GuiStyle.SILK_BOLD
const COST_FONT: FontVariation = GuiStyle.SILK
const NAME_SIZE: int = 10
const COST_SIZE: int = 12

@export var upgrade_id: String = ""

var model: UpgradeTreeModel = null
var _tier: int = 0
var _max: int = 1
var _cost: int = 0
var _caption: String = ""
var _badge: String = ""
var _icon_tint: Color = GuiColors.MUTED
var _corner: String = ""
var _usable: bool = true
var _enterprise: bool = true
var _gated: bool = false
var _glow: float = 0.0
var _sweep: PackedFloat32Array = PackedFloat32Array()
var _hovered: bool = false
var _down: bool = false
var _progress: float = -1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_PASS
	_apply_cursor()
	_apply_size()
	set_process(_progress >= 0.0)
	if model.pulse != null:
		model.pulse.pulse.connect(_on_pulse)
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))


func setup(tree_model: UpgradeTreeModel, id: String) -> void:
	model = tree_model
	upgrade_id = id
	_max = 1 if is_base() else maxi(1, model.node(id).max_level)
	_apply_size()
	queue_redraw()


func is_base() -> bool:
	return model != null and model.def.is_root(upgrade_id)


#Reads the pushed state: the owned level, the cost under the block, and whether the block can be clicked.
func refresh() -> void:
	var s: TreeNodeState = model.node(upgrade_id)
	_enterprise = model.open
	_icon_tint = s.icon_color
	_corner = s.corner_icon
	_cost = s.cost
	_caption = s.caption
	_badge = s.badge_text
	_progress = s.progress
	set_process(_progress >= 0.0)
	if is_base():
		_tier = 0
		_max = 1
		_gated = false
		_usable = false
		_apply_cursor()
		queue_redraw()
		return
	_max = maxi(1, s.max_level)
	_tier = clampi(s.level, 0, _max)
	_gated = s.gated
	_usable = _enterprise and not _gated
	_apply_cursor()
	queue_redraw()


func tier() -> int:
	return _tier


func max_tier() -> int:
	return _max


func is_maxed() -> bool:
	return not is_base() and _tier >= _max


func is_usable() -> bool:
	return _usable


func is_gated() -> bool:
	return _gated


func node_def() -> TreeNodeDef:
	var n: TreeNodeDef = null if model == null else model.def.node(upgrade_id)
	return TreeNodeDef.new() if n == null else n


func name_text() -> String:
	return node_def().title


#The lines the name prints on, wrapped to LABEL_WIDTH.
func name_lines() -> PackedStringArray:
	return wrap_name(name_text())


func desc_text() -> String:
	return node_def().desc


func kind_text() -> String:
	return node_def().kind


func cost_value() -> int:
	return _cost


func cost_text() -> String:
	return str(_cost)


#The plain caption printed in place of the cost run; "" for the cost run.
func caption_text() -> String:
	return _caption


func badge_text() -> String:
	return _badge


#The share of the running job done, 0 to 1; below 0 while idle.
func job_progress() -> float:
	return _progress


func _process(_delta: float) -> void:
	_progress = model.node(upgrade_id).progress
	if _progress < 0.0:
		set_process(false)
	queue_redraw()


func cost_color() -> Color:
	if is_base():
		return COST_COLOR
	return COST_COLOR if _tier > 0 else COST_OFF


#The face lifts under the pointer and sinks while pressed; a block that takes no click stays flat.
func bg_color() -> Color:
	var base: Color = BASE_BG if is_base() else (BG_MAX if is_maxed() else BG)
	if is_down():
		return base.darkened(BevelButton.PRESS_DROP)
	if _hovered and _usable:
		return base.lightened(BevelButton.HOVER_LIFT)
	return base


#Pressed means a left press is held on a block that takes a click.
func is_down() -> bool:
	return _down and _usable


func hi_color() -> Color:
	return _edge(not is_down())


func lo_color() -> Color:
	return _edge(is_down())


func ring_color() -> Color:
	if is_base():
		return RING if _enterprise else RING_BASE_OFF
	if not _enterprise:
		return RING_OFF
	return RING_MAX if is_maxed() else RING


func icon_color() -> Color:
	return _icon_tint


func alpha_value() -> float:
	if is_base():
		return 1.0
	return 1.0 if _usable else DIM_ALPHA


func pip_color(i: int) -> Color:
	return chunk_color(i, _tier, _max)


#The fill of tier chunk i of top with tier_value owned: its own rank colour when owned, else the empty tube colour.
static func chunk_color(i: int, tier_value: int, top: int) -> Color:
	if i < tier_value:
		return GuiColors.tier_color(i, top)
	return CHUNK_BG


func glow_factor() -> float:
	if not is_maxed():
		return 1.0
	return 1.0 if model.pulse == null else model.pulse.glow_of(_glow)


#Chunk i shines a step behind chunk i minus one once every tier is owned.
func pip_glow(i: int) -> float:
	if not is_maxed():
		return 1.0
	return 1.0 if model.pulse == null else model.pulse.sweep_of(_sweep, i)


#The click a headless run makes; a drag on the canvas suppresses the real one. A dimmed block sends disabled_press.
func press() -> void:
	if not _usable:
		if not is_base() and not _ask_tree(&"is_dragging"):
			sound.emit(&"disabled_press", self, 0.0)
		return
	pressed_block.emit(upgrade_id)


#Asks the tree two parents up, is_dragging for a pan or hover_blocked for a popover or drag; read by method name.
func _ask_tree(method: StringName) -> bool:
	var tree: Node = null if get_parent() == null else get_parent().get_parent()
	return tree != null and tree.has_method(method) and bool(tree.call(method))


func _apply_cursor() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _usable else Control.CURSOR_ARROW


func _apply_size() -> void:
	var side: float = TreeMetrics.DEFAULT_BLOCK if model == null else node_def().side
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)


func _on_hover(on: bool) -> void:
	_hovered = on
	if not on:
		_down = false
	elif not _usable and not is_base() and not _ask_tree(&"is_dragging") and not _ask_tree(&"hover_blocked"):
		sound.emit(&"disabled_hover", self, 0.0)
	queue_redraw()


#The light bevel colour of this block when lit is true, else its dark one.
func _edge(lit: bool) -> Color:
	if is_base():
		return BASE_HI if lit else BASE_LO
	if lit:
		return HI_MAX if is_maxed() else HI
	return LO


func _on_pulse(g: float, sweep: PackedFloat32Array) -> void:
	if not is_maxed():
		return
	_glow = g
	_sweep = sweep
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_down = click.pressed
	queue_redraw()
	if not click.pressed:
		press()


func _draw() -> void:
	var side: float = node_def().side
	var box: Rect2 = Rect2(Vector2.ZERO, Vector2(side, side))
	var a: float = alpha_value()
	var ring: Color = GuiColors.fade(ring_color(), a)
	_paint_bands(box, ring, ring, RING_WIDTH)
	_paint_bands(box.grow(-RING_WIDTH), GuiColors.fade(hi_color(), a),
		GuiColors.fade(lo_color(), a), BEVEL)
	draw_rect(box.grow(-(RING_WIDTH + BEVEL)), GuiColors.fade(bg_color(), a))
	_draw_icon(side, a)
	if not is_base():
		if badge_text() != "":
			_draw_badge(side, a)
		else:
			_draw_pips(side, a)
		_draw_job(side)
		_draw_mask(side, a)
	_draw_labels(side, a)


#Four bands of px along the edges of rect that never overlap, so a dimmed block shows no doubled
#corner: the top and bottom run the full width and the left and right fit between them.
func _paint_bands(rect: Rect2, edge_hi: Color, edge_lo: Color, px: float) -> void:
	BevelButton.paint_edges(self, rect, edge_hi, edge_lo, px,
		BevelButton.BEVEL_TOP | BevelButton.BEVEL_BOTTOM)
	BevelButton.paint_edges(self, rect.grow_individual(0.0, -px, 0.0, -px), edge_hi, edge_lo, px,
		BevelButton.BEVEL_LEFT | BevelButton.BEVEL_RIGHT)


func _draw_icon(side: float, a: float) -> void:
	var span: float = 16.0 * float(ICON_SCALE)
	var tint: Color = GuiColors.brighter(icon_color(), glow_factor())
	var at: Vector2 = Vector2((side - span) / 2.0,
		(side - span) / 2.0 if is_base() else ICON_TOP)
	if is_base():
		Icons.draw_texture(self, Icons.baked(node_def().icon_id, ICON_SCALE, Icons.MODE_GRAY), at, 1,
			Color(tint.r, tint.g, tint.b, a))
		return
	var icon_id: String = node_def().icon_id
	if icon_id == "":
		return
	Icons.draw(self, icon_id, at, ICON_SCALE, Color(tint.r, tint.g, tint.b, a), false)


func _draw_pips(side: float, a: float) -> void:
	var w: float = PIP_W_TIGHT if _max > TUBE_TIGHT_MAX else PIP_W
	var inner: float = float(_max) * w + float(maxi(0, _max - 1)) * PIP_GAP
	var tube: Rect2 = Rect2((side - inner - PIP_PAD_X * 2.0) / 2.0,
		side - PIP_LIFT - PIP_H - PIP_PAD_Y * 2.0, inner + PIP_PAD_X * 2.0,
		PIP_H + PIP_PAD_Y * 2.0)
	draw_rect(tube, GuiColors.fade(TUBE_BG, a))
	draw_rect(Rect2(tube.position, Vector2(tube.size.x, 1.0)), GuiColors.fade(TUBE_LO, a))
	draw_rect(Rect2(tube.position + Vector2(0.0, tube.size.y - 1.0), Vector2(tube.size.x, 1.0)),
		GuiColors.fade(TUBE_HI, a))
	for i: int in range(_max):
		var at: Vector2 = tube.position + Vector2(PIP_PAD_X + float(i) * (w + PIP_GAP), PIP_PAD_Y)
		var c: Color = GuiColors.brighter(pip_color(i), pip_glow(i))
		draw_rect(Rect2(at, Vector2(w, PIP_H)), GuiColors.fade(c, a))
		var hi: Color = c.lerp(Color.WHITE, 0.4) if i < _tier else CHUNK_HI
		var lo: Color = c.lerp(Color.BLACK, 0.35) if i < _tier else CHUNK_LO
		draw_rect(Rect2(at, Vector2(w, 1.0)), GuiColors.fade(hi, a))
		draw_rect(Rect2(at + Vector2(0.0, PIP_H - 1.0), Vector2(w, 1.0)), GuiColors.fade(lo, a))


#The count badge in the tube's place: cream text on an inset ink plate.
func _draw_badge(side: float, a: float) -> void:
	var text: String = badge_text()
	var w: float = BADGE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, BADGE_SIZE).x
	var plate: Rect2 = Rect2((side - w - PIP_PAD_X * 4.0) / 2.0, side - PIP_LIFT - PIP_H - PIP_PAD_Y * 2.0,
		w + PIP_PAD_X * 4.0, PIP_H + PIP_PAD_Y * 2.0)
	draw_rect(plate, GuiColors.fade(TUBE_BG, a))
	draw_rect(Rect2(plate.position, Vector2(plate.size.x, 1.0)), GuiColors.fade(TUBE_LO, a))
	draw_rect(Rect2(plate.position + Vector2(0.0, plate.size.y - 1.0), Vector2(plate.size.x, 1.0)),
		GuiColors.fade(TUBE_HI, a))
	draw_string(BADGE_FONT, Vector2(plate.position.x + PIP_PAD_X * 2.0, plate.end.y - PIP_PAD_Y - 1.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, BADGE_SIZE, GuiColors.fade(NAME_COLOR, a))


#The job bar across the top of the face while a job runs.
func _draw_job(side: float) -> void:
	if _progress < 0.0:
		return
	var inset: float = RING_WIDTH + BEVEL + JOB_PAD
	var track: Rect2 = Rect2(inset, inset, side - inset * 2.0, JOB_H)
	draw_rect(track, TUBE_BG)
	draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(_progress, 0.0, 1.0), JOB_H)), JOB_COLOR)


#The corner icon of this block, if any.
func _draw_mask(side: float, a: float) -> void:
	if _corner == "":
		return
	var span: float = 16.0
	Icons.draw(self, _corner, Vector2(side - span - 4.0, 4.0), MASK_SCALE,
		Color(LL_COLOR.r, LL_COLOR.g, LL_COLOR.b, a), false)


#Greedy word wrap of a block name to LABEL_WIDTH. Once NAME_MAX_LINES lines are open the rest stays on the last one.
static func wrap_name(text: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var line: String = ""
	for word: String in text.split(" ", false):
		var joined: String = word if line == "" else line + " " + word
		if line != "" and lines.size() < NAME_MAX_LINES - 1 and name_width(joined) > LABEL_WIDTH:
			lines.append(line)
			line = word
		else:
			line = joined
	lines.append(line)
	return lines


static func name_width(text: String) -> float:
	return NAME_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, NAME_SIZE).x


#How far the name capitals rise above their baseline.
static func name_rise() -> float:
	return CAP_RISE_EM * float(NAME_SIZE)


#Ink height of a caption with line_count name lines: the top of the first capitals to the bottom of the cost tile.
static func caption_height(line_count: int) -> float:
	var extra: float = float(maxi(1, line_count) - 1) * NAME_PITCH
	return name_rise() + extra + COST_SPACE + NoteIcon.TILE_SIZE_PX.y


#Baselines of a caption under a block of the given side, in block space: one per name line, then the cost last.
#The ink is centred in the gap between the node stub and the line that resumes.
static func caption_baselines(side: float, line_count: int, metrics: TreeMetrics = null) -> PackedFloat32Array:
	var count: int = maxi(1, line_count)
	var stub: float = TreeMetrics.DEFAULT_NODE_STUB if metrics == null else metrics.node_stub
	var drop: float = TreeMetrics.DEFAULT_LABEL_DROP if metrics == null else metrics.label_drop
	var gap_mid: float = side + (stub + drop) / 2.0
	var first: float = roundf(gap_mid - caption_height(count) / 2.0 + name_rise())
	var out: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(count):
		out.append(first + float(i) * NAME_PITCH)
	out.append(out[count - 1] + COST_SPACE + NoteIcon.TILE_SIZE_PX.y - COST_TILE_DROP)
	return out


func _draw_labels(side: float, a: float) -> void:
	var lines: PackedStringArray = name_lines()
	var rows: PackedFloat32Array = caption_baselines(side, lines.size(), model.def.metrics)
	var left: float = (side - LABEL_WIDTH) / 2.0
	var tint: Color = GuiColors.fade(NAME_COLOR, a)
	for i: int in range(lines.size()):
		draw_string(NAME_FONT, Vector2(left, rows[i]), lines[i], HORIZONTAL_ALIGNMENT_CENTER,
			LABEL_WIDTH, NAME_SIZE, tint)
	var caption: String = caption_text()
	if caption != "":
		draw_string(COST_FONT, Vector2(left, rows[rows.size() - 1]), caption, HORIZONTAL_ALIGNMENT_CENTER,
			LABEL_WIDTH, COST_SIZE, GuiColors.fade(cost_color(), a))
		return
	NoteIcon.draw_run(self, COST_FONT, COST_SIZE, cost_text(), model.def.cost_suffix, side / 2.0,
		rows[rows.size() - 1], GuiColors.fade(cost_color(), a))
