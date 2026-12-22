class_name TreeLevelDialog extends PanelContainer

#The 400 by 400 popover of one tree block: the owned level, the cost lines of the next one, the meter, and one
#row per level. Plus asks for a raise and minus for a lower through signals; the owner answers a refusal with
#refuse(), which plays the reject state and prints the reason. The rows are built in code, so the scene file holds
#nothing but the root.

signal raise_requested(id: String)
signal lower_requested(id: String)
signal link_pressed
#cue is summon, dismiss, step (value = owned share), or refuse.
signal sound(cue: StringName, control: Control, value: float)

const BOX: Vector2 = Vector2(400.0, 400.0)
const MARGIN: float = 8.0
const PAD_SIDE: int = 16
const PAD_TOP: int = 14
const PAD_BOTTOM: int = 12
const GAP: int = 10
const REJECT_MS: int = 420
const BAR_UP: float = 0.6
const BAR_DOWN: float = 0.45
const PLUS_POP: float = 0.5
const MINUS_POP: float = 0.35
const REJECT_FX: float = 0.4
const FLASH_COUNT: int = 3
const FLASH_SCALE: float = 1.2
const GLOW: Color = Color(1.4, 1.4, 1.4, 1.0)
const FLASH_SECONDS: float = REJECT_MS / 1000.0
#A held plus or minus steps once on the press, waits HOLD_DELAY seconds, then steps HOLD_RATE times a second.
const HOLD_DELAY: float = 0.35
const HOLD_RATE: float = 6.0
const BUTTON_BOX: Vector2 = Vector2(56.0, 56.0)
#The X sits this far in from the box's top right corner, past its outline ring.
const CLOSE_INSET: float = 6.0
const CHUNK_H: float = 18.0
const CHUNK_GAP: float = 4.0
const BAR_PAD: float = 4.0
const BEVEL: float = 3.0
const ROW_ICON: float = 38.0
const STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_dialog.tres")
const HAVE_STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_row_have.tres")
const NEXT_STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_row_next.tres")
const LOCKED_STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_row_locked.tres")
const HEAD_FONT: FontVariation = GuiStyle.SILK
const BOLD_FONT: FontVariation = GuiStyle.SILK_BOLD
const BODY_FONT: FontVariation = GuiStyle.BODY
const INK: Color = GuiColors.INK
const HEAD_COLOR: Color = GuiColors.SKY
const NAME_COLOR: Color = GuiColors.ORANGE
const CREAM: Color = GuiColors.CREAM
const GREEN: Color = GuiColors.GREEN
const RED: Color = GuiColors.RED
const NEXT_TEXT: Color = GuiColors.PALE_SKY
const LOCKED_TEXT: Color = GuiColors.MUTED
const LOCKED_LABEL: Color = GuiColors.LOCK_RING
const PLUS_BG: Color = GuiColors.GREEN
const PLUS_BG_MAX: Color = GuiColors.LOCKED_BG
const MINUS_BG: Color = GuiColors.RED
const GLYPH_SCALE: int = 1
const CONFIRM_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/ConfirmDialog.tscn")
const PLAIN_COLOR: Color = GuiColors.CREAM

var model: UpgradeTreeModel = null

var _id: String = ""
var _rej_until: int = 0
var _rej_kind: String = ""
var _reason: String = ""
var _sweep: PackedFloat32Array = PackedFloat32Array()
var _name: Label = null
var _desc: Label = null
var _tier_label: Label = null
var _bar: Control = null
var _minus: Button = null
var _plus: Button = null
var _costs: VBoxContainer = null
var _meter: Label = null
var _meter_line: HBoxContainer = null
var _meter_tag: Label = null
var _head: Label = null
var _plain: VBoxContainer = null
var _confirm: ConfirmDialog = null
var _confirm_id: String = ""
var _in_use: Label = null
var _rows: VBoxContainer = null
var _link: BevelButton = null
var _close: Button = null
var _rows_dirty: bool = false
var _want_tier: int = 0
var _hold_dir: int = 0
var _hold_time: float = 0.0
var _hold_carry: float = 0.0
var _flash_left: float = 0.0
var _refused: bool = false
var _press_kind: String = "up"


