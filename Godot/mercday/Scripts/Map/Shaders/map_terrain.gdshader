shader_type spatial;
//Terrain chunks: palette colour by cell index, river and lake motion, face shade, nation dim, rim and lift, then day and
//night.
render_mode unshaded, cull_back, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform sampler2D map_cell_index : filter_nearest;
global uniform sampler2D map_palette : filter_nearest;
//MapConst.WATER_SIDE, set in Resources/Map/Materials/terrain.tres.
uniform float water_side_mul = 1.0;
global uniform sampler2D map_nation_field : filter_linear;
global uniform sampler2D map_light_map : filter_nearest;
//Placement ghost: xy reserve origin image px, zw size px (zero hides it); colour rgb with fill strength a.
global uniform vec4 map_guild_ghost;
global uniform vec4 map_guild_ghost_color;
const float GUILD_GHOST_SQUARE = 9.0;
//Settlement light on water next to the shore.
const float SETTLE_WATER = 0.45;
//BakeWaterFlow per block: R angle step 0..63 (0 east, counter clockwise) in bits 0-5 and the class in bits 6-7,
//G speed 0..1.
global uniform sampler2D map_water_flow : filter_nearest;

//BakePalette.WATER_BASE; water classes and the grey ramp river 254 and sea 255 skip the nation dim.
const int PALETTE_WATER_MIN = 128;
//BakeWaterFlow.RIVER and LAKE.
const int FLOW_RIVER = 1;
const int FLOW_LAKE = 2;
//Pattern period in image px: map_water_phase wraps every 12 cells (24 px) and scrolls by whole periods, so the loop
//never jumps.
const float FLOW_PERIOD = 24.0;
const float FLOW_SEG = 3.0;
const float FLOW_STREAK = 0.62;
const float FLOW_LIGHT = 0.16;
const float FLOW_FLECK = 0.985;
const float FLOW_FLECK_MIX = 0.5;
const float LAKE_SHIMMER = 0.7;
const float LAKE_SHIMMER_MIX = 0.05;
const float FALL_BAND = 2.0;
const float FALL_LIGHT = 0.22;
const float FALL_FOOT = 0.42;

varying flat vec4 v_tag;
varying vec2 v_img;
varying float v_wy;
//Owner nation and not-islet flag times a top weight, then the weight; side bottom vertices carry the neighbour.
varying vec3 v_own;

void vertex() {
	vec4 tag = decode_tag(CUSTOM0);
	int face = tag_face(tag);
	v_tag = tag;
	v_img = VERTEX.xz + MAP_PAD + face_nudge(face);
	float top = (face == 0 || (VERTEX_ID % 4) < 2) ? 1.0 : 0.0;
	float rimmed = tag_islet(tag) ? 0.0 : 1.0;
	v_own = vec3(float(tag_nation(tag)) * top, top, rimmed * top);
	v_wy = VERTEX.y;
	VERTEX.y += flat_land_delta(VERTEX.y) + lift_offset(tag);
	VERTEX = planet_place(VERTEX);
}

//Integer triple to 0..1.
float flow_hash(ivec3 p) {
	uvec3 q = uvec3(p) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	n = n ^ (n >> 16u);
	n = n * 2246822519u;
	n = n ^ (n >> 13u);
	return float(n) / 4294967295.0;
}

//Pixel snapped 2 tone streaks per strip along angle a, drifting m px per phase px, with sparse flecks winking on the phase.
vec3 river_streaks(vec3 col, vec2 img, float a, float m) {
	vec2 px = floor(img) + 0.5;
	vec2 dir = vec2(cos(a), -sin(a));
	int strip = int(floor(dot(px, vec2(-dir.y, dir.x))));
	float u = mod(dot(px, dir) - map_water_phase * 2.0 * m + flow_hash(ivec3(strip, 0, 0)) * FLOW_PERIOD, FLOW_PERIOD);
	float tone = flow_hash(ivec3(strip, int(floor(u / FLOW_SEG)), 1)) > FLOW_STREAK ? FLOW_LIGHT : 0.0;
	int wink = int(floor(map_water_phase * 3.0));
	if (flow_hash(ivec3(strip, int(floor(u)), wink * 4 + 3)) > FLOW_FLECK) {
		tone = FLOW_FLECK_MIX;
	}
	return mix(col, vec3(1.0), tone);
}

//Still water: a faint per cell shimmer stepping on whole phase cells and the river flecks at fixed pixels.
vec3 lake_shimmer(vec3 col, vec2 img, ivec2 cell) {
	float tone = flow_hash(ivec3(cell, int(floor(map_water_phase)) * 4 + 2)) > LAKE_SHIMMER ? LAKE_SHIMMER_MIX : 0.0;
	if (flow_hash(ivec3(ivec2(floor(img)), int(floor(map_water_phase * 3.0)) * 4 + 1)) > FLOW_FLECK) {
		tone = FLOW_FLECK_MIX;
	}
	return mix(col, vec3(1.0), tone);
}

