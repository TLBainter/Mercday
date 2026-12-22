shader_type spatial;
//Cloud quads over the map: each instance turned, stretched and sized by its seed, its body domain warped noise and
//cells that slide slowly with the drift; darker with cover, faded by zoom and near geometry; lit by flash at ULTRA.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://Scripts/Map/Shaders/map_weather_common.gdshaderinc"

//Flash light on the quads; 0 below the ULTRA weather tier.
uniform float flash_lit = 0.0;
//Weather kind cloud tint, multiplied into the cover shade.
uniform vec3 cloud_tint = vec3(1.0);

//Map wide nation Cloud Tint by image uv: rgb premultiplied by its weight over the kind tint, weight in alpha
//(MapNationLookTable.cloud_field); sampled per fragment so a border blends across the cloud.
global uniform sampler2D map_nation_cloud : filter_linear;
//Share inside the Cyfrolaef walls by image uv (MapCyfrolaefTable.clear_texture); the clouds clear over the ground
//behind them there, so the walls show and the canopy stands in as the cloud.
global uniform sampler2D map_cyf_clear : filter_linear;

//Longest over shortest side of the most stretched cloud, the size range over the pool scale, noise cells across a
//quad (floor plus per unit of scale), the edge width, and the noise slide per drift unit.
const float MAX_STRETCH = 2.4;
const vec2 SIZE_RANGE = vec2(0.45, 1.9);
const vec2 CELLS = vec2(1.9, 1.5);
const float SOFT = 0.4;
const float EVOLVE = 0.0035;
//Clear share range over which the clouds thin out to nothing.
const vec2 CYF_CLEAR = vec2(0.15, 0.55);

varying flat vec3 v_shape;

void vertex() {
	vec3 h = weather_hash3(INSTANCE_CUSTOM.w);
	vec2 stretch;
	vec2 v = weather_turn(VERTEX.xz, h, MAX_STRETCH, stretch);
	vec4 c = INSTANCE_CUSTOM;
	c.z *= mix(SIZE_RANGE.x, SIZE_RANGE.y, h.z * h.z);
	v_shape = vec3(stretch * (CELLS.x + c.z * CELLS.y),mix(-0.24, 0.04, fract(h.x * 7.3 + h.y * 3.1)));
	vec2 img;
	vec2 wrap;
	VERTEX = weather_vertex(vec3(v.x, VERTEX.y, v.y), c, img, wrap);
	v_img = img;
	v_wrap = wrap;
	v_seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	float cover = wf_on() ? wf_layer(v_img, 0.0).a : map_cloud_cover;
	float n;
	float shape = weather_cloud(UV * 2.0 - 1.0, v_shape.xy, v_seed, map_weather_drift * EVOLVE + v_seed * 3.0,
		v_shape.z + cover * 0.12, SOFT, n);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 scene = v.xyz / v.w;
	//Sky (far plane) and ground past the image edge hold no Cyfrolaef share; an edge texel there would cut the cloud.
	vec2 behind = (planet_unplace((INV_VIEW_MATRIX * vec4(scene, 1.0)).xyz).xz + MAP_PAD) / MAP_IMG_SIZE;
	bool on_map = d > 0.0 && behind == clamp(behind, vec2(0.0), vec2(1.0));
	float clear = on_map ? smoothstep(CYF_CLEAR.x, CYF_CLEAR.y, texture(map_cyf_clear, behind).r) : 0.0;
	float a = shape * cover * (1.0 - clear);
	a *= zoom_alpha * wrap_fade(v_wrap) * (1.0 - edge_fade(v_img)) * clamp((VERTEX.z - scene.z) / depth_fade, 0.0, 1.0);
	vec4 nation_tint = texture(map_nation_cloud, v_img / MAP_IMG_SIZE);
	vec3 base = mix(vec3(0.95, 0.96, 0.98), vec3(0.46, 0.48, 0.53), cover * cover)
		* (cloud_tint * (1.0 - nation_tint.a) + nation_tint.rgb);
	vec3 col = day_night_at(base * mix(0.8, 1.06, n) * mix(1.0, 0.9, shape * cover), v_img);
	col = flash_light(col, map_flash.rgb, flash_k_at(v_img) * flash_lit * shape * 0.5);
	ALBEDO = srgb_to_linear(clamp(col, vec3(0.0), vec3(1.0)));
	ALPHA = clamp(a * 0.85, 0.0, 1.0);
}
