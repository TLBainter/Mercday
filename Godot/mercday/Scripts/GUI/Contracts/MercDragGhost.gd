class_name MercDragGhost extends Control

#What the cursor carries while a merc is dragged: the merc's full-body sprite at 2x, centred on the cursor
#and faded. The source row or slot dims itself while this is out.

const GHOST_ALPHA: float = 0.9
const GHOST_SIZE: int = 128
#A preview is top level under the source's frame, so it takes no z from it; it must clear every frame.
const GHOST_Z: int = TooltipPanel.TOOLTIP_Z
const PORTRAIT_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/MercPortrait.tscn")

#The ghost last handed to set_drag_preview while it is out; tests read it.
static var last_preview: MercDragGhost = null

var _portrait: MercPortrait = null


static func build(view: MercView) -> MercDragGhost:
	var ghost := MercDragGhost.new()
	ghost.name = "MercDragGhost"
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.modulate = Color(1.0, 1.0, 1.0, GHOST_ALPHA)
	ghost.custom_minimum_size = Vector2(GHOST_SIZE, GHOST_SIZE)
	ghost.z_index = GHOST_Z
	var portrait_node := PORTRAIT_SCENE.instantiate() as MercPortrait
	portrait_node.full_body = true
	portrait_node.pixel_size = GHOST_SIZE
	portrait_node.show_badge = false
	portrait_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.add_child(portrait_node)
	portrait_node.set_merc(view)
	portrait_node.position = -Vector2(GHOST_SIZE, GHOST_SIZE) * 0.5
	ghost._portrait = portrait_node
	return ghost


#The ghost waits on the viewport: set_drag_preview is only legal once a drag is under way.
static func attach(source: Control, view: MercView) -> void:
	if source.is_inside_tree() and source.get_viewport().gui_is_dragging():
		var ghost: MercDragGhost = build(view)
		source.set_drag_preview(ghost)
		if ghost.is_inside_tree():
			last_preview = ghost


static func clear_last_preview() -> void:
	last_preview = null


func _ready() -> void:
	#A one-shot render can land before the sprite is drawn; the ghost lives only for the drag.
	if _portrait != null and _portrait.view != null:
		_portrait.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _exit_tree() -> void:
	if last_preview == self:
		last_preview = null


func portrait() -> MercPortrait:
	return _portrait
