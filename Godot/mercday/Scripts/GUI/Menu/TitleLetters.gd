class_name TitleLetters
extends RefCounted

#The title word set in big letters on a row control. Each letter pops in on its own delay with an overshoot, then bobs on a
#slow cycle; DONE_S is the age at which every letter has landed.

const WORD: String = "MERCDAY"
const FONT_SIZE: int = 104
const OUTLINE: int = 8
const SHADOW: Vector2i = Vector2i(8, 10)
const DELAY_S: float = 1.5
const STAGGER_S: float = 0.12
const POP_S: float = 0.55
const RISE_PX: float = 40.0
const BOB_PX: float = 5.0
const BOB_S: float = 3.2
const DONE_S: float = DELAY_S + STAGGER_S * 7 + 0.7

var _row: Control = null
var _letters: Array[Label] = []


func build(row: Control) -> void:
	_row = row
	for i: int in WORD.length():
		var letter: Label = Label.new()
		letter.text = WORD[i]
		letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		letter.add_theme_font_override(&"font", GuiStyle.SILK_BOLD)
		letter.add_theme_font_size_override(&"font_size", FONT_SIZE)
		letter.add_theme_color_override(&"font_color", GuiColors.ORANGE)
		letter.add_theme_color_override(&"font_outline_color", GuiColors.INK)
		letter.add_theme_constant_override(&"outline_size", OUTLINE)
		letter.add_theme_color_override(&"font_shadow_color", GuiColors.INK)
		letter.add_theme_constant_override(&"shadow_offset_x", SHADOW.x)
		letter.add_theme_constant_override(&"shadow_offset_y", SHADOW.y)
		letter.modulate.a = 0.0
		row.add_child(letter)
		_letters.append(letter)
	place()
	row.resized.connect(place)


func place() -> void:
	var total: float = 0.0
	for letter: Label in _letters:
		letter.size = letter.get_combined_minimum_size()
		letter.pivot_offset = letter.size / 2.0
		total += letter.size.x
	var x: float = (_row.size.x - total) / 2.0
	for letter: Label in _letters:
		letter.position.x = x
		x += letter.size.x


func step(age: float) -> void:
	for i: int in _letters.size():
		var letter: Label = _letters[i]
		var t: float = age - (DELAY_S + STAGGER_S * i)
		if t < 0.0:
			letter.modulate.a = 0.0
			continue
		if t < POP_S:
			var k: float = _back_out(t / POP_S)
			letter.modulate.a = minf(1.0, t / (POP_S * 0.45))
			letter.scale = Vector2.ONE * lerpf(0.2, 1.0, k)
			letter.position.y = RISE_PX * (1.0 - k)
			continue
		var bob: float = t - POP_S
		letter.modulate.a = 1.0
		letter.scale = Vector2.ONE
		letter.position.y = -BOB_PX * 0.5 * (1.0 - cos(TAU * bob / BOB_S))


static func _back_out(k: float) -> float:
	var c1: float = 1.70158
	var m: float = k - 1.0
	return 1.0 + (c1 + 1.0) * m * m * m + c1 * m * m