func _ready() -> void:
	custom_minimum_size = BOX
	size = BOX
	add_theme_stylebox_override("panel", STYLE)
	_build()
	resized.connect(_keep_in_band)
	minimum_size_changed.connect(_fit_box, CONNECT_DEFERRED)
	resized.connect(_fit_box, CONNECT_DEFERRED)
	model.changed.connect(_on_changed)
	if model.pulse != null:
		model.pulse.pulse.connect(_on_pulse)
	set_process(false)
	hide()


#Opens the popover on one block at a frame position; the caller has already clamped it.
func open_for(id: String, at: Vector2 = Vector2(440.0, 160.0)) -> void:
	if not model.def.has_upgrade(id):
		return
	_id = id
	_rej_until = 0
	_rej_kind = ""
	_reason = ""
	_flash_left = 0.0
	_apply_flash()
	position = at
	refresh()
	if not visible:
		sound.emit(&"summon", self, 0.0)
	show()
	size = BOX
	_keep_in_band()
	GuiFrameStack.push(self)


func close() -> void:
	if _confirm != null and _confirm.is_open():
		_confirm.close()
	_flash_left = 0.0
	_apply_flash()
	hold_end()
	_rej_until = 0
	_rej_kind = ""
	_reason = ""
	if visible:
		sound.emit(&"dismiss", self, 0.0)
	hide()
	GuiFrameStack.remove(self)


func _exit_tree() -> void:
	hold_end()
	GuiFrameStack.remove(self)


#Hiding a held button drops its press without a button_up, so the hold stops with the popover.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		hold_end()


#Esc closes this popover only while it is the top frame of the stack.
func _unhandled_input(event: InputEvent) -> void:
	if GuiFrameStack.consume_escape(self, event):
		close()


#A left press outside the popover closes it. The press is not accepted, so a click on another
#block still reaches that block and opens its popover.
func _input(event: InputEvent) -> void:
	if not is_open() or is_confirming():
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not get_global_rect().has_point(click.position):
		close()


func press_close() -> void:
	close()


func close_button() -> Button:
	return _close


#The band is the viewport above the bottom bar; the whole box stays inside it wherever it opens.
func band_rect() -> Rect2:
	var view: Vector2 = get_viewport_rect().size
	return Rect2(Vector2.ZERO, Vector2(view.x, GuiFrameStack.band_height(view.y)))


#A wrapped label measured before its width settles grows the box; the box goes back to BOX after.
func _fit_box() -> void:
	if not visible or not is_inside_tree():
		return
	if not size.is_equal_approx(BOX):
		size = BOX
	_keep_in_band()


func _keep_in_band() -> void:
	if not visible or not is_inside_tree():
		return
	var band: Rect2 = band_rect()
	#A wrapped label can stretch the box for a frame before _fit_box; the clamp uses the settled BOX.
	var rect: Rect2 = Rect2(global_position, BOX)
	var x: float = clampf(rect.position.x, band.position.x, maxf(band.position.x, band.end.x - rect.size.x))
	var y: float = clampf(rect.position.y, band.position.y, maxf(band.position.y, band.end.y - rect.size.y))
	if not is_equal_approx(x, rect.position.x) or not is_equal_approx(y, rect.position.y):
		global_position = Vector2(x, y)


func press_plus() -> void:
	_press(1)


func press_minus() -> void:
	_press(-1)


#One step up for dir 1 or down for dir -1. The owner answers through refuse() during the request; a step it
#does not refuse plays the step fx.
func _press(dir: int) -> void:
	if _id == "":
		return
	var up: bool = dir > 0
	var kind: String = "up" if up else "down"
	var s: TreeNodeState = model.node(_id)
	if up and not s.confirm.is_empty() and s.can_raise:
		_reason = ""
		hold_end()
		_ask_confirm()
		return
	_reason = ""
	if not _request(_id, kind):
		return
	_play(kind)
	sound.emit(&"step", self, upgrade_ratio())


#Sends the raise or lower request; false when the owner refused it.
func _request(id: String, kind: String) -> bool:
	_refused = false
	_press_kind = kind
	if kind == "up":
		raise_requested.emit(id)
	else:
		lower_requested.emit(id)
	_press_kind = "up"
	return not _refused


#The owner's answer to a refused request: the reason prints, the button shakes, and flash pulses the meter.
func refuse(reason: String, flash: bool = false) -> void:
	_refused = true
	_reason = reason
	_reject(_press_kind, flash)


