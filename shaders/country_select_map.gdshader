shader_type canvas_item;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D territory_palette_tex : source_color, filter_nearest;
uniform sampler2D territory_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_mask_tex : filter_nearest;
uniform bool use_fog = false;

uniform int selected_territory_id = 1;
uniform int hovered_territory_id = 0;

void fragment() {
	vec3 relief_col = texture(albedo_relief_tex, UV).rgb;
	vec4 id_sample = texture(territory_id_tex, UV);
	int low_byte = int(round(id_sample.r * 255.0));
	int high_byte = int(round(id_sample.g * 255.0));
	int tid = low_byte + (high_byte * 256);
	bool is_land = id_sample.a > 0.5 && tid > 0;

	vec3 final_col;
	if (!is_land) {
		float depth = texture(water_depth_tex, UV).r;
		vec3 shallow = vec3(0.11, 0.25, 0.36);
		vec3 deep = vec3(0.05, 0.11, 0.19);
		final_col = mix(shallow, deep, clamp(depth * 1.25, 0.0, 1.0));
	} else {
		float pal_u = (float(tid) + 0.5) / 256.0;
		vec3 pol_col = texture(territory_palette_tex, vec2(pal_u, 0.5)).rgb;
		final_col = mix(relief_col * 0.72, pol_col * 0.78, 0.38);

		if (tid == hovered_territory_id && tid != selected_territory_id) {
			final_col = mix(final_col, vec3(0.98, 0.90, 0.65), 0.28);
		}
		if (tid == selected_territory_id) {
			float pulse = 0.26 + 0.12 * sin(TIME * 3.2);
			final_col = mix(relief_col, pol_col, 0.52);
			final_col = mix(final_col, vec3(1.0, 0.87, 0.45), pulse);
		}
		if (use_fog) {
			float explored = texture(fog_mask_tex, vec2(pal_u, 0.5)).r;
			if (explored < 0.5) {
				final_col = mix(vec3(0.07, 0.08, 0.10), relief_col * 0.22, 0.25);
			}
		}
	}

	vec3 border_sample = texture(territory_borders_tex, UV).rgb;
	float land_border = border_sample.r;
	float coast_edge = border_sample.g;
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), land_border * 0.92);
	final_col = mix(final_col, vec3(0.18, 0.24, 0.30), coast_edge * 0.65);

	// Subtle vignette around map edges
	vec2 d = UV - vec2(0.5);
	float vig = smoothstep(0.45, 0.78, length(d));
	final_col = mix(final_col, vec3(0.05, 0.06, 0.08), vig * 0.45);

	COLOR = vec4(final_col, 1.0);
}
