class_name TourCaption extends VBoxContainer
#Map tour caption: the nation name in its colour over the line "Nation N of M", faded in on each change.
#While shown the map labels under its text hide; both lines carry the dark map label outline over a dark backing.

const FADE_S: float = 0.3
const COUNT_TEXT: String = "Nation %d of %d"
const NAME_SIZE: int = 18
const COUNT_SIZE: int = 12
const COVER: StringName = &"caption"
const OUTLINE_PX: int = 4
const BACK_COLOR: Color = Color(MapLabelStyle.OUTLINE_COLOR, 0.62)
const BACK_PAD: Vector2 = Vector2(12.0, 3.0)
const NAME_LUM_MIN: float = 0.6

@export var name_path: NodePath
@export var count_path: NodePath

var _name: Label = null
var _count: Label = null
var _fade: Tween = null
var _labels: MapLabels = null
var _drawn: Rect2 = Rect2()


func _ready() -> void:
	_name = get_node(name_path) as Label
	_count = get_node(count_path) as Label
	GuiStyle.paint(_name, GuiStyle.SILK_BOLD, NAME_SIZE, GuiColors.CREAM)
	GuiStyle.paint(_count, GuiStyle.SILK, COUNT_SIZE, GuiColors.CREAM)
	for label: Label in [_name, _count]:
		label.add_theme_color_override("font_outline_color", MapLabelStyle.OUTLINE_COLOR)
		label.add_theme_constant_override("outline_size", OUTLINE_PX)
	visibility_changed.connect(cover_labels)
	sort_children.connect(queue_redraw)


func set_nation(nation: int, index: int, total: int) -> void:
	_name.text = MapNations.name_of(nation)
	_name.add_theme_color_override("font_color", name_color(nation))
	_count.text = COUNT_TEXT % [index, total]
	show()
	if _fade != null:
		_fade.kill()
	modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, FADE_S)
	cover_labels.call_deferred()
	queue_redraw()


#The nation label colour lifted toward cream until its luminance reaches NAME_LUM_MIN, so it reads on the backing.
static func name_color(nation: int) -> Color:
	var base: Color = MapNations.label_color(nation)
	var low: float = base.get_luminance()
	if low >= NAME_LUM_MIN:
		return base
	return base.lerp(GuiColors.CREAM, (NAME_LUM_MIN - low) / (GuiColors.CREAM.get_luminance() - low))


func line() -> String:
	return _count.text


#Hides the shown map labels under the caption text while the caption shows, and clears that cover when it hides.
#With no labels shown yet, it runs again when any map labels change visibility.
func cover_labels() -> void:
	if is_instance_valid(_labels):
		_labels.set_cover(Rect2(), COVER)
	_labels = MapLabels.shown_in(get_tree()) if is_visible_in_tree() else null
	if _labels != null:
		_labels.set_cover(text_rect(), COVER, 0.0)
	elif is_visible_in_tree():
		for node: Node in get_tree().get_nodes_in_group(MapLabels.GROUP):
			if not node.visibility_changed.is_connected(cover_labels):
				node.visibility_changed.connect(cover_labels)


#The backing behind both text lines, in canvas units: the text rect grown by BACK_PAD.
func backing_rect() -> Rect2:
	return text_rect().grow_individual(BACK_PAD.x, BACK_PAD.y, BACK_PAD.x, BACK_PAD.y)


#The backing rect the last draw filled, in canvas units.
func drawn_backing() -> Rect2:
	return _drawn


func _draw() -> void:
	var back: Rect2 = backing_rect() if text_rect().size.x > 0.0 else Rect2()
	_drawn = back
	if not back.has_area():
		return
	draw_rect(Rect2(back.position - get_global_rect().position, back.size), BACK_COLOR)


func _exit_tree() -> void:
	if is_instance_valid(_labels):
		_labels.set_cover(Rect2(), COVER)
	_labels = null


#The drawn text of the name and the count lines together, centred in their labels.
func text_rect() -> Rect2:
	return _text_rect(_name).merge(_text_rect(_count))


func _text_rect(label: Label) -> Rect2:
	var font: Font = label.get_theme_font(&"font")
	var wide: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size(&"font_size")).x
	var at: Rect2 = label.get_global_rect()
	return Rect2(at.get_center().x - wide * 0.5, at.position.y, wide, at.size.y)
