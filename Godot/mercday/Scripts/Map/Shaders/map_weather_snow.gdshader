shader_type spatial;
//Snow flakes: soft round camera facing dots that fall slowly and flutter, hidden by geometry.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc"

//Moonlit floor so flakes stay lighter than the ground at night.
const vec3 SNOW_NIGHT = vec3(0.5, 0.55, 0.68);

void vertex() {
	vec2 img;
	vec2 wrap;
	float fall;
	float near;
	float keep;
	VERTEX = precip_vertex(VERTEX, INSTANCE_CUSTOM, TIME, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE,
		false, INSTANCE_ID, img, wrap, fall, near, keep);
	v_img = img;
	v_wrap = wrap;
	v_fall = fall;
	v_near = near;
	v_keep = keep;
}

void fragment() {
	float a = smoothstep(1.0, 0.3, length(UV * 2.0 - 1.0)) * mix(0.9, 1.0, map_precip.y);
	a *= precip_wrap_fade(v_wrap) * precip_fall_fade(v_fall) * v_near * v_keep * (1.0 - edge_fade(v_img));
	ALBEDO = srgb_to_linear(min(max(day_night(vec3(0.96, 0.97, 1.0)), SNOW_NIGHT) + 0.12, vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
