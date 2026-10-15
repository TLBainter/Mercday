@tool
class_name PoolColorPage extends PoolPage

#The palette groups, one foldable section each. A swatch stands for a fold of near-identical rows (PaletteFolds);
#its tick and weight write color_weights[group][row] for every row of the fold. Equipment 1-5 share the common
#palette and custom colors; traditions show them only. The custom color picker is a panel drawn in the page.

const SHARED_GROUPS: Array[String] = ["skin", "hair", "eyes", "eye_white"]
const GROUPS: Array[String] = ["skin", "hair", "eyes", "eye_white", "equip1", "equip2", "equip3", "equip4", "equip5"]
#Section titles that differ from the capitalized group name.
const TITLES: Dictionary = {"eyes": "Pupil", "eye_white": "Eye Whites", "equip1": "Equipment 1",
	"equip2": "Equipment 2", "equip3": "Equipment 3", "equip4": "Equipment 4", "equip5": "Equipment 5"}
const TRADITION_GROUPS: Array[String] = CharacterParts.EQUIP_GROUPS
const OPEN_GROUP: String = "skin"
const SWATCH: Vector2 = Vector2(28, 28)
const SWATCH_INSET: float = 3.0
const CELL_WIDTH: float = 120.0
const CELL_GAP: int = 8
const DEFAULT_CUSTOM: Color = Color(0.5, 0.5, 0.5)
const PANEL_VARIATION: StringName = &"SubWindowPanel"

var _sections: Dictionary = {}
var _bodies: Dictionary = {}
var _folds: Dictionary = {}
var _checks: Dictionary = {}
var _sliders: Dictionary = {}
var _shown: Array[String] = GROUPS
#group -> Color the picker last held for that group.
var _pending: Dictionary = {}
var _pick_buttons: Dictionary = {}
var _pick_fills: Dictionary = {}
var _picker_panel: PanelContainer = null
var _picker: ColorPicker = null
var _catcher: Control = null
var _picker_group: String = ""


func show_groups(groups: Array[String]) -> void:
	_shown = groups
	for group: String in _sections:
		(_sections[group] as Control).visible = group in _shown


func folds(group: String) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	out.assign(_folds.get(group, []))
	return out


func section_title(group: String) -> String:
	var section: FoldableContainer = _sections.get(group) as FoldableContainer
	return section.title if section != null else ""


func section_visible(group: String) -> bool:
	var section: Control = _sections.get(group) as Control
	return section != null and section.visible


func set_fold_ticked(group: String, fold: int, on: bool) -> void:
	((_checks[group] as Array)[fold] as CheckBox).button_pressed = on


func add_custom(group: String, color: Color) -> Error:
	var palette: String = CharacterParts.palette_group(group)
	var colors: PackedColorArray = CharacterParts.custom_colors(palette).duplicate()
	colors.append(color)
	return _save_custom(palette, colors)


#Only the bound profile's row weights are erased and re-indexed, in every group on the palette; other profiles are
#not touched.
func remove_custom(group: String, index: int) -> Error:
	var palette: String = CharacterParts.palette_group(group)
	var colors: PackedColorArray = CharacterParts.custom_colors(palette).duplicate()
	if index < 0 or index >= colors.size():
		return ERR_INVALID_PARAMETER
	var row: int = CharacterParts.base_rows(palette) + index
	colors.remove_at(index)
	var changed: bool = false
	if profile != null:
		for g: String in _sharing(palette):
			changed = _drop_row(g, row) or changed
	var err: Error = _save_custom(palette, colors)
	if changed:
		edited.emit()
	return err


func open_picker(group: String) -> void:
	ensure_built()
	_picker_group = group
	_picker.color = _pending.get(group, DEFAULT_CUSTOM)
	if _picker_panel.theme_type_variation.is_empty() and _picker_panel.has_theme_stylebox(&"panel", PANEL_VARIATION):
		_picker_panel.theme_type_variation = PANEL_VARIATION
	_catcher.show()
	_picker_panel.show()
	_place_picker(_pick_buttons.get(group) as Control)


func picker_open() -> bool:
	return _picker_panel != null and _picker_panel.visible


func picker_color() -> Color:
	return _picker.color if _picker != null else DEFAULT_CUSTOM


func set_picker_color(c: Color) -> void:
	if _picker == null:
		return
	_picker.color = c
	_on_picker_color(c)


func confirm_picker() -> void:
	if not picker_open():
		return
	var group: String = _picker_group
	var color: Color = _picker.color
	cancel_picker()
	var err: Error = add_custom(group, color)
	if err != OK:
		push_warning("PoolColorPage: saving custom colors failed (%s)" % error_string(err))


func cancel_picker() -> void:
	if _picker_panel == null:
		return
	_picker_panel.hide()
	_catcher.hide()


#The groups that read the palette, plus the palette itself so stale weights on it are re-indexed too.
func _sharing(palette: String) -> Array[String]:
	var out: Array[String] = []
	for g: String in GROUPS:
		if CharacterParts.palette_group(g) == palette:
			out.append(g)
	if not out.has(palette):
		out.append(palette)
	return out


