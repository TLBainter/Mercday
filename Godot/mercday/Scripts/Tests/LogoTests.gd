extends RefCounted

#Guild logo editor and the logo reveal.

const PAINTER_SCENE: String = "res://Scenes/GUI/Onboarding/LogoPainter.tscn"
const WHEEL_SCENE: String = "res://Scenes/GUI/Onboarding/PaletteWheel.tscn"
const REVEAL_SCENE: String = "res://Scenes/GUI/Onboarding/LogoReveal.tscn"
const WHITE: int = LogoPainter.WHITE_INDEX
const BLACK: int = LogoPainter.START_SWATCH


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var listed: bool = false
	for row: Array in HarnessEntry._suite_flags(null):
		listed = listed or str(row[0]) == "--logo-tests"
	TestFixtures.check(res, "--logo-tests is a harness suite flag", listed, "")
	await _case_strokes(res, host)
	await _case_fill_erase_clear(res, host)
	await _case_open_confirm(res, host)
	await _case_before_tree(res, host)
	await _case_layout(res, host)
	await _case_icon_fit(res, host)
	await _case_wheel(res, host)
	await _case_wheel_hits(res, host)
	await _case_wheel_pointer(res, host)
	await _case_draw_list(res, host)
	await _case_draw_hover(res, host)
	await _case_hover_neighbour(res, host)
	await _case_repaint(res, host)
	await _case_painter_swatch(res, host)
	await _case_scene_tools(res, host)
	await _case_tool_glyphs(res, host)
	await _case_centred(res, host)
	await _case_reveal(res, host)
	return TestFixtures.summarize(res, "LOGO")


static func _painter(host: Node) -> LogoPainter:
	var painter: LogoPainter = (load(PAINTER_SCENE) as PackedScene).instantiate()
	host.add_child(painter)
	await TestFixtures.frames(host, 2)
	return painter


static func _retire(host: Node, node: Node) -> void:
	node.queue_free()
	await TestFixtures.frames(host, 1)


static func _canvas(painter: LogoPainter) -> Control:
	return painter.get_node(painter.canvas_path)


static func _button(painter: LogoPainter, path: NodePath) -> BevelButton:
	return painter.get_node(path)


static func _slot(x: int, y: int) -> int:
	return y * GuildIdentity.SIDE + x


static func _centre(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * float(LogoPainter.CELL_PX)


static func _click(at: Vector2, down: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	return event


static func _press(painter: LogoPainter, cell: Vector2i, down: bool) -> void:
	_canvas(painter).gui_input.emit(_click(_centre(cell), down))


static func _move(painter: LogoPainter, cell: Vector2i) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _centre(cell)
	_canvas(painter).gui_input.emit(event)


static func _drag(painter: LogoPainter, cells: Array) -> void:
	_press(painter, cells[0], true)
	for i: int in range(1, cells.size()):
		_move(painter, cells[i])
	_press(painter, cells[cells.size() - 1], false)


static func _pattern() -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(GuildIdentity.SIDE * GuildIdentity.SIDE)
	for i: int in out.size():
		out[i] = i % GuildIdentity.PALETTE.size()
	return out


static func _case_strokes(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	var fresh: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "a new painter holds 1024 white pixels and no node per pixel",
		fresh.count(WHITE) == 1024 and _canvas(painter).get_child_count() == 0, "white %d" % fresh.count(WHITE))
	TestFixtures.check(res, "the erase index is the palette white and the start swatch the palette black",
		GuildIdentity.PALETTE[WHITE] == Color.WHITE and GuildIdentity.PALETTE[BLACK] == Color.BLACK, "")
	_drag(painter, [Vector2i(3, 4)])
	var one: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "paint sets the pixel under the pointer",
		one[_slot(3, 4)] == BLACK and one.count(WHITE) == 1023, "black %d" % one.count(BLACK))
	_move(painter, Vector2i(20, 20))
	_press(painter, Vector2i(-3, -3), true)
	TestFixtures.check(res, "motion without a press and a press outside the canvas paint nothing",
		painter.pixels() == one, "")
	_press(painter, Vector2i(-3, -3), false)
	_drag(painter, [Vector2i(2, 10), Vector2i(9, 10)])
	var row: PackedByteArray = painter.pixels().slice(_slot(2, 10), _slot(10, 10))
	TestFixtures.check(res, "a drag paints every pixel between its ends",
		row.count(BLACK) == 8 and painter.pixels().count(BLACK) == 9, "row %d" % row.count(BLACK))
	_drag(painter, [Vector2i(0, 20), Vector2i(5, 25)])
	var after: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "a slanted drag paints its diagonal and nothing else",
		range(6).all(func(k: int) -> bool: return after[_slot(k, 20 + k)] == BLACK) and after.count(BLACK) == 15,
		"black %d" % after.count(BLACK))
	await _retire(host, painter)


