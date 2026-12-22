//MapWeatherField cells: a WF_GRID square of cells over map_weather_box per layer (0 rain, snow, dust, cloud;
//1 weather grade rgb, desaturation; 2 gained fog density, shimmer, pollen), the shown cells above the new ones,
//mixed by map_weather_box.w. Points past the box read its edge cells. A box edge of 0 means no field, and callers
//use the frame globals.
#ifndef MAP_WEATHER_FIELD
#define MAP_WEATHER_FIELD

global uniform sampler2D map_weather_field : filter_linear, repeat_disable;
global uniform vec4 map_weather_box;

const float WF_GRID = 32.0;
const float WF_LAYERS = 3.0;

bool wf_on() {
	return map_weather_box.z > 0.0;
}

vec4 wf_layer(vec2 img, float layer) {
	vec2 g = clamp((img - map_weather_box.xy) / max(map_weather_box.z, 1.0) * WF_GRID, vec2(0.5), vec2(WF_GRID - 0.5));
	vec2 size = vec2(WF_GRID, WF_GRID * WF_LAYERS * 2.0);
	vec4 a = textureLod(map_weather_field, (g + vec2(0.0, layer * WF_GRID)) / size, 0.0);
	vec4 b = textureLod(map_weather_field, (g + vec2(0.0, (layer + WF_LAYERS) * WF_GRID)) / size, 0.0);
	return mix(a, b, clamp(map_weather_box.w, 0.0, 1.0));
}

#endif
