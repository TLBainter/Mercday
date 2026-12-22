class_name LogoPainter extends PanelContainer

#The guild logo editor: a canvas of palette indexes, the tool column, the colour wheel and Confirm.

signal confirmed(pixels: PackedByteArray)

enum Brush { PAINT, FILL, ERASE }

const SIDE: int = GuildIdentity.SIDE
const CELL_PX: int = 12
const WHITE_INDEX: int = 24
const START_SWATCH: int = 31
const NO_CELL: Vector2i = Vector2i(-1, -1)
const STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
const GRID: Color = Color(GuiColors.INK, 0.14)
const FRAME_PX: int = 4
const MAT_PX: int = 4
const PAD: float = 16.0
const ICON_SCALE: int = 3

@export var frame_path: NodePath
@export var canvas_path: NodePath
@export var wheel_path: NodePath
@export var paint_path: NodePath
@export var fill_path: NodePath
@export var erase_path: NodePath
@export var clear_path: NodePath
@export var confirm_path: NodePath

var brush: Brush = Brush.PAINT
var swatch: int = START_SWATCH
#Cells per side of the open logo and the palette index a blank cell takes.
var side: int = SIDE
var blank: int = WHITE_INDEX

var _pixels: PackedByteArray = _filled(SIDE, WHITE_INDEX)
var _down: bool = false
var _last: Vector2i = NO_CELL

@onready var _canvas: Control = get_node(canvas_path)
@onready var _wheel: PaletteWheel = get_node(wheel_path)


func _ready() -> void:
	if not (get_parent() is Container):
		_centre()
	add_theme_stylebox_override("panel", GuiStyle.flat(GuiColors.CLEAR, 0, GuiColors.CLEAR, PAD))
	var frame: StyleBoxFlat = GuiStyle.flat(GuiColors.INK, FRAME_PX, GuiColors.BLUE, float(FRAME_PX + MAT_PX))
	frame.shadow_color = Color(GuiColors.INK, 0.6)
	frame.shadow_size = 4
	frame.shadow_offset = Vector2(6.0, 6.0)
	(get_node(frame_path) as Control).add_theme_stylebox_override("panel", frame)
	_canvas.custom_minimum_size = Vector2(side * CELL_PX, side * CELL_PX)
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_canvas_input)
	_wheel.picked.connect(func(index: int) -> void: swatch = index)
	_wheel.select(swatch)
	var tools: ButtonGroup = ButtonGroup.new()
	_tool(paint_path, "brush", tools).toggled.connect(_on_brush_toggled.bind(Brush.PAINT))
	_tool(fill_path, "bucket", tools).toggled.connect(_on_brush_toggled.bind(Brush.FILL))
	_tool(erase_path, "eraser", tools).toggled.connect(_on_brush_toggled.bind(Brush.ERASE))
	_tool(clear_path, "trash", null).pressed.connect(clear_canvas)
	(get_node(confirm_path) as BaseButton).pressed.connect(func() -> void: confirmed.emit(pixels()))


#The logo as palette indexes, row by row.
func pixels() -> PackedByteArray:
	return _pixels.duplicate()


#Loads grid x grid palette indexes; any other length starts blank, every cell the palette index of start_color.
func open(start: PackedByteArray, grid: int = SIDE, start_color: String = "") -> void:
	side = grid if grid > 0 else SIDE
	blank = palette_index(start_color, WHITE_INDEX)
	_pixels = _filled(side, blank)
	if not start.is_empty() and start.size() != _pixels.size():
		push_warning("LogoPainter: %d stored px do not fill a %d grid; opening blank at %d" % [start.size(), side, SIDE])
		side = SIDE
		_pixels = _filled(side, blank)
	elif start.size() == _pixels.size():
		for i: int in start.size():
			_pixels[i] = start[i] if start[i] < GuildIdentity.PALETTE.size() else blank
	swatch = START_SWATCH
	if is_node_ready():
		_canvas.custom_minimum_size = Vector2(side * CELL_PX, side * CELL_PX)
		(get_node(paint_path) as BaseButton).button_pressed = true
		_wheel.select(swatch)
	_redraw()


