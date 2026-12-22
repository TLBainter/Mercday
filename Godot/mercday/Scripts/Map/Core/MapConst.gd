@tool
class_name MapConst extends RefCounted
#Every map constant the bake steps and the runtime read.
#Distances: 1 map px = KM_PER_PX km; WORLD_PER_PX stays 1 world unit.

const PAD_L: int = 800
const PAD_T: int = 500
const PAD_R: int = 800
const PAD_B: int = 300
const IMG_W: int = PAD_L + PLAY_W + PAD_R
const IMG_H: int = PAD_T + PLAY_H + PAD_B
const PLAY_W: int = 4096
const PLAY_H: int = 2160
const PLAY_RECT: Rect2i = Rect2i(800, 500, 4096, 2160)
const WORLD_PER_PX: float = 1.0
const KM_PER_PX: float = 0.6293  #200 km / 317.8 px, Alcazar Central (3096,1341) to Sierra (2854,1547) labels
#Light pool glow levels map_light_quality carries: none at lighting MINIMAL, minimal from LOW, where the shaders gate.
const GLOW_NONE: int = 0
const GLOW_MINIMAL: int = 1
const GLOW_DEFAULT: int = 2
const GLOW_HIGH: int = 3
const GLOW_MAXIMUM: int = 4
#Pool gain per glow level; mirrors GLOW_POOL_GAIN in map_common.gdshaderinc.
const GLOW_POOL_GAIN: PackedFloat32Array = [0.0, 1.0, 1.35, 1.675, 2.0]
#Environment glow levels 1..N per glow level; 0 = pass off.
const GLOW_ENV_LEVELS: PackedInt32Array = [0, 0, 3, 4, 5]
const GLOW_HDR_THRESHOLD: float = 1.0
#Threshold rise at full fog density, so fog and rain dim the halos.
const GLOW_FOG_THRESHOLD: float = 0.35
#HDR boost on lit texels at the view centre; the zoom weight runs from GLOW_ZOOM_FAR at ZOOM_MIN to 1 at ZOOM_MAX.
const GLOW_HDR_BOOST: PackedFloat32Array = [0.0, 0.0, 0.8, 1.1, 1.4]
const GLOW_ZOOM_FAR: float = 0.4
#Settlement light gain per glow level; mirrors SETTLE_LIGHT_GAIN in map_common.gdshaderinc. Minimal lights the ground only.
const SETTLE_LIGHT_GAIN: PackedFloat32Array = [0.0, 0.45, 0.8, 0.95, 1.1]
#Settlement light strength by settlement kind; the building count adds up to SETTLE_LIGHT_SIZE_GAIN at
#SETTLE_LIGHT_SIZE_FULL buildings and shifts the tone up to SETTLE_LIGHT_SIZE_TONE toward pale.
const SETTLE_LIGHT_KIND_GAIN: Dictionary = {"capital": 1.1, "city": 1.0, "station": 1.0, "temple": 0.9, "landmark": 0.9}
const SETTLE_LIGHT_SIZE_GAIN: float = 0.2
const SETTLE_LIGHT_SIZE_FULL: int = 150
const SETTLE_LIGHT_SIZE_TONE: float = 0.15
#Late night key minutes for map_night_late: 0 at LATE_RISE_MIN, 1 from LATE_FULL_MIN to LATE_HOLD_MIN, 0 at LATE_END_MIN.
const LATE_RISE_MIN: int = 21 * 60
const LATE_FULL_MIN: int = 25 * 60
const LATE_HOLD_MIN: int = 28 * 60
const LATE_END_MIN: int = 30 * 60
const LATE_DIRTY_STEP: float = 1.0 / 256.0

