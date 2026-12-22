//Shared map shader code: CUSTOM0 tag decode, face shade, group state lookup, lift, day and night, nation rim,
//planet bend and radial placement, image edge fade and the streamed chunk dither.
//Values mirror MapConst (FACE_*, LIFT, DIM, NIGHT_MUL, RIM_*, PAD_L, PAD_T, PAD_R, PAD_B, GLOW_CRATER_PX);
//MAP_IMG_SIZE comes from map_sky_common.

#include "res://Scripts/Map/Shaders/map_sky_common.gdshaderinc"

//xy bend centre world xz; zw carry the MapCurve label fade distances, read on the CPU only. MapUniforms.set_curve.
global uniform vec4 map_curve;
//Bend amount 1 / (2 R), 0 = flat; MapUniforms.set_curve_k.
global uniform float map_curve_k;
//PAD_L, PAD_T; PAD_R, PAD_B.
const vec2 MAP_PAD = vec2(800.0, 500.0);
const vec2 MAP_PAD_END = vec2(800.0, 300.0);

//World units the surface at world_xz sits below its unbent height; mirrors MapCurve.drop.
float planet_drop(vec2 world_xz) {
	vec2 a = world_xz - map_curve.xy;
	return dot(a, a) * map_curve_k;
}

//Unit normal of the bent surface at world_xz: +y at the bend centre, leaning away from it; mirrors MapCurve.up.
vec3 planet_up(vec2 world_xz) {
	vec2 g = 2.0 * map_curve_k * (world_xz - map_curve.xy);
	return normalize(vec3(g.x, 1.0, g.y));
}

//World offset o turned so +y maps to planet_up(world_xz).
vec3 planet_tilt(vec3 o, vec2 world_xz) {
	vec3 n = planet_up(world_xz);
	vec3 k = vec3(n.z, 0.0, -n.x);
	return o * n.y + cross(k, o) + k * (dot(k, o) / (1.0 + n.y));
}

//Water surface world y (MapConst.CURVE_REF_Y): points lean about it, so the water plane only drops.
const float MAP_CURVE_REF_Y = 77.0 / 255.0 * 160.0;

//World offset of a point at world y over world_xz from its dropped spot: (y - ref) along planet_up minus along +y.
vec3 planet_lean_y(float y, vec2 world_xz) {
	return (y - MAP_CURVE_REF_Y) * (planet_up(world_xz) - vec3(0.0, 1.0, 0.0));
}

vec3 planet_lean(vec3 w) {
	return planet_lean_y(w.y, w.xz);
}

//Bent world point of unbent world point w: dropped, then leaned about MAP_CURVE_REF_Y; w itself when flat.
vec3 planet_place(vec3 w) {
	return vec3(w.x, w.y - planet_drop(w.xz), w.z) + planet_lean(w);
}

//Unbent world point of bent world point p (inverse of planet_place, five Newton steps); p itself when flat.
vec3 planet_unplace(vec3 p) {
	if (map_curve_k == 0.0) {
		return p;
	}
	vec2 a = p.xz - map_curve.xy;
	float aa = dot(a, a);
	float e0 = p.y - MAP_CURVE_REF_Y;
	float e = e0 + map_curve_k * aa;
	for (int i = 0; i < 5; i++) {
		float s = 1.0 + 2.0 * map_curve_k * e;
		e -= (e - e0 - map_curve_k * aa / (s * s)) / (1.0 + 4.0 * map_curve_k * map_curve_k * aa / (s * s * s));
	}
	vec2 u = a / (1.0 + 2.0 * map_curve_k * e);
	return vec3(map_curve.x + u.x, MAP_CURVE_REF_Y + e * sqrt(1.0 + 4.0 * map_curve_k * map_curve_k * dot(u, u)),
		map_curve.y + u.y);
}

//World vector w in the model space of a basis with orthogonal columns (rotation and scale, no shear).
vec3 to_model(vec3 w, vec3 m0, vec3 m1, vec3 m2) {
	return vec3(dot(m0, w) / max(dot(m0, m0), 1e-8), dot(m1, w) / max(dot(m1, m1), 1e-8),
		dot(m2, w) / max(dot(m2, m2), 1e-8));
}

