shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_map_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D territory_palette_tex : source_color, filter_nearest;
uniform sampler2D territory_borders_tex : filter_linear_mipmap;

uniform float political_opacity : hint_range(0.0, 1.0) = 0.42;
uniform float border_opacity : hint_range(0.0, 1.0) = 0.90;
uniform float coast_line_opacity : hint_range(0.0, 1.0) = 0.55;
uniform int selected_territory_id = 0;
uniform int hovered_territory_id = 0;
uniform float elevation_exaggeration = 1.0;

varying vec3 v_world_pos;

void vertex() {
	VERTEX.y *= elevation_exaggeration;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 relief_col = texture(albedo_relief_tex, UV).rgb;
	vec3 n_map = texture(normal_map_tex, UV).rgb;

	vec4 id_sample = texture(territory_id_tex, UV);
	int low_byte = int(round(id_sample.r * 255.0));
	int high_byte = int(round(id_sample.g * 255.0));
	int tid = low_byte + (high_byte * 256);
	bool is_land = id_sample.a > 0.5 && tid > 0;

	vec3 final_col = relief_col;
	if (is_land) {
		float pal_u = (float(tid) + 0.5) / 256.0;
		vec3 pol_col = texture(territory_palette_tex, vec2(pal_u, 0.5)).rgb;
		final_col = mix(relief_col, pol_col, political_opacity);

		if (tid == hovered_territory_id) {
			final_col = mix(final_col, vec3(1.0, 0.96, 0.78), 0.25);
		}
		if (tid == selected_territory_id) {
			float pulse = 0.28 + 0.10 * sin(TIME * 3.5);
			final_col = mix(final_col, vec3(1.0, 0.92, 0.55), pulse);
		}
	}

	vec3 border_sample = texture(territory_borders_tex, UV).rgb;
	float land_border = border_sample.r;
	float coast_edge = border_sample.g;

	final_col = mix(final_col, vec3(0.09, 0.07, 0.06), land_border * border_opacity);
	final_col = mix(final_col, vec3(0.14, 0.18, 0.22), coast_edge * coast_line_opacity);

	ALBEDO = final_col;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = 0.42;
	ROUGHNESS = is_land ? 0.88 : 0.55;
	SPECULAR = is_land ? 0.12 : 0.20;
}
