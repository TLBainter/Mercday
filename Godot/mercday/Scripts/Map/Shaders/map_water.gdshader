shader_type spatial;
//Sea plane: palette colour of the cell under each fragment inside the map rect, flat water_color outside; no animation.
render_mode unshaded, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform sampler2D map_cell_index : filter_nearest;
global uniform sampler2D map_palette : filter_nearest;
global uniform sampler2D map_light_map : filter_nearest;
global uniform sampler2D map_nation_field : filter_linear;
uniform vec4 water_color = vec4(0.149, 0.243, 0.384, 1.0);

//BakePalette empty and reserved slots never show on the sea.
const int PALETTE_EMPTY = 126;
const int PALETTE_RESERVED = 127;

varying vec2 v_img;

void vertex() {
	v_img = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz + MAP_PAD;
}

void fragment() {
	vec3 col = water_color.rgb;
	ivec2 cells = textureSize(map_cell_index, 0);
	bool inside = cells.x > 1 && all(greaterThanEqual(v_img, vec2(0.0))) && all(lessThan(v_img, MAP_IMG_SIZE));
	if (inside) {
		ivec2 cell = clamp(ivec2(floor(v_img * 0.5)), ivec2(0), cells - ivec2(1));
		int index = int(texelFetch(map_cell_index, cell, 0).r * 255.0 + 0.5);
		if (index != PALETTE_EMPTY && index != PALETTE_RESERVED) {
			col = texelFetch(map_palette, ivec2(index, 0), 0).rgb;
		}
	}
	if (!map_show_color) {
		col = MAP_NEUTRAL_WATER;
	}
	ALBEDO = srgb_to_linear(day_night(col));
}
