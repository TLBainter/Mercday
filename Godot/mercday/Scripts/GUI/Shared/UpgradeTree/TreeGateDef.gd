class_name TreeGateDef
extends Resource

#One requirement gate as plain data: id names the block it opens, sources the blocks whose levels count towards it.
#The router places the gate in a lane beside, above or below the block and fills rect.

@export var id: String = ""
@export var need: int = 1
@export var sources: PackedStringArray = PackedStringArray()
#Sources that leave from their top face instead of their side.
@export var top_exit: PackedStringArray = PackedStringArray()
#Sources that run straight across into the lane; the first one sets the lane height.
@export var side_exit: PackedStringArray = PackedStringArray()
#Source id -> how far below its centre a side leg leaves.
@export var exit_dy: Dictionary = {}
@export var rect: Rect2 = Rect2()
