shader_type spatial;
//Cyfrolaef volume mist on a box over the walled area, drawn from its back faces into the reduced-resolution mist
//viewport, which map_cyf_mist_blit lays over the map. Each pixel finds where its ray meets the block ground and
//marches it from the top of the layer to the ground with steps closing up toward it, after a few even steps through
//any plume column the ray crosses above the layer. Steps sit at fixed shares of the span, so neighbouring pixels sample
//alike and the mist shades smoothly with no dither. Every
//step samples the world anchored density, so the mist stays put as the camera moves. Seen from far out at a low pitch
//the layer, its noise and its sky taps stretch upward by the view lift (cyf_view_lift), so it builds over the wall
//line. A short march toward the sky
//shades each step from the shadow tint to the light tint, so the deep layer darkens under the mist above it; without
//it the height alone does. The colour comes once per pixel from the world anchored colour field at the march's
//weighted mean position: near-black, deep and brighter purple with thin glowing seams. Against the walls the mist
//deepens toward the shadow tint with a ragged glowing front; the plumes glow at the foot, the sources pulse and the
//lightning flash lights it. Held still (flowing off) the noise is read once per step at time 0. Past the walled edge
//the march runs on through the thinner spill over land only, so no mist lies on the water. The output is
//premultiplied: colour times alpha over a clear target.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"

uniform int steps = 12;
uniform int light_taps = 2;
uniform bool flowing = true;
uniform float extinction = 0.09;
uniform float max_alpha = 0.3;
uniform float glow_amount = 0.2;
//0..1: lifts the light share and the glow, for a tier with no puffs over the mist.
uniform float colour_lift = 0.0;
//Highest land world y over the mask rect (MapCyfrolaefTable.land_top); the ground search starts the full hover lift
//over it.
uniform float ground_top = 300.0;

const int MAX_STEPS = 20;
//Most even steps over the stretch of the ray inside the plume columns above the layer.
const int COLUMN_STEPS = 4;
//Light at the floor and its gain to the top with no sky taps, about the mean the taps give, so the colour holds.
const vec2 HELD_LIGHT = vec2(0.55, 0.35);
//Light share and glow gain colour_lift adds at full.
const float LIFT_LIGHT = 0.4;
const float LIFT_GLOW = 1.5;
const float LIGHT_STEP = 4.0;
//Glow over the bright shades of the colour field at full night, so the brighter purples light up in the dark.
const float NIGHT_GLOW = 0.35;
//Share of the opacity the mist sheds at full night, so the dark land under it still reads.
const float NIGHT_THIN = 0.3;
//Light share a plume core holds at least, and the glow at a plume foot fading over the lower half of Plume Height.
const float PLUME_LIGHT = 0.35;
const float PLUME_GLOW = 0.25;
//Light share the mist over a strong source holds at least, so a crater or scar keeps a faint dark glow.
const float SOURCE_LIGHT = 0.2;
//Gain on the plume share of the cover pulled toward a purple between the lit tint and the glow, that purple's glow
//share and gain, so a column keeps a faint deep purple over the layer it climbs out of.
const vec3 PLUME_TINT = vec3(0.6, 0.35, 0.8);
//Alpha cap of a plume column, so it stays thin and the ground shows through.
const float PLUME_ALPHA = 0.4;
//Alpha cap of the mist banked against a wall, and the light it gains low on the face, so the foot stays thin and dark.
const float WALL_ALPHA = 0.26;
//Alpha cap of the far bank (cyf_far_bank), held at night as well; the gain on its share pulled toward a purple between
//the lit tint and the glow, that purple's glow share and gain, so the build-up over the wall line reads light purple
//against a pale sky by day and still shows at night.
const float FAR_ALPHA = 0.6;
const vec3 FAR_TINT = vec3(0.9, 0.3, 1.5);
const float WALL_LIFT = 0.15;
//Gain on the banked share of the mist pulled toward a purple between the lit tint and the glow, that purple's glow
//share and gain, so the mist along the wall foot takes a dim purple over the stone.
const vec3 WALL_PURPLE = vec3(0.6, 0.3, 0.8);
//Opacity gain on the banked share of the cover, so thin mist at the foot of a wall still fills in.
const float WALL_FILL = 0.25;
//Ground search: coarse samples from the highest land over the mask rect down to the lowest land, then halvings of the
//first span that crosses, so no ray steps over a ridge and marches the mist behind it; the last span is cut where the
//gap line crosses zero, so the found ground moves smoothly from pixel to pixel and draws no bands.
const int GROUND_SAMPLES = 14;
const int GROUND_HALVINGS = 6;

