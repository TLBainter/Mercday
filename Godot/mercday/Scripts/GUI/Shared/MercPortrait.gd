class_name MercPortrait extends SubViewportContainer

#Renders characterScene.tscn into a small SubViewport for a merc portrait icon. set_merc shows the look
#MercAppearance resolves for the merc, stores the uid and the tooltip name and
#puts the status badge in the bottom right corner at one icon cell, with a hover tip of the status text.
#The viewport shows pixel_size / stretch_shrink px of the 64 px SV frame from the head
#down (48x48 at multiples of 48, 44x44 or 56x56 at those sizes), or the whole frame when full_body is on.
#The baked headroom rows above the 64 px frame fall outside the portrait by design.

const CROP_SIZE: int = 48
const FULL_SIZE: int = CharacterBaker.FRAME_SIZE.x
const HEAD_OFFSET: Vector2 = Vector2(0, -5)
const TIP_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/TooltipPanel.tscn")
const TIP_WIDTH: float = 160.0

@export var pixel_size: int = 48:
	set(value):
		pixel_size = value
		_refresh()
@export var full_body: bool = false:
	set(value):
		full_body = value
		_refresh()
@export var frame: int = 0:
	set(value):
		frame = value
		_refresh()
#Off hides the status badge at this site.
@export var show_badge: bool = true:
	set(value):
		show_badge = value
		_apply_badge()

@onready var view: SubViewport = $View
@onready var character: CharacterSprite = $View/Character
@onready var camera: Camera2D = $View/Camera

var merc_uid: int = 0

var _badge: IconRect = null
var _badge_status: int = GuiTypes.MercStatus.AVAILABLE
var _badge_fraction: float = -1.0
var _tip: TooltipPanel = null
var _name_text: String = ""
var _badge_hover: bool = false


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	custom_minimum_size = Vector2(pixel_size, pixel_size)
	stretch_shrink = shrink_for(pixel_size, full_body)
	camera.position = Vector2.ZERO if full_body else HEAD_OFFSET
	if character != null:
		character.set_motion(0, frame)
	_rearm()
	_apply_badge()


func _rearm() -> void:
	if view != null:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_leave_badge()


func set_merc(merc_view: MercView) -> void:
	if merc_view == null:
		merc_uid = 0
		_write_name("")
		_show_appearance(null)
		_badge_status = GuiTypes.MercStatus.AVAILABLE
		_badge_fraction = -1.0
		_apply_badge()
		return
	merc_uid = merc_view.uid
	_write_name(merc_view.name)
	_badge_status = merc_view.status
	_badge_fraction = merc_view.status_fraction_left
	_show_appearance(MercAppearance.of_view(merc_view))
	_apply_badge()


#For a site that holds only a uid: sets the face, uid and tooltip and leaves the badge alone.
func show_uid(uid: int, display_name: String) -> void:
	merc_uid = uid
	_write_name(display_name)
	_show_appearance(MercAppearance.of_uid(uid))


func _write_name(value: String) -> void:
	_name_text = value
	if not _badge_hover:
		tooltip_text = value


func _show_appearance(app: CharacterAppearance) -> void:
	if character == null:
		character = get_node_or_null(^"View/Character") as CharacterSprite
	if character != null:
		character.set_appearance(app)
	_rearm()


func _apply_badge() -> void:
	if not is_node_ready():
		return
	var id: String = GuiTypes.badge_id(_badge_status)
	if not show_badge or id == "":
		if _badge != null:
			_badge.visible = false
		_leave_badge()
		return
	if _badge == null:
		_badge = IconRect.new()
		_badge.mouse_filter = Control.MOUSE_FILTER_PASS
		_badge.trimmed = false
		_badge.mouse_entered.connect(_enter_badge)
		_badge.mouse_exited.connect(_leave_badge)
		add_child(_badge)
	_badge.tint = GuiTypes.badge_color(_badge_status, _badge_fraction)
	_badge.set_id(id, 1)
	_badge.size = Vector2(Icons.CELL, Icons.CELL)
	_badge.position = Vector2(pixel_size, pixel_size) - _badge.size
	_badge.visible = true
	if _badge_hover:
		_show_tip()


func _enter_badge() -> void:
	_badge_hover = true
	tooltip_text = ""
	_show_tip()


func _leave_badge() -> void:
	_badge_hover = false
	tooltip_text = _name_text
	if _tip != null:
		_tip.hide_tip()


func _show_tip() -> void:
	if _tip == null:
		_tip = TIP_SCENE.instantiate() as TooltipPanel
		_tip.side = &"right"
		_tip.body_width = TIP_WIDTH
		add_child(_tip)
	_tip.set_text(MercStatusBook.name_of(_badge_status), MercStatusBook.text_of(_badge_status))
	_tip.show_at(_badge)


#Test probe: the atlas id the badge shows, empty when it is hidden.
func badge_id() -> String:
	return _badge.icon_id if badge_shown() else ""


func badge_shown() -> bool:
	return _badge != null and _badge.visible


func badge_tint() -> Color:
	return _badge.tint if _badge != null else Color.WHITE


func badge_node() -> IconRect:
	return _badge


#Test probe: the status tip, null until the first hover.
func tip_node() -> TooltipPanel:
	return _tip


func badge_hovered() -> bool:
	return _badge_hover


static func shrink_for(size_px: int, whole: bool = false) -> int:
	return maxi(1, int(size_px / float(FULL_SIZE if whole else CROP_SIZE)))
