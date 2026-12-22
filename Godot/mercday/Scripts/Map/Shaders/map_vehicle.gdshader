shader_type spatial;
//Vehicle kits and smoke: atlas texel, normal shade, nation lift, livery recolour, horse coats, lamps, hover, airship sway.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

uniform sampler2D vehicle_atlas : filter_nearest;
uniform sampler2D vehicle_light : filter_nearest;
//Raw sRGB values like the atlas texels; MapVehicleConst.livery_colors.
uniform vec4 livery_body = vec4(0.1804, 0.1686, 0.1882, 1.0);
uniform vec4 livery_trim = vec4(0.9804, 0.8902, 0.6039, 1.0);
uniform vec4 hover_color = vec4(0.949, 0.549, 0.157, 1.0);
//Bay to coat hm rect offsets in texels, COATS order (PixelKitVehicles.hm_offsets).
uniform vec2 mane_offsets[9];
uniform bool smoke = false;
uniform bool train = false;
//Prop frame (0 or 1) of the mesh of a hovering airship, which draws both frames and shows the one the map loop is on; -1 for
//every other vehicle.
uniform int air_hover_frame = -1;

const int KIND_VEHICLE = 4;
//MapVehicleConst IRON, GOLD; LAMP is the fixed night lamp colour.
const vec3 IRON = vec3(0.1804, 0.1686, 0.1882);
const vec3 GOLD = vec3(0.9804, 0.8902, 0.6039);
const vec3 LAMP = vec3(1.0, 0.9569, 0.7529);
//Brightest channel of the lightest IR iron texel (#55505a); lighter greys keep their colour under any livery.
const float IRON_MAX = 0.36;
const float HOVER_TINT = 0.42;
const float HOVER_MUL = 1.12;
//Hovering airship on the map loop frame map_water_frame; mirrors MapVehicleConst.AIRSHIP_HOVER_* and MapConst.WATER_LOW_FRAMES.
const int AIR_HOVER_LOOP_FRAMES = 24;
const int AIR_HOVER_FLIP_FRAMES = 4;
const float AIR_HOVER_BOB_PX = 1.0;
const float AIR_HOVER_DRIFT_PX = 2.0;
const float AIR_HOVER_BOB_CYCLES = 2.0;
const float AIR_HOVER_DRIFT_CYCLES = 1.0;
//Radians added to the sway phase per vehicle id, so airships side by side do not move together.
const float AIR_HOVER_ID_PHASE = 2.4;

varying flat vec4 v_tag;
//Instance custom: x nation, y kind, z vehicle id + 1, w frame bits 0-1, coat 2-5, marks 6-7 (smoke: shade);
//train w: frame 0, class 1-2, rear nation 3-6, rear islet 7.
varying flat vec4 v_inst;
varying flat vec4 v_rect;
varying float v_shade;
varying flat vec2 v_xz;

void vertex() {
	v_tag = decode_tag(CUSTOM0);
	v_inst = decode_tag(INSTANCE_CUSTOM);
	v_rect = CUSTOM1;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float hz = max(n.x * n.x + n.z * n.z, 0.0001);
	float sd = (n.z * n.z * (n.z > 0.0 ? 0.9 : 0.82) + n.x * n.x * (n.x > 0.0 ? 0.76 : 0.96)) / hz;
	v_shade = n.y >= 0.0 ? sd + (1.0 - sd) * n.y : sd * (1.0 + 0.4 * n.y);
	vec3 m0 = MODEL_MATRIX[0].xyz; vec3 m1 = MODEL_MATRIX[1].xyz; vec3 m2 = MODEL_MATRIX[2].xyz;
	int w = int(v_inst.w);
	//Train cars mix the rear and front nation lifts along local x over the bogie span (LEN * KP * BOGIE / 2).
	float hb = (w & 6) == 2 ? 7.28 : ((w & 6) == 4 ? 6.16 : 5.6);
	float t = train ? clamp(0.5 + VERTEX.x * length(m0) / (2.0 * hb), 0.0, 1.0) : 1.0;
	vec4 rear = vec4(float(((w >> 3) & 15) | ((w >> 7) << 7)), v_inst.yzw);
	v_xz = MODEL_MATRIX[3].xz;
	float dl = prop_flat_delta(MODEL_MATRIX[3].xyz) + mix(lift_offset(rear), lift_offset(v_inst), t);
	float d = dl - planet_drop(v_xz);
	vec3 o = mat3(MODEL_MATRIX) * VERTEX;
	VERTEX += to_model(planet_tilt(o, v_xz) - o + vec3(0.0, d, 0.0), m0, m1, m2);
	VERTEX += to_model(planet_lean_y(MODEL_MATRIX[3].y + dl, v_xz), m0, m1, m2);
	if (air_hover_frame >= 0) {
		float turn = TAU * float(map_water_frame) / float(AIR_HOVER_LOOP_FRAMES) + v_inst.z * AIR_HOVER_ID_PHASE;
		vec2 drift = vec2(cos(turn * AIR_HOVER_DRIFT_CYCLES), sin(turn * AIR_HOVER_DRIFT_CYCLES)) * AIR_HOVER_DRIFT_PX;
		VERTEX += to_model(vec3(drift.x, sin(turn * AIR_HOVER_BOB_CYCLES) * AIR_HOVER_BOB_PX, drift.y), m0, m1, m2);
	}
}

