shader_type spatial;
//Low fog sheets: each quad turned and stretched by its seed, its outline a domain warped cloud body and its inside cut
//by world space warped noise that slides with the drift; tinted by map_fog rgb at map_fog a density, soft where they
//cut the ground.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_common.gdshaderinc"

const float MAX_STRETCH = 2.2;
const vec2 CELLS = vec2(2.2, 2.8);
const float SOFT = 0.5;
const float EVOLVE = 0.004;

varying flat vec2 v_k;

void vertex() {
	vec3 h = weather_hash3(INSTANCE_CUSTOM.w);
	vec2 stretch;
	vec2 v = weather_turn(VERTEX.xz, h, MAX_STRETCH, stretch);
	v_k = stretch * mix(CELLS.x, CELLS.y, h.z);
	vec2 img;
	vec2 wrap;
	VERTEX = weather_vertex(vec3(v.x, VERTEX.y, v.y), INSTANCE_CUSTOM, img, wrap);
	v_img = img;
	v_wrap = wrap;
	v_seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	float n;
	float shape = weather_cloud(UV * 2.0 - 1.0, v_k, v_seed, map_weather_drift * EVOLVE + v_seed * 3.0, 0.08, SOFT, n);
	vec2 p = v_img * 0.008 - map_weather_drift * 0.02;
	vec2 w = vec2(weather_fbm(p + v_seed * 5.0), weather_fbm(p + vec2(5.2, 1.3))) - 0.5;
	float m = weather_fbm4(p * 1.6 + w * 2.2);
	float a = shape * smoothstep(0.28, 0.66, m) * (wf_on() ? wf_layer(v_img, 2.0).r : map_fog.a);
	a *= zoom_alpha * wrap_fade(v_wrap) * (1.0 - edge_fade(v_img)) * scene_fade(SCREEN_UV, -VERTEX.z, INV_PROJECTION_MATRIX);
	ALBEDO = srgb_to_linear(day_night_at(map_fog.rgb * mix(0.9, 1.05, n), v_img));
	ALPHA = clamp(a * 0.75, 0.0, 1.0);
}
