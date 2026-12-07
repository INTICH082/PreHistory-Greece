shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D water_data_tex : filter_linear_mipmap;
uniform sampler2D land_mask_tex : filter_linear;
uniform sampler2D water_normal_a_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D water_normal_b_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D water_foam_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_clouds_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool has_water_data = false;
uniform bool has_water_textures = false;
uniform bool has_fog_clouds = false;
uniform bool use_fog = false;

uniform vec4 fog_shadow_color : source_color = vec4(0.08, 0.10, 0.14, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.16, 0.20, 0.26, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.28, 0.33, 0.40, 1.0);
uniform float fog_opacity = 0.94;

uniform vec3 shore_sand_tint : source_color = vec3(0.46, 0.68, 0.68);
uniform vec3 shallow_color : source_color = vec3(0.17, 0.54, 0.65);
uniform vec3 mid_color : source_color = vec3(0.08, 0.31, 0.49);
uniform vec3 deep_color : source_color = vec3(0.035, 0.13, 0.26);
uniform vec3 foam_color : source_color = vec3(0.84, 0.93, 0.96);

float sample_cloud_mist(vec2 uv) {
	if (has_fog_clouds) {
		vec2 uv1 = uv * 2.4 + vec2(TIME * 0.0045, TIME * 0.0020);
		vec2 uv2 = uv * 4.7 + vec2(-TIME * 0.0032, TIME * 0.0026);
		float c1 = texture(fog_clouds_tex, uv1).r;
		float c2 = texture(fog_clouds_tex, uv2).g;
		float c3 = texture(fog_clouds_tex, uv * 8.5 + vec2(c1 * 0.12, c2 * 0.12)).b;
		return c1 * 0.50 + c2 * 0.32 + c3 * 0.18;
	}
	return 0.5;
}

void fragment() {
	float bathy_depth = texture(water_depth_tex, UV).r;
	float shore_shelf = clamp(bathy_depth * 3.5, 0.0, 1.0);
	float coast_sdf = 0.0;
	if (has_water_data) {
		vec4 wd = texture(water_data_tex, UV);
		bathy_depth = wd.r * wd.r;
		shore_shelf = wd.g;
		coast_sdf = wd.b;
		float fw_c = max(fwidth(coast_sdf), 0.004);
		// Discard strictly inside land while allowing smooth anti-aliased water edge
		if (coast_sdf > 0.505 + fw_c) {
			discard;
		}
	} else {
		float land_m = texture(land_mask_tex, UV).r;
		if (land_m > 0.72) {
			discard;
		}
	}

	// Combine coastal distance shelf and GEBCO depth for silky-smooth turquoise -> azure -> deep blue transition
	float combined_depth = clamp(shore_shelf * 0.42 + bathy_depth * 0.58, 0.0, 1.0);
	vec3 col = mix(shore_sand_tint, shallow_color, smoothstep(0.0, 0.14, shore_shelf));
	col = mix(col, mid_color, smoothstep(0.08, 0.48, combined_depth));
	col = mix(col, deep_color, smoothstep(0.42, 0.92, combined_depth));

	// Dual-scrolling high-res wave normal maps
	vec3 wave_n = vec3(0.0, 1.0, 0.0);
	float foam_tex = 0.5;
	if (has_water_textures) {
		vec2 wuv1 = UV * 24.0 + vec2(TIME * 0.016, TIME * 0.011);
		vec2 wuv2 = UV * 42.0 + vec2(-TIME * 0.013, TIME * 0.019);
		vec3 n1 = texture(water_normal_a_tex, wuv1).rgb * 2.0 - 1.0;
		vec3 n2 = texture(water_normal_b_tex, wuv2).rgb * 2.0 - 1.0;
		// Blend tangent-space normals into world XZ perturbation
		vec2 n_xy = (n1.xy * 0.58 + n2.xy * 0.42) * 0.45;
		wave_n = normalize(vec3(n_xy.x, 1.0, n_xy.y));

		foam_tex = texture(water_foam_tex, UV * 34.0 + vec2(TIME * 0.009, -TIME * 0.007)).r;
		// Subtle shallow-water sunlit caustics shimmer
		float caustics = texture(water_foam_tex, UV * 58.0 - vec2(TIME * 0.014, TIME * 0.010)).r;
		float shallow_mask = 1.0 - smoothstep(0.02, 0.30, shore_shelf);
		col += vec3(0.05, 0.09, 0.10) * caustics * shallow_mask;
	}

	// Fresnel reflection tint (sky / sunlit sheen at grazing angles)
	float ndotv = clamp(dot(normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz), VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.2);
	col = mix(col, vec3(0.42, 0.68, 0.80), fresnel * 0.24);

	// Soft animated shoreline surf & gentle foam
	if (has_water_data) {
		float surf_band_zone = (1.0 - smoothstep(0.0, 0.12, shore_shelf)) * (1.0 - smoothstep(0.495, 0.51, coast_sdf));
		float wave_ring = sin(shore_shelf * 95.0 - TIME * 1.65 + foam_tex * 3.2);
		float surf = smoothstep(0.30, 0.92, wave_ring) * foam_tex * surf_band_zone;
		float inner_foam = (1.0 - smoothstep(0.0, 0.032, shore_shelf)) * (0.45 + 0.55 * foam_tex);
		col = mix(col, foam_color, clamp(inner_foam * 0.36 + surf * 0.32, 0.0, 0.58));
	}

	// Subtle cartographic sea graticule (antique chart lines)
	float gx = abs(fract(UV.x * 12.0) - 0.5);
	float gy = abs(fract(UV.y * 12.0) - 0.5);
	float fw_g = max(fwidth(UV.x * 12.0), 0.003);
	float grid_line = max(1.0 - smoothstep(0.0, fw_g * 1.2, gx), 1.0 - smoothstep(0.0, fw_g * 1.2, gy));
	col = mix(col, vec3(0.24, 0.38, 0.48), grid_line * 0.10 * smoothstep(0.08, 0.26, shore_shelf));

	// Smooth alpha fade at coast_sdf boundary AND soft parchment vignette at outer map edges
	float alpha_coast = 1.0;
	if (has_water_data) {
		float fw_c = max(fwidth(coast_sdf), 0.005);
		alpha_coast = 1.0 - smoothstep(0.492 - fw_c, 0.504 + fw_c, coast_sdf);
	}
	vec2 edge_d = min(UV, vec2(1.0) - UV);
	float edge_fade = smoothstep(0.0, 0.018, min(edge_d.x, edge_d.y));

	float fog_amount = 0.0;
	if (use_fog) {
		float state = texture(fog_mask_tex, UV).r;
		float mist = sample_cloud_mist(UV);
		float edge_noise = (mist - 0.5) * 0.16;
		float unexplored = 1.0 - smoothstep(0.14 - edge_noise, 0.62 + edge_noise, state);
		fog_amount = clamp(unexplored * fog_opacity, 0.0, 1.0);

		float puff = smoothstep(0.18, 0.84, mist);
		vec3 cloud_col = mix(fog_shadow_color.rgb, fog_mid_color.rgb, smoothstep(0.15, 0.62, puff));
		cloud_col = mix(cloud_col, fog_crest_color.rgb, smoothstep(0.55, 0.94, puff));
		col = mix(col, cloud_col, fog_amount);
	}

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(wave_n, vec3(0.0, 1.0, 0.0), fog_amount), 0.0)).xyz);
	ROUGHNESS = mix(0.18, 0.94, fog_amount);
	SPECULAR = mix(0.52, 0.02, fog_amount);
	ALPHA = alpha_coast * edge_fade;
}
