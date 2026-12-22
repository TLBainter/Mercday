class_name TreeCategoryState
extends RefCounted

#What one category box shows right now.

var have: int = 0
var total: int = 0
#Share of the branch owned, 0 to 1; it lights the icon.
var progress: float = 0.0
#The line under the box, and whether it carries the cost glyph and the cost suffix.
var total_text: String = ""
var total_cost: bool = false


func is_complete() -> bool:
	return total > 0 and have >= total
