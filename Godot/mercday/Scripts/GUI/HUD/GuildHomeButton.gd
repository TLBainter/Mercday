class_name GuildHomeButton extends SettingsButton

#Flies the map camera to the guild home label. MapWidgets disables it with the rest of the map widgets.

const TIP_TEXT: String = "Return to Guild Home"

var _view: MapView = null
var _placing: bool = false


func _init() -> void:
	super()
	disabled_solid = true


func _ready() -> void:
	super()
	icon_rect.tint = Color.WHITE
	pressed.connect(_on_pressed)


func setup(view: MapView, tip: HudTooltip) -> void:
	_view = view
	if tip != null:
		tip.attach(self, TIP_TEXT)


#The button does nothing while the hall is being placed.
func set_placing(on: bool) -> void:
	_placing = on
	disabled = on


func _on_pressed() -> void:
	if _view != null and not disabled and not _placing:
		_view.camera().fly_to(LocationPoint.home().img_px)
