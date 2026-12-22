class_name MercAppearance extends RefCounted

#The look of a merc from a view or a uid: the stored appearance resource, else the adult look rolled from the
#merc's seed over its resolved pool. idle_strip bakes the motion 0 frames of that look for sprite sources and
#rest_frame bakes its lying frame.

const IDLE_FRAMES: int = CharacterBaker.MOTION_FRAMES
#Play order of the idle frames: forward, then back through the middle frame.
const IDLE_ORDER: PackedInt32Array = [0, 1, 2, 1]
#Battler motion of the lying pose; its frames are alike, so frame 0 stands for it.
const REST_MOTION: int = 17


#The view's own appearance; a view without one or a seed takes the roster merc's, else the roll.
static func of_view(merc_view: MercView) -> CharacterAppearance:
	if merc_view == null:
		return null
	var app: CharacterAppearance = merc_view.appearance
	if app == null and merc_view.appearance_seed == 0:
		app = roster_appearance(merc_view.uid)
	if app == null:
		app = rolled(merc_view.uid, merc_view.appearance_seed)
	return app


#The roster merc's appearance, else the roll; null for uid 0 or below.
static func of_uid(uid: int) -> CharacterAppearance:
	if uid <= 0:
		return null
	var app: CharacterAppearance = roster_appearance(uid)
	return app if app != null else rolled(uid, 0)


static func roster_appearance(uid: int) -> CharacterAppearance:
	var live: MercView = GameState.view_by_uid(uid)
	return live.appearance if live != null else null


#A view without a seed (picker rows, uid-only sites) takes the roster merc's seed, else the uid.
static func seed_for(uid: int, appearance_seed: int) -> int:
	if appearance_seed != 0:
		return appearance_seed
	var live: MercView = GameState.view_by_uid(uid)
	return live.appearance_seed if live != null and live.appearance_seed != 0 else uid


#A roll with no stored appearance uses the roster merc's resolved pool, so it matches the generated look.
static func rolled(uid: int, appearance_seed: int) -> CharacterAppearance:
	var pool: ResolvedPool = AppearanceRules.resolve(GameState.merc_by_uid(uid))
	return CharacterAppearance.roll(seed_for(uid, appearance_seed), true, pool)


#The idle frames of of_uid(uid) in IDLE_ORDER, each one baked frame (CharacterBaker.FRAME_SIZE); empty for no look.
static func idle_strip(uid: int) -> Array[Image]:
	var frames: Array[Image] = []
	var app: CharacterAppearance = of_uid(uid)
	if app == null:
		return frames
	var size: Vector2i = CharacterBaker.FRAME_SIZE
	var strip: Image = CharacterBaker.bake_rect(app, Rect2i(0, 0, size.x * IDLE_FRAMES, size.y))
	if strip == null:
		return frames
	var cells: Array[Image] = []
	for i: int in range(IDLE_FRAMES):
		cells.append(strip.get_region(Rect2i(i * size.x, 0, size.x, size.y)))
	for i: int in IDLE_ORDER:
		frames.append(cells[i])
	return frames


#The lying frame of of_uid(uid) at the baked frame size (CharacterBaker.FRAME_SIZE); null for no look.
static func rest_frame(uid: int) -> Image:
	var app: CharacterAppearance = of_uid(uid)
	if app == null:
		return null
	var index: int = CharacterSprite.frame_index(REST_MOTION, 0)
	return CharacterBaker.bake_frame(app, index % CharacterSprite.HFRAMES, floori(index / float(CharacterSprite.HFRAMES)))