//0 inside the play rect, 1 at the image edge and past it; per-axis pad bands, corners rounded; mirrors MapCurve.edge_fade.
float edge_fade(vec2 img) {
	vec2 lo = vec2(1.0) - smoothstep(vec2(0.0), MAP_PAD, img);
	vec2 hi = smoothstep(MAP_IMG_SIZE - MAP_PAD_END, MAP_IMG_SIZE, img);
	return min(1.0, length(max(lo, hi)));
}

//Building areas, half resolution R8 over the image; dim 0..1 darkens everything outside and gilds the areas.
global uniform sampler2D map_guild_mask : filter_linear;
global uniform float map_guild_dim;
const vec3 GUILD_GOLD = vec3(0.95, 0.78, 0.30);
const float GUILD_DIM_MUL = 0.38;

//Placement dim and gold area tint of an sRGB colour at image position img; identity while map_guild_dim is 0.
vec3 guild_tint(vec3 c, vec2 img) {
	if (map_guild_dim <= 0.0) {
		return c;
	}
	float m = texture(map_guild_mask, img / MAP_IMG_SIZE).r;
	float inside = smoothstep(0.35, 0.65, m);
	float rim = 1.0 - smoothstep(0.0, 0.18, abs(m - 0.5));
	c = mix(c, c * GUILD_DIM_MUL, map_guild_dim * (1.0 - inside));
	c = mix(c, mix(c, GUILD_GOLD, 0.28), map_guild_dim * inside);
	return mix(c, GUILD_GOLD, map_guild_dim * rim * 0.85);
}