#The confirm the block state names, over the popover; the right button raises and closes both, the left only
#the confirm.
func _ask_confirm() -> void:
	var ask: Dictionary = model.node(_id).confirm
	if _confirm == null:
		_confirm = CONFIRM_SCENE.instantiate() as ConfirmDialog
		_confirm.name = "Confirm"
		add_child(_confirm)
		_confirm.chosen.connect(_on_confirm_chosen)
	_confirm_id = _id
	var rows: Array[Dictionary] = []
	rows.assign(ask.get("rows", []))
	var labels: Array[String] = []
	labels.assign(ask.get("labels", []))
	var kinds: Array[int] = [ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.GO]
	_confirm.ask_recap(String(ask.get("title", "")), String(ask.get("body", "")), [], rows, labels,
		ConfirmDialog.Severity.ORANGE, kinds)


func _on_confirm_chosen(index: int) -> void:
	if index != 1 or _confirm_id == "":
		return
	if _request(_confirm_id, "up"):
		sound.emit(&"step", self, upgrade_ratio())
		close()


func confirm_dialog() -> ConfirmDialog:
	return _confirm


func is_confirming() -> bool:
	return _confirm != null and _confirm.is_open()


#A press steps once right away and arms the repeat; a refused first step leaves nothing armed.
func hold_begin(dir: int) -> void:
	_hold_dir = signi(dir)
	_hold_time = 0.0
	_hold_carry = 0.0
	_hold_step()
	set_process(_hold_dir != 0 or is_flashing())


func hold_end() -> void:
	_hold_dir = 0
	_hold_time = 0.0
	_hold_carry = 0.0
	set_process(is_flashing())


func is_holding() -> bool:
	return _hold_dir != 0


#One slice of a held button: nothing before HOLD_DELAY, then one step per 1 / HOLD_RATE seconds.
func step_hold(delta: float) -> void:
	if _hold_dir == 0:
		return
	var before: float = _hold_time
	_hold_time += delta
	if _hold_time < HOLD_DELAY:
		return
	_hold_carry += (_hold_time - maxf(before, HOLD_DELAY)) * HOLD_RATE
	while _hold_carry >= 1.0 and _hold_dir != 0:
		_hold_carry -= 1.0
		_hold_step()


func _hold_step() -> void:
	if _hold_dir > 0:
		press_plus()
	elif _hold_dir < 0:
		press_minus()


func _process(delta: float) -> void:
	step_hold(delta)
	step_flash(delta)
	if _hold_dir == 0 and not is_flashing():
		set_process(false)


#The meter value pulses FLASH_COUNT times inside the refusal window when a refusal asks for the flash.
func is_flashing() -> bool:
	return _flash_left > 0.0


func flash_phase() -> float:
	if not is_flashing():
		return 0.0
	return fmod((1.0 - _flash_left / FLASH_SECONDS) * float(FLASH_COUNT), 1.0)


func flash_scale() -> float:
	return 1.0 + (FLASH_SCALE - 1.0) * sin(PI * flash_phase())


func flash_glow() -> Color:
	return Color.WHITE.lerp(GLOW, sin(PI * flash_phase()))


func step_flash(seconds: float) -> void:
	if not is_flashing():
		return
	_flash_left = maxf(0.0, _flash_left - maxf(0.0, seconds))
	_apply_flash()
	if not is_flashing():
		_meter.add_theme_color_override("font_color", meter_color())


func meter_scale() -> float:
	return _meter.scale.x


func meter_glow() -> Color:
	return _meter.modulate


func _apply_flash() -> void:
	if _meter == null:
		return
	_meter.scale = Vector2.ONE * flash_scale()
	_meter.modulate = flash_glow()


func press_link() -> void:
	link_pressed.emit()


func link_button() -> BevelButton:
	return _link


#The plus and minus buttons, which make no click of their own: the step cue speaks for them.
func quiet_buttons() -> Array[Button]:
	return [_plus, _minus]


func upgrade_id() -> String:
	return _id


func is_open() -> bool:
	return visible


func is_rejecting() -> bool:
	return Time.get_ticks_msec() < _rej_until


func reject_kind() -> String:
	return _rej_kind if is_rejecting() else ""


func reason_text() -> String:
	return _reason


