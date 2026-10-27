//Shared map shader code: CUSTOM0 tag decode, face shade, group state lookup, lift, day and night, nation rim, sRGB decode.
//Values mirror MapConst (FACE_*, LIFT, DIM, NIGHT_MUL, RIM_*, PAD_L, PAD_T, IMG_W, IMG_H, GLOW_CRATER_PX).

global uniform vec3 map_daylight;
global uniform float map_night;
global uniform int map_anim_frame;
global uniform float map_wind;
global uniform sampler2D map_group_state;
global uniform sampler2D map_nation_glow;
global uniform sampler2D map_nation_rim;
global uniform int map_glow_level;

const int KIND_NATION = 0;
const int ISLET_BIT = 128;
const int NATION_MASK = 127;
const int FACE_MASK = 7;
const int WATER_SIDE_BIT = 8;
const int STRUCT_BIT = 8; //w bit 3: STRUCT on props (wall, tower, wall brazier), WATER_SIDE on terrain, lit on vehicles
const float MAP_LIFT = 10.0;
const float MAP_DIM = 0.25;
const vec2 MAP_PAD = vec2(800.0, 500.0);
const vec2 MAP_IMG_SIZE = vec2(5696.0, 2960.0);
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

//R highlight, G lift, B dim, A select; index 0 is none.
vec4 group_state(int kind, int index) {
	if (index <= 0) {
		return vec4(0.0);
	}
	return texelFetch(map_group_state, ivec2(clamp(index, 0, 255), clamp(kind, 0, 7)), 0);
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

vec3 day_night(vec3 albedo) {
	return albedo * map_daylight * mix(vec3(1.0), MAP_NIGHT_MUL, map_night);
}

//Palette, rim and shading math runs on sRGB values like the reference; the result is decoded once for ALBEDO.
vec3 srgb_to_linear(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(hi, lo, lessThanEqual(c, vec3(0.04045)));
}

//Lit atlas texels: the nation glow colour fades in with map_night; a nation with glow alpha 0 stays plain night.
vec3 light_emissive(vec3 rgb, int nation) {
	vec3 dark = day_night(rgb);
	vec4 glow = texelFetch(map_nation_glow, ivec2(clamp(nation, 0, 255), 0), 0);
	if (glow.a <= 0.5) {
		return dark;
	}
	return mix(dark, glow.rgb, map_night);
}

bool glow_blocked(vec2 img, vec4 tag) {
	return (int(tag.w) & STRUCT_BIT) == 0 && distance(img, MAP_GLOW_CRATER) < MAP_GLOW_CRATER_PX;
}

//Additive pool of the nation glow over an already lit colour; l is the light_map byte / 255.
vec3 light_pool(vec3 lit, float l, int nation) {
	if (map_glow_level <= 0 || l <= 0.0) {
		return lit;
	}
	vec4 g = texelFetch(map_nation_glow, ivec2(clamp(nation, 0, 255), 0), 0);
	return min(lit + g.rgb * g.a * l * LIGHT_POOL * map_night, vec3(1.0));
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

ivec2 clamp_texel(ivec2 t, ivec2 size) {
	return clamp(t, ivec2(0), max(size - ivec2(1), ivec2(0)));
}

ivec2 field_texel(vec2 img, ivec2 size) {
	return clamp_texel(ivec2(floor(img / MAP_IMG_SIZE * vec2(size))), size);
}

//d is the nation_field distance in half res texels; strength is the nation lift G.
vec3 nation_rim(vec3 col, int nation, float d, float side_shade) {
	float strength = group_state(KIND_NATION, nation).g;
	if (strength <= 0.0) {
		return col;
	}
	vec3 rim = texelFetch(map_nation_rim, ivec2(clamp(nation, 0, 255), 0), 0).rgb;
	if (side_shade < 0.99) {
		rim *= RIM_SIDE_BASE + RIM_SIDE_SHADE * side_shade;
	}
	float core = 1.0 - smoothstep(RIM_CORE_LO, RIM_CORE_HI, d);
	float glow = exp(-RIM_GLOW_K * d) * (1.0 - core);
	return mix(col, rim, strength * clamp(core * 0.95 + glow * 0.55, 0.0, 1.0));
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
