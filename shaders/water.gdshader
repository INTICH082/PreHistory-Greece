shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_depth_tex : filter_linear_mipmap;
uniform sampler2D land_mask_tex : filter_linear;

uniform vec3 shallow_color : source_color = vec3(0.22, 0.54, 0.68);
uniform vec3 mid_color : source_color = vec3(0.11, 0.34, 0.50);
uniform vec3 deep_color : source_color = vec3(0.06, 0.18, 0.32);
uniform vec3 shore_tint : source_color = vec3(0.45, 0.72, 0.80);

void fragment() {
	float depth = texture(water_depth_tex, UV).r;
	float land_m = texture(land_mask_tex, UV).r;

	if (land_m > 0.72) {
		discard;
	}

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.0, 0.22, depth));
	col = mix(col, deep_color, smoothstep(0.22, 0.78, depth));

	float shore = (1.0 - smoothstep(0.0, 0.012, depth)) * (1.0 - land_m);
	col = mix(col, shore_tint, shore * 0.22);

	ALBEDO = col;
	ROUGHNESS = 0.55;
	SPECULAR = 0.20;
	ALPHA = 1.0;
}