//Horse coat rect offset by part role (CUSTOM0 y): body, head with blaze, leg with sock, mane.
vec2 coat_offset(int face, vec4 inst, vec4 tag) {
	int w = int(inst.w);
	int coat = clamp((w >> 2) & 15, 0, 8);
	int marks = w >> 6;
	int vk = int(tag.y);
	if (vk == 1) {
		return vec2(9.0 * float(coat), 0.0);
	} else if (vk == 2) {
		return vec2(8.0 * float(coat) + (marks == 3 && (face == 0 || face == 3) ? 4.0 : 0.0), 0.0);
	} else if (vk == 3) {
		bool sock = marks == 2 || (marks != 0 && int(tag.z) == 1);
		return vec2(4.0 * float(coat) + (sock ? 2.0 : 0.0), 0.0);
	} else if (vk == 4) {
		return mane_offsets[coat];
	}
	return vec2(0.0);
}

void fragment() {
	if (air_hover_frame >= 0 && air_hover_frame != ((map_water_frame / AIR_HOVER_FLIP_FRAMES + int(v_inst.z)) & 1)) {
		discard;
	}
	int face = tag_face(v_tag);
	vec2 org = v_rect.xy + (smoke ? vec2(0.0) : coat_offset(face, v_inst, v_tag));
	ivec2 sz = max(ivec2(v_rect.zw + 0.5), ivec2(1));
	ivec2 c = ((ivec2(floor(UV)) % sz) + sz) % sz;
	ivec2 tx = clamp_texel(ivec2(org + 0.5) + ivec2(c.x, sz.y - 1 - c.y), textureSize(vehicle_atlas, 0));
	vec4 col = texelFetch(vehicle_atlas, tx, 0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = col.a;
	vec3 t = col.rgb;
	float hi = max(t.r, max(t.g, t.b));
	float spread = hi - min(t.r, min(t.g, t.b));
	vec3 rgb = t;
	if (smoke) {
		rgb = t * (150.0 + 14.0 * v_inst.w) / 255.0;
	} else if (spread < 0.05 && t.b >= t.r && hi < IRON_MAX) {
		rgb = t * livery_body.rgb / IRON;
	} else if (t.r > 0.5 && t.g > 0.72 * t.r && t.b < 0.75 * t.g) {
		rgb = t * livery_trim.rgb / GOLD;
	}
	rgb *= (smoke ? vec3(1.0) : COLOR.rgb) * v_shade;
	float sh = int(v_inst.y) == KIND_VEHICLE ? group_state(KIND_VEHICLE, int(v_inst.z)).r : 0.0;
	rgb = hover_tint(rgb, hover_color.rgb, sh, HOVER_TINT, HOVER_MUL);
	vec4 lt = texelFetch(vehicle_light, clamp_texel(tx, textureSize(vehicle_light, 0)), 0);
	bool lit = map_light_quality >= 1 && !smoke && (int(v_tag.w) & 8) != 0 && lt.r > 0.5 && lt.a > 0.5;
	vec3 dn = day_night_at(rgb, v_xz + MAP_PAD);
	ALBEDO = srgb_to_linear(mix(guild_tint(lit ? mix(dn, LAMP, map_night) : dn, v_xz + MAP_PAD), sky_horizon_srgb(), edge_fade(v_xz + MAP_PAD)));
}
