class_name HudTooltip extends TooltipPanel

#The one hover tip of the HUD buttons and labels, in place of the engine popup: it opens clear of the shown map labels
#and the labels under its box fade. GameHUD sets the two callables, so the tip holds no map node.

#func() -> Array[Rect2]: the global rects the box keeps clear of.
var avoid_source: Callable = Callable()
#func(rect: Rect2) -> void: fades what lies under rect; Rect2() clears.
var cover_sink: Callable = Callable()

var _texts: Dictionary = {}
var _owner: Control = null


func _ready() -> void:
	super._ready()
	clear_sides = [&"below", &"above", &"left", &"right"]


#Opens the tip with text while the pointer is over widget; a press, a hide or a tree exit closes it.
func attach(widget: Control, text: String) -> void:
	_texts[widget] = text
	if widget.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		widget.mouse_filter = Control.MOUSE_FILTER_PASS
	widget.mouse_entered.connect(_on_entered.bind(widget))
	widget.mouse_exited.connect(_on_left.bind(widget))
	widget.hidden.connect(_on_left.bind(widget))
	widget.tree_exiting.connect(_on_left.bind(widget))
	widget.gui_input.connect(_on_input.bind(widget))


#Swaps the text of an attached widget without a second attach; an open tip for it updates in place.
func retext(widget: Control, text: String) -> void:
	if not _texts.has(widget):
		return
	_texts[widget] = text
	if visible and widget == _owner:
		set_text(text, "")
		reset_size()


func text_for(widget: Control) -> String:
	return String(_texts.get(widget, ""))


func owner_widget() -> Control:
	return _owner if visible else null


func show_tip(anchor: Rect2, text: String) -> void:
	set_text(text, "")
	reset_size()
	place_clear(anchor, floored(Rect2(), float(MapConst.TOOLTIP_TOP_MIN)), _avoid())
	show()
	if cover_sink.is_valid():
		cover_sink.call(get_global_rect())


func hide_tip() -> void:
	super.hide_tip()
	_owner = null
	if cover_sink.is_valid():
		cover_sink.call(Rect2())


func _avoid() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var got: Variant = avoid_source.call() if avoid_source.is_valid() else null
	if got is Array:
		out.assign(got)
	return out


func _on_entered(widget: Control) -> void:
	if widget != _owner:
		_last_side = &""
	_owner = widget
	show_tip(widget.get_global_rect(), text_for(widget))


func _on_left(widget: Control) -> void:
	if widget == _owner:
		hide_tip()


func _on_input(event: InputEvent, widget: Control) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press != null and press.pressed:
		_on_left(widget)