//Highest layer world y over the ground image texel at img at view stretch (cyf_view_lift).
float layer_top(vec2 img, float stretch) {
	return cyf_layer_reach(cyf_ground_at(img), stretch);
}

//Share of the layer span from its top (0) to the scene (1) at step position s, closing up toward the scene.
float step_at(float s) {
	return 1.0 - pow(1.0 - s, 1.5);
}

//Ray height over the block ground at distance t: positive above it.
float ground_gap(vec3 eye, vec3 dir, float t) {
	vec3 q = planet_unplace(eye + dir * t);
	return q.y - cyf_block_y(q.xz + MAP_PAD);
}

//Distance along the ray to the first block ground it meets between the highest and the lowest land.
float ground_t(vec3 eye, vec3 dir) {
	float t0 = max(planet_ray_t(eye, dir, ground_top + MAP_LIFT), 0.0);
	float tb = planet_ray_t(eye, dir, MAP_LAND_MIN_Y);
	float t1 = max(tb > 0.0 ? tb : (eye.y - MAP_LAND_MIN_Y) / -dir.y, t0) + 1.0;
	float dt = (t1 - t0) / float(GROUND_SAMPLES);
	float lo = t0;
	float hi = t1;
	float g_lo = ground_gap(eye, dir, t0);
	float g_hi = -1.0;
	bool found = false;
	for (int i = 1; i <= GROUND_SAMPLES; i++) {
		float t = t0 + dt * float(i);
		float g = ground_gap(eye, dir, t);
		if (g <= 0.0) {
			lo = t - dt;
			hi = t;
			g_hi = g;
			found = true;
			break;
		}
		g_lo = g;
	}
	if (!found) {
		return hi;
	}
	for (int i = 0; i < GROUND_HALVINGS; i++) {
		float mid = 0.5 * (lo + hi);
		float g = ground_gap(eye, dir, mid);
		if (g <= 0.0) {
			hi = mid;
			g_hi = g;
		} else {
			lo = mid;
			g_lo = g;
		}
	}
	return mix(lo, hi, clamp(g_lo / max(g_lo - g_hi, 0.0001), 0.0, 1.0));
}

float still_noise(vec2 img, float h) {
	vec3 p = vec3(img.x, h * CYF_NOISE_RISE, img.y) / (cyf_border.w * 4.0);
	float n = texture(cyf_noise, p).r * 0.68 + texture(cyf_noise, p * 2.7 + 0.21).r * 0.32;
	return clamp((n - 0.5) * 2.2 + 0.5, 0.0, 1.0);
}

