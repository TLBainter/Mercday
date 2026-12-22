@tool
class_name MonsterFootprintPreview extends Control

#Draws the battle grid cells a body of `paces` diameter covers, the anchor cell solid, on a grid that fits the
#widest band.

const CELL: float = 18.0
const GRID_CELLS: int = 12
const LINE_ALPHA: float = 0.25
const FILL_ALPHA: float = 0.55

var paces: int = 1:
	set(value):
		paces = maxi(1, value)
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(CELL * GRID_CELLS, CELL * GRID_CELLS)


func _draw() -> void:
	var ink: Color = get_theme_color(&"font_color", &"Label")
	var fill: Color = Color(ink, FILL_ALPHA)
	var grid_ink: Color = Color(ink, LINE_ALPHA)
	var anchor: Vector2i = Vector2i(GRID_CELLS / 2 - 1, GRID_CELLS / 2 - 1)
	for offset: Vector2i in BattleFootprint.offsets(paces):
		var cell: Vector2i = anchor + offset
		draw_rect(Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)), fill)
	draw_rect(Rect2(Vector2(anchor) * CELL, Vector2(CELL, CELL)), ink)
	for i: int in range(GRID_CELLS + 1):
		draw_line(Vector2(i * CELL, 0.0), Vector2(i * CELL, GRID_CELLS * CELL), grid_ink)
		draw_line(Vector2(0.0, i * CELL), Vector2(GRID_CELLS * CELL, i * CELL), grid_ink)
