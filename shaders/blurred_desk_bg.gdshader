shader_type canvas_item;

uniform float blur_radius : hint_range(0.0, 14.0) = 6.5;
uniform float darken : hint_range(0.0, 0.8) = 0.22;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * blur_radius;
	// 13-tap smooth Gaussian-like disc blur for the antique desk backdrop
	vec4 sum = texture(TEXTURE, UV) * 0.20;
	sum += texture(TEXTURE, UV + vec2(px.x, 0.0)) * 0.10;
	sum += texture(TEXTURE, UV - vec2(px.x, 0.0)) * 0.10;
	sum += texture(TEXTURE, UV + vec2(0.0, px.y)) * 0.10;
	sum += texture(TEXTURE, UV - vec2(0.0, px.y)) * 0.10;
	sum += texture(TEXTURE, UV + vec2(px.x, px.y) * 0.85) * 0.075;
	sum += texture(TEXTURE, UV + vec2(-px.x, px.y) * 0.85) * 0.075;
	sum += texture(TEXTURE, UV + vec2(px.x, -px.y) * 0.85) * 0.075;
	sum += texture(TEXTURE, UV + vec2(-px.x, -px.y) * 0.85) * 0.075;
	sum += texture(TEXTURE, UV + vec2(px.x * 1.9, 0.0)) * 0.025;
	sum += texture(TEXTURE, UV - vec2(px.x * 1.9, 0.0)) * 0.025;
	sum += texture(TEXTURE, UV + vec2(0.0, px.y * 1.9)) * 0.025;
	sum += texture(TEXTURE, UV - vec2(0.0, px.y * 1.9)) * 0.025;

	vec2 d = UV - vec2(0.5);
	float vig = smoothstep(0.32, 0.78, length(d));
	vec3 col = sum.rgb * (1.0 - darken - vig * 0.22);
	COLOR = vec4(col, 1.0);
}