float noise_at(vec2 img, float h, vec2 flow, float rise, float t, bool detail) {
	return flowing ? cyf_noise_t(img, h, flow, rise, t, detail) : still_noise(img, h);
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
	if (fade <= 0.001 || steps <= 0) {
		discard;
	}
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * VERTEX);
	if (dir.y > -0.0001) {
		discard;
	}
	float t_end = ground_t(eye, dir);
	vec3 hit = eye + dir * t_end;
	vec3 hu = planet_unplace(hit);
	vec2 img_hit = hu.xz + MAP_PAD;
	//Heights along the ray in the ground frame: y_eye + dir.y * t.
	float y_eye = eye.y + (hu.y - hit.y);
	float stretch = cyf_view_lift(-INV_VIEW_MATRIX[2].xyz);
	float lay_y = layer_top(img_hit, stretch);
	float t_lay = max((y_eye - lay_y) / -dir.y, 0.0);
	lay_y = max(lay_y, layer_top(planet_unplace(eye + dir * t_lay).xz + MAP_PAD, stretch));
	t_lay = min(max((y_eye - lay_y) / -dir.y, 0.0), t_end);
	float share = cyf_lift_share(stretch);
	vec2 span = cyf_rect_span(eye, dir);
	float clip = smoothstep(0.0, CYF_FAR_EASE.x, share);
	t_lay = mix(t_lay, clamp(span.x, t_lay, t_end), clip);
	float t_hi = mix(t_end, clamp(span.y, t_lay, t_end), clip);
	vec2 img_top = planet_unplace(eye + dir * t_lay).xz + MAP_PAD;
	vec2 img_mid = planet_unplace(eye + dir * (0.5 * (t_lay + t_hi))).xz + MAP_PAD;
	vec4 m_hit = cyf_mask_at(img_hit);
	vec4 m_top = cyf_mask_at(img_top);
	vec4 m_mid = cyf_mask_at(img_mid);
	bool layer = t_lay < t_hi - 0.01 && (max(m_hit.r, max(m_top.r, m_mid.r)) > 0.0
		|| max(m_hit.g, max(m_top.g, m_mid.g)) > CYF_SRC_OUT.x
		|| max(cyf_spill_at(img_hit), max(cyf_spill_at(img_top), cyf_spill_at(img_mid))) > CYF_SPILL_MIN);
	vec2 col = cyf_plume_span(eye, dir, y_eye);
	col = vec2(max(col.x, 0.0), min(col.y, layer ? t_lay : t_end));
	int n_col = col.y > col.x + 0.5 ? clamp(steps, 4, COLUMN_STEPS) : 0;
	if (!layer && n_col == 0) {
		discard;
	}
	float t_flow = flowing ? TIME : 0.0;
	vec2 flow = flowing ? cyf_flow_at(img_mid) : vec2(0.0);
	int n_lo = layer ? clamp(steps, 1, MAX_STEPS) : 0;
	float night = clamp(map_night, 0.0, 1.0);
	vec3 lit_c = cyf_graded(cyf_tint, img_hit);
	vec3 dark_c = cyf_graded(cyf_shadow, img_hit);
	vec3 flash = cyf_flash(img_hit);
	float pulse = flowing ? 0.6 + 0.4 * sin(TIME * 0.7 + weather_noise(img_hit * 0.01) * 6.0) : 0.8;
	float trans = 1.0;
	float pressed = 0.0;
	//Weighted sums over the march: light, colour field position (image xz and height), wall darkening, glow, source
	//glow, flash light, plume density share and plume column share; the colour is built once from their means so the
	//colour field does not average away.
	float sum_light = 0.0;
	vec3 sum_pos = vec3(0.0);
	float sum_dark = 0.0;
	float sum_glow = 0.0;
	float sum_seam = 0.0;
	float sum_src = 0.0;
	float sum_flash = 0.0;
	float sum_rise = 0.0;
	float sum_col = 0.0;
	float sum_far = 0.0;
	for (int i = 0; i < MAX_STEPS + COLUMN_STEPS; i++) {
		if (i >= n_col + n_lo || trans < 0.02) {
			break;
		}
		float ti;
		float dt;
		if (i < n_col) {
			dt = (col.y - col.x) / float(n_col);
			ti = col.x + (float(i) + 0.5) * dt;
		} else {
			int j = i - n_col;
			float s0 = step_at(float(j) / float(n_lo));
			float s1 = step_at(float(j + 1) / float(n_lo));
			ti = t_lay + 0.5 * (s0 + s1) * (t_hi - t_lay);
			dt = (s1 - s0) * (t_hi - t_lay);
		}
		vec2 img = eye.xz + dir.xz * ti + MAP_PAD;
		vec4 m = cyf_mask_at(img);
		float sp = m.r < cyf_border.z ? cyf_spill_at(img) : 0.0;
		if (m.r <= 0.0 && ((sp <= CYF_SPILL_MIN && m.g <= CYF_SRC_OUT.x) || !cyf_land(img))) {
			continue;
		}
		vec4 g = cyf_ground_at(img);
		float y = y_eye + dir.y * ti;
		float patch = cyf_patch(img, t_flow);
		float front = cyf_front(img);
		float base = cyf_floor(g);
		float st = cyf_stretch_at(m, stretch);
		float hs = (y - g.y) / st;
		float n = noise_at(img, hs, flow, m.a, t_flow, light_taps > 0);
		float pl = cyf_plume(img, y - g.x, t_flow);
		float up;
		float rise;
		float dens = cyf_density(m, g, y, base, sp, n, patch, front, pl, st, up, rise);
		float bank = cyf_banks(img, hs, m.g, t_flow);
		dens *= mix(bank, 1.0, rise);
		float far = cyf_far_bank(m, y - g.y, n, share);
		dens += far;
		if (dens <= 0.001) {
			continue;
		}
		float light = HELD_LIGHT.x + HELD_LIGHT.y * up;
		if (light_taps > 0) {
			float shade = 0.0;
			float yk = y;
			for (int k = 1; k <= 3; k++) {
				if (k > light_taps) {
					break;
				}
				float seg = LIGHT_STEP * float(2 * k - 1);
				yk += seg * st;
				float nk = noise_at(img, (yk - g.y) / st, flow, m.a, t_flow, false);
				float up_k;
				float rise_k;
				shade += cyf_density(m, g, yk, base, sp, nk, patch, front, 0.3 * cyf_plume(img, yk - g.x, t_flow), st,
					up_k, rise_k) * seg * bank;
			}
			light = exp(-shade * extinction * 0.6) * (0.7 + 0.3 * up);
		}
		light = max(light, max(smoothstep(0.1, 0.6, pl) * PLUME_LIGHT, smoothstep(0.5, 0.95, m.a) * SOURCE_LIGHT * (0.4 + 1.2 * n)));
		float a_s = 1.0 - exp(-dens * extinction * dt * fade);
		float w = trans * a_s;
		float wall = cyf_near_wall(m.b) * cyf_walled(m);
		float e = m.r > 0.0 ? cyf_edge(m, front, n) : max(cyf_coast.x * sp, cyf_src_out(m, n));
		sum_light += w * clamp(light + (n - 0.5) * 0.4 + WALL_LIFT * wall * (1.0 - up), 0.0, 1.0);
		sum_pos += w * vec3(img, hs);
		sum_dark += w * wall * (0.08 - 0.05 * up) * (1.0 - smoothstep(0.5, 0.85, n));
		sum_glow += w * (e * e * (m.a * (1.0 - up * 0.7) * 0.25 + wall * 0.3 * smoothstep(0.55, 0.85, n) * (0.4 + 0.6 * up))
			+ e * pl * PLUME_GLOW * (1.0 - smoothstep(0.0, 0.5, (y - g.x) / max(cyf_plume_h, 1.0))));
		sum_seam += w * e * e;
		sum_src += w * smoothstep(0.5, 0.95, m.a) * (1.0 - 0.6 * up);
		sum_flash += w * (0.4 + 0.6 * light);
		pressed += w * wall;
		sum_rise += w * rise;
		sum_col += w * e * smoothstep(0.1, 0.6, pl);
		sum_far += w * far / dens;
		trans *= 1.0 - a_s;
	}
	float cover = 1.0 - trans;
	//Optical depth eased toward the alpha cap rather than clipped at it, so thick mist keeps its shading and edges.
	float plume_w = max(sum_rise, sum_col) / max(cover, 0.0001);
	float far_w = sum_far / max(cover, 0.0001);
	float cap = mix(mix(mix(max_alpha, WALL_ALPHA, pressed / max(cover, 0.0001)), PLUME_ALPHA, plume_w), FAR_ALPHA, far_w);
	float a = cap * (1.0 - exp(-max(-log(max(trans, 1e-4)), 0.0) / cap));
	a = max(a, min(pressed * WALL_FILL, cap)) * (1.0 - NIGHT_THIN * night * (1.0 - far_w));
	if (a <= 0.002) {
		discard;
	}
	float inv = 1.0 / max(cover, 0.0001);
	vec3 pos = sum_pos * inv;
	vec3 cf = cyf_colour_at(pos.xy, pos.z, t_flow);
	vec3 c = cyf_palette(dark_c, lit_c, sum_light * inv + colour_lift * LIFT_LIGHT, cf);
	c = mix(c, dark_c, sum_dark * inv);
	vec3 wall_c = mix(lit_c, cyf_graded(cyf_glow, img_hit), WALL_PURPLE.y) * WALL_PURPLE.z;
	c = mix(c, wall_c, min(WALL_PURPLE.x * pressed * inv * (1.0 - 0.4 * cf.x), 1.0));
	float glow_k = glow_amount * pulse * mix(0.6, 1.1, night) * (1.0 + colour_lift * LIFT_GLOW);
	c += cyf_glow * (glow_k * (sum_glow * inv + cyf_colour_glow(cf) * 2.4 * sum_seam * inv)
		+ glow_amount * pulse * (0.4 + 0.4 * night) * sum_src * inv * (0.25 + 0.75 * smoothstep(0.45, 0.9, cf.x) + cf.z)
		+ night * NIGHT_GLOW * pulse * smoothstep(0.5, 0.95, cf.x) * sum_light * inv);
	vec3 plume_c = mix(lit_c, cyf_graded(cyf_glow, img_hit), PLUME_TINT.y) * PLUME_TINT.z;
	c = mix(c, plume_c, min(PLUME_TINT.x * plume_w, 1.0));
	vec3 far_c = mix(lit_c, cyf_graded(cyf_glow, img_hit), FAR_TINT.y) * FAR_TINT.z;
	c = mix(c, far_c, min(FAR_TINT.x * far_w, 1.0));
	c += flash * sum_flash * inv;
	ALBEDO = srgb_to_linear(clamp(c, vec3(0.0), vec3(1.0)));
	ALPHA = a;
}
