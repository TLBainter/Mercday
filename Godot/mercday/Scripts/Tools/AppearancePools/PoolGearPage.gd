@tool
class_name PoolGearPage extends PoolPage

#Tradition gear weights: the weapon and armor names as click-to-tick lists, each with a side column holding a
#weight slider for every ticked name. Writes gear_weights[category][item_name].

const CATEGORIES: Array[String] = ["weapon", "armor"]
const TICKED: String = "[x] "
const UNTICKED: String = "[ ] "
const SIDE_WIDTH: float = 180.0

var _lists: Dictionary = {}
var _sides: Dictionary = {}
var _sliders: Dictionary = {}


func is_ticked(category: String, item: String) -> bool:
	return float(_weights(category).get(item, 0.0)) > 0.0


func toggle(category: String, item: String) -> void:
	if profile == null:
		return
	var weights: Dictionary = _weights(category)
	var moved: String = ""
	if is_ticked(category, item):
		weights.erase(item)
	else:
		weights[item] = float(WeightSlider.DEFAULT)
		moved = item
	_balance(weights, moved)
	_put(category, weights)
	_load_category(category)
	edited.emit()


func _build() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(row)
	for category: String in CATEGORIES:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(column)
		column.add_child(label(category.capitalize()))
		var list := ItemList.new()
		list.size_flags_vertical = SIZE_EXPAND_FILL
		for item: String in AppearancePoolsData.item_names(category):
			var at: int = list.add_item(UNTICKED + item)
			list.set_item_metadata(at, item)
		list.item_clicked.connect(_on_clicked.bind(category))
		column.add_child(list)
		_lists[category] = list
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.x = SIDE_WIDTH
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.add_child(scroll)
		var side := VBoxContainer.new()
		side.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.add_child(side)
		_sides[category] = side


func _load() -> void:
	for category: String in CATEGORIES:
		_load_category(category)


func _load_category(category: String) -> void:
	var list: ItemList = _lists.get(category) as ItemList
	if list == null:
		return
	for i: int in range(list.item_count):
		var item: String = String(list.get_item_metadata(i))
		var on: bool = is_ticked(category, item)
		list.set_item_text(i, (TICKED if on else UNTICKED) + item)
		list.set_item_custom_bg_color(i, HIGHLIGHT if on else Color(0, 0, 0, 0))
	var side: VBoxContainer = _sides[category] as VBoxContainer
	for child: Node in side.get_children():
		side.remove_child(child)
		child.queue_free()
	var sliders: Dictionary = {}
	var weights: Dictionary = _weights(category)
	for item: String in _ticked_names(weights):
		var line := HBoxContainer.new()
		var caption: Label = label(item)
		caption.clip_text = true
		caption.tooltip_text = item
		caption.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(caption)
		var slider := WeightSlider.new()
		slider.set_value_silent(roundi(float(weights[item])))
		slider.changed.connect(_on_weight.bind(category, item))
		line.add_child(slider)
		side.add_child(line)
		set_highlight(line, true)
		sliders[item] = slider
	_sliders[category] = sliders


func _weights(category: String) -> Dictionary:
	if profile == null:
		return {}
	return profile.gear_weights.get(category, {}) as Dictionary


func _put(category: String, weights: Dictionary) -> void:
	if weights.is_empty():
		profile.gear_weights.erase(category)
	else:
		profile.gear_weights[category] = weights


func _on_clicked(index: int, _at: Vector2, _mouse: int, category: String) -> void:
	var list: ItemList = _lists[category] as ItemList
	list.deselect_all()
	toggle(category, String(list.get_item_metadata(index)))


func _on_weight(value: int, category: String, item: String) -> void:
	if profile == null:
		return
	var weights: Dictionary = _weights(category)
	weights[item] = float(value)
	_balance(weights, item)
	_put(category, weights)
	var sliders: Dictionary = _sliders.get(category, {}) as Dictionary
	for item_name: String in _ticked_names(weights):
		var slider: WeightSlider = sliders.get(item_name) as WeightSlider
		if slider != null and slider.value() != roundi(float(weights[item_name])):
			slider.set_value_silent(roundi(float(weights[item_name])))
	edited.emit()


static func _ticked_names(weights: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in weights:
		if float(weights[key]) > 0.0:
			out.append(String(key))
	out.sort()
	return out


#Rebalances the ticked weights in place; moved names the edited item ("" after an untick).
static func _balance(weights: Dictionary, moved: String) -> void:
	var names: Array[String] = _ticked_names(weights)
	var values: Array[int] = []
	for item_name: String in names:
		values.append(roundi(float(weights[item_name])))
	var balanced: Array[int] = ShareBalance.rebalance(values, names.find(moved))
	for k: int in range(names.size()):
		weights[names[k]] = float(balanced[k])