//Stream fade of a map chunk, 0 hidden to 1 shown; MapLayer sets it while a chunk loads in or frees.
instance uniform float map_fade = 1.0;
const float BAYER4[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

//True when the 4x4 ordered dither cell of frag (FRAGCOORD.xy) lies above fade; streamed fragments discard on it.
bool stream_dither(vec2 frag, float fade) {
	ivec2 q = ivec2(mod(floor(frag), 4.0));
	return (BAYER4[q.y * 4 + q.x] + 0.5) / 16.0 > fade;
}

global uniform int map_anim_frame;
global uniform float map_wind;
//Unit wind heading on the image plane; MapUniforms.set_wind_dir.
global uniform vec2 map_wind_dir;
//GameSettings.MapQuality tiers, 0 minimal, 1 low, 2 average, 3 high, 4 ultra: water shader (MapUniforms.set_water_quality),
//night lights and water lighting (set_light_quality).
global uniform int map_water_quality;
global uniform int map_light_quality;
//MapWaterClock: band phase in cells and the drift offset in noise cells, both wrapped.
global uniform float map_water_phase;
global uniform vec2 map_water_drift;
//MINIMAL water loop frame 0..23 from MapAnimClock.
global uniform int map_water_frame;
//MapWaterClock tide cycle 0..1.
global uniform float map_water_tide;
global uniform sampler2D map_group_state;
global uniform sampler2D map_nation_glow;
global uniform sampler2D map_nation_rim;
//BakeLiftGroups hover lift group per block, block_nation byte format.
global uniform sampler2D map_block_lift : filter_nearest;

const int KIND_NATION = 0;
const int ISLET_BIT = 128;
const int NATION_MASK = 127;
const int FACE_MASK = 7;
const int WATER_SIDE_BIT = 8;
const int STRUCT_BIT = 8; //w bit 3: STRUCT on props (wall, tower, wall brazier), WATER_SIDE on terrain, lit on vehicles
const float MAP_LIFT = 10.0;
//Gate leaf props: tag kind and the leaf mesh height in world units (WallMesh.LEAF_H x KY).
const int KIND_GATE = 7;
const float GATE_LEAF_H = 19.2;
const float MAP_DIM = 0.25;
const vec3 MAP_NIGHT_MUL = vec3(0.30, 0.34, 0.55);
const float RIM_CORE_LO = 0.3;
const float RIM_CORE_HI = 1.0;
const float RIM_GLOW_K = 0.9;
const float RIM_SIDE_BASE = 0.55;
const float RIM_SIDE_SHADE = 0.45;
//Yrspholahs crater (image px) and radius; mirrors BakeFires.CRATER and MapConst.GLOW_CRATER_PX.
const vec2 MAP_GLOW_CRATER = vec2(1175.0, 1625.0);
const float MAP_GLOW_CRATER_PX = 260.0;
//Light pool strength on terrain and water at full night.
const float LIGHT_POOL = 0.75;
//Pool gain per glow level none, minimal, default, high, maximum; mirrors MapConst.GLOW_POOL_GAIN.
const float GLOW_POOL_GAIN[5] = float[5](0.0, 1.0, 1.35, 1.675, 2.0);
//Fire light in every nation: torch, brazier and camp pools and the fire share of settlement light; MapNations.GLOW_ORANGE.
const vec3 FIRE_ORANGE = vec3(1.0, 0.549, 0.18);
//x HDR boost, y centre band radius in screen uv.
global uniform vec2 map_glow;
//BakeSettleLight over the play rect: R light that goes out late, G the rest, B tone 0 fire to 1 pale, A emitter top / 255.
global uniform sampler2D map_settle_light : filter_linear, repeat_disable;
//0 in the evening to 1 in the small hours.
global uniform float map_night_late;
//Settlement light gain per glow level none, minimal, default, high, maximum; mirrors MapConst.SETTLE_LIGHT_GAIN.
const float SETTLE_LIGHT_GAIN[5] = float[5](0.0, 0.45, 0.8, 0.95, 1.1);
const float SETTLE_LATE_DIM = 0.75;
//World y over which light fades out above the emitters that cast it.
const float SETTLE_TOP_FADE = 10.0;
const vec3 SETTLE_PALE = vec3(1.0, 0.9, 0.72);
const float SETTLE_NATION_MIX = 0.25;
//Contrast power on the baked light, so pools stay bright at doors and fall dark between buildings.
const float SETTLE_CONTRAST = 1.7;
const float SETTLE_SURFACE = 0.6;

//Editor layer view; heights in world units: HEIGHT_SCALE 160 x (WATER_H 77/255 + k x TERRACE 10.5/255).
global uniform bool map_show_relief;
global uniform bool map_show_color;
global uniform sampler2D map_block_level : filter_nearest;
const float MAP_LAND_MIN_Y = 79.625 / 255.0 * 160.0;
const float MAP_FLAT_Y = 87.5 / 255.0 * 160.0;
const vec3 MAP_NEUTRAL_LAND = vec3(0.62);
const vec3 MAP_NEUTRAL_WATER = vec3(0.42);

//x nation byte (bit 7 = islet), y group kind, z group index, w face bits 0-2, water (terrain) or STRUCT bit 3, sway 4-7.
vec4 decode_tag(vec4 custom0) {
	return floor(custom0 * 255.0 + 0.5);
}

int tag_nation(vec4 tag) {
	return int(tag.x) & NATION_MASK;
}

bool tag_islet(vec4 tag) {
	return (int(tag.x) & ISLET_BIT) != 0;
}

int tag_face(vec4 tag) {
	return int(tag.w) & FACE_MASK;
}

bool tag_water_side(vec4 tag) {
	return (int(tag.w) & WATER_SIDE_BIT) != 0;
}

//0 top, 1 S, 2 W, 3 E, 4 N.
float face_shade(float face_code) {
	int f = int(face_code);
	if (f == 1) {
		return 0.62;
	}
	if (f == 2) {
		return 0.78;
	}
	if (f == 3) {
		return 0.50;
	}
	if (f == 4) {
		return 0.45;
	}
	return 1.0;
}

//Half a block (1 map px) from a side face back into the block that owns it.
vec2 face_nudge(int face) {
	if (face == 1) {
		return vec2(0.0, -1.0);
	}
	if (face == 2) {
		return vec2(1.0, 0.0);
	}
	if (face == 3) {
		return vec2(-1.0, 0.0);
	}
	if (face == 4) {
		return vec2(0.0, 1.0);
	}
	return vec2(0.0);
}

//R highlight, G lift, B dim, A select (flash on the WALKER row); index 0 is none.
vec4 group_state(int kind, int index) {
	if (index <= 0) {
		return vec4(0.0);
	}
	return texelFetch(map_group_state, ivec2(clamp(index, 0, 255), clamp(kind, 0, 7)), 0);
}

//Hover tint of rgb at hover weight h (the group R channel): mixed toward tint by tint_k, brightened by mul at full hover.
vec3 hover_tint(vec3 rgb, vec3 tint, float h, float tint_k, float mul) {
	return mix(rgb, tint, tint_k * h) * mix(1.0, mul, h);
}

float group_lift(int kind, int index) {
	return group_state(kind, index).g * MAP_LIFT;
}

//Max of the nation row and the group row; islets never lift.
float lift_offset(vec4 tag) {
	if (tag_islet(tag)) {
		return 0.0;
	}
	return max(group_lift(KIND_NATION, tag_nation(tag)), group_lift(int(tag.y), int(tag.z)));
}

//Nation lift of the ground block under image px img, from the block_lift byte (bit 7 no lift).
float ground_lift(vec2 img) {
	ivec2 size = textureSize(map_block_lift, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int b = int(texelFetch(map_block_lift, block, 0).r * 255.0 + 0.5);
	if ((b & ISLET_BIT) != 0) {
		return 0.0;
	}
	return group_lift(KIND_NATION, b & NATION_MASK);
}

//Props lift by their tag nation; an untagged prop (bridge deck) or one with the islet bit (debris in water) follows the
//ground under each vertex. STRUCT props (great walls, towers, wall braziers) never lift. Gate leaves sink by the gate row
//lift x 2 leaf heights, so an open gate (lift 1) leaves an empty arch.
float prop_lift(vec4 tag, vec2 img) {
	if (int(tag.y) == KIND_GATE) {
		return -group_state(KIND_GATE, int(tag.z)).g * 2.0 * GATE_LEAF_H;
	}
	if ((int(tag.w) & STRUCT_BIT) != 0) {
		return 0.0;
	}
	float own = tag_nation(tag) == 0 || tag_islet(tag) ? ground_lift(img) : group_lift(KIND_NATION, tag_nation(tag));
	return max(own, group_lift(int(tag.y), int(tag.z)));
}

//Frame weather grade, no flash: for screen wide layers.
vec3 day_night(vec3 albedo) {
	return weather_grade(albedo * map_daylight * mix(vec3(1.0), MAP_NIGHT_MUL, map_night));
}

//Weather grade and lightning of the world point at image px img.
vec3 day_night_at(vec3 albedo, vec2 img) {
	return flash_at(weather_grade_at(albedo * map_daylight * mix(vec3(1.0), MAP_NIGHT_MUL, map_night), img), img);
}

//Lit atlas texels: the nation glow colour fades in with map_night; a nation with glow alpha 0 stays plain night.
vec3 light_emissive(vec3 rgb, int nation, vec2 img) {
	vec3 dark = day_night_at(rgb, img);
	vec4 glow = texelFetch(map_nation_glow, ivec2(clamp(nation, 0, 255), 0), 0);
	if (glow.a <= 0.5) {
		return dark;
	}
	return mix(dark, glow.rgb, map_night);
}

bool glow_blocked(vec2 img, vec4 tag) {
	return (int(tag.w) & STRUCT_BIT) == 0 && distance(img, MAP_GLOW_CRATER) < MAP_GLOW_CRATER_PX;
}

//Additive fire pool over an already lit colour; l is the light_map byte / 255. A nation with glow alpha 0 stays dark.
vec3 light_pool(vec3 lit, float l, int nation) {
	if (map_light_quality <= 0 || l <= 0.0) {
		return lit;
	}
	float a = texelFetch(map_nation_glow, ivec2(clamp(nation, 0, 255), 0), 0).a;
	float gain = LIGHT_POOL * GLOW_POOL_GAIN[clamp(map_light_quality, 0, 4)];
	return min(lit + FIRE_ORANGE * a * l * gain * map_night, vec3(1.0));
}

//HDR push for lit texels and flame cards past the glow threshold: centre weight on screen times the zoom weight in x.
float glow_boost(vec2 screen_uv) {
	return map_glow.x * map_night * (1.0 - smoothstep(0.0, map_glow.y, distance(screen_uv, vec2(0.5))));
}

//Image px past the play rect over which settlement light fades out; the bake covers the play rect only.
const float SETTLE_EDGE_FADE = 16.0;

vec4 settle_light_at(vec2 img) {
	vec2 hi = MAP_IMG_SIZE - MAP_PAD_END;
	vec4 s = texture(map_settle_light, (img - MAP_PAD) / (hi - MAP_PAD));
	float past = length(max(max(MAP_PAD - img, img - hi), vec2(0.0)));
	s.rg *= 1.0 - smoothstep(0.0, SETTLE_EDGE_FADE, past);
	return s;
}

//Adds baked settlement light s to an already lit colour; col is the surface colour before night, k a per surface gain.
//The fire share of the tone stays FIRE_ORANGE; the pale share leans toward the nation glow. A nation with glow alpha 0
//stays dark.
vec3 settle_light(vec3 lit, vec3 col, vec4 s, float wy, int nation, float k) {
	if (map_light_quality <= 0 || map_night <= 0.0 || k <= 0.0) {
		return lit;
	}
	vec4 g = texelFetch(map_nation_glow, ivec2(clamp(nation, 0, 255), 0), 0);
	if (g.a <= 0.5) {
		return lit;
	}
	float l = s.r * (1.0 - SETTLE_LATE_DIM * map_night_late) + s.g;
	l = pow(clamp(l, 0.0, 1.0), SETTLE_CONTRAST) * (1.0 - smoothstep(s.a * 255.0, s.a * 255.0 + SETTLE_TOP_FADE, wy));
	vec3 tone = mix(FIRE_ORANGE, mix(SETTLE_PALE, g.rgb, SETTLE_NATION_MIX), s.b);
	float gain = SETTLE_LIGHT_GAIN[clamp(map_light_quality, 0, 4)] * k * map_night;
	return min(lit + tone * l * gain * SETTLE_SURFACE * (col * 0.9 + 0.12), vec3(1.0));
}

//Prop pool from the light_map R byte: top faces full, side faces half.
vec3 prop_pool(vec3 lit, float l, int face, int nation) {
	return light_pool(lit, face == 0 ? l : 0.5 * l, nation);
}

const float POOL_RY = 8.0; //vertical reach in px of a fire pool; mirrors BakeLightMap.POOL_RY
//3D pool: R is 1 - (dxz / r)^2, G the fire base y in px (255 ruin); wy is the fragment world y before flat and lift.
float torch_pool(vec4 lm, float wy) {
	float dy = (wy - lm.g * 255.0) / POOL_RY;
	return lm.g > 0.998 ? 0.0 : clamp(lm.r - dy * dy, 0.0, 1.0);
}

//Merc camp lights from MapCampPool.set_lights: texel i holds x, y image px, radius px and flicker phase, nearest first.
//The constants mirror the MapCampPool LIGHT_, FLICKER_ ones.
global uniform sampler2D map_camp_lights : filter_nearest, repeat_disable;
global uniform int map_camp_count;
//Strength 0..1 from camera nearness; MapCampPool.near_strength.
global uniform float map_camp_near;
const int CAMP_LIGHT_MAX = 32;
//From this light quality the camp light replaces the baked light_map disc; from the soft one it is wider and softer.
const int CAMP_LIGHT_MIN_QUALITY = 2;
const int CAMP_LIGHT_SOFT_QUALITY = 3;
const float CAMP_LIGHT_WIDE = 1.25;
const float CAMP_LIGHT_CAP = 1.25;
const float CAMP_FLICKER_AMP[5] = float[5](0.0, 0.0, 0.18, 0.22, 0.25);
const vec3 CAMP_FLICKER_HZ = vec3(7.3, 12.9, 23.1);
const vec3 CAMP_FLICKER_MIX = vec3(0.5, 0.3, 0.2);
const vec3 CAMP_FLICKER_PHASE = vec3(1.0, 1.7, 2.3);

float camp_flicker(float phase, int q, float time) {
	vec3 w = sin(vec3(time) * CAMP_FLICKER_HZ + vec3(phase) * CAMP_FLICKER_PHASE);
	return 1.0 + CAMP_FLICKER_AMP[q] * dot(w, CAMP_FLICKER_MIX);
}

//Summed flickering radial falloff of the listed camps at img: 1 at a fire, 0 past its radius, capped at CAMP_LIGHT_CAP.
float camp_light(vec2 img, float time) {
	int q = clamp(map_light_quality, 0, 4);
	bool soft = q >= CAMP_LIGHT_SOFT_QUALITY;
	float wide = soft ? CAMP_LIGHT_WIDE : 1.0;
	int n = min(map_camp_count, CAMP_LIGHT_MAX);
	float sum = 0.0;
	for (int i = 0; i < CAMP_LIGHT_MAX; i++) {
		if (i >= n) {
			break;
		}
		vec4 c = texelFetch(map_camp_lights, ivec2(i, 0), 0);
		float t = distance(img, c.xy) / max(c.z * wide, 0.001);
		if (t < 1.0) {
			float f = soft ? 1.0 - smoothstep(0.0, 1.0, t) : (1.0 - t * t) * (1.0 - t * t);
			sum += f * camp_flicker(c.w, q, time);
		}
	}
	return min(sum, CAMP_LIGHT_CAP);
}

//Seconds per fire frame, 1 / MapConst.FIRE_FPS: the flicker steps with map_anim_frame, which redraws the gated map.
const float CAMP_FLICKER_FRAME_S = 1.0 / 6.0;

//Pool level for a ground fragment: the camp light by nearness from CAMP_LIGHT_MIN_QUALITY, else 0.
float camp_pool(vec2 img) {
	if (map_light_quality < CAMP_LIGHT_MIN_QUALITY || map_camp_count <= 0 || map_camp_near <= 0.0) {
		return 0.0;
	}
	return camp_light(img, float(map_anim_frame) * CAMP_FLICKER_FRAME_S) * map_camp_near;
}

ivec2 clamp_texel(ivec2 t, ivec2 size) {
	return clamp(t, ivec2(0), max(size - ivec2(1), ivec2(0)));
}

ivec2 field_texel(vec2 img, ivec2 size) {
	return clamp_texel(ivec2(floor(img / MAP_IMG_SIZE * vec2(size))), size);
}

//d is the nation_field distance in half res texels; rim_g is the nation lift G.
vec3 nation_rim(vec3 col, int nation, float d, float side_shade) {
	float rim_g = group_state(KIND_NATION, nation).g;
	if (rim_g <= 0.0) {
		return col;
	}
	vec3 rim = texelFetch(map_nation_rim, ivec2(clamp(nation, 0, 255), 0), 0).rgb;
	if (side_shade < 0.99) {
		rim *= RIM_SIDE_BASE + RIM_SIDE_SHADE * side_shade;
	}
	float core = 1.0 - smoothstep(RIM_CORE_LO, RIM_CORE_HI, d);
	float glow = exp(-RIM_GLOW_K * d) * (1.0 - core);
	return mix(col, rim, rim_g * clamp(core * 0.95 + glow * 0.55, 0.0, 1.0));
}

//Unclaimed land has no state texel; any two nations hold the shared dim, since at most one is focused.
float nation_dim(int nation) {
	if (nation > 0) {
		return group_state(KIND_NATION, nation).b;
	}
	return max(group_state(KIND_NATION, 1).b, group_state(KIND_NATION, 2).b);
}

//With relief off, terrain vertices above the water line drop to the shore top.
float flat_land_delta(float world_y) {
	if (map_show_relief || world_y < MAP_LAND_MIN_Y) {
		return 0.0;
	}
	return MAP_FLAT_Y - world_y;
}

//Land block level code (2 river floor, 3 shore, n >= 4 is n + 5 terraces) to its top height.
float level_top_y(int level) {
	if (level == 2) {
		return 84.0 / 255.0 * 160.0;
	}
	if (level == 3) {
		return MAP_FLAT_Y;
	}
	return float(level + 5) * 10.5 / 255.0 * 160.0;
}

//With relief off, props move by the drop of the land block under world_pos; water and sea blocks do not move.
float prop_flat_delta(vec3 world_pos) {
	if (map_show_relief) {
		return 0.0;
	}
	ivec2 size = textureSize(map_block_level, 0);
	ivec2 block = clamp(ivec2(floor((world_pos.xz + MAP_PAD) * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int level = int(texelFetch(map_block_level, block, 0).r * 255.0 + 0.5) & 63;
	if (level < 2) {
		return 0.0;
	}
	return MAP_FLAT_Y - level_top_y(level);
}