//2 px bands falling down a river face per px column at 2m px per phase px; foot is px above the face bottom.
vec3 fall_bands(vec3 col, float across, float foot, float m) {
	float f = floor(foot);
	float u = mod(f + map_water_phase * 4.0 * m, FLOW_PERIOD);
	float tone = flow_hash(ivec3(int(floor(across)), int(floor(u / FALL_BAND)), 5)) > 0.5 ? FALL_LIGHT : 0.0;
	return mix(col, vec3(1.0), f < FALL_BAND ? FALL_FOOT : tone);
}

void fragment() {
	if (stream_dither(FRAGCOORD.xy, map_fade)) {
		discard;
	}
	ivec2 cells = textureSize(map_cell_index, 0);
	ivec2 cell = clamp(ivec2(floor(v_img * 0.5)), ivec2(0), max(cells - ivec2(1), ivec2(0)));
	int index = int(texelFetch(map_cell_index, cell, 0).r * 255.0 + 0.5);
	vec3 col = texelFetch(map_palette, ivec2(index, 0), 0).rgb;
	int face = tag_face(v_tag);
	bool water = index >= PALETTE_WATER_MIN || tag_water_side(v_tag);
	float fall_h = fwidth(v_wy) / max(fwidth(v_own.y), 0.00001);
	if (!map_show_color) {
		col = index >= PALETTE_WATER_MIN ? MAP_NEUTRAL_WATER : MAP_NEUTRAL_LAND;
	} else {
		vec4 flow = texelFetch(map_water_flow, clamp_texel(cell, textureSize(map_water_flow, 0)), 0);
		int fr = int(flow.r * 255.0 + 0.5);
		int fclass = fr >> 6;
		float m = 1.0 + floor(flow.g * 3.0 + 0.5);
		bool river = fclass == FLOW_RIVER && tag_water_side(v_tag);
		if (face > 0 && river) {
			col = fall_bands(col, (face == 1 || face == 4) ? v_img.x : v_img.y, v_own.y * fall_h, m);
		} else if (face == 0 && river) {
			col = river_streaks(col, v_img, float(fr & 63) * 6.28318531 / 64.0, m);
		} else if (face == 0 && fclass == FLOW_LAKE) {
			col = lake_shimmer(col, v_img, cell);
		}
	}
	float shade = face_shade(float(face));
	col *= shade;
	if (face > 0 && tag_water_side(v_tag)) {
		col *= water_side_mul;
	}
	int nation = int(v_own.x / max(v_own.y, 0.0001) + 0.5);
	if (!water) {
		col *= 1.0 - MAP_DIM * nation_dim(nation);
	}
	if (nation > 0 && (water || v_own.z / max(v_own.y, 0.0001) > 0.5)) {
		float d = texture(map_nation_field, v_img / MAP_IMG_SIZE).r * 255.0 / 16.0;
		col = nation_rim(col, nation, d, shade);
	}
	vec3 lit = day_night_at(col, v_img);
	vec4 lm = texelFetch(map_light_map, clamp_texel(cell, textureSize(map_light_map, 0)), 0);
	float l = max(torch_pool(lm, v_wy), camp_pool(v_img));
	ivec2 ft = field_texel(v_img, textureSize(map_nation_field, 0));
	int pool_nation = int(texelFetch(map_nation_field, ft, 0).g * 255.0 + 0.5);
	if (l > 0.0 && !water) {
		lit = light_pool(lit, l, pool_nation);
	}
	lit = settle_light(lit, col, settle_light_at(v_img), v_wy, pool_nation, water ? SETTLE_WATER : 1.0);
	if (!water) {
		lit = guild_tint(lit, v_img);
	}
	if (map_guild_ghost.z > 0.0) {
		vec2 q = v_img - map_guild_ghost.xy;
		vec2 sz = map_guild_ghost.zw;
		if (q.x >= 0.0 && q.y >= 0.0 && q.x < sz.x && q.y < sz.y) {
			float edge = min(min(q.x, sz.x - q.x), min(q.y, sz.y - q.y));
			vec2 cell = mod(q, GUILD_GHOST_SQUARE);
			float grid = (cell.x < 1.0 || cell.y < 1.0) ? 0.18 : 0.0;
			lit = mix(lit, map_guild_ghost_color.rgb, map_guild_ghost_color.a);
			lit = mix(lit, vec3(1.0), max(grid, edge < 2.0 ? 0.95 : 0.0));
		}
	}
	lit = mix(lit, sky_horizon_srgb(), edge_fade(v_img));
	ALBEDO = srgb_to_linear(clamp(lit, vec3(0.0), vec3(1.0)));
}
