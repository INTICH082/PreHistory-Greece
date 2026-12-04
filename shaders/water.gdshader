shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D land_mask_tex : filter_linear;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool use_fog = false;
uniform vec4 fog_shadow_color : source_color = vec4(0.065, 0.085, 0.115, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.21, 0.26, 0.33, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.44, 0.49, 0.56, 1.0);
uniform float fog_opacity = 0.98;
uniform float fog_cloud_scale = 16.0;
uniform float fog_cloud_speed = 0.010;
uniform float fog_cloud_strength = 0.22;

uniform vec3 shallow_color : source_color = vec3(0.22, 0.58, 0.68);
uniform vec3 mid_color : source_color = vec3(0.10, 0.34, 0.50);
uniform vec3 deep_color : source_color = vec3(0.05, 0.16, 0.30);
uniform vec3 shore_tint : source_color = vec3(0.68, 0.86, 0.90);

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

float wave_height(vec2 uv) {
	vec2 p1 = uv * 95.0 + vec2(TIME * 0.18, TIME * 0.11);
	vec2 p2 = uv * 165.0 + vec2(-TIME * 0.14, TIME * 0.22);
	float w1 = fog_noise2d(p1);
	float w2 = fog_noise2d(p2);
	float swells = sin(uv.x * 110.0 + uv.y * 70.0 + TIME * 1.1) * 0.25 + 0.5;
	return w1 * 0.45 + w2 * 0.35 + swells * 0.20;
}

void fragment() {
	float depth = texture(water_depth_tex, UV).r;
	float land_m = texture(land_mask_tex, UV).r;

	if (land_m > 0.72) {
		discard;
	}

	// Dynamic wave height & analytical normal for sunlit Aegean glints
	float eps = 0.0012;
	float h_c = wave_height(UV);
	float h_x = wave_height(UV + vec2(eps, 0.0));
	float h_y = wave_height(UV + vec2(0.0, eps));
	vec3 wave_n = normalize(vec3((h_c - h_x) * 4.2, 1.0, (h_c - h_y) * 4.2));

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.0, 0.20, depth));
	col = mix(col, deep_color, smoothstep(0.20, 0.76, depth));

	// Gentle water surface shimmer
	col += vec3(0.025, 0.045, 0.055) * (h_c - 0.5) * 1.4;

	// Animated coastal surf & foam rings near shore
	float shore_zone = (1.0 - smoothstep(0.0, 0.030, depth)) * (1.0 - land_m);
	float surf_wave = sin(depth * 240.0 - TIME * 1.9 + h_c * 4.0);
	float surf_band = smoothstep(0.35, 0.95, surf_wave) * shore_zone;
	float inner_foam = (1.0 - smoothstep(0.0, 0.008, depth)) * (1.0 - land_m);
	col = mix(col, shore_tint, clamp(inner_foam * 0.42 + surf_band * 0.28, 0.0, 0.65));

	// Subtle cartographic sea graticule (antique chart lines)
	float gx = abs(fract(UV.x * 12.0) - 0.5);
	float gy = abs(fract(UV.y * 12.0) - 0.5);
	float grid_line = max(1.0 - smoothstep(0.0, 0.008, gx), 1.0 - smoothstep(0.0, 0.008, gy));
	col = mix(col, vec3(0.22, 0.34, 0.44), grid_line * 0.14 * smoothstep(0.04, 0.18, depth));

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
		col = mix(col, cloud_col, fog_amount);
	}

	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(wave_n, vec3(0.0, 1.0, 0.0), fog_amount), 0.0)).xyz);
	ROUGHNESS = mix(0.28, 0.95, fog_amount);
	SPECULAR = mix(0.42, 0.02, fog_amount);
	ALPHA = 1.0;
}
