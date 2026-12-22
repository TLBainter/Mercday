class_name SaveDetail extends PanelContainer

#The detail pane of one save file: the guild name, the stored thumbnail of a row with a shot file (or the Thumb
#texture of a row with a camera), and one ValueRow per campaign fact.
#A fact whose key is missing from the meta row is hidden; money shows as Notes. A damaged row, or one made by
#another version, shows its note as the title and no facts.

const ROW_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/ValueRow.tscn")
const DEBT_KEY: String = "debt"
const MONEY_KEYS: Array[String] = ["notes", "debt"]
#key, caption
const LINES: Array[Array] = [
	["nation", "Start nation"],
	["difficulty", "Difficulty"],
	["onboarding", "Onboarding"],
	["plan", "Plan"],
	["notes", "Notes"],
	["debt", "Debt"],
	["mercs", "Mercs"],
	["contracts_done", "Contracts done"],
	["playtime_s", "Playtime"],
]

@export var title_path: NodePath
@export var thumb_path: NodePath
@export var rows_path: NodePath

var _rows: Dictionary = {}
var _meta: Dictionary = {}
var _shot_key: String = ""
var _shot_texture: Texture2D = null
var _shown_shot: Texture2D = null


func _ready() -> void:
	var box: Container = get_node(rows_path)
	for line: Array in LINES:
		var row: ValueRow = ROW_SCENE.instantiate()
		row.caption = str(line[1])
		row.use_notes = MONEY_KEYS.has(str(line[0]))
		box.add_child(row)
		_rows[str(line[0])] = row
	fill(_meta)


func fill(meta: Dictionary) -> void:
	_meta = meta
	if _rows.is_empty():
		return
	var note: String = SaveBar.status_text(meta)
	(get_node(title_path) as Label).text = note if note != "" else str(meta.get("guild_name", ""))
	_show_thumb(meta)
	for key: String in _rows:
		var row: ValueRow = _rows[key]
		row.visible = note == "" and meta.has(key)
		if not row.visible:
			continue
		if row.use_notes:
			row.notes = int(meta[key])
		else:
			row.value_text = value_text(key, meta[key])
		var owing: bool = key == DEBT_KEY and int(meta[key]) > 0
		row.value_color = GuiColors.RED if owing else GuiColors.CREAM


func row(key: String) -> ValueRow:
	return _rows.get(key, null)


func _show_thumb(meta: Dictionary) -> void:
	var thumb: TextureRect = get_node(thumb_path)
	var shot: Texture2D = _stored_shot(meta)
	if shot != null or thumb.texture == _shown_shot:
		thumb.texture = shot
	_shown_shot = shot
	thumb.visible = thumb.texture != null and (shot != null or meta.get("camera") != null)


#Reads the shot file of a slot once per save: the cache key is the slot and its write time.
func _stored_shot(meta: Dictionary) -> Texture2D:
	if not bool(meta.get("shot", false)):
		return null
	var slot: String = str(meta.get("slot", ""))
	var key: String = "%s/%d" % [slot, int(meta.get("created_unix", 0))]
	if key != _shot_key:
		_shot_key = key
		_shot_texture = shot_texture(SaveIndex.read_shot(slot))
	return _shot_texture


#A texture from stored shot data, which holds the PNG file bytes under the png key.
static func shot_texture(data: Dictionary) -> Texture2D:
	var png: Variant = data.get("png", null)
	if not (png is PackedByteArray):
		return null
	var image: Image = Image.new()
	if image.load_png_from_buffer(png as PackedByteArray) != OK or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


static func value_text(key: String, value: Variant) -> String:
	match key:
		"plan":
			return SaveBar.plan_name(str(value))
		"playtime_s":
			return GuiDates.duration_text(float(value) / 3600.0)
		"onboarding":
			return "On" if bool(value) else "Off"
	return str(value)
