class_name TreeNodeDef
extends Resource

#One block of an upgrade tree as plain data: its words, icon, place and the text of every level.

@export var id: String = ""
@export var title: String = ""
@export var kind: String = ""
@export_multiline var desc: String = ""
@export var icon_id: String = ""
#Content space centre and side of the square.
@export var center: Vector2 = Vector2.ZERO
@export var side: float = TreeMetrics.DEFAULT_BLOCK
#Grid cell; the def turns it into center when the def has a grid.
@export var cell: Vector2 = Vector2.ZERO
#Blocks sharing a stack name close up in one column: in def order they take successive rows from the cell row of the
#first of them.
@export var stack: StringName = &""
#Level n is index n - 1.
@export var level_texts: PackedStringArray = PackedStringArray()
@export var row_labels: PackedStringArray = PackedStringArray()


#Fills the text and row label of levels 1 to count from text_of(n) and label_of(n).
func fill_levels(count: int, text_of: Callable, label_of: Callable) -> void:
	level_texts = PackedStringArray()
	row_labels = PackedStringArray()
	for lv: int in range(1, count + 1):
		level_texts.append(String(text_of.call(lv)))
		row_labels.append(String(label_of.call(lv)))


func rect() -> Rect2:
	return Rect2(center - Vector2(side, side) / 2.0, Vector2(side, side))


func level_text(n: int) -> String:
	return level_texts[n - 1] if n >= 1 and n <= level_texts.size() else ""


func row_label(n: int) -> String:
	return row_labels[n - 1] if n >= 1 and n <= row_labels.size() else str(n)