func tier() -> int:
	return model.node(_id).level


func max_tier() -> int:
	return model.node(_id).max_level


func is_max() -> bool:
	return tier() >= max_tier()


func upgrade_ratio() -> float:
	return float(tier()) / float(maxi(1, max_tier()))


func tier_label_text() -> String:
	var line: String = model.node(_id).level_line
	if line != "":
		return line
	return str(tier()) + " / " + str(max_tier())


#The plain lines shown in place of the cost lines; empty while the cost lines show.
func plain_texts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for child: Node in _plain.get_children():
		if (child as Label).visible:
			out.append((child as Label).text)
	return out


func minus_visible() -> bool:
	return _minus.visible


#The amount of one shown cost line by its key; "" while that line is hidden or missing.
func line_text(key: String) -> String:
	var line: NotesLabel = cost_line(key)
	return "" if line == null or not line.visible else line.value_text()


func cost_line(key: String) -> NotesLabel:
	return _costs.get_node_or_null(NodePath(key)) as NotesLabel


func meter_color() -> Color:
	return RED if is_flashing() else model.meter_color


func meter_text() -> String:
	return _meter.text


#The line that names what holds a level in place.
func in_use_text() -> String:
	return model.node(_id).in_use_text


func row_count() -> int:
	return _rows.get_child_count()


#Where one tier row sits inside the scrolled list.
func row_offset(i: int) -> int:
	if i < 0 or i >= _rows.get_child_count():
		return 0
	var row: Control = _rows.get_child(i) as Control
	if row == null:
		return 0
	return int(row.position.y)


#How far the level list is scrolled right now.
func tier_scroll() -> int:
	var scroll: ScrollContainer = _rows.get_parent() as ScrollContainer
	if scroll == null:
		return 0
	return scroll.scroll_vertical


#Brings one level row into view; a deep link asks for the level it wants. Rows added
#this frame carry no offset yet, so the scroll waits for the sort that lays them out.
func scroll_to_tier(wanted: int) -> void:
	if _rows.get_child_count() == 0:
		return
	if _rows_dirty:
		_want_tier = wanted
		return
	_apply_scroll(wanted)


#The sort signal arrives before the box places its rows, so the scroll is applied once the
#frame has laid them out and row.position.y is the offset the list really uses.
func _on_rows_sorted() -> void:
	_rows_dirty = false
	var wanted: int = _want_tier
	_want_tier = 0
	if wanted > 0 and is_inside_tree():
		_apply_scroll.call_deferred(wanted)


func _apply_scroll(wanted: int) -> void:
	var scroll: ScrollContainer = _rows.get_parent() as ScrollContainer
	if scroll == null or _rows.get_child_count() == 0:
		return
	var index: int = clampi(wanted - 1, 0, _rows.get_child_count() - 1)
	var row: Control = _rows.get_child(index) as Control
	if row == null:
		return
	scroll.set_deferred("scroll_vertical", int(row.position.y))


#"have" below the owned level, "next" on the one for sale, "locked" above it.
func row_state(i: int) -> String:
	if i < tier():
		return "have"
	if i == tier():
		return "next"
	return "locked"


func row_label(i: int) -> String:
	if row_state(i) == "next":
		return model.def.next_label
	return node_def().row_label(i + 1)


func row_text(i: int) -> String:
	return node_def().level_text(i + 1)


func node_def() -> TreeNodeDef:
	var n: TreeNodeDef = null if model == null else model.def.node(_id)
	return TreeNodeDef.new() if n == null else n


func row_label_color(i: int) -> Color:
	var state: String = row_state(i)
	if state == "next":
		return NAME_COLOR
	if state == "locked":
		return LOCKED_LABEL
	return GuiColors.tier_color(i, max_tier())


func row_text_color(i: int) -> Color:
	var state: String = row_state(i)
	if state == "have":
		return CREAM
	if state == "next":
		return NEXT_TEXT
	return LOCKED_TEXT


func row_style(i: int) -> StyleBox:
	var state: String = row_state(i)
	if state == "have":
		return HAVE_STYLE
	if state == "next":
		return NEXT_STYLE
	return LOCKED_STYLE


#Brightness of one chunk: flat until the block is maxed, then the left to right sweep of the tree clock.
func chunk_glow(i: int) -> float:
	if not is_max():
		return 1.0
	return 1.0 if model.pulse == null else model.pulse.sweep_of(_sweep, i)


