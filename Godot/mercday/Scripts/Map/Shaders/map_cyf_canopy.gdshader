shader_type spatial;
//The dark cloud canopy over Cyfrolaef: a thin rolling sheet at canopy height, eased in from the walled-area edge so it
//has no rim, thicker under cloud cover and never past max_alpha, so the land shows through; the colour field shifts its
//shade and hue. At night it thins to CANOPY_NIGHT of its alpha, so it never smothers the dark land. It draws into the
//reduced-resolution mist viewport, which holds no land, so it gives way where the block ground stands above it, and it
//thins out over the walls under it along the view, so no wall top or tower is covered. It rides the hover lift of the
//land under it, so a lifted nation keeps the same gap to the canopy.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"

uniform vec3 canopy_tint = vec3(0.1, 0.07, 0.13);
uniform float max_alpha = 0.35;
//Inside distance in image px the canopy eases in over.
uniform float edge_px = 160.0;
//Off at the lowest tier: the canopy holds still so an idle map needs no redraw.
uniform bool flowing = true;

const float CANOPY_NIGHT = 0.4;

varying float v_y;
varying vec3 v_w;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_img = w.xz + MAP_PAD;
	float lf = cyf_lift_at(v_img);
	w.y += lf;
	v_y = w.y;
	v_w = w;
	VERTEX.y += lf - planet_drop(w.xz);
	VERTEX += to_model(planet_lean(w), MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
}

void fragment() {
	vec4 m = cyf_mask_at(v_img);
	float edge = smoothstep(0.0, edge_px, m.r);
	if (edge <= 0.0 || fade <= 0.001 || cyf_block_y(v_img) >= v_y) {
		discard;
	}
	float t = flowing ? TIME : 0.0;
	vec2 p = (v_img + CYF_WIND * t * 0.6) / 210.0;
	vec2 warp = vec2(weather_fbm(p * 0.6 + t * 0.004), weather_fbm(p * 0.6 + vec2(4.1, 7.7) - t * 0.003)) - 0.5;
	float n = weather_fbm4(p + warp * 1.8);
	float cover = smoothstep(0.46, 0.8, n) * mix(0.55, 1.0, clamp(map_cloud_cover, 0.0, 1.0))
		* mix(1.0, CANOPY_NIGHT, clamp(map_night, 0.0, 1.0));
	vec3 dir = planet_untilt(normalize(planet_place(v_w) - INV_VIEW_MATRIX[3].xyz), v_w.xz);
	vec2 under = v_img + dir.xz * (v_y - cyf_ground_at(v_img).y) / max(-dir.y, 0.05);
	float a = max_alpha * edge * cover * fade * cyf_wall_hold(cyf_mask_at(under).b);
	if (a <= 0.002) {
		discard;
	}
	vec3 cf = cyf_colour_at(v_img, 0.0, t);
	vec3 shade = mix(vec3(0.8, 0.9, 1.2), vec3(1.12, 0.84, 0.95), cf.y) * mix(0.75, 1.35, cf.x);
	vec3 c = cyf_graded(canopy_tint * mix(0.8, 1.25, n) * shade, v_img) + cyf_flash(v_img) * 0.35;
	ALBEDO = srgb_to_linear(clamp(c, vec3(0.0), vec3(1.0)));
	ALPHA = clamp(a, 0.0, 1.0);
}
