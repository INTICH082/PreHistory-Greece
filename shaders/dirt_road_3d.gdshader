shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D road_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_roughness_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D road_strip_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform bool use_fog = false;
uniform vec4 tint : source_color = vec4(1.06, 0.98, 0.86, 0.94);
uniform float tile_freq = 0.65;

void fragment() {
	// dirt_road_strip.png is oriented vertically (along V), so map UV2.y across width and UV2.x along path
	vec2 strip_uv = vec2(UV2.y, UV2.x * tile_freq);
	vec2 detail_uv = vec2(UV2.y * 1.4, UV2.x * tile_freq * 1.8);

	vec4 strip_sample = texture(road_strip_tex, strip_uv);
	vec3 albedo_col = texture(road_albedo_tex, detail_uv).rgb;
	vec3 road_col = mix(albedo_col, strip_sample.rgb, 0.45) * tint.rgb;

	// Combine organic strip alpha with subtle edge feathering
	float center_dist = abs(UV2.y - 0.5) * 2.0;
	float edge_fade = 1.0 - smoothstep(0.76, 1.0, center_dist);
	float alpha = strip_sample.a * edge_fade * tint.a;

	if (use_fog) {
		float f = texture(fog_mask_tex, UV).r;
		if (f < 0.25) {
			discard;
		}
		alpha *= smoothstep(0.25, 0.58, f);
	}

	if (alpha < 0.02) {
		discard;
	}

	ALBEDO = road_col;
	NORMAL_MAP = texture(road_normal_tex, detail_uv).rgb;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = clamp(texture(road_roughness_tex, detail_uv).r * 0.95, 0.45, 0.98);
	SPECULAR = 0.12;
	ALPHA = alpha;
}