#Weather tiers ride GameSettings.map_weather. Pools are allocated once at the ULTRA count.
const CLOUD_COUNT: PackedInt32Array = [0, 24, 32, 40, 48]
const FOG_SHEET_COUNT: PackedInt32Array = [0, 12, 16, 20, 24]
#Cloud alpha falls from full at ZOOM_MIN to 0 at this zoom.
const CLOUD_FADE_ZOOM: float = 1.7
const CLOUD_HEIGHT: float = 140.0
const CLOUD_SIZE: float = 360.0
const FOG_SHEET_HEIGHT: float = 6.0
const FOG_SHEET_SIZE: float = 220.0
#Weather box edge in map px around the camera target; positions wrap inside it in the shaders.
const WEATHER_BOX_PX: float = 2400.0
const WEATHER_DRIFT: float = 6.0
#Rain streaks and snow flakes at a kind's full amount; low is 60% of average, minimal has none.
const RAIN_COUNT: PackedInt32Array = [0, 5400, 9000, 9000, 9000]
#Rain count multiple at ZOOM_MAX; it ramps from 1 at ZOOM_MIN, so closer views draw denser rain.
const RAIN_ZOOM_GAIN: float = 1.3
const SNOW_COUNT: PackedInt32Array = [0, 2400, 4000, 4000, 4000]
#Blown dust motes at a full Dust amount; ultra carries the full sandstorm density.
const DUST_COUNT: PackedInt32Array = [0, 600, 1200, 1800, 2400]
#Floating pollen motes over the whole camera box at a full Pollen amount; a meadow patch holds a tenth of the box, so
#the counts run high to keep a dense drift over it. Minimal has none.
const POLLEN_COUNT: PackedInt32Array = [0, 4000, 8000, 10000, 12000]
#Weather systems drawn in the world as a cloud mass plus a curtain each; the pool holds both for every system slot.
const SYSTEM_MASS_MAX: int = 48
#Over camera weather gain at ZOOM_MIN; ZOOM_MAX shows the sampled strength in full.
const WEATHER_ZOOM_GAIN: float = 0.35
#Seconds of the look crossfade on a weather kind change.
const WEATHER_FADE_S: float = 6.0
#Smoothing time per look key while the strength drifts within one kind.
const WEATHER_FOLLOW_S: float = 2.5
#Seconds rain, snow and dust take to move one full amount; they follow the target on their own, so a dry sample clears
#the drops within this time whatever the rest of the look does.
const PRECIP_FADE_S: float = 4.0
#Fixed precipitation box edge in map px around the camera target.
const PRECIP_BOX_PX: float = WEATHER_BOX_PX * 2.0
#Precipitation box edge as a multiple of the longest side of the framed ground.
const PRECIP_BOX_MUL: float = 1.15
#World units a drop falls through, from above the box ground to below it.
const PRECIP_FALL_H: float = 220.0

#Foliage sway rides GameSettings.map_particles: tier 0 off, 1 gust noise, 2 gust plus bend near in.
const SWAY_NEAR_ZOOM: float = 1.6
const SWAY_TIER: PackedInt32Array = [0, 1, 2, 2, 2]
const SWAY_RADIUS_PX: PackedFloat32Array = [0.0, 600.0, 600.0, 750.0, 900.0]
#Particle levels where the sway holds a render token.
const SWAY_TOKEN_FROM: int = 2

const BLOCK_PX: int = 2
const CHUNK_BLOCKS: int = 128
const CHUNK_PX: int = 256
const CHUNKS_X: int = 23
const CHUNKS_Y: int = 12
#Main thread ms a frame for streamed chunk adds across every MapLayer, in-view chunks first; one add always fits.
const CHUNK_ADD_BUDGET_MS: float = 4.0
const BLOCKS_X: int = 2848
const BLOCKS_Y: int = 1480

const SEA_GRAY: int = 77
#sea_frac byte at or above which a block counts as sea.
const SEA_BYTE: int = 128
const TERRACE: float = 10.5 / 255.0
const WATER_H: float = 77.0 / 255.0
const SEA_BED: float = WATER_H - 0.06
const HEIGHT_SCALE: float = 160.0
const TR_CARVE: float = 0.15
const POND: float = 0.3
#Level codes in block_level: 0 sea bed, 1 water, 2 the 8 terrace river floor, 3 shore, n >= 4 is (n + 5) terraces.
const LEVEL_SEA: int = 0
const LEVEL_WATER: int = 1
const LEVEL_RIVER_FLOOR: int = 2
const LEVEL_SHORE: int = 3
const LEVEL_TERRACE_OFFSET: int = 5
const RIVER_FLOOR_TERRACES: int = 8
const LEVEL_COUNT: int = 20
const POND_BIT := 128
const TRAIL_BIT: int = 64

const FACE_TOP: float = 1.0
const FACE_S: float = 0.62
const FACE_W: float = 0.78
const FACE_E: float = 0.50
const FACE_N: float = 0.45
const WATER_SIDE: float = 0.8
const FAR_PLANE: float = 30000.0
const DEEP_SEA: Color = Color("#263e62")

