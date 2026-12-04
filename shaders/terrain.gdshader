shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_map_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D subprovince_id_tex : filter_nearest;
uniform sampler2D subprovince_palette_tex : source_color, filter_nearest;
uniform sampler2D subprovince_siege_tex : source_color, filter_nearest;
uniform sampler2D subprovince_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool use_fog = false;
uniform vec4 fog_shadow_color : source_color = vec4(0.065, 0.085, 0.115, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.21, 0.26, 0.33, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.44, 0.49, 0.56, 1.0);
uniform float fog_opacity = 0.98;
uniform float fog_cloud_scale = 16.0;
uniform float fog_cloud_speed = 0.010;
uniform float fog_cloud_strength = 0.22;

uniform float political_opacity : hint_range(0.0, 1.0) = 0.44;
uniform float border_opacity : hint_range(0.0, 1.0) = 0.92;
uniform float sub_border_opacity : hint_range(0.0, 1.0) = 0.48;
uniform float coast_line_opacity : hint_range(0.0, 1.0) = 0.72;
uniform int selected_territory_id = 0;
uniform int hovered_territory_id = 0;
uniform int selected_subprovince_id = 0;
uniform int hovered_subprovince_id = 0;
uniform int ai_active_territory_id = 0;
uniform float elevation_exaggeration = 1.0;

varying vec3 v_world_pos;

float fog_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float fog_noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fog_hash21(i);
	float b = fog_hash21(i + vec2(1.0, 0.0));
	float c = fog_hash21(i + vec2(0.0, 1.0));
	float d = fog_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fog_fbm(vec2 uv) {
	vec2 drift1 = vec2(TIME * fog_cloud_speed, TIME * fog_cloud_speed * 0.41);
	vec2 drift2 = vec2(-TIME * fog_cloud_speed * 0.65, TIME * fog_cloud_speed * 0.28);
	float n1 = fog_noise2d(uv * fog_cloud_scale + drift1);
	float n2 = fog_noise2d(uv * fog_cloud_scale * 2.15 + drift2);
	float n3 = fog_noise2d(uv * fog_cloud_scale * 4.4 - drift1 * 1.2);
	return n1 * 0.54 + n2 * 0.30 + n3 * 0.16;
}

float detail_fbm(vec2 uv) {
	float d1 = fog_noise2d(uv * 320.0);
	float d2 = fog_noise2d(uv * 980.0);
	float d3 = fog_noise2d(uv * 2600.0);
	return (d1 * 0.48 + d2 * 0.34 + d3 * 0.18) - 0.5;
}

