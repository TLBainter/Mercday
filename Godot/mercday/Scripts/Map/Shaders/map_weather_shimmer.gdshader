shader_type spatial;
//Heat shimmer: the opaque scene redrawn with rising wavy shifts and a pulsing warm glare, ahead of every other transparent
//pass. Each pixel ripples by the weather field shimmer at the ground it shows, over land blocks only, so the ripple keeps
//to the hot ground of its patch and never shows over water. The quad shows only while strength is above 0, so the
//screen copy costs nothing when off.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
//0 off, 1 the full ripple: the frame peak shimmer.
uniform float strength = 0.0;
//Strength at and above which the ripple is full; a weaker peak scales it down.
uniform float full_at = 0.5;
//Screen px of the shift at full strength.
uniform float amp_px = 7.0;
//Ground distance, in camera heights, where the ripple starts and where it is full.
uniform vec2 band = vec2(0.05, 0.35);
//Screen px between ripple crests and crests per second rising up the screen.
uniform float wave_px = 14.0;
uniform float speed = 0.8;
//Share of the warm glare over the rippling ground at full strength; the glare pulses along the crests.
uniform float glare = 0.3;
const vec3 GLARE_TINT = vec3(1.0, 0.9, 0.7);
const vec3 GLARE_LIFT = vec3(0.09, 0.07, 0.04);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

//0..1 share of the field shimmer at image px img over the frame peak; 1 without a field.
float shimmer_at(vec2 img) {
	if (!wf_on()) {
		return 1.0;
	}
	return smoothstep(0.0, 1.0, clamp(wf_layer(img, 2.0).g / max(strength, 0.05), 0.0, 1.0));
}

//1 over a land block, 0 over water and sea.
float land_at(vec2 img) {
	ivec2 size = textureSize(map_block_level, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int level = int(texelFetch(map_block_level, block, 0).r * 255.0 + 0.5) & 63;
	return level < 2 ? 0.0 : 1.0;
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 view_pos = v.xyz / v.w;
	vec2 img = planet_unplace((INV_VIEW_MATRIX * vec4(view_pos, 1.0)).xyz).xz + MAP_PAD;
	float h = max(CAMERA_POSITION_WORLD.y, 1.0);
	float k = 0.0;
	if (d > 0.0) {
		k = clamp(strength / full_at, 0.0, 1.0) * smoothstep(band.x, band.y, length(view_pos) / h) * shimmer_at(img)
			* land_at(img);
	}
	vec2 px = SCREEN_UV * VIEWPORT_SIZE;
	float t = TIME * speed;
	float ph = px.y / wave_px + t * TAU + 2.0 * sin(px.x / (wave_px * 3.1) + t * 1.3);
	float ph2 = px.y / (wave_px * 0.53) + t * TAU * 1.7 + 1.7 * sin(px.x / (wave_px * 1.9) - t * 0.9);
	float wob = 0.65 * sin(ph) + 0.35 * sin(ph2);
	vec2 shift = vec2(wob, 0.6 * cos(ph * 0.9 + 0.7)) * amp_px * k;
	vec3 col = texture(screen_tex, SCREEN_UV + shift / VIEWPORT_SIZE).rgb;
	float g = glare * k * (0.55 + 0.45 * sin(ph * 0.5 + 0.8 * sin(px.x / (wave_px * 4.3) - t * 2.1)));
	ALBEDO = mix(col, min(col * GLARE_TINT + GLARE_LIFT, vec3(1.0)), g);
	ALPHA = k > 0.0 ? 1.0 : 0.0;
}