const RENDER_SIZE: Vector2i = Vector2i(640, 322)
const BAND_SIZE: Vector2i = Vector2i(1280, 644)
const GRID: int = 4
const CAM_BLUR: int = 24
const CAM_BLUR_PASSES: int = 3
const CAM_HEIGHT: float = 520.0
#Camera pitch runs linearly from CAM_PITCH_FAR_DEG at ZOOM_MIN to CAM_PITCH_DEG at ZOOM_MAX before the edge tilt.
const CAM_PITCH_DEG: float = 55.0
const CAM_PITCH_FAR_DEG: float = 35.0
const CAM_FOV: float = 40.0
#Outer fraction of PLAY_RECT width (east and west edges) and height (south edge) over which the camera tilts.
const EDGE_TILT_BAND: float = 0.30
#Outer fraction of PLAY_RECT height over which the north pitch ramps in quadratically to its full value at the edge.
const EDGE_TILT_NORTH_BAND: float = 0.70
#Degrees reached at the edge: pitch down at the north edge, pitch up at the south edge, heading turn toward the continent
#at the east and west edges. The south and side terms scale from 1 at ZOOM_MIN to EDGE_TILT_ZOOM_GAIN at ZOOM_MAX.
const EDGE_TILT_NORTH_DEG: float = 12.0
const EDGE_TILT_SOUTH_DEG: float = 6.0
const EDGE_TILT_SIDE_DEG: float = 8.0
const EDGE_TILT_ZOOM_GAIN: float = 1.6
#SmoothDamp time of the pose tilt toward the edge tilt at the target; short, so the tilt tracks a drag without frame jolts.
const EDGE_TILT_SMOOTH_S: float = 0.12
#Heading cap and the pitch range the pose stays in, so the south facing prop cards never show their backs.
const EDGE_TILT_HEADING_MAX_DEG: float = 14.0
const CAM_PITCH_MIN_DEG: float = 24.0
const CAM_PITCH_MAX_DEG: float = 70.0
const CAM_SMOOTH_S: float = 0.9
const ZOOM_MIN: float = 1.0
const ZOOM_MAX: float = 2.0
const ZOOM_STEP: float = 0.25
const ZOOM_DEFAULT: float = 1.5
#SmoothDamp time of the zoom and the wheel aim target; the zoom snaps within ZOOM_SNAP once slower than ZOOM_SNAP_VEL/s.
const ZOOM_SMOOTH_S: float = 0.2
const ZOOM_SNAP: float = 0.001
const ZOOM_SNAP_VEL: float = 0.01
const WHEEL_STEP_ACCUM: float = 60.0
#Fly duration is clamp(FLY_BASE_S + dist / FLY_PX_PER_S, FLY_MIN_S, FLY_MAX_S), eased in-out cubic.
const FLY_BASE_S: float = 0.5
const FLY_PX_PER_S: float = 2500.0
const FLY_MIN_S: float = 0.6
const FLY_MAX_S: float = 1.6
#Slow sweep over a rect: seconds per leg, seconds held at each end, and its zoom.
const SWEEP_LEG_S: float = 3.0
const SWEEP_HOLD_S: float = 0.5
const SWEEP_ZOOM: float = 2.0

const LIFT: float = 10.0
const LIFT_MS: int = 140
const DIM: float = 0.25
const DIM_MS: int = 450
const ISLET_MIN_BLOCKS: int = 400
const ISLET_FRAC: float = 0.03
const DF_CLAMP: int = 16
#Rim core is 1 - smoothstep(RIM_CORE_LO, RIM_CORE_HI, d); glow is exp(-RIM_GLOW_K * d); d in field texels (2 map px).
const RIM_CORE_LO: float = 0.3
const RIM_CORE_HI: float = 1.0
const RIM_GLOW_K: float = 0.9
#Rim on side faces is RIM_SIDE_BASE + RIM_SIDE_SHADE * face shade.
const RIM_SIDE_BASE: float = 0.55
const RIM_SIDE_SHADE: float = 0.45
const SETTLEMENT_TINT: Color = Color("#f28c28")
const SETTLE_LAYERS: PackedStringArray = ["settlements", "forts"]
const SETTLE_HIT_PRIORITY: int = 1
const ROUTE_LAYER: StringName = &"routes"
const RAIL_LAYER: StringName = &"rail"
const STRUCT_LAYER: StringName = &"structures"
const SETTLE_LABEL_MIN_ELEMENTS: int = 3
const POPUP_MS: int = 160