func refresh() -> void:
	if _id == "":
		return
	var top: int = max_tier()
	var maxed: bool = is_max()
	var s: TreeNodeState = model.node(_id)
	_head.text = model.def.dialog_head
	_close.tooltip_text = model.def.close_tip
	_link.text = model.def.link_label
	_meter_tag.text = model.def.meter_label
	_name.text = node_def().title
	_desc.text = node_def().desc
	_tier_label.text = tier_label_text()
	_meter.text = model.meter_text
	_meter.add_theme_color_override("font_color", meter_color())
	var plain: PackedStringArray = s.plain_lines
	var costs: Array[Dictionary] = []
	if plain.is_empty():
		costs = s.cost_lines
	_fill_costs(costs)
	_fill_plain(plain)
	_meter_line.visible = plain.is_empty() and model.def.meter_label != ""
	_minus.visible = model.def.lowers
	_in_use.text = in_use_text()
	_in_use.visible = _in_use.text != ""
	_plus.modulate = Color.WHITE
	_minus.modulate = Color.WHITE
	_plus.add_theme_color_override("font_color", INK)
	_minus.add_theme_color_override("font_color", INK)
	_tint(_plus, PLUS_BG_MAX if maxed else PLUS_BG)
	_tint(_minus, MINUS_BG)
	_link.visible = model.link_shown
	_fill_rows(top)
	_bar.queue_redraw()


func _on_changed() -> void:
	if visible:
		refresh()


func _on_pulse(_g: float, sweep: PackedFloat32Array) -> void:
	if not visible or not is_max():
		return
	_sweep = sweep
	_bar.queue_redraw()


func _play(kind: String) -> void:
	_rej_until = 0
	_rej_kind = ""
	_flash_left = 0.0
	_apply_flash()
	refresh()
	var seconds: float = BAR_UP if kind == "up" else BAR_DOWN
	var tween: Tween = create_tween()
	tween.tween_property(_bar, "modulate", GLOW, seconds * 0.25)
	tween.tween_property(_bar, "modulate", Color.WHITE, seconds * 0.75)
	var node: Button = _plus if kind == "up" else _minus
	var pop: float = PLUS_POP if kind == "up" else MINUS_POP
	var bump: Tween = create_tween()
	bump.tween_property(node, "modulate", Color(1.3, 1.3, 1.3, 1.0), pop * 0.3)
	bump.tween_property(node, "modulate", Color.WHITE, pop * 0.7)


func _reject(kind: String, flash: bool = false) -> void:
	hold_end()
	_rej_kind = kind
	_rej_until = Time.get_ticks_msec() + REJECT_MS
	_flash_left = FLASH_SECONDS if kind == "up" and flash else 0.0
	_apply_flash()
	set_process(is_flashing())
	refresh()
	sound.emit(&"refuse", self, 0.0)
	var node: Button = _plus if kind == "up" else _minus
	var tween: Tween = create_tween()
	tween.tween_property(node, "modulate", RED, REJECT_FX * 0.5)
	tween.tween_property(node, "modulate", Color.WHITE, REJECT_FX * 0.5)


func _fill_rows(top: int) -> void:
	while _rows.get_child_count() > top:
		var extra: Node = _rows.get_child(_rows.get_child_count() - 1)
		_rows.remove_child(extra)
		extra.queue_free()
		_rows_dirty = true
	while _rows.get_child_count() < top:
		_rows.add_child(_new_row())
		_rows_dirty = true
	for i: int in top:
		var row: PanelContainer = _rows.get_child(i) as PanelContainer
		row.add_theme_stylebox_override("panel", row_style(i))
		var icon: IconRect = row.get_node("Line/Icon") as IconRect
		var c: Color = row_label_color(i)
		icon.set_id(node_def().icon_id, 2)
		icon.tint = Color(c.r, c.g, c.b, 0.5 if row_state(i) == "next" else 1.0)
		var label: Label = row.get_node("Line/Text/Label") as Label
		label.text = row_label(i)
		label.add_theme_color_override("font_color", row_label_color(i))
		var body: Label = row.get_node("Line/Text/Body") as Label
		body.text = row_text(i)
		body.add_theme_color_override("font_color", row_text_color(i))


