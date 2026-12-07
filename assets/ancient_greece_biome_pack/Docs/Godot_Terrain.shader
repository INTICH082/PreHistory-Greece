shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color;
uniform sampler2D normal_tex;
uniform sampler2D roughness_tex;
uniform float uv_scale = 8.0;

void fragment() {
    vec2 tiled_uv = UV * uv_scale;
    ALBEDO = texture(albedo_tex, tiled_uv).rgb;
    NORMAL_MAP = texture(normal_tex, tiled_uv).rgb;
    ROUGHNESS = texture(roughness_tex, tiled_uv).r;
}