const TEXEL_K: float = 1.4
const TEXEL_KY: float = 1.6
const LATHE_SEGMENTS: int = 12

const NIGHT_MUL: Vector3 = Vector3(0.30, 0.34, 0.55)
const NIGHT_DIRTY_STEP: float = 1.0 / 256.0
#Rim and glow colours per nation live in MapNations.
const GLOW_CRATER_PX: float = 260.0
const FIRE_FRAMES: int = 4
const FIRE_W: int = 5
const FIRE_H: int = 8
const FIRE_FPS: int = 6
#Water motion in drift noise cells; map_water.gdshader keeps copies of the ones it reads.
const WATER_DRIFT_MIN: float = 0.6
const WATER_DRIFT_WIND: float = 1.4
#Toward-land band speed in cells per second above MINIMAL; WATER_WAVE_LEN is the band spacing in cells.
const WATER_WAVE_SPEED: float = 0.6
const WATER_WAVE_LEN: float = 6.0
#The water clock wraps every offset here; the shader lattice repeats every WATER_HASH_PERIOD cells.
const WATER_NOISE_PERIOD: float = 4096.0
const WATER_HASH_PERIOD: float = 512.0
#MINIMAL water loop: WATER_LOW_FRAMES at FIRE_FPS over WATER_LOW_LOOP_S, a whole number of fire cycles.
const WATER_LOW_FRAMES: int = 24
const WATER_LOW_LOOP_S: float = 4.0
#Seconds per tide cycle of the water clock.
const WATER_TIDE_S: float = 8.0
#ULTRA sea surface: WATER_MESH_RINGS clipmap levels of WATER_MESH_CELLS cells a side, the inner step WATER_MESH_PX doubling
#per level, and the vertex lift and swing in world units.
const WATER_MESH_PX: float = 8.0
const WATER_MESH_CELLS: int = 192
const WATER_MESH_RINGS: int = 4
const WATER_LIFT: float = 0.3
const WATER_HEIGHT: float = 3.0
#Full night from NIGHT_START_MIN to NIGHT_END_MIN (minute of day) with smoothstep ramps of NIGHT_RAMP_MIN either side.
const NIGHT_START_MIN: int = 21 * 60
const NIGHT_END_MIN: int = 5 * 60
const NIGHT_RAMP_MIN: int = 120
#Daylight tint keys over the day: x minute of day, yzw rgb. Linear between keys; first and last share a colour.
#Blue before dawn, faint purple, golden hour, white day, golden hour, red, purple, blue into night.
const DAYLIGHT_DIRTY_STEP: float = 1.0 / 64.0
const DAYLIGHT_KEYS: Array[Vector4] = [
	Vector4(0.0, 0.82, 0.88, 1.0),
	Vector4(270.0, 0.82, 0.88, 1.0),
	Vector4(330.0, 0.96, 0.82, 1.0),
	Vector4(390.0, 1.0, 0.76, 0.50),
	Vector4(480.0, 1.0, 0.92, 0.80),
	Vector4(570.0, 1.0, 1.0, 1.0),
	Vector4(960.0, 1.0, 1.0, 1.0),
	Vector4(1050.0, 1.0, 0.93, 0.80),
	Vector4(1110.0, 1.0, 0.72, 0.42),
	Vector4(1170.0, 1.0, 0.58, 0.50),
	Vector4(1230.0, 0.88, 0.66, 0.98),
	Vector4(1290.0, 0.82, 0.88, 1.0),
	Vector4(1440.0, 0.82, 0.88, 1.0),
]

const CURVE_BAKE_INTERVAL: float = 4.0

