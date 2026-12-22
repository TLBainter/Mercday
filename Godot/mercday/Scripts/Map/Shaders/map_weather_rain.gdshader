shader_type spatial;
//Rain streaks: thin quads along the fall direction, brightest at the head, hidden by geometry. Each drop takes
//map_rain_tint moved toward the nation Rain Tint field where it falls, and the Rain Glow field moves it toward a self lit
//tint that keeps its colour at night. Drops fade in over RAIN_FADE_IN of the column under the cloud base. Where the
//tint weight climbs from the walled edge (WALL_GAP) no drop falls, so the tinted rain stays clear of the wall top, and
//under a full weight only TINT_SHARE of the drops fall, so the self lit rain stays sparse.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc"

const float RAIN_FADE_IN = 0.3;
//Share of its own tint a drop keeps at night, so storm rain still reads in the dark.
const float RAIN_NIGHT_FLOOR = 0.7;
//Tint weights over which drops fade out (x to y) and back in (z to w) inside a tinted nation's edge.
const vec4 WALL_GAP = vec4(0.0, 0.08, 0.35, 0.9);
const float TINT_SHARE = 0.25;

//Nation Rain Tint rgb premultiplied by its weight, weight in alpha; Rain Glow times its weight in r. By image uv.
uniform sampler2D nation_rain : hint_default_transparent, filter_linear, repeat_disable;
uniform sampler2D nation_glow : hint_default_transparent, filter_linear, repeat_disable;

varying vec3 v_tint;
varying float v_glow;

void vertex() {
	vec2 img;
	vec2 wrap;
	float fall;
	float near;
	float keep;
	VERTEX = precip_vertex(VERTEX, INSTANCE_CUSTOM, TIME, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE,
		true, INSTANCE_ID, img, wrap, fall, near, keep);
	v_img = img;
	v_wrap = wrap;
	v_fall = fall;
	v_near = near;
	vec4 nation = textureLod(nation_rain, img / MAP_IMG_SIZE, 0.0);
	float gap = smoothstep(WALL_GAP.x, WALL_GAP.y, nation.a) * (1.0 - smoothstep(WALL_GAP.z, WALL_GAP.w, nation.a));
	float share = mix(1.1, TINT_SHARE, nation.a);
	v_keep = keep * (1.0 - gap) * (1.0 - smoothstep(share - 0.1, share, fract(float(INSTANCE_ID) * 0.7548777)));
	v_tint = map_rain_tint * (1.0 - nation.a) + nation.rgb;
	v_glow = textureLod(nation_glow, img / MAP_IMG_SIZE, 0.0).r;
}

void fragment() {
	float across = smoothstep(1.0, 0.35, abs(UV.x * 2.0 - 1.0));
	float a = mix(0.25, 1.0, smoothstep(0.0, 0.8, UV.y)) * across * mix(0.6, 0.95, map_precip.x) * mix(1.0, 1.35, v_glow);
	a *= smoothstep(0.0, RAIN_FADE_IN, v_fall) * smoothstep(1.0, 0.9, v_fall);
	a *= precip_wrap_fade(v_wrap) * v_near * v_keep * (1.0 - edge_fade(v_img));
	vec3 day = max(day_night(v_tint) * 1.25 + 0.1, v_tint * RAIN_NIGHT_FLOOR);
	vec3 lit = mix(day, v_tint * 1.3 + 0.08, v_glow);
	ALBEDO = srgb_to_linear(min(lit, vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