#One NotesLabel per cost line, named by its key; lines missing from the list hide.
func _fill_costs(lines: Array[Dictionary]) -> void:
	var shown: Dictionary = {}
	for row: Dictionary in lines:
		var key: String = String(row.get("key", "Line"))
		var line: NotesLabel = cost_line(key)
		if line == null:
			line = _make_cost_line(key, int(row.get("size", 12)), row.get("color", CREAM), "")
			_costs.add_child(line)
		line.font_size = int(row.get("size", 12))
		line.value_color = row.get("color", CREAM)
		line.text_override = String(row.get("text", ""))
		line.prefix = String(row.get("prefix", ""))
		line.suffix = String(row.get("suffix", ""))
		line.visible = true
		_costs.move_child(line, shown.size())
		shown[key] = true
	for child: Node in _costs.get_children():
		if not shown.has(String(child.name)):
			(child as Control).visible = false
	_costs.visible = not shown.is_empty()


func _fill_plain(lines: PackedStringArray) -> void:
	_plain.visible = not lines.is_empty()
	while _plain.get_child_count() < lines.size():
		var line: Label = GuiStyle.label("", BOLD_FONT, 12, PLAIN_COLOR, "Line")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_plain.add_child(line)
	for i: int in _plain.get_child_count():
		var label: Label = _plain.get_child(i) as Label
		label.visible = i < lines.size()
		label.text = lines[i] if i < lines.size() else ""


func _new_row() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_ICON)
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Line"
	line.add_theme_constant_override("separation", 8)
	row.add_child(line)
	var icon: IconRect = IconRect.new()
	icon.name = "Icon"
	icon.pixel_scale = 2
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.add_child(icon)
	var text: VBoxContainer = VBoxContainer.new()
	text.name = "Text"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 4)
	line.add_child(text)
	text.add_child(GuiStyle.label("", BOLD_FONT, 10, CREAM, "Label"))
	var body: Label = GuiStyle.label("", BODY_FONT, 12, CREAM, "Body")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(body)
	return row


func _build() -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.name = "Pad"
	pad.add_theme_constant_override("margin_left", PAD_SIDE)
	pad.add_theme_constant_override("margin_right", PAD_SIDE)
	pad.add_theme_constant_override("margin_top", PAD_TOP)
	pad.add_theme_constant_override("margin_bottom", PAD_BOTTOM)
	add_child(pad)
	var col: VBoxContainer = VBoxContainer.new()
	col.name = "Col"
	col.add_theme_constant_override("separation", GAP)
	pad.add_child(col)
	_head = GuiStyle.label("", HEAD_FONT, 8, HEAD_COLOR, "Head")
	col.add_child(_head)
	_name = GuiStyle.label("", BOLD_FONT, 14, NAME_COLOR, "Name")
	col.add_child(_name)
	_desc = GuiStyle.label("", BODY_FONT, 12, HEAD_COLOR, "Desc")
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_desc)
	_tier_label = GuiStyle.label("", BOLD_FONT, 11, CREAM, "TierLabel")
	col.add_child(_tier_label)
	_bar = Control.new()
	_bar.name = "Bar"
	_bar.custom_minimum_size = Vector2(0.0, CHUNK_H + BAR_PAD * 2.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	col.add_child(_bar)
	col.add_child(_controls())
	_in_use = GuiStyle.label("", BODY_FONT, 13, RED, "InUse")
	_in_use.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_in_use)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Tiers"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	_rows.sort_children.connect(_on_rows_sorted)
	_link = _nav_button("Link", "", 11)
	_link.pressed.connect(press_link)
	col.add_child(_link)
	_close = CloseX.make(CloseX.SCALE_WINDOW)
	_close.name = "CloseX"
	_close.pressed.connect(press_close)
	CloseX.pin(_close, self, CloseX.SCALE_WINDOW, CLOSE_INSET)