func _drop_row(group: String, row: int) -> bool:
	if not profile.color_weights.has(group):
		return false
	var old: Dictionary = profile.color_weights[group]
	var shifted: Dictionary = {}
	var changed: bool = false
	for key: Variant in old:
		var r: int = int(key)
		if r < row:
			shifted[r] = old[key]
			continue
		changed = true
		if r > row:
			shifted[r - 1] = old[key]
	if shifted.is_empty():
		profile.color_weights.erase(group)
	else:
		profile.color_weights[group] = shifted
	return changed


func _build() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(column)
	for group: String in GROUPS:
		var section := FoldableContainer.new()
		section.folded = group != OPEN_GROUP
		column.add_child(section)
		_sections[group] = section
		var body := VBoxContainer.new()
		section.add_child(body)
		_bodies[group] = body
		_fill(group)
	_build_picker()
	show_groups(_shown)


#The catcher goes in first so the panel draws and takes input above it.
func _build_picker() -> void:
	_catcher = Control.new()
	_catcher.top_level = true
	_catcher.mouse_filter = MOUSE_FILTER_STOP
	_catcher.gui_input.connect(_on_catcher_input)
	_catcher.hide()
	add_child(_catcher)
	_picker_panel = PanelContainer.new()
	_picker_panel.top_level = true
	_picker_panel.hide()
	add_child(_picker_panel)
	var box := VBoxContainer.new()
	_picker_panel.add_child(box)
	_picker = ColorPicker.new()
	_picker.edit_alpha = false
	_picker.presets_visible = false
	_picker.sampler_visible = false
	_picker.color = DEFAULT_CUSTOM
	_picker.color_changed.connect(_on_picker_color)
	box.add_child(_picker)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	row.add_child(button("Cancel", cancel_picker))
	row.add_child(button("Add", confirm_picker))


func _place_picker(anchor: Control) -> void:
	if not is_inside_tree():
		return
	var view: Rect2 = get_viewport_rect()
	_catcher.position = view.position
	_catcher.size = view.size
	_picker_panel.reset_size()
	var panel_size: Vector2 = _picker_panel.get_combined_minimum_size()
	var at: Vector2 = view.position
	if anchor != null and anchor.is_inside_tree():
		var rect: Rect2 = anchor.get_global_rect()
		at = Vector2(rect.position.x, rect.end.y)
	at.x = clampf(at.x, view.position.x, maxf(view.position.x, view.end.x - panel_size.x))
	at.y = clampf(at.y, view.position.y, maxf(view.position.y, view.end.y - panel_size.y))
	_picker_panel.position = at


func _fill(group: String) -> void:
	var palette: String = CharacterParts.palette_group(group)
	var body: VBoxContainer = _bodies[group]
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var group_folds: Array[PackedInt32Array] = PaletteFolds.groups(palette)
	_folds[group] = group_folds
	(_sections[group] as FoldableContainer).title = "%s (%d colors)" % [String(TITLES.get(group, group.capitalize())),
		group_folds.size()]
	var head := HBoxContainer.new()
	body.add_child(head)
	head.add_child(button("None", _tick_group.bind(group, false)))
	head.add_child(button("All", _tick_group.bind(group, true)))
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", CELL_GAP)
	flow.add_theme_constant_override("v_separation", CELL_GAP)
	body.add_child(flow)
	var base: int = CharacterParts.base_rows(palette)
	var checks: Array[CheckBox] = []
	var sliders: Array[WeightSlider] = []
	for i: int in range(group_folds.size()):
		var cell := VBoxContainer.new()
		cell.custom_minimum_size.x = CELL_WIDTH
		flow.add_child(cell)
		cell.add_child(_swatch(group, group_folds[i], base))
		var check := CheckBox.new()
		check.toggled.connect(_on_fold_toggled.bind(group, i))
		cell.add_child(check)
		var slider := WeightSlider.new()
		slider.changed.connect(_on_fold_weight.bind(group, i))
		cell.add_child(slider)
		checks.append(check)
		sliders.append(slider)
	_checks[group] = checks
	_sliders[group] = sliders
	var add_row := HBoxContainer.new()
	body.add_child(add_row)
	add_row.add_child(_pick_button(group))
	add_row.add_child(label("Add a custom color"))


func _pick_button(group: String) -> Button:
	var pick := Button.new()
	pick.flat = true
	pick.custom_minimum_size = SWATCH
	pick.tooltip_text = "Pick a custom %s color" % CharacterParts.palette_group(group)
	pick.pressed.connect(open_picker.bind(group))
	var fill := ColorRect.new()
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.offset_left = SWATCH_INSET
	fill.offset_top = SWATCH_INSET
	fill.offset_right = -SWATCH_INSET
	fill.offset_bottom = -SWATCH_INSET
	fill.mouse_filter = MOUSE_FILTER_IGNORE
	fill.color = _pending.get(group, DEFAULT_CUSTOM)
	pick.add_child(fill)
	_pick_buttons[group] = pick
	_pick_fills[group] = fill
	return pick


