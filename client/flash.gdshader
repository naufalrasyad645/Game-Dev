shader_type canvas_item;
// Hit feedback (design spec §5.7): the sprite turns white for FLASH_FRAMES frames.

uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(c.rgb, vec3(1.0), flash), c.a);
}
