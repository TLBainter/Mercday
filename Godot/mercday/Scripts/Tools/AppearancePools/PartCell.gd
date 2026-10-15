@tool
class_name PartCell extends VBoxContainer

#One part family in an Appearance Pools grid: frame 0 as drawn in the part file, the caption
#with its gender tag, a tick and a weight that is editable only while ticked. The None cell stands for the empty choice.

signal changed(cell: PartCell)

const THUMB: int = 64
const CELL_WIDTH: int = 120
const DEFAULT_WEIGHT: float = float(WeightSlider.DEFAULT)
const NONE_CAPTION: String = "None"

#A part family, CharacterOdds.NONE_ID for the None cell.
var part_id: String = ""
var slot: String = ""
#Member genders joined with "/", e.g. "F/M/K".
var gender: String = ""
var pack: String = ""

var _check: CheckBox = null
var _weight: WeightSlider = null


func setup(id: String, part_slot: String, genders: String, part_pack: String, caption: String,
		thumb: Texture2D, origin: String = "") -> void:
	part_id = id
	slot = part_slot
	gender = genders
	pack = part_pack
	custom_minimum_size.x = CELL_WIDTH
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2(THUMB, THUMB)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size_flags_horizontal = SIZE_SHRINK_CENTER
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.texture = thumb
	add_child(image)
	var full_caption: String = caption if gender.is_empty() else "%s (%s)" % [caption, gender]
	var name_label: Label = PoolPage.label(full_caption)
	name_label.clip_text = true
	name_label.custom_minimum_size.x = CELL_WIDTH
	name_label.tooltip_text = full_caption if origin.is_empty() else full_caption + "\n" + origin
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(name_label)
	_check = CheckBox.new()
	_check.toggled.connect(_on_toggled)
	add_child(_check)
	_weight = WeightSlider.new()
	_weight.custom_minimum_size.x = CELL_WIDTH
	_weight.set_editable(false)
	_weight.changed.connect(_on_weight)
	add_child(_weight)
	PoolPage.set_highlight(self, false)


func setup_none(unit_slot: String) -> void:
	setup(CharacterOdds.NONE_ID, unit_slot, "", "", NONE_CAPTION, null)


func is_none() -> bool:
	return part_id == CharacterOdds.NONE_ID


func set_state(ticked: bool, w: float) -> void:
	_check.set_pressed_no_signal(ticked)
	_weight.set_value_silent(int(round(w)))
	_weight.set_editable(ticked and not _check.disabled)
	PoolPage.set_highlight(self, ticked)


func set_disabled(on: bool) -> void:
	_check.disabled = on
	_weight.set_editable(is_ticked() and not on)


func is_disabled() -> bool:
	return _check.disabled


#Ticks or unticks as a click would, emitting changed.
func set_ticked(on: bool) -> void:
	_check.button_pressed = on


func is_ticked() -> bool:
	return _check.button_pressed


func weight() -> float:
	return float(_weight.value())


func _on_toggled(on: bool) -> void:
	_weight.set_editable(on)
	PoolPage.set_highlight(self, on)
	changed.emit(self)


func _on_weight(_value: int) -> void:
	if is_ticked():
		changed.emit(self)


#Frame 0 of id, with each extra part blended over it in order.
static func thumbnail(id: String, extra: Array[String] = []) -> Texture2D:
	var out: Image = _frame(id)
	if out == null:
		return null
	var area := Rect2i(0, 0, THUMB, THUMB)
	for other: String in extra:
		var layer: Image = _frame(other)
		if layer != null:
			out.blend_rect(layer, area, Vector2i.ZERO)
	return ImageTexture.create_from_image(out)


static func _frame(id: String) -> Image:
	var pair: Array[Image] = CharacterParts.load_pair(id)
	if pair.is_empty() or pair[0] == null:
		return null
	return pair[0].get_region(Rect2i(Vector2i.ZERO, Vector2i(THUMB, THUMB)))
