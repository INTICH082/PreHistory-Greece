shader_type spatial;
render_mode blend_mix, unshaded, depth_test_disabled;

uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D territory_palette_tex : source_color, filter_nearest;
uniform float overlay_alpha : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec4 id_sample = texture(territory_id_tex, UV);
	int tid = int(round(id_sample.r * 255.0)) + int(round(id_sample.g * 255.0)) * 256;
	if (id_sample.a < 0.5 || tid <= 0) {
		discard;
	}
	float pal_u = (float(tid) + 0.5) / 256.0;
	vec3 pol_col = texture(territory_palette_tex, vec2(pal_u, 0.5)).rgb;
	ALBEDO = pol_col;
	ALPHA = overlay_alpha;
}
