class_name TreeCategoryDef
extends Resource

#One category box of an upgrade tree as plain data.

@export var id: String = ""
@export var title: String = ""
@export_multiline var desc: String = ""
@export var icon_id: String = ""
@export var center: Vector2 = Vector2.ZERO
#Grid cell; the def turns it into center when the def has a grid.
@export var cell: Vector2 = Vector2.ZERO
