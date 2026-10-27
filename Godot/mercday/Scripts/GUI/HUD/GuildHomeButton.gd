class_name GuildHomeButton extends SettingsButton

#Flies the map camera to the guild home label. MapWidgets disables it with the rest of the map widgets.

const TIP_TEXT: String = "Return to Guild Home"

var _view: MapView = null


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


func _on_pressed() -> void:
	if _view != null and not disabled:
		_view.camera().fly_to(LocationPoint.home().img_px)