func _controls() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Controls"
	line.add_theme_constant_override("separation", GAP)
	_minus = _button("Minus", "minus", MINUS_BG)
	_minus.custom_minimum_size = BUTTON_BOX
	_minus.button_down.connect(hold_begin.bind(-1))
	_minus.button_up.connect(hold_end)
	line.add_child(_minus)
	#A plain Control reports no child minimum, so a long cost line clips instead of widening the box.
	var clip: Control = Control.new()
	clip.name = "Clip"
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip.custom_minimum_size = Vector2(0.0, BUTTON_BOX.y)
	line.add_child(clip)
	var middle: VBoxContainer = VBoxContainer.new()
	middle.name = "Middle"
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override("separation", 6)
	clip.add_child(middle)
	_costs = VBoxContainer.new()
	_costs.name = "Costs"
	_costs.add_theme_constant_override("separation", 6)
	middle.add_child(_costs)
	_plain = VBoxContainer.new()
	_plain.name = "Plain"
	_plain.add_theme_constant_override("separation", 4)
	_plain.visible = false
	middle.add_child(_plain)
	_meter_line = HBoxContainer.new()
	_meter_line.name = "Meter"
	_meter_line.add_theme_constant_override("separation", 6)
	middle.add_child(_meter_line)
	_meter_tag = GuiStyle.label("", HEAD_FONT, 9, HEAD_COLOR, "Tag")
	_meter_line.add_child(_meter_tag)
	_meter = GuiStyle.label("", BOLD_FONT, 11, GREEN, "Value")
	_meter.pivot_offset_ratio = Vector2(0.5, 0.5)
	_meter_line.add_child(_meter)
	_plus = _button("Plus", "plus", PLUS_BG)
	_plus.custom_minimum_size = BUTTON_BOX
	_plus.button_down.connect(hold_begin.bind(1))
	_plus.button_up.connect(hold_end)
	line.add_child(_plus)
	return line


func _draw_bar() -> void:
	var top: int = max_tier()
	if top <= 0:
		return
	var box: Rect2 = Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_rect(box, INK)
	var span: float = _bar.size.x - BAR_PAD * 2.0 - CHUNK_GAP * float(top - 1)
	var width: float = maxf(2.0, span / float(top))
	for i: int in top:
		var at: Vector2 = Vector2(BAR_PAD + (width + CHUNK_GAP) * float(i), BAR_PAD)
		var cell: Rect2 = Rect2(at, Vector2(width, CHUNK_H))
		var on: bool = i < tier()
		var body: Color = TreeNodeTile.chunk_color(i, tier(), top)
		var hi: Color = body.lightened(0.4) if on else TreeNodeTile.CHUNK_HI
		var lo: Color = body.darkened(0.35) if on else TreeNodeTile.CHUNK_LO
		var k: float = chunk_glow(i)
		_bar.draw_rect(cell, GuiColors.brighter(body, k))
		_bar.draw_rect(Rect2(at, Vector2(width, BEVEL)), GuiColors.brighter(hi, k))
		_bar.draw_rect(Rect2(at + Vector2(0.0, CHUNK_H - BEVEL), Vector2(width, BEVEL)),
			GuiColors.brighter(lo, k))


#One cost line in bold: an amount, the notes tile and the suffix.
func _make_cost_line(label: String, size_px: int, tint: Color, suffix: String) -> NotesLabel:
	var line: NotesLabel = GuiStyle.notes(0, size_px, tint)
	line.name = label
	line.separation = 2
	line.glyph_scale = GLYPH_SCALE
	line.suffix = suffix
	return line


#The link button: the shared BevelButton scene in the blue kind.
func _nav_button(label: String, text: String, size_px: int) -> BevelButton:
	var out: BevelButton = BevelButton.make(text, &"blue")
	out.name = label
	out.add_theme_font_override("font", BOLD_FONT)
	out.add_theme_font_size_override("font_size", size_px)
	return out


func _button(label: String, id: String, bg: Color) -> Button:
	var out: Button = Button.new()
	out.name = label
	out.text = ""
	out.expand_icon = false
	out.icon = Icons.baked(id, 2, Icons.MODE_PLAIN, true)
	out.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.add_theme_color_override("icon_normal_color", GuiColors.CREAM)
	out.add_theme_color_override("icon_hover_color", Color.WHITE)
	out.add_theme_color_override("icon_pressed_color", GuiColors.INK)
	out.add_theme_color_override("icon_disabled_color", GuiColors.MUTED)
	_tint(out, bg)
	return out


func _tint(node: Button, tint: Color) -> void:
	GuiStyle.set_all_boxes(node, GuiStyle.flat(tint, 2, INK), [&"normal", &"hover", &"pressed", &"disabled"])
