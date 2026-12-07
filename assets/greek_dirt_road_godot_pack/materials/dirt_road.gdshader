shader_type canvas_item;

// Attach to a Polygon2D or Sprite2D with a repeating UV layout.
// Set texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED on the CanvasItem.
// The albedo texture is seamless and intentionally low-detail.
uniform sampler2D road_albedo : source_color, repeat_enable;
uniform vec2 uv_scale = vec2(2.0, 2.0);
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
    vec2 tiled_uv = UV * uv_scale;
    vec4 tex = texture(road_albedo, tiled_uv);
    COLOR = tex * tint;
}
