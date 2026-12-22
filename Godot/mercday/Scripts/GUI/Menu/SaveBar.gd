class_name SaveBar extends ListRow

#One save file in the file select list: guild, campaign date, plan, kind, playtime, age, size and the
#beaten star on one line, and the Copy, Load and Delete row under it while the bar is open.
#An empty meta row shows an empty slot. A damaged row, or one made by another version, shows a note in place of
#the details and cannot be loaded.

signal copy_requested(slot: String)
signal load_requested(slot: String)
signal delete_requested(slot: String)

const CLOSED_H: float = 64.0
const OPEN_H: float = 108.0
const EMPTY_TEXT: String = "Empty slot"
const AUTO_DELETE_TIP: String = "The auto-save can't be deleted"
const NO_SLOT_TIP: String = "No free slot"
const PLAN_TINTS: Array[Color] = [GuiColors.DIM_TEXT, GuiColors.SKY, GuiColors.ORANGE]
const BYTES_PER_MB: float = 1048576.0
const DAMAGED_TEXT: String = "Damaged"
const OTHER_VERSION_TEXT: String = "Made by another version"
const LOGO_ID: String = "guild_banner"
const LOGO_SCALE: int = 2
const LOGO_BYTES: int = 1024

@export var stripe_path: NodePath
@export var logo_path: NodePath
@export var tag_path: NodePath
@export var guild_path: NodePath
@export var when_path: NodePath
@export var plan_path: NodePath
@export var kind_path: NodePath
@export var played_path: NodePath
@export var created_path: NodePath
@export var size_path: NodePath
@export var star_path: NodePath
@export var actions_path: NodePath
@export var copy_path: NodePath
@export var load_path: NodePath
@export var delete_path: NodePath

var meta: Dictionary = {}


func _ready() -> void:
	super()
	(get_node(copy_path) as BaseButton).pressed.connect(func() -> void: copy_requested.emit(slot()))
	(get_node(load_path) as BaseButton).pressed.connect(func() -> void: load_requested.emit(slot()))
	(get_node(delete_path) as BaseButton).pressed.connect(func() -> void: delete_requested.emit(slot()))
	var trash: String = Icons.pick("trash", "")
	if trash != "":
		delete_button().icon = Icons.tex(trash)
	show_actions(false)
	fill_row(meta)


func fill_row(new_meta: Dictionary) -> void:
	meta = new_meta
	if not is_node_ready():
		return
	var empty: bool = is_empty()
	var auto: bool = is_auto()
	var note: String = status_text(meta)
	var details: bool = not empty and note == ""
	(get_node(stripe_path) as CanvasItem).visible = auto
	(get_node(tag_path) as CanvasItem).visible = auto
	guild_label().text = EMPTY_TEXT if empty else (note if note != "" else str(meta.get("guild_name", "")))
	_set_cell(when_path, "" if not details else when_text(int(meta.get("minute", 0))))
	var plan_key: String = str(meta.get("plan", ""))
	var plan_label: Label = _set_cell(plan_path, "" if not details else plan_name(plan_key))
	plan_label.add_theme_color_override(&"font_color", plan_tint(plan_key))
	_set_cell(kind_path, "" if not details else str(meta.get("kind", "")))
	_set_cell(played_path, "" if not details else "Played " + played_text(meta))
	_set_cell(created_path, "" if not details else "Created " + created_text(meta))
	_set_cell(size_path, "" if empty else size_text(int(meta.get("bytes", 0))))
	var star: IconRect = get_node(star_path)
	star.visible = details
	star.icon_id = star_id(meta)
	star.tint = Color.WHITE if bool(meta.get("beaten", false)) else GuiColors.DIM_TEXT
	(get_node(logo_path) as CanvasItem).visible = not empty
	_draw_logo()
	var delete: BaseButton = delete_button()
	delete.disabled = auto
	delete.tooltip_text = AUTO_DELETE_TIP if auto else ""
	load_button().disabled = note != ""


func slot() -> String:
	return str(meta.get("slot", ""))


func is_auto() -> bool:
	return bool(meta.get("auto", false))


func is_empty() -> bool:
	return meta.is_empty()


func show_actions(open: bool) -> void:
	(get_node(actions_path) as CanvasItem).visible = open
	min_size = Vector2(0.0, OPEN_H if open else CLOSED_H)


func actions_open() -> bool:
	return (get_node(actions_path) as CanvasItem).visible


func set_copy_allowed(allowed: bool) -> void:
	var copy: BaseButton = copy_button()
	copy.disabled = not allowed
	copy.tooltip_text = "" if allowed else NO_SLOT_TIP


func copy_button() -> BevelButton:
	return get_node(copy_path)


func load_button() -> BevelButton:
	return get_node(load_path)


func delete_button() -> BevelButton:
	return get_node(delete_path)


func guild_label() -> Label:
	return get_node(guild_path)


func logo_cell() -> IconRect:
	return get_node(logo_path)


func cell_text(which: StringName) -> String:
	var paths: Dictionary = {&"when": when_path, &"plan": plan_path, &"kind": kind_path, &"played": played_path,
		&"created": created_path, &"size": size_path}
	return (get_node(paths[which]) as Label).text


func _set_cell(path: NodePath, text: String) -> Label:
	var label: Label = get_node(path)
	label.text = text
	label.visible = text != ""
	return label


func _draw_logo() -> void:
	var cell: IconRect = logo_cell()
	var drawn: Texture2D = logo_texture(meta)
	if drawn != null:
		cell.pixel_scale = 1
		cell.set_icon(drawn)
	elif cell.icon_id != LOGO_ID or cell.pixel_scale != LOGO_SCALE:
		cell.set_id(LOGO_ID, LOGO_SCALE)


static func when_text(minute: int) -> String:
	return "%s %s" % [TrynnCalendar.date_text(minute), TrynnCalendar.time_text(minute)]


#An unknown plan key reads as the free plan.
static func plan_index(key: String) -> int:
	return maxi(0, SubscriptionManager.PLAN_KEYS.find(key))


static func plan_name(key: String) -> String:
	return SubscriptionManager.PLAN_NAMES[plan_index(key)]


static func plan_tint(key: String) -> Color:
	return PLAN_TINTS[plan_index(key)]


static func played_text(row: Dictionary) -> String:
	return GuiDates.duration_text(float(row.get("playtime_s", 0)) / 3600.0)


static func created_text(row: Dictionary) -> String:
	return GuiDates.since_unix_text(int(row.get("created_unix", 0)))


static func size_text(bytes: int) -> String:
	return "%.1f MB" % (float(bytes) / BYTES_PER_MB)


static func star_id(row: Dictionary) -> String:
	return "star_set" if bool(row.get("beaten", false)) else "star_unused"


#The note a damaged row or a row made by another version shows in place of its details; "" for any other row.
static func status_text(row: Dictionary) -> String:
	if bool(row.get("damaged", false)):
		return DAMAGED_TEXT
	if row.has("version") and int(row["version"]) != SaveCodec.VERSION:
		return OTHER_VERSION_TEXT
	return ""


#The guild logo of a row as a texture; null when the row holds no 1024 byte logo or none can be drawn.
static func logo_texture(row: Dictionary) -> Texture2D:
	var pixels: Variant = row.get("logo", null)
	if not (pixels is PackedByteArray) or (pixels as PackedByteArray).size() != LOGO_BYTES:
		return null
	return GuildIdentity.texture_of(pixels as PackedByteArray, 1)
