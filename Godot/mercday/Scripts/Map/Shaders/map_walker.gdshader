shader_type spatial;
//Upright card slabs (MapCardLayer): atlas cell per slot and frame, hover growth from the group R channel, stepped
//wobble while moving, slow breathe while the clock is paused or the card stands still, red and black flash from the
//group A channel, camp light pool brightest on the fire side, the rest cell for seated cards, nation lift and planet lean.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

uniform sampler2D card_atlas : filter_nearest;
uniform ivec2 cell_size = ivec2(16, 18);
uniform int frames = 4;
//Cells after the walk frames in each slot; a seated card draws the first one.
uniform int rest_frames = 1;
uniform int atlas_columns = 16;
//MapGroupState row of these cards; the instance group id is the atlas slot + 1.
uniform int group_kind = 0;
uniform float hover_scale = 2.0;
uniform vec4 hover_color = vec4(0.949, 0.549, 0.157, 1.0);
uniform float wobble_deg = 6.0;
uniform float breathe = 0.04;
//1 while the game clock runs; wobble_amp eases from 1 to 0 on the CPU after it stops.
uniform float clock_running = 1.0;
uniform float wobble_amp = 1.0;

//MapCardLayer bit layout of the instance custom a byte.
const int BIT_MOVING = 1;
const int BIT_STILL = 2;
const int BIT_SEATED = 4;
const int BIT_FIRE_SIDE = 32;
const int BIT_FIRE_PLUS = 64;
const int CH_FLASH = 3;
const float WOBBLE_HZ = 2.0;
const float WOBBLE_STEPS = 4.0;
const float FRAME_HZ = 4.0;
const float BREATHE_S = 3.2;
const vec3 FLASH_RED = vec3(0.86, 0.08, 0.06);
const float CAMP_POOL = 0.9;
//A card lit from one side: pool share on the edge away from the fire, and the curve of the rise toward the fire edge.
const float FIRE_SIDE_DIM = 0.25;
const float FIRE_SIDE_CURVE = 1.5;
const float HOVER_TINT = 0.42;
const float HOVER_MUL = 1.12;

varying flat vec4 v_inst;
varying flat int v_slot;
varying flat int v_frame;
varying flat float v_hover;
varying flat float v_flash;
varying flat float v_light;
//0 lights the card evenly; 1 or -1 puts the fire toward card local +x or -x.
varying flat float v_side;
varying flat vec2 v_xz;

//Pool share at card local x (UV x, 0 to 1) for side v_side: FIRE_SIDE_DIM on the far edge to 1 on the fire edge.
float fire_side(float x, float side) {
	if (side == 0.0) {
		return 1.0;
	}
	float t = clamp(side > 0.0 ? x : 1.0 - x, 0.0, 1.0);
	return mix(FIRE_SIDE_DIM, 1.0, pow(t, FIRE_SIDE_CURVE));
}

void vertex() {
	v_inst = decode_tag(INSTANCE_CUSTOM);
	int w = int(v_inst.w);
	int gid = int(v_inst.z);
	vec4 gs = group_state(group_kind, gid);
	v_hover = gs.r;
	v_flash = gs[CH_FLASH];
	v_slot = max(gid - 1, 0);
	v_light = float((w >> 3) & 3) / 3.0;
	v_side = (w & BIT_FIRE_SIDE) == 0 ? 0.0 : ((w & BIT_FIRE_PLUS) != 0 ? 1.0 : -1.0);
	bool still = (w & BIT_STILL) != 0;
	bool moving = (w & BIT_MOVING) != 0 && !still;
	float phase = float((v_slot * 5) & 7) / 8.0;
	bool seated = (w & BIT_SEATED) != 0 && rest_frames > 0;
	int nf = max(frames, 1);
	v_frame = seated ? nf : ((moving && clock_running > 0.5) ? int(floor(TIME * FRAME_HZ + phase * float(nf))) % nf : 0);
	float t = floor((TIME * WOBBLE_HZ + phase) * WOBBLE_STEPS) / WOBBLE_STEPS;
	float wobble = moving ? radians(wobble_deg) * wobble_amp * sin(TAU * t) : 0.0;
	float rest = still ? 1.0 : 1.0 - wobble_amp;
	float breath = 1.0 + breathe * rest * sin(TAU * TIME / BREATHE_S);
	vec2 p = VERTEX.xy * mix(1.0, hover_scale, v_hover) * breath;
	float c = cos(wobble);
	float s = sin(wobble);
	VERTEX.xy = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
	vec3 m0 = MODEL_MATRIX[0].xyz; vec3 m1 = MODEL_MATRIX[1].xyz; vec3 m2 = MODEL_MATRIX[2].xyz;
	v_xz = MODEL_MATRIX[3].xz;
	float dl = prop_flat_delta(MODEL_MATRIX[3].xyz) + lift_offset(v_inst);
	float d = dl - planet_drop(v_xz);
	//Each vertex leans by its world height above MAP_CURVE_REF_Y.
	vec3 lean = vec3(0.0, d, 0.0) + planet_lean_y(MODEL_MATRIX[3].y + dl + VERTEX.y * length(m1), v_xz);
	VERTEX += to_model(lean, m0, m1, m2);
}

void fragment() {
	ivec2 cs = max(cell_size, ivec2(1));
	int cols = max(atlas_columns, 1);
	ivec2 org = ivec2(((v_slot % cols) * (max(frames, 1) + max(rest_frames, 0)) + v_frame) * cs.x, (v_slot / cols) * cs.y);
	ivec2 cell = clamp(ivec2(floor(UV * vec2(cs))), ivec2(0), cs - ivec2(1));
	vec4 col = texelFetch(card_atlas, clamp_texel(org + cell, textureSize(card_atlas, 0)), 0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = col.a;
	vec3 rgb = hover_tint(col.rgb * COLOR.rgb, hover_color.rgb, v_hover, HOVER_TINT, HOVER_MUL);
	if (v_flash > 0.0) {
		vec3 flash = (map_anim_frame & 1) == 0 ? FLASH_RED : vec3(0.0);
		rgb = mix(rgb, flash, min(1.0, v_flash * 2.0));
	}
	vec2 img = v_xz + MAP_PAD;
	vec3 lit = light_pool(day_night_at(rgb, img), v_light * CAMP_POOL * fire_side(UV.x, v_side), tag_nation(v_inst));
	ALBEDO = srgb_to_linear(mix(guild_tint(lit, img), sky_horizon_srgb(), edge_fade(img)));
}
