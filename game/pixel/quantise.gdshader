shader_type canvas_item;
// Last step of the 3D image: every pixel lands on the palette. A light checker dither hides the steps between ramps.
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D table : filter_nearest, repeat_disable;
uniform float dither = 0.018;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	ivec2 p = ivec2(FRAGCOORD.xy);
	float n = float(((p.x & 1) ^ (p.y & 1))) - 0.5;
	c = clamp(c + n * dither, 0.0, 1.0);
	ivec3 q = ivec3(c * 31.0 + 0.5);
	COLOR = vec4(texelFetch(table, ivec2(q.b * 32 + q.r, q.g), 0).rgb, 1.0);
}
