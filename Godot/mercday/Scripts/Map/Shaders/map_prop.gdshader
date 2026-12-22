shader_type spatial;
//Pixel model props: atlas texel per model unit through the rect wrap, prop face shade, nation dim and rim, sway.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform sampler2D map_prop_atlas : filter_nearest;
global uniform sampler2D map_prop_light : filter_nearest;
global uniform sampler2D map_light_map : filter_nearest;
//World units of sway at the model top.
uniform float sway_amp = 1.5;
uniform float rim_r = 0.0;
//Mirrors MapConst.SETTLEMENT_TINT; used as the hover tint for settlements without a nation.
uniform vec4 settlement_tint : source_color = vec4(0.949, 0.549, 0.157, 1.0);

const int KIND_SETTLEMENT = 1;
//Share of lit windows on in the evening and in the small hours; civic light keeps its windows on.
const float WINDOWS_EVENING = 0.85;
const float WINDOWS_LATE = 0.3;
//Share of the window hash range over which a window dims out as the lit share falls past it.
const float WINDOW_FADE = 0.04;
//Image px from a side face to where it samples settlement light; gain on top faces and on side faces.
const float SETTLE_FACE_OUT = 3.0;
const float SETTLE_TOP_K = 0.4;
//Face codes 0 top, 1 s, 2 w, 3 e, 4 n, 5 rs.
const float PROP_SHADE[6] = float[6](1.0, 0.9, 0.96, 0.76, 0.82, 0.98);

varying flat vec4 v_tag;
//Atlas rect in texels: x, y origin, z width, w height.
varying flat vec4 v_rect;
//Image px of the vertex for the crater test.
varying vec2 v_img;
varying float v_wy;

//xy camera target image px, z radius px, w tier 0 off, 1 gust noise, 2 gust plus bend.
global uniform vec4 map_sway;
//Gust scroll at the last wind write (xy) and the TIME of that write (z); MapWind rebases it on every write.
global uniform vec4 map_wind_scroll;
const float SWAY_NOISE_SCALE = 0.012;
const float SWAY_GUST_SPEED = 0.35;

float sway_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sway_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = mix(sway_hash(i), sway_hash(i + vec2(1.0, 0.0)), u.x);
	float b = mix(sway_hash(i + vec2(0.0, 1.0)), sway_hash(i + vec2(1.0, 1.0)), u.x);
	return mix(a, b, u.y) * 2.0 - 1.0;
}

//Static per window: atlas texel and a coarse image cell, so windows switch by time, never by frame.
float window_hash(ivec2 tx, vec2 img) {
	return fract(sin(dot(vec4(vec2(tx), floor(img / 16.0)), vec4(12.9898, 78.233, 37.719, 4.581))) * 43758.5453);
}

//Sway along the wind: a gust noise scrolling along map_wind_dir from map_wind_scroll, plus a two frequency bend at tier
//2; 0 past the radius.
vec2 sway_offset(float weight, vec2 img, vec2 uv2) {
	float d = distance(img, map_sway.xy);
	if (weight <= 0.0 || map_sway.w < 0.5 || d >= map_sway.z) {
		return vec2(0.0);
	}
	float k = weight * map_wind * sway_amp * uv2.x * (1.0 - smoothstep(0.8 * map_sway.z, map_sway.z, d));
	vec2 scroll = map_wind_scroll.xy + map_wind_dir * (TIME - map_wind_scroll.z) * SWAY_GUST_SPEED;
	float off = sway_noise(img * SWAY_NOISE_SCALE - scroll);
	if (map_sway.w > 1.5) {
		off += 0.35 * sin(TIME * 1.3 + uv2.y) + 0.15 * sin(TIME * 3.1 + uv2.y * 2.0);
	}
	return map_wind_dir * k * off;
}

void vertex() {
	vec4 tag = decode_tag(CUSTOM0);
	v_tag = tag;
	v_rect = CUSTOM1;
	v_img = VERTEX.xz + MAP_PAD;
	v_wy = VERTEX.y;
	VERTEX.y += prop_flat_delta(VERTEX) + prop_lift(tag, v_img);
	VERTEX.xz += sway_offset(float(int(tag.w) >> 4) / 15.0, v_img, UV2);
	//Radial lean: each vertex leans by its world height above MAP_CURVE_REF_Y, as the terrain columns.
	VERTEX = planet_place(VERTEX);
}

void fragment() {
	if ((int(v_tag.w) & STRUCT_BIT) == 0 && stream_dither(FRAGCOORD.xy, map_fade)) {
		discard;
	}
	ivec2 sz = max(ivec2(v_rect.zw + 0.5), ivec2(1));
	ivec2 c = ((ivec2(floor(UV)) % sz) + sz) % sz;
	ivec2 tx = ivec2(v_rect.xy + 0.5) + ivec2(c.x, sz.y - 1 - c.y);
	vec4 col = texelFetch(map_prop_atlas, tx, 0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = col.a;
	int nation = tag_nation(v_tag);
	vec3 rgb = col.rgb * COLOR.rgb * PROP_SHADE[clamp(tag_face(v_tag), 0, 5)];
	rgb *= 1.0 - MAP_DIM * nation_dim(nation);
	vec3 rim = texelFetch(map_nation_rim, ivec2(clamp(nation, 0, 255), 0), 0).rgb;
	rgb = mix(rgb, rim, rim_r * group_state(KIND_NATION, nation).r);
	if (int(v_tag.y) == KIND_SETTLEMENT) {
		float sh = group_state(KIND_SETTLEMENT, int(v_tag.z)).r;
		vec3 hc = nation == 0 ? settlement_tint.rgb : rim;
		rgb = hover_tint(rgb, hc, sh, 0.42, 1.12);
	}
	vec4 lt = texelFetch(map_prop_light, tx, 0);
	vec4 lm = texelFetch(map_light_map, clamp_texel(ivec2(floor(v_img * 0.5)), textureSize(map_light_map, 0)), 0);
	float on = 1.0;
	bool lit = map_light_quality >= 1 && lt.r > 0.5 && lt.a > 0.5 && !glow_blocked(v_img, v_tag) && lm.g < 0.998;
	int face = tag_face(v_tag);
	bool top = face == 0 || face == 5;
	vec4 sl = settle_light_at(top ? v_img : v_img - face_nudge(face) * SETTLE_FACE_OUT);
	if (lit && int(v_tag.y) == KIND_SETTLEMENT) {
		float civic = sl.g / max(sl.r + sl.g, 0.001);
		float thr = mix(mix(WINDOWS_EVENING, WINDOWS_LATE, map_night_late), 1.0, civic);
		on = clamp((thr - window_hash(tx, v_img)) / WINDOW_FADE, 0.0, 1.0);
		lit = on > 0.0;
	}
	vec3 base = lit ? mix(day_night_at(rgb, v_img), light_emissive(rgb, nation, v_img), on) : day_night_at(rgb, v_img);
	vec3 pooled = prop_pool(base, torch_pool(lm, v_wy), face, nation);
	float lit_k = lit ? on : 0.0;
	if (lit_k < 1.0 && map_light_quality >= 2) {
		pooled = mix(settle_light(pooled, rgb, sl, v_wy, nation, top ? SETTLE_TOP_K : 1.0), pooled, lit_k);
	}
	ALBEDO = srgb_to_linear(mix(guild_tint(pooled, v_img), sky_horizon_srgb(), edge_fade(v_img)));
	ALBEDO *= 1.0 + glow_boost(SCREEN_UV) * lit_k;
}
