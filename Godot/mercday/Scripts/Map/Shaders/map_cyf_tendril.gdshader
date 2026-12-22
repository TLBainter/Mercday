shader_type spatial;
//Eldritch smoke tendrils, plumes and wall wisps over Cyfrolaef: one ribbon per instance, turned about the vertical to
//face the view, rooted on the ground under the instance and grown up the instance y axis, which also carries its lean.
//The ribbon widens as it rises and sways in two waves over height and time; wall wisps bend toward the wall they lean
//at. INSTANCE_CUSTOM: x spawn time (shader TIME), y life in s, z seed 0..1, w kind (0 tendril, 1 plume, 2 wall wisp).
//The smoke is a soft translucent profile around a wandering centreline, broken by flowing warped noise: deep purple
//in its thick middle, paler and faintly glowing where it thins to wisps, the shade and hue shifting with the world
//colour field. Plumes catch a little light on their tops. Each fragment fades out near the walled-area edge and under
//the wall top, and the smoke fades in and out over life. The ribbon draws in square cells of block_px world units
//counted from its root and middle: each cell shades once at its centre, and its alpha and brightness are cut to
//alpha_steps and shade_steps flat levels with a 4 x 4 ordered dither on the cells, so edges and fades break up in
//whole cells.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"

uniform vec3 base_tint = vec3(0.03, 0.016, 0.04);
uniform vec3 tip_tint = vec3(0.48, 0.24, 0.77);
uniform float fade_in = 1.5;
uniform float fade_out = 2.5;
//Cell edge in world units; 0 shades every pixel.
uniform float block_px = 2.0;
uniform float alpha_steps = 4.0;
uniform float shade_steps = 6.0;

//Highest smoke top as Wall Height multiples, reached at five Wall Reach from a wall; MapCyfrolaefTendrils.height_cap.
const float CAP_FAR = 3.0;
//Alpha the alpha steps span: the thickest smoke.
const float ALPHA_TOP = 0.4;
//Plume shade toward the tip tint at no density and its loss at full density, so a plume over a crater or scar rises
//as dark smoke with a faint purple edge.
const vec2 PLUME_SHADE = vec2(0.5, 0.3);

varying float v_life_a;
varying float v_plume;
varying float v_src;
varying vec2 v_frag_img;
varying float v_rise;
//Card width and grown height in world units, and the grown share.
varying vec3 v_size;

//Ribbon width share at grown height share y.
float ribbon_widen(float y) {
	return mix(mix(0.45, 1.05, y), mix(0.6, 1.6, y), v_plume);
}

