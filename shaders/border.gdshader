shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never;

uniform sampler2D territory_borders_tex : filter_linear_mipmap;
uniform vec3 border_color : source_color = vec3(0.10, 0.08, 0.06);
uniform float border_alpha : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	float b = texture(territory_borders_tex, UV).r;
	if (b < 0.05) {
		discard;
	}
	ALBEDO = border_color;
	ALPHA = b * border_alpha;
}