void vertex() {
	VERTEX.y *= elevation_exaggeration;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 relief_col = texture(albedo_relief_tex, UV).rgb;
	vec3 n_map = texture(normal_map_tex, UV).rgb;
	vec3 sdf = texture(subprovince_borders_tex, UV).rgb;

	vec4 sub_sample = texture(subprovince_id_tex, UV);
	int sub_id = int(round(sub_sample.r * 255.0)) + int(round(sub_sample.g * 255.0)) * 256;
	vec4 macro_sample = texture(territory_id_tex, UV);
	int macro_id = int(round(macro_sample.r * 255.0)) + int(round(macro_sample.g * 255.0)) * 256;
	bool is_land = sub_sample.a > 0.5 && sub_id > 0;

	vec3 final_col = relief_col;
	if (is_land) {
		float micro = detail_fbm(UV);
		float macro_var = fog_noise2d(UV * 42.0) - 0.5;
		float h_norm = clamp((v_world_pos.y / max(elevation_exaggeration, 0.25)) / 10.5, 0.0, 1.0);
		float slope = clamp(length(n_map.xy * 2.0 - vec2(1.0)) * 1.4, 0.0, 1.0);

		// Sculpted Mediterranean topographic shading: warm coastal sands, olive valleys, ochre hills, limestone ridges
		vec3 olive_valley = vec3(0.43, 0.53, 0.31);
		vec3 ochre_hills = vec3(0.60, 0.52, 0.35);
		vec3 limestone_rock = vec3(0.54, 0.50, 0.45);
		vec3 peak_marble = vec3(0.76, 0.73, 0.67);
		vec3 coastal_sand = vec3(0.70, 0.63, 0.46);

		vec3 topo = mix(olive_valley, ochre_hills, smoothstep(0.10, 0.48, h_norm + macro_var * 0.18));
		topo = mix(topo, limestone_rock, smoothstep(0.28, 0.72, slope + h_norm * 0.35));
		topo = mix(topo, peak_marble, smoothstep(0.68, 0.94, h_norm));
		float coast_shore = 1.0 - smoothstep(0.0, 0.45, sdf.g);
		topo = mix(topo, coastal_sand, coast_shore * 0.42);

		// Blend gently with baked biome relief so biome regions stay legible while eliminating flat posterized bands
		vec3 natural_relief = mix(relief_col * 0.92, topo, 0.56);
		natural_relief *= (1.0 + micro * 0.16 + macro_var * 0.08 - slope * 0.14);
		natural_relief = clamp(natural_relief, vec3(0.0), vec3(1.0));

		float pal_u = (float(sub_id) + 0.5) / 256.0;
		vec3 pol_col = texture(subprovince_palette_tex, vec2(pal_u, 0.5)).rgb;
		// When political_opacity == 0.0 (Biomes mode), show pure readable biome palette enriched with micro-grain
		float mode_blend = smoothstep(0.02, 0.18, political_opacity);
		vec3 base_land = mix(clamp(relief_col * (1.0 + micro * 0.12 - slope * 0.10), vec3(0.0), vec3(1.0)), natural_relief, mode_blend);
		final_col = mix(base_land, pol_col * (0.86 + micro * 0.10 - slope * 0.12 + h_norm * 0.08), political_opacity);

		// Diagonal animated siege hatching (Paradox-style occupation stripes)
		vec4 siege = texture(subprovince_siege_tex, vec2(pal_u, 0.5));
		if (siege.a > 0.05) {
			float stripe_coord = (v_world_pos.x + v_world_pos.z) * 0.24 - TIME * 0.22;
			float saw = abs(fract(stripe_coord) - 0.5) * 2.0;
			float fw_s = max(fwidth(stripe_coord), 0.04);
			float stripe_mask = smoothstep(0.48 - fw_s, 0.48 + fw_s, saw);
			vec3 siege_col = mix(siege.rgb, vec3(0.92, 0.22, 0.16), 0.35);
			final_col = mix(final_col, siege_col, stripe_mask * (0.48 + 0.22 * siege.a));
		}

		if (macro_id == hovered_territory_id && hovered_territory_id > 0) {
			final_col = mix(final_col, vec3(1.0, 0.96, 0.78), 0.14);
		}
		if (sub_id == hovered_subprovince_id && hovered_subprovince_id > 0) {
			final_col = mix(final_col, vec3(1.0, 0.96, 0.78), 0.22);
		}
		if (macro_id == selected_territory_id && selected_territory_id > 0) {
			final_col = mix(final_col, vec3(1.0, 0.92, 0.55), 0.16);
		}
		if (sub_id == selected_subprovince_id && selected_subprovince_id > 0) {
			float pulse = 0.24 + 0.10 * sin(TIME * 3.5);
			final_col = mix(final_col, vec3(1.0, 0.92, 0.50), pulse);
		}
		if (macro_id == ai_active_territory_id && ai_active_territory_id > 0) {
			float ai_pulse = 0.24 + 0.16 * sin(TIME * 8.0);
			final_col = mix(final_col, vec3(1.0, 0.85, 0.40), ai_pulse);
		}
	}

	// Crisp screen-space SDF anti-aliased borders
	float fw_macro = max(fwidth(sdf.r), 0.015);
	float fw_coast = max(fwidth(sdf.g), 0.015);
	float fw_mini = max(fwidth(sdf.b), 0.015);

	float macro_line = 1.0 - smoothstep(0.14 - fw_macro, 0.14 + fw_macro, sdf.r);
	float coast_line = 1.0 - smoothstep(0.11 - fw_coast, 0.11 + fw_coast, sdf.g);
	float mini_line = (1.0 - smoothstep(0.08 - fw_mini, 0.08 + fw_mini, sdf.b)) * float(is_land);

	final_col = mix(final_col, vec3(0.24, 0.20, 0.16), mini_line * sub_border_opacity);
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), macro_line * border_opacity);
	final_col = mix(final_col, vec3(0.13, 0.19, 0.24), coast_line * coast_line_opacity);

	float fog_amount = 0.0;
	if (use_fog) {
		float state = texture(fog_mask_tex, UV).r;
		float clouds = fog_fbm(UV);
		float detail = fog_fbm(UV * 1.7 + vec2(3.1, 7.4));
		float edge_noise = (clouds - 0.5) * fog_cloud_strength;
		float unexplored = 1.0 - smoothstep(0.16 - edge_noise, 0.58 + edge_noise, state);
		fog_amount = clamp(unexplored * fog_opacity, 0.0, 1.0);

		float puff = smoothstep(0.26, 0.78, clouds * 0.72 + detail * 0.28);
		vec3 cloud_col = mix(fog_shadow_color.rgb, fog_mid_color.rgb, smoothstep(0.15, 0.62, puff));
		cloud_col = mix(cloud_col, fog_crest_color.rgb, smoothstep(0.58, 0.92, puff));
		final_col = mix(final_col, cloud_col, fog_amount);
	}

	ALBEDO = final_col;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = mix(0.52, 0.06, fog_amount);
	ROUGHNESS = mix(is_land ? 0.86 : 0.55, 0.95, fog_amount);
	SPECULAR = mix(is_land ? 0.14 : 0.20, 0.02, fog_amount);
}
