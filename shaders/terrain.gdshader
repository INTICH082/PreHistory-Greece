shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_map_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D subprovince_id_tex : filter_nearest;
uniform sampler2D subprovince_palette_tex : source_color, filter_nearest;
uniform sampler2D subprovince_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool use_fog = false;
uniform vec4 fog_unexplored_color : source_color = vec4(0.075, 0.095, 0.12, 1.0);
uniform float fog_opacity = 0.96;
uniform float fog_cloud_scale = 18.0;
uniform float fog_cloud_speed = 0.012;
uniform float fog_cloud_strength = 0.13;

uniform float political_opacity : hint_range(0.0, 1.0) = 0.44;
uniform float border_opacity : hint_range(0.0, 1.0) = 0.92;
uniform float sub_border_opacity : hint_range(0.0, 1.0) = 0.48;
uniform float coast_line_opacity : hint_range(0.0, 1.0) = 0.65;
uniform int selected_territory_id = 0;
uniform int hovered_territory_id = 0;
uniform int selected_subprovince_id = 0;
uniform int hovered_subprovince_id = 0;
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

float fog_cloud_noise(vec2 uv) {
	vec2 drift = vec2(TIME * fog_cloud_speed, TIME * fog_cloud_speed * 0.37);
	float n1 = fog_noise2d(uv * fog_cloud_scale + drift);
	float n2 = fog_noise2d(uv * fog_cloud_scale * 2.1 - drift * 1.4);
	return n1 * 0.68 + n2 * 0.32;
}

float detail_fbm(vec2 uv) {
	float d1 = fog_noise2d(uv * 380.0);
	float d2 = fog_noise2d(uv * 1150.0);
	float d3 = fog_noise2d(uv * 2800.0);
	return (d1 * 0.45 + d2 * 0.35 + d3 * 0.20) - 0.5;
}

void vertex() {
	VERTEX.y *= elevation_exaggeration;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 relief_col = texture(albedo_relief_tex, UV).rgb;
	vec3 n_map = texture(normal_map_tex, UV).rgb;

	vec4 sub_sample = texture(subprovince_id_tex, UV);
	int sub_id = int(round(sub_sample.r * 255.0)) + int(round(sub_sample.g * 255.0)) * 256;
	vec4 macro_sample = texture(territory_id_tex, UV);
	int macro_id = int(round(macro_sample.r * 255.0)) + int(round(macro_sample.g * 255.0)) * 256;
	bool is_land = sub_sample.a > 0.5 && sub_id > 0;

	vec3 final_col = relief_col;
	if (is_land) {
		// High-frequency crisp surface micro-detail (prevents zoom-in blur)
		float micro = detail_fbm(UV);
		vec3 crisp_relief = clamp(relief_col * (1.0 + micro * 0.14), vec3(0.0), vec3(1.0));

		float pal_u = (float(sub_id) + 0.5) / 256.0;
		vec3 pol_col = texture(subprovince_palette_tex, vec2(pal_u, 0.5)).rgb;
		final_col = mix(crisp_relief, pol_col * (1.0 + micro * 0.08), political_opacity);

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
		if (use_fog) {
			float state = texture(fog_mask_tex, UV).r;
			float clouds = fog_cloud_noise(UV);
			float edge_noise = (clouds - 0.5) * fog_cloud_strength;
			float unexplored = 1.0 - smoothstep(0.12 - edge_noise, 0.42 + edge_noise, state);
			float fog_amount = clamp(unexplored * fog_opacity * mix(0.91, 1.0, clouds), 0.0, 1.0);
			final_col = mix(final_col, fog_unexplored_color.rgb, fog_amount);
		}
	}

	// Crisp screen-space SDF anti-aliased borders (sharp at every zoom!)
	vec3 sdf = texture(subprovince_borders_tex, UV).rgb;
	float fw_macro = max(fwidth(sdf.r), 0.015);
	float fw_coast = max(fwidth(sdf.g), 0.015);
	float fw_mini = max(fwidth(sdf.b), 0.015);

	float macro_line = 1.0 - smoothstep(0.14 - fw_macro, 0.14 + fw_macro, sdf.r);
	float coast_line = 1.0 - smoothstep(0.11 - fw_coast, 0.11 + fw_coast, sdf.g);
	float mini_line = (1.0 - smoothstep(0.08 - fw_mini, 0.08 + fw_mini, sdf.b)) * float(is_land);

	final_col = mix(final_col, vec3(0.24, 0.20, 0.16), mini_line * sub_border_opacity);
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), macro_line * border_opacity);
	final_col = mix(final_col, vec3(0.13, 0.19, 0.24), coast_line * coast_line_opacity);

	ALBEDO = final_col;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = 0.45;
	ROUGHNESS = is_land ? 0.88 : 0.55;
	SPECULAR = is_land ? 0.12 : 0.20;
}
