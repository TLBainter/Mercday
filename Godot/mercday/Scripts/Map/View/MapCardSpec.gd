class_name MapCardSpec extends Resource
#Look and feel of one card set drawn by MapCardLayer: card size, atlas cells, hover growth, wobble, breathe and flip.

enum FlipRule { NONE, HEADING }

#Default card width in world units; the seat ring, member spacing and party fire distances are set for it.
const BASE_WIDTH: float = 4.0
#Walker card width and height in world units: about 7 x 9 screen px at ZOOM_MIN and 20 x 18 px at ZOOM_MAX in the
#1280 x 720 window.
const WALKER_SIZE: Vector2 = Vector2(7.0, 10.8)
#Walker card scale against BASE_WIDTH.
const WALKER_SCALE: float = WALKER_SIZE.x / BASE_WIDTH

#Mover pose kind this set draws.
@export var pose_kind: StringName = &""
#Card width and height in world units; the base sits on the card origin.
@export var card_size: Vector2 = Vector2(BASE_WIDTH, 4.5)
#Gap between the front card and the darker back card.
@export var thickness: float = 0.2
#Atlas cell in texels, walk frames and rest frames per slot for the atlas this set fills; the layer reads them from
#the atlas. A seated card draws the first rest frame.
@export var cell_size: Vector2i = Vector2i(16, 18)
@export var frames: int = 4
@export var rest_frames: int = 1
#MapGroupState row that carries the hover (R) and flash (A) of these cards.
@export var group_kind: int = 0
#Card scale at full hover.
@export var hover_scale: float = 2.0
@export var hover_ms: int = 160
#Wobble amplitude in degrees while moving with the clock running.
@export var wobble: float = 6.0
#Breathe scale amplitude while the clock is paused or the card stands still.
@export var breathe: float = 0.04
@export var flip_rule: FlipRule = FlipRule.HEADING
#Heading x share inside which a card keeps its last flip.
@export var flip_dead_band: float = 0.2
#Fixed card yaw about up in degrees; 0 faces image +y.
@export var yaw_deg: float = 0.0
@export var shader: Shader = null
#Radius in image px of the ring a camped set sits on; the camp light fades out at twice this distance.
@export var camp_ring_radius: float = 5.0
#Wobble ease to and from the rest pose when the clock stops or starts.
@export var rest_ms: int = 400
#Flash decay time after flash().
@export var flash_ms: int = 1200


#Screen x share of a heading against the card facing: positive runs toward card +x.
func side_of(heading: float) -> float:
	return cos(heading - deg_to_rad(yaw_deg))


#Mirror state for heading given the last one: inside the dead band the last state holds.
func flip_for(heading: float, was: bool) -> bool:
	if flip_rule == FlipRule.NONE:
		return false
	var x: float = side_of(heading)
	if absf(x) <= flip_dead_band:
		return was
	return x < 0.0


#Scale factor at hover weight h (0 rest, 1 full hover).
func grow(h: float) -> float:
	return lerpf(1.0, hover_scale, clampf(h, 0.0, 1.0))
