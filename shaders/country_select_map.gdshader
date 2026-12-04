shader_type canvas_item;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D territory_palette_tex : source_color, filter_nearest;
uniform sampler2D territory_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;
uniform bool use_fog = false;
uniform vec4 fog_shadow_color : source_color = vec4(0.065, 0.085, 0.115, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.21, 0.26, 0.33, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.44, 0.49, 0.56, 1.0);
uniform float fog_opacity = 0.98;
uniform float fog_cloud_scale = 16.0;
uniform float fog_cloud_speed = 0.010;
uniform float fog_cloud_strength = 0.22;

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
	}

	vec3 border_sample = texture(territory_borders_tex, UV).rgb;
	float land_border = border_sample.r;
	float coast_edge = border_sample.g;
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), land_border * 0.92);
	final_col = mix(final_col, vec3(0.18, 0.24, 0.30), coast_edge * 0.65);

	if (use_fog) {
		float state = texture(fog_mask_tex, UV).r;
		float clouds = fog_fbm(UV);
		float detail = fog_fbm(UV * 1.7 + vec2(3.1, 7.4));
		float edge_noise = (clouds - 0.5) * fog_cloud_strength;
		float unexplored = 1.0 - smoothstep(0.16 - edge_noise, 0.58 + edge_noise, state);
		float fog_amount = clamp(unexplored * fog_opacity, 0.0, 1.0);

		float puff = smoothstep(0.26, 0.78, clouds * 0.72 + detail * 0.28);
		vec3 cloud_col = mix(fog_shadow_color.rgb, fog_mid_color.rgb, smoothstep(0.15, 0.62, puff));
		cloud_col = mix(cloud_col, fog_crest_color.rgb, smoothstep(0.58, 0.92, puff));
		final_col = mix(final_col, cloud_col, fog_amount);
	}

	// Subtle vignette around map edges
	vec2 d = UV - vec2(0.5);
	float vig = smoothstep(0.45, 0.78, length(d));
	final_col = mix(final_col, vec3(0.05, 0.06, 0.08), vig * 0.45);

	COLOR = vec4(final_col, 1.0);
}
