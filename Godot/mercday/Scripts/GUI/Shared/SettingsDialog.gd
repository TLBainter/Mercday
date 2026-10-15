class_name SettingsDialog extends ModalDialog

#The settings dialog opened by the HUD gear: one drop-down for the map quality. A pick applies and saves at once
#through GameSettings, so the map shows it live. Done, the close X, Esc and a backdrop click all close it.

const LABELS: PackedStringArray = ["Low", "Medium", "High", "Max"]

@export var quality_path: NodePath

var _quality: OptionDropdown = null


func _ready() -> void:
	super()
	_quality = get_node(quality_path) as OptionDropdown
	var opts: Array[Dictionary] = []
	for i: int in GameSettings.QUALITY_NAMES.size():
		opts.append({"key": StringName(GameSettings.QUALITY_NAMES[i]), "label": LABELS[i]})
	_quality.set_options(opts)
	_quality.option_selected.connect(_on_quality_selected)


func quality_dropdown() -> OptionDropdown:
	return _quality


#Shows the dialog with the drop-down on the saved map quality.
func open_settings() -> void:
	_quality.select(StringName(GameSettings.QUALITY_NAMES[GameSettings.map_quality]))
	if not is_open():
		present()


func _on_quality_selected(key: StringName) -> void:
	var index: int = GameSettings.QUALITY_NAMES.find(String(key))
	if index >= 0:
		GameSettings.set_map_quality(index)
