class_name GuildHallLabel
extends Node

#The guild hall's map label: one extra record of the map labels at the Main Hall label point while the hall stands. A click
#on it emits opened; hovering it emits lit so the hall can tint.

signal opened
signal lit(on: bool)

const KEY: String = "guild_hall"
const NAME_TEXT: String = "Guild Hall"
const TYPE_TEXT: String = "guild hall"
const BODY_TEXT: String = "Your guild's home."

var _view: MapView = null
var _was_hovered: bool = false
var _shown: Dictionary = {}


#Adds a label node under parent for the map view of parent's HUD; returns it.
static func attach(parent: Node, view: MapView) -> GuildHallLabel:
	var out: GuildHallLabel = GuildHallLabel.new()
	out.name = "GuildHallLabel"
	parent.add_child(out)
	out.setup(view)
	return out


func setup(view: MapView) -> void:
	_view = view
	if _view == null:
		return
	_view.labels_changed.connect(_bind)
	GuildHallState.changed_hooks.append(refresh)
	_bind()


func _exit_tree() -> void:
	GuildHallState.changed_hooks.erase(refresh)


func refresh() -> void:
	var labels: MapLabels = _view.labels() if _view != null else null
	if labels == null:
		return
	if not GuildHallState.is_placed():
		if not _shown.is_empty() or labels.record_of(KEY) >= 0:
			labels.clear_extra()
		_shown = {}
		return
	var img: Vector2 = GuildHallState.img()
	var rec: Dictionary = {"key": KEY, "text": NAME_TEXT, "img": img, "level": MapData.level_at_img(img),
		"nation": GuildHallState.nation_id(), "type": TYPE_TEXT, "category": MapLabelStyle.GUILD_CATEGORY, "body": BODY_TEXT}
	if rec != _shown or labels.record_of(KEY) < 0:
		_shown = rec
		labels.set_extra(rec)


#True while the pointer is over the label.
func is_hovered() -> bool:
	var labels: MapLabels = _view.labels() if _view != null else null
	return labels != null and labels.record_of(KEY) >= 0 and labels.hovered_record() == labels.record_of(KEY)


func _bind() -> void:
	var labels: MapLabels = _view.labels() if _view != null else null
	if labels == null:
		return
	if not labels.record_clicked.is_connected(_on_clicked):
		labels.record_clicked.connect(_on_clicked)
		labels.label_hover_changed.connect(_on_hover)
	refresh()


func _on_clicked(key: String) -> void:
	if key == KEY:
		opened.emit()


func _on_hover() -> void:
	var now: bool = is_hovered()
	if now != _was_hovered:
		_was_hovered = now
		lit.emit(now)