const LABEL_LEAD: int = 10
const LABEL_TITLE: int = 20
const LABEL_REGION_SEA: int = 14
const LABEL_REGION_RIVER: int = 9
const LABEL_REGION_OTHER: int = 11
const LABEL_POI: int = 10
const LABEL_POI_HOVER: int = 13
const LABEL_REGION_HOVER_ADD: int = 4
const LABEL_TITLE_HOVER_ADD: int = 4
const LABEL_LEAD_HOVER_ADD: int = 2
#Share of white mixed into a city's nation colour for its text at rest.
const LABEL_CITY_REST_WHITE: float = 0.35
#Share of white mixed into a city's nation colour for its text fully hovered.
const LABEL_CITY_HOVER_WHITE: float = 0.65
#Label size by view depth (map px along the camera axis on the plane through the camera target) past the depth of the
#bottom frame edge: full size within LABEL_NEAR_PX; titles draw at LABEL_FAR_SCALE from LABEL_FAR_PX. A label draws at the
#depth of the ground its anchor covers on screen and is admitted at the depth of its flat image point. One screen row is
#one depth, so the bottom row keeps full size at every zoom; at ZOOM_DEFAULT the top row lies about 440 px past it.
const LABEL_NEAR_PX: float = 60.0
const LABEL_FAR_PX: float = 400.0
const LABEL_FAR_SCALE: float = 0.55
#Far floor of the nation titles while the labels show nation titles only.
const LABEL_PICK_SCALE: float = 0.85
#Per MapLabelSet.Tier: depth past the bottom edge where a non-title label shrinks to 0; INF tiers keep the title floor.
const LABEL_TIER_VANISH_PX: PackedFloat32Array = [INF, 440.0, 440.0, 440.0, 440.0, 440.0]
#Smallest drawn scale at which a shrinking tier is still admitted to the cull.
const LABEL_VANISH_MIN_SCALE: float = 0.2
#Smallest scale an admitted label draws at.
const LABEL_DRAWN_MIN_SCALE: float = 0.5
#Seconds a label takes to fade in after the cull admits it and to fade out after the cull drops it.
const LABEL_EASE_S: float = 0.25
const TOOLTIP_TOP_MIN: int = 84

const LAT0_DEG: float = 45.0
const LON0_DEG: float = 100.0
const PLANET_FRACTION: float = 1.0 / 3.0
#Render curvature: bend radius at curvature 0.5, its bend amount 1 / (2 R) and the horizon fade start.
const PLANET_RADIUS: float = 5000.0
const CURVE_K: float = 1.0 / (2.0 * PLANET_RADIUS)
#World y points lean about under curvature: the water surface; mirrors map_common MAP_CURVE_REF_Y.
const CURVE_REF_Y: float = WATER_H * HEIGHT_SCALE
const HORIZON_FADE_START: float = 0.55
#Horizon distance at curvature 0: finite so fade distances and view rects stay finite.
const FLAT_HORIZON: float = 1.0e6
#Horizon fade start and end before the camera first applies; the project.godot map_curve z and w.
const FADE_DEFAULT: Vector2 = Vector2(100000.0, 1000000.0)
#Labels hide once the horizon fade of their ground point reaches this.
const LABEL_FADE_HIDE: float = 0.85
#Per view distance level (GameSettings.VIEW_DISTANCE_NAMES): chunk load margin past the camera view rect and the same
#margin in map px for instance windows and the label fade radius; 1000 chunks covers the whole map.
const VIEW_DIST_CHUNKS: PackedInt32Array = [1, 2, 4, 1000]
const VIEW_DIST_PX: PackedFloat32Array = [CHUNK_PX * 1.0, CHUNK_PX * 2.0, CHUNK_PX * 4.0, CHUNK_PX * 1000.0]
const VIEW_DIST_DEFAULT: int = 1
#Seconds a streamed chunk takes to dither in after it loads and out before it is freed.
const STREAM_FADE_S: float = 0.3
#Cull margin of map chunks and instance layers: covers the drop at the horizon at curvature 1.
const CURVE_CULL_MARGIN: float = 560.0
#Most a map shader raises a chunk vertex: the hover LIFT plus the relief-off rise of low land to the flat height.
const CULL_RISE: float = 16.0
#Prop height above its ground point at COLOR.a 1; baked into prop meshes.
const PROP_H_MAX: float = 128.0
const TERRAIN_CHUNK_VERTS: int = 60000
const PROPS_CHUNK_VERTS: int = 40000
const GROUND_CHUNK_VERTS: int = 500000
const STRUCT_CHUNK_VERTS: int = 20000
const TERRAIN_TOTAL_VERTS: int = 2000000
const BAKED_CAP_BYTES: int = 268435456
const CENSUS_TOLERANCE: float = 0.05

static func km(px: float) -> float:
	return px * KM_PER_PX

static func px_of_km(km_value: float) -> float:
	return km_value / KM_PER_PX

#Block index of the map px point (x, z), or -1 when it falls off the block grid.
static func cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= BLOCKS_X or cz >= BLOCKS_Y else cz * BLOCKS_X + cx
