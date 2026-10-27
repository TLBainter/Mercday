class_name SettingsDialog extends ModalDialog
#The settings dialog opened by the HUD gear: drop-downs for the map quality and the map glow. A pick applies and saves
#at once through GameSettings, so the map shows it live. Done, the close X, Esc and a backdrop click all close it.

const LABELS: PackedStringArray = ["Low", "Medium", "High", "Max"]
const GLOW_LABELS: PackedStringArray = ["None", "Minimal"]

@export var quality_path: NodePath
@export var glow_path: NodePath

var _quality: OptionDropdown = null
var _glow: OptionDropdown = null


func _ready() -> void:
	super()
	_quality = _bind(quality_path, GameSettings.QUALITY_NAMES, LABELS, GameSettings.set_map_quality)
	_glow = _bind(glow_path, GameSettings.GLOW_NAMES, GLOW_LABELS, GameSettings.set_map_glow)


#Fills the drop-down at path with one option per name; a pick hands the name's index to setter.
#Null when the scene holds no drop-down at path.
func _bind(path: NodePath, names: PackedStringArray, labels: PackedStringArray, setter: Callable) -> OptionDropdown:
	var menu: OptionDropdown = get_node_or_null(path) as OptionDropdown if not path.is_empty() else null
	if menu == null:
		return null
	var opts: Array[Dictionary] = []
	for i: int in names.size():
		opts.append({"key": StringName(names[i]), "label": labels[i]})
	menu.set_options(opts)
	menu.option_selected.connect(func(key: StringName) -> void:
		var index: int = names.find(String(key))
		if index >= 0:
			setter.call(index))
	return menu


func quality_dropdown() -> OptionDropdown:
	return _quality


func glow_dropdown() -> OptionDropdown:
	return _glow


#Shows the dialog with the drop-downs on the saved map quality and glow.
func open_settings() -> void:
	_quality.select(StringName(GameSettings.QUALITY_NAMES[GameSettings.map_quality]))
	if _glow != null:
		_glow.select(StringName(GameSettings.GLOW_NAMES[GameSettings.map_glow_level]))
	if not is_open():
		present()
