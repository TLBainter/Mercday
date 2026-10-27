class_name ModalFrame extends RefCounted

#Fits a dialog to the viewport instead of the scaled canvas it hangs under: the frame goes top
#level and covers the whole visible rect, the backdrop dims the band above the bottom bar and the
#box centres in that band. GuiModal fits again from _layout on every present and viewport resize.
#The frame still pushes itself on GuiFrameStack when it opens and removes itself when it closes.


static func fit(frame: Control, backdrop: Control, box: Control) -> void:
	if frame == null or not frame.is_inside_tree():
		return
	var view: Viewport = frame.get_viewport()
	if view == null:
		return
	var view_size: Vector2 = view.get_visible_rect().size
	var band: float = GuiFrameStack.band_height(view_size.y)
	frame.top_level = true
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.position = Vector2.ZERO
	if backdrop != null and is_instance_valid(backdrop):
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		backdrop.offset_bottom = -GuiFrameStack.bottom_reserve
	if box != null and is_instance_valid(box):
		_place_box(box, view_size, band)


#A box that already spans the frame keeps its anchors and loses the bottom bar's band; a box of
#its own size is centred by hand.
static func _place_box(box: Control, view_size: Vector2, band: float) -> void:
	if box.anchor_right == 1.0 and box.anchor_bottom == 1.0:
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_bottom = -GuiFrameStack.bottom_reserve
		return
	var wanted: Vector2 = box.size.max(box.get_combined_minimum_size())
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.size = wanted
	box.position = Vector2(floorf((view_size.x - wanted.x) / 2.0), maxf(floorf((band - wanted.y) / 2.0), 0.0))
