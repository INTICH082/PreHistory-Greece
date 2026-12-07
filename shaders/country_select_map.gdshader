shader_type canvas_item;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D territory_palette_tex : source_color, filter_nearest;
uniform sampler2D territory_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_clouds_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool has_fog_clouds = false;
uniform bool use_fog = false;
uniform vec4 fog_shadow_color : source_color = vec4(0.08, 0.10, 0.14, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.16, 0.20, 0.26, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.28, 0.33, 0.40, 1.0);
uniform float fog_opacity = 0.94;

uniform int selected_territory_id = 1;
uniform int hovered_territory_id = 0;

float sample_cloud_mist(vec2 uv) {
	if (has_fog_clouds) {
		vec2 uv1 = uv * 2.4 + vec2(TIME * 0.0045, TIME * 0.0020);
		vec2 uv2 = uv * 4.7 + vec2(-TIME * 0.0032, TIME * 0.0026);
		float c1 = texture(fog_clouds_tex, uv1).r;
		float c2 = texture(fog_clouds_tex, uv2).g;
		return c1 * 0.58 + c2 * 0.42;
	}
	return 0.5;
}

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
		vec3 shallow = vec3(0.14, 0.36, 0.48);
		vec3 deep = vec3(0.04, 0.12, 0.22);
		final_col = mix(shallow, deep, clamp(sqrt(depth) * 1.15, 0.0, 1.0));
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
	}

	vec3 border_sample = texture(territory_borders_tex, UV).rgb;
	float land_border = border_sample.r;
	float coast_edge = border_sample.g;
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), land_border * 0.92);
	final_col = mix(final_col, vec3(0.20, 0.26, 0.32), coast_edge * 0.35);

	if (use_fog) {
		float state = texture(fog_mask_tex, UV).r;
		float mist = sample_cloud_mist(UV);
		float edge_noise = (mist - 0.5) * 0.16;
		float unexplored = 1.0 - smoothstep(0.14 - edge_noise, 0.62 + edge_noise, state);
		float fog_amount = clamp(unexplored * fog_opacity, 0.0, 1.0);

		float puff = smoothstep(0.18, 0.84, mist);
		vec3 cloud_col = mix(fog_shadow_color.rgb, fog_mid_color.rgb, smoothstep(0.15, 0.62, puff));
		cloud_col = mix(cloud_col, fog_crest_color.rgb, smoothstep(0.55, 0.94, puff));
		final_col = mix(final_col, cloud_col, fog_amount);
	}

	vec2 d = UV - vec2(0.5);
	float vig = smoothstep(0.45, 0.78, length(d));
	final_col = mix(final_col, vec3(0.05, 0.06, 0.08), vig * 0.45);

	COLOR = vec4(final_col, 1.0);
}