static func _case_fill_erase_clear(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	_drag(painter, [Vector2i(10, 10), Vector2i(20, 10), Vector2i(20, 20), Vector2i(10, 20), Vector2i(10, 10)])
	_button(painter, painter.fill_path).button_pressed = true
	painter.swatch = 0
	_drag(painter, [Vector2i(15, 15)])
	var inner: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "fill covers the enclosed region and stops at its border",
		inner.count(0) == 81 and inner.count(BLACK) == 40, "filled %d border %d" % [inner.count(0), inner.count(BLACK)])
	painter.swatch = 4
	_drag(painter, [Vector2i(0, 0)])
	var outer: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "fill outside the border leaves the region and the border alone",
		outer.count(4) == 903 and outer.count(0) == 81 and outer.count(BLACK) == 40, "outside %d" % outer.count(4))
	_drag(painter, [Vector2i(0, 0)])
	TestFixtures.check(res, "fill with the index already there changes nothing", painter.pixels() == outer, "")
	painter.clear_canvas()
	painter.swatch = 7
	_button(painter, painter.paint_path).button_pressed = true
	var released: bool = not _button(painter, painter.fill_path).button_pressed
	_drag(painter, [Vector2i(5, 5), Vector2i(8, 5)])
	_button(painter, painter.erase_path).button_pressed = true
	_drag(painter, [Vector2i(6, 5), Vector2i(7, 5)])
	var erased: PackedByteArray = painter.pixels()
	TestFixtures.check(res, "pressing a tool makes it the brush and releases the others",
		released and painter.brush == LogoPainter.Brush.ERASE, "brush %d" % painter.brush)
	TestFixtures.check(res, "erase paints the white index and paint only the pixels dragged over",
		erased[_slot(6, 5)] == WHITE and erased[_slot(7, 5)] == WHITE and erased.count(7) == 2,
		"sevens %d" % erased.count(7))
	var frame: Control = GuiFrameStack.top()
	_button(painter, painter.clear_path).pressed.emit()
	TestFixtures.check(res, "clear sets every pixel white and asks nothing",
		painter.pixels().count(WHITE) == 1024 and GuiFrameStack.top() == frame, "")
	await _retire(host, painter)


static func _case_open_confirm(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	var data: PackedByteArray = _pattern()
	var sent: Array[PackedByteArray] = []
	painter.confirmed.connect(func(pixels: PackedByteArray) -> void: sent.append(pixels))
	GuildIdentity.reset()
	var stored: PackedByteArray = GuildIdentity.logo
	_drag(painter, [Vector2i(1, 1), Vector2i(4, 4)])
	painter.clear_canvas()
	painter.open(data)
	_button(painter, painter.confirm_path).pressed.emit()
	TestFixtures.check(res, "open shows the 1024 values it was given and confirm sends them once",
		painter.pixels() == data and sent.size() == 1 and sent[0] == data, "sent %d" % sent.size())
	TestFixtures.check(res, "the painter leaves the stored guild identity alone", GuildIdentity.logo == stored, "")
	GuildIdentity.set_logo(sent[0])
	var saved: Dictionary = GuildIdentity.to_dict()
	GuildIdentity.reset()
	GuildIdentity.from_dict(saved)
	TestFixtures.check(res, "set_logo, to_dict and from_dict return the confirmed pixels", GuildIdentity.logo == data, "")
	GuildIdentity.reset()
	for length: int in [0, 1023, 1025]:
		var odd: PackedByteArray = PackedByteArray()
		odd.resize(length)
		odd.fill(3)
		painter.open(odd)
		TestFixtures.check(res, "open with %d values falls back to white" % length,
			painter.pixels().count(WHITE) == 1024, "white %d" % painter.pixels().count(WHITE))
	data[5] = 200
	painter.open(data)
	TestFixtures.check(res, "an index outside the palette reads as white", painter.pixels()[5] == WHITE, "")
	painter.swatch = 3
	_button(painter, painter.fill_path).button_pressed = true
	painter.open(PackedByteArray())
	TestFixtures.check(res, "open returns to the paint brush and the start swatch",
		painter.brush == LogoPainter.Brush.PAINT and painter.swatch == BLACK,
		"brush %d swatch %d" % [painter.brush, painter.swatch])
	await _retire(host, painter)


static func _case_before_tree(res: Dictionary, host: Node) -> void:
	var early: LogoPainter = (load(PAINTER_SCENE) as PackedScene).instantiate()
	var data: PackedByteArray = _pattern()
	early.open(data)
	var kept: bool = early.pixels() == data
	early.clear_canvas()
	var cleared: bool = early.pixels().count(WHITE) == 1024
	early.open(data)
	host.add_child(early)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "open and clear work before the painter is in the tree and the loaded pixels stay",
		kept and cleared and early.pixels() == data, "kept %s cleared %s" % [kept, cleared])
	await _retire(host, early)


