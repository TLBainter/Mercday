class_name GuildPlacementCard
extends PanelContainer

#The founding card: the Main Hall price, the planned build site with its area, the difficulty of its nation and the
#Move and Build here buttons. set_info shows a site record handed in by the owner; the buttons only emit.

signal move_pressed
signal build_pressed

const STATE_HOVERING: int = 0
const STATE_PENDING: int = 1
const TEXT_NONE: String = "Press a build site flag"
const TEXT_SITE: String = "%s, area %d"
const FREE_TEXT: String = "Free"
const DOT_NONE: Color = GuiColors.MUTED
const DOT_CLEAR: Color = Color("#5fd068")

@export var move_path: NodePath
@export var build_path: NodePath
@export var price_path: NodePath
@export var note_path: NodePath
@export var status_dot_path: NodePath
@export var status_text_path: NodePath
@export var stars_path: NodePath
@export var nation_path: NodePath

var _move: BevelButton = null
var _build: BevelButton = null
var _price: Label = null
var _note: Control = null
var _dot: ColorRect = null
var _text: Label = null
var _stars: Stars = null
var _nation: Label = null


func _ready() -> void:
	_move = get_node(move_path) as BevelButton
	_build = get_node(build_path) as BevelButton
	_price = get_node(price_path) as Label
	_note = get_node(note_path) as Control
	_dot = get_node(status_dot_path) as ColorRect
	_text = get_node(status_text_path) as Label
	_stars = get_node(stars_path) as Stars
	_nation = get_node(nation_path) as Label
	_move.pressed.connect(move_pressed.emit)
	_build.pressed.connect(build_pressed.emit)
	set_info(STATE_HOVERING, {"none": true})


func move_button() -> BevelButton:
	return _move


func build_button() -> BevelButton:
	return _build


func status_text() -> String:
	return _text.text


func status_color() -> Color:
	return _dot.color


func price_text() -> String:
	return _price.text


func stars_value() -> float:
	return _stars.value


func nation_text() -> String:
	return _nation.text


#Zero shows Free with no note glyph.
func set_cost(amount: int) -> void:
	_price.text = FREE_TEXT if amount <= 0 else str(amount)
	_note.visible = amount > 0


#info keys: none, valid, reason, name (shown site name), area, stars (difficulty) and nation_name; stars and the
#nation name show only for a real site.
func set_info(state: int, info: Dictionary) -> void:
	var none: bool = bool(info.get("none", false))
	var valid: bool = bool(info.get("valid", false))
	if none:
		_dot.color = DOT_NONE
		_text.text = TEXT_NONE
	elif valid:
		_dot.color = DOT_CLEAR
		_text.text = TEXT_SITE % [str(info.get("name", "")), int(info.get("area", 0)) + 1]
	else:
		_dot.color = GuiColors.RED
		_text.text = str(info.get("reason", ""))
	var nation_name: String = str(info.get("nation_name", ""))
	var shown: bool = not none and nation_name != ""
	_stars.value = float(info.get("stars", 0.0)) if shown else 0.0
	_nation.text = nation_name if shown else ""
	_build.disabled = state != STATE_PENDING
	_move.disabled = state != STATE_PENDING