func clear_canvas() -> void:
	_pixels.fill(blank)
	_redraw()


func cell_at(point: Vector2) -> Vector2i:
	var cell: Vector2i = Vector2i(floori(point.x / CELL_PX), floori(point.y / CELL_PX))
	return cell if _inside(cell) else NO_CELL


#With an atlas icon the button shows the icon centred and keeps its word as the tooltip; without one the word stays.
static func show_icon(button: BevelButton, icon_id: String) -> void:
	var found: String = Icons.pick(icon_id, "")
	if found == "":
		return
	var glyph: Texture2D = Icons.baked(found, ICON_SCALE)
	button.tooltip_text = button.text
	button.text = ""
	button.icon = glyph
	button.pad_x = (button.min_size.x - glyph.get_width()) / 2.0


#The palette index of a #rrggbb colour, or fallback when the text is no palette colour.
static func palette_index(html: String, fallback: int) -> int:
	if not html.is_valid_html_color():
		return fallback
	var at: int = GuildIdentity.PALETTE.find(Color.html(html))
	return at if at >= 0 else fallback


static func _filled(cells: int, index: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(cells * cells)
	out.fill(index)
	return out


func _inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < side and cell.y < side


func _slot(cell: Vector2i) -> int:
	return cell.y * side + cell.x


#Zero offsets on centre anchors with both grow directions: the minimum size spreads evenly around the parent centre.
func _centre() -> void:
	set_anchors_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


func _redraw() -> void:
	if is_node_ready():
		_canvas.queue_redraw()


func _tool(path: NodePath, icon_id: String, group: ButtonGroup) -> BevelButton:
	var button: BevelButton = get_node(path)
	button.button_group = group
	show_icon(button, icon_id)
	return button


func _on_brush_toggled(on: bool, which: Brush) -> void:
	if on:
		brush = which


func _on_canvas_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		_down = click.pressed
		_last = cell_at(click.position)
		if _down and brush == Brush.FILL:
			_flood(_last)
		elif _down:
			_stroke(_last, _last)
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _down and brush != Brush.FILL:
		var cell: Vector2i = cell_at(motion.position)
		_stroke(_last, cell)
		_last = cell


#Every cell on the line from one cell to the next, so a fast drag leaves no gaps.
func _stroke(from: Vector2i, to: Vector2i) -> void:
	if to == NO_CELL:
		return
	var index: int = blank if brush == Brush.ERASE else swatch
	var start: Vector2 = Vector2(to if from == NO_CELL else from)
	var span: Vector2 = Vector2(to) - start
	var steps: int = maxi(1, int(maxf(absf(span.x), absf(span.y))))
	for i: int in steps + 1:
		_pixels[_slot(Vector2i((start + span * float(i) / float(steps)).round()))] = index
	_redraw()


func _flood(start: Vector2i) -> void:
	if start == NO_CELL or _pixels[_slot(start)] == swatch:
		return
	var target: int = _pixels[_slot(start)]
	var pending: Array[Vector2i] = [start]
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		if not _inside(cell) or _pixels[_slot(cell)] != target:
			continue
		_pixels[_slot(cell)] = swatch
		for step: Vector2i in STEPS:
			pending.append(cell + step)
	_redraw()


func _draw_canvas() -> void:
	for y: int in side:
		for x: int in side:
			_canvas.draw_rect(Rect2(x * CELL_PX, y * CELL_PX, CELL_PX, CELL_PX),
				GuildIdentity.PALETTE[_pixels[y * side + x]])
	var edge: float = float(side * CELL_PX)
	for i: int in range(1, side):
		var line: float = float(i * CELL_PX)
		_canvas.draw_line(Vector2(line, 0.0), Vector2(line, edge), GRID)
		_canvas.draw_line(Vector2(0.0, line), Vector2(edge, line), GRID)
