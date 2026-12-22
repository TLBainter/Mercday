shader_type spatial;
//Full screen weather pass drawn last: distance haze in the fog tint, then a vignette; blends without a screen copy.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform vec4 map_fog;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
//Haze per world unit at full fog density, and its cap.
uniform float haze_k = 0.0012;
uniform float haze_max = 0.85;
//World distance the sky counts as, so the horizon haze matches the far ground.
uniform float haze_far = 2400.0;
//0 below the ULTRA weather tier.
uniform float vignette = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float dist = d <= 0.0 ? haze_far : length(v.xyz / v.w);
	float h = min(1.0 - exp(-dist * haze_k * map_fog.a), haze_max);
	float vig = 1.0 - vignette * smoothstep(0.35, 0.85, length(SCREEN_UV - 0.5) * 1.41421);
	float a = 1.0 - (1.0 - h) * vig;
	vec3 haze = srgb_to_linear(day_night(map_fog.rgb));
	ALBEDO = a > 0.0001 ? haze * h * vig / a : vec3(0.0);
	ALPHA = a;
}