#The four tool buttons of the painter, each with its tooltip word and icon id.
static func _tools(painter: LogoPainter) -> Array:
	return [[painter.paint_path, "Paint", "brush"], [painter.fill_path, "Fill", "bucket"],
		[painter.erase_path, "Erase", "eraser"], [painter.clear_path, "Clear", "trash"]]


static func _case_layout(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	var canvas: Control = _canvas(painter)
	var confirm: BevelButton = _button(painter, painter.confirm_path)
	var tools: Array = _tools(painter)
	var right: bool = confirm.global_position.x > canvas.global_position.x + canvas.size.x
	var labels: bool = true
	var seen: Array[String] = []
	for entry: Array in tools:
		var tool: BevelButton = _button(painter, entry[0])
		right = right and confirm.global_position.x > tool.global_position.x + tool.size.x
		var shown: bool = tool.text == "" and tool.tooltip_text == entry[1] \
			and tool.icon == Icons.baked(entry[2], LogoPainter.ICON_SCALE)
		labels = labels and shown
		seen.append("%s %s" % [entry[1], shown])
	TestFixtures.check(res, "the canvas is 384 by 384 and the positive Confirm lies right of it and the tools",
		canvas.size == Vector2(384.0, 384.0) and right and confirm.kind == &"go", "canvas %s" % canvas.size)
	TestFixtures.check(res, "each paint tool shows its brush, bucket, eraser or trash icon and keeps its word as tooltip",
		labels, ", ".join(seen))
	_button(painter, painter.fill_path).button_pressed = true
	var orange: Color = BevelButton.palette(&"orange")["fill"]
	var lit: Array[bool] = []
	for entry: Array in tools.slice(0, 3):
		lit.append(_button(painter, entry[0]).body_color() == orange)
	TestFixtures.check(res, "the pressed tool paints the active orange and the others do not",
		lit == [false, true, false], "lit %s" % [lit])
	TestFixtures.check(res, "the painter answers to the logo_painter event target",
		EventTargets.find(&"logo_painter") == painter, "")
	await _retire(host, painter)


static func _case_icon_fit(res: Dictionary, host: Node) -> void:
	var iconed: BevelButton = BevelButton.make("Erase", &"blue", Vector2(72.0, 56.0))
	LogoPainter.show_icon(iconed, "lock")
	var plain: BevelButton = BevelButton.make("Erase", &"blue", Vector2(72.0, 56.0))
	LogoPainter.show_icon(plain, "no_such_icon")
	host.add_child(iconed)
	host.add_child(plain)
	await TestFixtures.frames(host, 2)
	var glyph: Texture2D = iconed.icon
	var centred: bool = glyph != null and absf(iconed.pad_x * 2.0 + float(glyph.get_width()) - 72.0) < 0.01
	TestFixtures.check(res, "an icon replaces the word, which becomes the tooltip, and the icon centres in its button",
		iconed.text == "" and iconed.tooltip_text == "Erase" and centred and iconed.size.x == 72.0,
		"text '%s' pad %s size %s" % [iconed.text, iconed.pad_x, iconed.size])
	TestFixtures.check(res, "an id the atlas does not hold leaves the word and no icon",
		plain.text == "Erase" and plain.icon == null and plain.tooltip_text == "", "text '%s'" % plain.text)
	iconed.queue_free()
	plain.queue_free()
	await TestFixtures.frames(host, 1)


static func _wheel(host: Node) -> PaletteWheel:
	var wheel: PaletteWheel = (load(WHEEL_SCENE) as PackedScene).instantiate()
	host.add_child(wheel)
	await TestFixtures.frames(host, 2)
	return wheel


static func _field(node: Node, field: StringName) -> int:
	var value: Variant = node.get(field)
	return int(value) if value is int else -2


static func _motion(at: Vector2) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	return event


#How far two drawn swatches overlap: positive when the circles cut into each other.
static func _overlap(wheel: PaletteWheel, i: int, j: int) -> float:
	var a: Rect2 = wheel.swatch_rect(i)
	var b: Rect2 = wheel.swatch_rect(j)
	return (a.size.x + b.size.x) / 2.0 - a.get_center().distance_to(b.get_center())


#The swatches before and after index i on its own ring.
static func _ring_neighbours(i: int, hues: int) -> Array[int]:
	var ring_size: int = hues if i < hues else PaletteWheel.GREYS
	var first: int = 0 if i < hues else hues
	return [first + (i - first + 1) % ring_size, first + (i - first + ring_size - 1) % ring_size]


static func _case_wheel(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	var total: int = GuildIdentity.PALETTE.size()
	var hues: int = total - PaletteWheel.GREYS
	var centre: Vector2 = wheel.size / 2.0
	var whole: Rect2 = Rect2(Vector2.ZERO, wheel.size)
	var unreachable: int = 0
	var cramped: int = 0
	for i: int in total:
		unreachable += 0 if wheel.index_at(wheel.swatch_rect(i).get_center()) == i else 1
		wheel.select(i)
		wheel.hovered = i
		cramped += 0 if whole.encloses(wheel.swatch_rect(i).grow(PaletteWheel.PICK_RING_PX)) else 1
	wheel.hovered = -1
	wheel.select(-1)
	TestFixtures.check(res, "the wheel offers one swatch per palette entry and each is reachable at its centre",
		wheel.swatch_count() == total and total == 32 and unreachable == 0, "unreachable %d" % unreachable)
	TestFixtures.check(res, "an enlarged picked swatch and its ring stay inside the wheel, also while hovered",
		cramped == 0, "cramped %d" % cramped)
	var outer: Array[float] = []
	var inner: Array[float] = []
	for i: int in total:
		(outer if i < hues else inner).append(wheel.swatch_rect(i).get_center().distance_to(centre))
	var rings: bool = outer.size() == 24 and inner.size() == 8 and outer.max() - outer.min() < 0.01 \
		and inner.max() - inner.min() < 0.01 and inner.max() + wheel.swatch_rect(hues).size.x < outer.min() \
		and inner.min() > wheel.swatch_rect(hues).size.x / 2.0 and wheel.index_at(centre) == -1
	TestFixtures.check(res, "24 hues sit on one outer ring and 8 greys on one inner ring, none on the centre point",
		rings, "hue %s..%s grey %s..%s" % [outer.min(), outer.max(), inner.min(), inner.max()])
	var order: bool = true
	for start: int in [0, hues]:
		var top: Vector2 = wheel.swatch_rect(start).get_center() - centre
		var next: Vector2 = wheel.swatch_rect(start + 1).get_center() - centre
		order = order and absf(top.x) < 0.01 and top.y < 0.0 and next.x > 0.0
	TestFixtures.check(res, "hue 0 and the white grey sit at the top and both rings run clockwise", order, "")
	var bad: Array[String] = []
	for i: int in total:
		var near: Array[int] = _ring_neighbours(i, hues)
		for j: int in total:
			if j == i:
				continue
			var cut: float = _overlap(wheel, i, j)
			var ok: bool = cut >= 1.0 and cut <= 4.0 if j in near else cut <= 0.0
			if not ok:
				bad.append("%d-%d %.1f" % [i, j, cut])
	TestFixtures.check(res, "each swatch overlaps its two ring neighbours by 1 to 4 px and no other swatch",
		bad.is_empty(), ", ".join(bad.slice(0, 6)))
	var deep: Array[String] = []
	for i: int in total:
		var near: Array[int] = _ring_neighbours(i, hues)
		wheel.select(i)
		for pointer: int in [-1, i]:
			wheel.hovered = pointer
			for j: int in total:
				if j == i:
					continue
				var cut: float = _overlap(wheel, i, j) + PaletteWheel.PICK_RING_PX
				var ok: bool = cut < PaletteWheel.SWATCH / 3.0 if j in near else cut <= 0.0
				if not ok:
					deep.append("%d-%d %.2f" % [i, j, cut])
	wheel.hovered = -1
	wheel.select(-1)
	TestFixtures.check(res,
		"a picked swatch and its ring cut into each ring neighbour by less than a third of a swatch"
		+ " and touch no other swatch",
		deep.is_empty(), ", ".join(deep.slice(0, 6)))
	var got: Array[int] = []
	wheel.picked.connect(func(index: int) -> void: got.append(index))
	wheel._gui_input(_click(wheel.swatch_rect(5).get_center(), true))
	wheel._gui_input(_click(wheel.swatch_rect(5).get_center(), false))
	wheel._gui_input(_click(centre, true))
	TestFixtures.check(res, "a click on a swatch picks its index and rings it; one in the centre picks nothing",
		got == [5] and wheel.selected == 5, "got %s selected %d" % [got, wheel.selected])
	await _retire(host, wheel)


static func _case_wheel_hits(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	var hues: int = GuildIdentity.PALETTE.size() - PaletteWheel.GREYS
	var middle: Vector2 = (wheel.swatch_rect(3).get_center() + wheel.swatch_rect(4).get_center()) / 2.0
	var wrap: Vector2 = (wheel.swatch_rect(hues - 1).get_center() + wheel.swatch_rect(0).get_center()) / 2.0
	var plain: int = wheel.index_at(middle)
	var wrapped: int = wheel.index_at(wrap)
	wheel.select(3)
	var lifted: int = wheel.index_at(middle)
	TestFixtures.check(res, "where two swatches overlap the one drawn on top wins, and a picked swatch is on top",
		plain == 4 and wrapped == hues - 1 and lifted == 3, "plain %d wrap %d picked %d" % [plain, wrapped, lifted])
	var order: Array = wheel.call(&"draw_order") if wheel.has_method(&"draw_order") else []
	var big: float = wheel.swatch_rect(3).size.x
	var base: float = wheel.swatch_rect(4).size.x
	TestFixtures.check(res, "the picked swatch is drawn last and larger than its neighbours",
		not order.is_empty() and order[order.size() - 1] == 3 and big > base, "size %s vs %s" % [big, base])
	await _retire(host, wheel)


static func _case_wheel_pointer(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	var centre: Vector2 = wheel.size / 2.0
	var base: float = wheel.swatch_rect(5).size.x
	wheel._gui_input(_motion(wheel.swatch_rect(5).get_center()))
	var hover_ok: bool = _field(wheel, &"hovered") == 5 and wheel.swatch_rect(5).size.x > base \
		and wheel.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND
	wheel._gui_input(_motion(centre))
	var off_ok: bool = _field(wheel, &"hovered") == -1 and wheel.mouse_default_cursor_shape == Control.CURSOR_ARROW
	wheel._gui_input(_motion(wheel.swatch_rect(6).get_center()))
	wheel.notification(Control.NOTIFICATION_MOUSE_EXIT)
	var exit_ok: bool = _field(wheel, &"hovered") == -1
	TestFixtures.check(res, "a hovered swatch grows and shows the hand; the centre and leaving the wheel clear it",
		hover_ok and off_ok and exit_ok, "hover %s off %s exit %s" % [hover_ok, off_ok, exit_ok])
	var got: Array[int] = []
	wheel.picked.connect(func(index: int) -> void: got.append(index))
	wheel._gui_input(_click(wheel.swatch_rect(9).get_center(), true))
	var held: int = _field(wheel, &"pressed")
	wheel._gui_input(_click(wheel.swatch_rect(9).get_center(), false))
	TestFixtures.check(res, "a press shows the pressed swatch and picks it; the release clears the pressed state",
		held == 9 and got == [9] and wheel.selected == 9 and _field(wheel, &"pressed") == -1,
		"held %d got %s released %d" % [held, got, _field(wheel, &"pressed")])
	await _retire(host, wheel)


static func _by_index(list: Array[PaletteWheel.SwatchDraw]) -> Dictionary:
	var out: Dictionary = {}
	for entry: PaletteWheel.SwatchDraw in list:
		out[entry.index] = entry
	return out


static func _neutral(colour: Color) -> bool:
	return is_equal_approx(colour.r, colour.g) and is_equal_approx(colour.g, colour.b)


static func _case_draw_list(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	var total: int = GuildIdentity.PALETTE.size()
	var hues: int = total - PaletteWheel.GREYS
	var centre: Vector2 = wheel.size / 2.0
	wheel.select(3)
	var list: Array[PaletteWheel.SwatchDraw] = wheel.draw_list()
	var drawn: Dictionary = _by_index(list)
	var outer: Array[float] = []
	var inner: Array[float] = []
	var on_centre: int = 0
	for i: int in drawn:
		var entry: PaletteWheel.SwatchDraw = drawn[i]
		(outer if i < hues else inner).append(entry.centre.distance_to(centre))
		on_centre += 1 if entry.centre.distance_to(centre) <= entry.radius else 0
	var rings: bool = list.size() == total and outer.size() == hues and inner.size() == PaletteWheel.GREYS \
		and outer.max() - outer.min() < 0.01 and inner.max() - inner.min() < 0.01 and inner.max() < outer.min() \
		and on_centre == 0
	TestFixtures.check(res, "the painted list puts 24 hues on one ring and 8 greys on a smaller one, none on the centre",
		rings, "hue %s..%s grey %s..%s on centre %d" % [outer.min(), outer.max(), inner.min(), inner.max(), on_centre])
	var rimless: Array[int] = []
	var apart: Array[String] = []
	for i: int in drawn:
		var entry: PaletteWheel.SwatchDraw = drawn[i]
		if entry.outline_px < 2.0 or entry.outline_colour.is_equal_approx(entry.fill):
			rimless.append(i)
		var first: int = 0 if i < hues else hues
		var ring_size: int = hues if i < hues else PaletteWheel.GREYS
		var next: PaletteWheel.SwatchDraw = drawn[first + (i - first + 1) % ring_size]
		if entry.centre.distance_to(next.centre) >= entry.radius + next.radius:
			apart.append("%d-%d" % [i, next.index])
	TestFixtures.check(res, "every painted swatch has an outline of 2 px or more unlike its fill and overlaps its neighbour",
		rimless.is_empty() and apart.is_empty(), "rimless %s apart %s" % [rimless, apart])
	var last: PaletteWheel.SwatchDraw = list[list.size() - 1]
	var largest: bool = true
	var ringed: Array[int] = []
	var wrong_fill: Array[int] = []
	for entry: PaletteWheel.SwatchDraw in list:
		largest = largest and (entry == last or entry.radius < last.radius)
		if entry.ring_px > 0.0:
			ringed.append(entry.index)
		if not entry.fill.is_equal_approx(GuildIdentity.PALETTE[entry.index]):
			wrong_fill.append(entry.index)
	TestFixtures.check(res, "the picked swatch is painted last, larger than every other and alone carries the pick ring",
		last.index == 3 and largest and ringed == [3],
		"last %d ringed %s" % [last.index, ringed])
	var greys: bool = true
	for i: int in range(hues, total):
		greys = greys and _neutral((drawn[i] as PaletteWheel.SwatchDraw).fill)
	TestFixtures.check(res, "each painted fill is its palette colour and the 8 inner swatches are neutral greys",
		wrong_fill.is_empty() and greys, "wrong %s greys %s" % [wrong_fill, greys])
	await _retire(host, wheel)


static func _case_draw_hover(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	wheel.select(3)
	var still: float = (_by_index(wheel.draw_list())[3] as PaletteWheel.SwatchDraw).radius
	wheel._gui_input(_motion(wheel.swatch_centre(3)))
	var picked: PaletteWheel.SwatchDraw = _by_index(wheel.draw_list())[3]
	wheel._gui_input(_motion(wheel.swatch_centre(5)))
	var other: PaletteWheel.SwatchDraw = _by_index(wheel.draw_list())[5]
	TestFixtures.check(res, "a hovered picked swatch is painted larger than unhovered and a hovered other one grows past 1x",
		picked.radius > still and other.radius > PaletteWheel.SWATCH / 2.0
		and picked.fill.is_equal_approx(GuildIdentity.PALETTE[3].lightened(PaletteWheel.HOVER_LIGHTEN))
		and other.fill.is_equal_approx(GuildIdentity.PALETTE[5].lightened(PaletteWheel.HOVER_LIGHTEN))
		and other.fill.get_luminance() > GuildIdentity.PALETTE[5].get_luminance(),
		"picked %s vs %s other %s" % [picked.radius, still, other.radius])
	wheel._gui_input(_click(wheel.swatch_centre(5), true))
	var held: PaletteWheel.SwatchDraw = _by_index(wheel.draw_list())[5]
	wheel._gui_input(_click(wheel.swatch_centre(5), false))
	TestFixtures.check(res, "a pressed swatch is painted in its darkened palette colour",
		held.fill.is_equal_approx(GuildIdentity.PALETTE[5].darkened(PaletteWheel.PRESS_DARKEN))
		and held.fill.get_luminance() < GuildIdentity.PALETTE[5].get_luminance(), "fill %s" % held.fill)
	await _retire(host, wheel)


static func _case_hover_neighbour(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	wheel.select(3)
	var away: Vector2 = (wheel.swatch_centre(4) - wheel.swatch_centre(3)).normalized()
	var point: Vector2 = wheel.swatch_centre(4) + away * wheel.swatch_radius(4) * 0.5
	var outside: bool = point.distance_to(wheel.swatch_centre(3)) > wheel.swatch_radius(3)
	TestFixtures.check(res, "the probe point lies inside swatch 4 and outside the enlarged picked swatch 3",
		outside and wheel.index_at(point) == 4, "distance %s radius %s" % [point.distance_to(wheel.swatch_centre(3)),
		wheel.swatch_radius(3)])
	wheel._gui_input(_motion(point))
	var order: Array[int] = wheel.draw_order()
	var list: Array[PaletteWheel.SwatchDraw] = wheel.draw_list()
	var last: PaletteWheel.SwatchDraw = list[list.size() - 1]
	var hovered: PaletteWheel.SwatchDraw = _by_index(list)[4]
	TestFixtures.check(res, "with a neighbour hovered the picked swatch is still painted last, ringed and larger",
		_field(wheel, &"hovered") == 4 and order.slice(-2) == [4, 3] and last.index == 3 and last.ring_px > 0.0
		and last.radius > hovered.radius, "order tail %s last %d ring %s radius %s vs %s" % [order.slice(-2), last.index,
		last.ring_px, last.radius, hovered.radius])
	await _retire(host, wheel)


#Frames until the draw count passes a reading, at most a few.
static func _drawn_since(host: Node, count: Array[int], before: int) -> int:
	for i: int in 4:
		if count[0] > before:
			break
		await TestFixtures.frames(host, 1)
	return count[0] - before


static func _case_repaint(res: Dictionary, host: Node) -> void:
	var wheel: PaletteWheel = await _wheel(host)
	var count: Array[int] = [0]
	wheel.draw.connect(func() -> void: count[0] += 1)
	await TestFixtures.frames(host, 2)
	var before: int = count[0]
	wheel.queue_redraw()
	var control: int = await _drawn_since(host, count, before)
	TestFixtures.check(res, "a queued redraw of the wheel emits its draw signal on a later frame", control > 0,
		"draws %d" % control)
	var seen: Dictionary = {}
	var steps: Array = [
		["hover", _motion(wheel.swatch_centre(5))],
		["press", _click(wheel.swatch_centre(9), true)],
		["release", _click(wheel.swatch_centre(9), false)],
		["hover again", _motion(wheel.swatch_centre(12))],
	]
	for step: Array in steps:
		await TestFixtures.frames(host, 2)
		before = count[0]
		wheel._gui_input(step[1])
		seen[step[0]] = await _drawn_since(host, count, before)
	await TestFixtures.frames(host, 2)
	before = count[0]
	wheel.notification(Control.NOTIFICATION_MOUSE_EXIT)
	seen["exit"] = await _drawn_since(host, count, before)
	var bare: Array[String] = []
	for key: String in seen:
		if int(seen[key]) <= 0:
			bare.append(key)
	TestFixtures.check(res, "the wheel repaints after a hover change, a press, a release and the pointer leaving",
		bare.is_empty() and seen.size() == 5, "draws %s" % [seen])
	await _retire(host, wheel)


static func _case_painter_swatch(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	var wheel: PaletteWheel = painter.get_node(painter.wheel_path)
	var ready_pair: Vector2i = Vector2i(painter.swatch, wheel.selected)
	wheel._gui_input(_click(wheel.swatch_centre(5), true))
	wheel._gui_input(_click(wheel.swatch_centre(5), false))
	var picked_pair: Vector2i = Vector2i(painter.swatch, wheel.selected)
	painter.open(PackedByteArray())
	var open_pair: Vector2i = Vector2i(painter.swatch, wheel.selected)
	TestFixtures.check(res, "the painter swatch and the wheel pick agree after ready, after a pick and after open",
		ready_pair == Vector2i(BLACK, BLACK) and picked_pair == Vector2i(5, 5) and open_pair == Vector2i(BLACK, BLACK),
		"ready %s picked %s open %s" % [ready_pair, picked_pair, open_pair])
	await _retire(host, painter)


static func _case_scene_tools(res: Dictionary, host: Node) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = Vector2i(3840, 2160)
	var painter: LogoPainter = await _painter(host)
	var scale: float = window.get_final_transform().x.x
	var tools: Array = _tools(painter)
	var bad: Array[String] = []
	for entry: Array in tools:
		var tool: BevelButton = _button(painter, entry[0])
		var glyph: Texture2D = tool.icon
		var fits: bool = glyph != null and is_equal_approx(tool.pad_x * 2.0 + float(glyph.get_width()), tool.size.x) \
			and glyph == Icons.baked(entry[2], 3)
		if not fits:
			bad.append("%s pad %s size %s" % [entry[1], tool.pad_x, tool.size])
	window.size = kept
	TestFixtures.check(res, "at scale 3 the four scene tools are as wide as their 3x icon plus padding on both sides",
		is_equal_approx(scale, 3.0) and bad.is_empty(), "scale %s %s" % [scale, ", ".join(bad)])
	await _retire(host, painter)


static func _opaque_pixels(glyph: Texture2D) -> int:
	if glyph == null:
		return 0
	var image: Image = glyph.get_image()
	var out: int = 0
	for y: int in image.get_height():
		for x: int in image.get_width():
			out += 1 if image.get_pixel(x, y).a >= 0.5 else 0
	return out


static func _case_tool_glyphs(res: Dictionary, host: Node) -> void:
	var painter: LogoPainter = await _painter(host)
	var bad: Array[String] = []
	for entry: Array in _tools(painter):
		var tool: BevelButton = _button(painter, entry[0])
		var opaque: int = _opaque_pixels(tool.icon)
		if not Icons.has(entry[2]) or opaque == 0:
			bad.append("%s has %s opaque %d" % [entry[2], Icons.has(entry[2]), opaque])
	TestFixtures.check(res, "the atlas holds brush, bucket, eraser and trash and each tool icon has opaque pixels",
		bad.is_empty(), ", ".join(bad))
	await _retire(host, painter)


static func _case_centred(res: Dictionary, host: Node) -> void:
	var stage: Control = Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(stage)
	stage.position = Vector2.ZERO
	stage.size = Vector2(1280.0, 720.0)
	var painter: LogoPainter = (load(PAINTER_SCENE) as PackedScene).instantiate()
	stage.add_child(painter)
	await TestFixtures.frames(host, 2)
	var small: Vector2 = painter.get_global_rect().get_center() - stage.get_global_rect().get_center()
	stage.size = Vector2(1920.0, 1080.0)
	await TestFixtures.frames(host, 2)
	var large: Vector2 = painter.get_global_rect().get_center() - stage.get_global_rect().get_center()
	TestFixtures.check(res, "the painter centres in a full-rect parent and stays centred when the parent grows",
		small.length() < 0.5 and large.length() < 0.5, "off %s then %s" % [small, large])
	await _retire(host, stage)
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	var layer: CanvasLayer = CanvasLayer.new()
	host.add_child(layer)
	var floating: LogoPainter = (load(PAINTER_SCENE) as PackedScene).instantiate()
	layer.add_child(floating)
	var seen: Array[String] = []
	var centred: bool = true
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		window.size = screen
		await TestFixtures.frames(host, 2)
		var scale: float = window.get_final_transform().x.x
		var off: Vector2 = floating.get_global_rect().get_center() - window.get_visible_rect().get_center()
		centred = centred and off.length() < 0.5 and is_equal_approx(scale, float(screen.x) / 1280.0)
		seen.append("%s scale %s off %s" % [screen, scale, off])
	window.size = kept
	TestFixtures.check(res, "the painter centres in the viewport under a canvas layer at 1280x720 and at 3840x2160 scale 3",
		centred, ", ".join(seen))
	await _retire(host, layer)


static func _case_reveal(res: Dictionary, host: Node) -> void:
	var reveal: LogoReveal = (load(REVEAL_SCENE) as PackedScene).instantiate()
	host.add_child(reveal)
	reveal.set_identity("Iron Lanterns", _pattern())
	await TestFixtures.frames(host, 2)
	var logo: TextureRect = reveal.get_node(reveal.logo_path)
	var outer: Control = reveal.get_node(reveal.outer_path)
	var outer_box: StyleBoxFlat = outer.get_theme_stylebox("panel") as StyleBoxFlat
	var inner_box: StyleBoxFlat = (reveal.get_node(reveal.inner_path) as Control).get_theme_stylebox("panel") as StyleBoxFlat
	TestFixtures.check(res, "the reveal logo is 224 px inside a 4 px and an 8 px frame",
		logo.size == Vector2(224.0, 224.0) and logo.texture != null and logo.texture.get_width() == 224
		and outer_box != null and inner_box != null and outer_box.border_width_left == 8
		and inner_box.border_width_left == 4 and logo.global_position - outer.global_position == Vector2(12.0, 12.0)
		and outer.size == Vector2(248.0, 248.0), "logo %s outer %s" % [logo.size, outer.size])
	TestFixtures.check(res, "the reveal shows the guild name and no buttons",
		(reveal.get_node(reveal.name_path) as Label).text == "Iron Lanterns"
		and reveal.find_children("*", "BaseButton", true, false).is_empty(), "")
	reveal.set_identity("Iron Lanterns", PackedByteArray())
	TestFixtures.check(res, "a pixel array that is not a full logo leaves the frame empty", logo.texture == null, "")
	await _retire(host, reveal)
