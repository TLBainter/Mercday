shader_type spatial;
//Solid colour map markers: face shade, flat relief rise, hover lift of their group, radial curve placement, prop day and night.
render_mode unshaded, cull_back, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

uniform vec4 box_color : source_color = vec4(1.0);
//Hover lift group (block_lift class) of the marker; 0 follows the ground under each vertex.
uniform int lift_group = 0;

varying vec2 v_img;
varying float v_shade;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_img = w.xz + MAP_PAD;
	v_shade = NORMAL.y > 0.5 ? 1.0 : (abs(NORMAL.x) > 0.5 ? 0.82 : 0.9);
	float dl = prop_flat_delta(w) + prop_lift(vec4(float(lift_group), 0.0, 0.0, 0.0), v_img);
	VERTEX.y += dl - planet_drop(w.xz);
	VERTEX += to_model(planet_lean(vec3(w.x, w.y + dl, w.z)), MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz,
		MODEL_MATRIX[2].xyz);
}

void fragment() {
	vec3 rgb = day_night_at(box_color.rgb * v_shade, v_img);
	ALBEDO = srgb_to_linear(mix(guild_tint(rgb, v_img), sky_horizon_srgb(), edge_fade(v_img)));
}