void vertex() {
	float age = TIME - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	v_seed = INSTANCE_CUSTOM.z;
	float kind = INSTANCE_CUSTOM.w;
	v_plume = step(0.5, kind) * step(kind, 1.5);
	float wisp = step(1.5, kind);
	v_life_a = life > 0.0 ? smoothstep(0.0, fade_in, age) * (1.0 - smoothstep(life - fade_out, life, age)) : 0.0;
	vec3 root = MODEL_MATRIX[3].xyz;
	v_img = root.xz + MAP_PAD;
	v_src = cyf_mask_at(v_img).g;
	vec3 stalk = MODEL_MATRIX[1].xyz;
	vec3 lean = vec3(stalk.x, 0.0, stalk.z);
	float tall = length(stalk);
	float width = length(MODEL_MATRIX[0].xyz);
	vec3 right = vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z);
	right = dot(right, right) > 1e-6 ? normalize(right) : vec3(1.0, 0.0, 0.0);
	vec3 fwd = vec3(-right.z, 0.0, right.x);
	float grow = 1.0 - pow(1.0 - clamp(age / max(life * 0.4, 0.01), 0.0, 1.0), 3.0);
	float y = clamp(UV.y, 0.0, 1.0) * grow;
	float ph = v_seed * 40.0;
	float slow = mix(1.0, 0.55, v_plume);
	float wave = (sin(y * 3.3 - TIME * 0.5 * slow + ph * 0.6) * 0.16
		+ sin(y * 7.5 - TIME * 1.2 * slow + ph) * 0.11
		+ sin(y * 15.0 + TIME * 1.9 * slow + ph * 1.7) * 0.04) * mix(1.0, 0.55, v_plume);
	float swirl = (sin(y * 5.2 - TIME * 0.8 * slow + ph * 2.3) * 0.12 + sin(y * 11.0 + TIME * 1.4 + ph * 0.9) * 0.04)
		* mix(1.0, 0.55, v_plume);
	float widen = ribbon_widen(y);
	v_size = vec3(width, tall * grow, grow);
	float ground = cyf_block_y(v_img);
	vec3 p = root;
	p.y = ground - 2.0;
	p += stalk * y + lean * (wisp * y * y * 0.5);
	p += right * (wave * tall * y + (UV.x - 0.5) * width * widen);
	p += fwd * (swirl * tall * y);
	v_frag_img = p.xz + MAP_PAD;
	v_rise = p.y - ground;
	p = planet_place(p);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
	if (v_life_a <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

//Smoke density 0..1 at card uv and time t: one soft strand around a centreline that curls up the card, wanders with
//warped noise and widens upward, broken into wisps by noise that climbs the card, thinning with height.
float smoke(vec2 uv, float t, float plume) {
	vec2 q = vec2(uv.x * 1.4, uv.y * mix(2.4, 1.6, plume) - t) + v_seed * 13.0;
	vec2 warp = vec2(weather_fbm(q), weather_fbm(q + 5.2)) - 0.5;
	float rise = 0.25 + 0.75 * uv.y;
	float curl = (sin(uv.y * mix(9.0, 4.0, plume) - t * 2.5 + v_seed * 31.0) * 0.13
		+ sin(uv.y * 17.0 + t * 1.7 + v_seed * 11.0) * 0.04) * mix(1.0, 0.5, plume) * rise;
	float centre = clamp(0.5 + curl + warp.x * mix(0.3, 0.2, plume) * rise, 0.24, 0.76);
	float spread = mix(0.19, 0.24, plume) * (0.75 + 1.0 * uv.y);
	float d = (uv.x - centre) / spread;
	vec2 f = vec2(uv.x * mix(2.6, 1.9, plume), uv.y * mix(4.2, 2.6, plume) - t * 1.3) + warp * 1.6 + v_seed * 7.0;
	float breakup = weather_fbm4(f);
	float gaps = smoothstep(0.3, 0.62, weather_fbm(vec2(uv.y * mix(5.0, 3.0, plume) - t * 1.6, v_seed * 9.0) + warp));
	float s = exp(-d * d) * (0.3 + 0.85 * breakup) * mix(0.45, 1.0, gaps) - uv.y * mix(0.32, 0.26, plume);
	return smoothstep(0.02, mix(0.95, 1.05, plume), s);
}

void fragment() {
	vec2 uv = UV;
	vec2 cell = UV * 64.0;
	if (block_px > 0.0) {
		float row = floor(uv.y * v_size.y / block_px);
		uv.y = min((row + 0.5) * block_px / max(v_size.y, 1e-3), 1.0);
		float span = v_size.x * ribbon_widen(uv.y * v_size.z) / block_px;
		float col = floor((UV.x - 0.5) * span);
		uv.x = 0.5 + (col + 0.5) / max(span, 1e-3);
		cell = vec2(col, row) + floor(v_seed * 16.0);
	}
	float t = TIME * mix(0.45, 0.22, v_plume);
	float dens = smoke(uv, t, v_plume);
	float frame = smoothstep(0.0, 0.25, uv.x) * (1.0 - smoothstep(0.75, 1.0, uv.x))
		* smoothstep(0.0, 0.3, uv.y) * (1.0 - smoothstep(0.6, 1.0, uv.y));
	vec4 m = cyf_mask_at(v_frag_img);
	float cap = mix(cyf_wall.y, cyf_wall.y * CAP_FAR, smoothstep(cyf_wall.x * 0.5, cyf_wall.x * 5.0, m.b));
	float keep = smoothstep(4.0, 28.0, m.r) * (1.0 - smoothstep(cap * 0.55, cap, v_rise));
	float thin = smoothstep(0.03, 0.2, dens) * (1.0 - smoothstep(0.3, 0.65, dens));
	float a = pow(dens, 1.3) * mix(0.38, 0.32, v_plume) * frame * keep * v_life_a * fade;
	float dither = cyf_dither(cell);
	a = cyf_steps(a / ALPHA_TOP, alpha_steps, dither) * ALPHA_TOP;
	if (a <= 0.003) {
		discard;
	}
	float pulse = 0.7 + 0.3 * sin(TIME * 1.3 + v_seed * 9.0);
	vec3 cf = cyf_colour_at(v_frag_img, v_rise, TIME);
	float shade = mix(0.6 - 0.35 * dens, PLUME_SHADE.x - PLUME_SHADE.y * dens, v_plume) + 0.2 * thin;
	vec3 c = cyf_palette(cyf_graded(base_tint, v_img), cyf_graded(tip_tint, v_img), shade, cf)
		+ cyf_glow * ((0.06 + 0.1 * v_src + 0.25 * cyf_colour_glow(cf)) * pulse * thin);
	if (v_plume > 0.5) {
		float lit = clamp((dens - smoke(uv + vec2(0.0, 0.05), t, 1.0)) * 3.0, 0.0, 1.0);
		c = mix(c, cyf_graded(tip_tint, v_img), 0.2 * lit);
	}
	c += cyf_flash(v_img) * (0.15 + 0.4 * thin);
	ALBEDO = cyf_shade_steps(srgb_to_linear(clamp(c, vec3(0.0), vec3(1.0))), shade_steps, fract(dither + 0.5));
	ALPHA = clamp(a, 0.0, 1.0);
}