func _swatch(group: String, rows: PackedInt32Array, base: int) -> Control:
	var palette: String = CharacterParts.palette_group(group)
	var rect := ColorRect.new()
	rect.custom_minimum_size = SWATCH
	rect.size_flags_vertical = SIZE_SHRINK_CENTER
	rect.color = PaletteRamp.mid_color(CharacterParts.palette_row(palette, rows[0]))
	if rows[0] < base:
		var row_texts: Array[String] = []
		for row: int in rows:
			row_texts.append(str(row))
		rect.tooltip_text = "%s rows %s" % [palette, ", ".join(row_texts)]
		return rect
	rect.tooltip_text = "%s custom #%s (row %d)" % [palette, rect.color.to_html(false), rows[0]]
	var box := HBoxContainer.new()
	box.add_child(rect)
	var remove: Button = button("x", _on_remove.bind(group, rows[0] - base))
	remove.tooltip_text = "Remove this custom color"
	box.add_child(remove)
	return box


func _load() -> void:
	for group: String in GROUPS:
		_load_group(group)


func _load_group(group: String) -> void:
	var weights: Dictionary = _weights(group)
	var group_folds: Array = _folds[group]
	var checks: Array[CheckBox] = _checks[group]
	var sliders: Array[WeightSlider] = _sliders[group]
	for i: int in range(group_folds.size()):
		var w: float = 0.0
		for row: int in group_folds[i] as PackedInt32Array:
			w = float(weights.get(row, 0.0))
			if w > 0.0:
				break
		checks[i].set_pressed_no_signal(w > 0.0)
		sliders[i].set_value_silent(roundi(w) if w > 0.0 else WeightSlider.DEFAULT)
		sliders[i].set_editable(w > 0.0)
		set_highlight(checks[i].get_parent() as Control, w > 0.0)


func _weights(group: String) -> Dictionary:
	if profile == null:
		return {}
	return profile.color_weights.get(group, {}) as Dictionary


func _store(group: String, fold: int) -> void:
	if profile == null:
		return
	var weights: Dictionary = _weights(group)
	var check: CheckBox = (_checks[group] as Array)[fold] as CheckBox
	var slider: WeightSlider = (_sliders[group] as Array)[fold] as WeightSlider
	slider.set_editable(check.button_pressed)
	set_highlight(check.get_parent() as Control, check.button_pressed)
	for row: int in (_folds[group] as Array)[fold] as PackedInt32Array:
		if check.button_pressed:
			weights[row] = float(slider.value())
		else:
			weights.erase(row)
	if weights.is_empty():
		profile.color_weights.erase(group)
	else:
		profile.color_weights[group] = weights


#Rebalances the ticked folds of the group (moved = the fold edited, -1 after an untick), then stores every fold.
func _balance(group: String, moved: int) -> void:
	var checks: Array = _checks[group]
	var sliders: Array = _sliders[group]
	var ticked: Array[int] = []
	var values: Array[int] = []
	var moved_at: int = -1
	for i: int in range(checks.size()):
		if (checks[i] as CheckBox).button_pressed:
			if i == moved:
				moved_at = ticked.size()
			ticked.append(i)
			values.append((sliders[i] as WeightSlider).value())
	var balanced: Array[int] = ShareBalance.rebalance(values, moved_at)
	for k: int in range(ticked.size()):
		if balanced[k] != values[k]:
			(sliders[ticked[k]] as WeightSlider).set_value_silent(balanced[k])
	for i: int in range(checks.size()):
		_store(group, i)
	edited.emit()


#Saves the palette's custom colors, then refills and reloads every section reading that palette.
func _save_custom(palette: String, colors: PackedColorArray) -> Error:
	var err: Error = CharacterParts.set_custom_colors(palette, colors)
	CharacterBaker.reset()
	if built:
		for g: String in _sharing(palette):
			if _bodies.has(g):
				_fill(g)
				_load_group(g)
	return err


func _tick_group(group: String, on: bool) -> void:
	for check: CheckBox in _checks[group]:
		check.set_pressed_no_signal(on)
	_balance(group, -1)


func _on_fold_toggled(on: bool, group: String, fold: int) -> void:
	_balance(group, fold if on else -1)


func _on_fold_weight(_value: int, group: String, fold: int) -> void:
	if ((_checks[group] as Array)[fold] as CheckBox).button_pressed:
		_balance(group, fold)


func _on_picker_color(c: Color) -> void:
	if _picker_group.is_empty():
		return
	_pending[_picker_group] = c
	var fill: ColorRect = _pick_fills.get(_picker_group) as ColorRect
	if fill != null:
		fill.color = c


func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		cancel_picker()
		_catcher.accept_event()


func _on_remove(group: String, index: int) -> void:
	var err: Error = remove_custom(group, index)
	if err != OK:
		push_warning("PoolColorPage: removing custom color %d failed (%s)" % [index, error_string(err)])
