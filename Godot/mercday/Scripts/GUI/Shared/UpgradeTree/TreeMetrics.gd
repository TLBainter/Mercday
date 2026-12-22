class_name TreeMetrics
extends Resource

#Sizes and line colours shared by every part of an upgrade tree.

const DEFAULT_BLOCK: float = 92.0
const DEFAULT_CAT_BOX: Vector2 = Vector2(140.0, 44.0)
const DEFAULT_GATE_BOX: Vector2 = Vector2(52.0, 26.0)
const DEFAULT_LINE_WIDTH: float = 4.0
const DEFAULT_LABEL_DROP: float = 56.0
const DEFAULT_NODE_STUB: float = 10.0
const DEFAULT_CAT_STUB: float = 8.0
const DEFAULT_CAT_TOTAL_DROP: float = 76.0
const DEFAULT_DIM: float = 0.5

@export var cat_box: Vector2 = DEFAULT_CAT_BOX
@export var gate_box: Vector2 = DEFAULT_GATE_BOX
@export var line_width: float = DEFAULT_LINE_WIDTH
#How far below a block the line resumes, past its caption.
@export var label_drop: float = DEFAULT_LABEL_DROP
#The leg a line leaves off the bottom of a block before the caption.
@export var node_stub: float = DEFAULT_NODE_STUB
@export var cat_stub: float = DEFAULT_CAT_STUB
#How far below a category box centre the line resumes, past its total.
@export var cat_total_drop: float = DEFAULT_CAT_TOTAL_DROP
@export var pan_margin: float = 500.0
@export var drag_slop: float = 4.0
#The alpha of a dimmed line.
@export var dim: float = DEFAULT_DIM

@export_group("Gates")
#Sources at least this far beside the target merge in a lane on that side; nearer ones merge above or below it.
@export var gate_reach: float = 270.0
#How far beside the target the side legs merge, and where the gate box sits on that side.
@export var gate_lane: float = 118.0
@export var gate_step: float = 59.0
#How far above or below the target the upright legs merge, and where the gate box sits there.
@export var lane_gap: float = 92.0
@export var lane_half: float = 46.0
#The bus gap used when an edge leaves bend below 0.
@export var bus_gap: float = 40.0
