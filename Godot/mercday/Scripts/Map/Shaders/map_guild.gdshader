shader_type spatial;
//Vertex colour guild buildings: day colour in COLOR, night colour in UV.xy + UV2.x, glow weight in UV2.y.
//Glowing vertices fade to their night colour at night instead of the night tint; others light like the map props.
//COLOR.a 0 marks a front (south) wall vertex. roof_fade 0..1 drops front walls to front_drop_y and screen-doors the
//roof layer out with the 4x4 Bayer dither.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

//Hover lift group (block_lift class) of the hall; 0 follows the ground under each vertex.
uniform int lift_group = 0;
uniform vec4 highlight_color =vec4(0.949, 0.827, 0.239, 1.0);
instance uniform float highlight = 0.0;
uniform bool roof_layer = false;
uniform float roof_fade = 0.0;
//Local height a front wall vertex drops to at roof_fade 1.
uniform float front_drop_y = 0.85;

varying vec2 v_img;
varying vec3 v_night;
varying float v_glow;

void vertex() {
	if (!roof_layer && COLOR.a < 0.5) {
		VERTEX.y = mix(VERTEX.y, min(VERTEX.y, front_drop_y), roof_fade);
	}
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_img = w.xz + MAP_PAD;
	v_night = vec3(UV.x, UV.y, UV2.x);
	v_glow = UV2.y;
	float dl = prop_flat_delta(w) + prop_lift(vec4(float(lift_group), 0.0, 0.0, 0.0), v_img);
	VERTEX.y += dl - planet_drop(w.xz);
	VERTEX += to_model(planet_lean(vec3(w.x, w.y + dl, w.z)), MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz,
		MODEL_MATRIX[2].xyz);
}

void fragment() {
	if (roof_layer && stream_dither(FRAGCOORD.xy, 1.0 - roof_fade)) {
		discard;
	}
	vec3 day = mix(COLOR.rgb, highlight_color.rgb, 0.4 * highlight);
	vec3 rgb = day_night_at(day, v_img);
	if (v_glow > 0.5) {
		rgb = mix(rgb, v_night * (1.0 + glow_boost(SCREEN_UV)), map_night);
	}
	ALBEDO = srgb_to_linear(mix(guild_tint(rgb, v_img), sky_horizon_srgb(), edge_fade(v_img)));
}
