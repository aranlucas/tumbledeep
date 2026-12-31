shader_type spatial;
// Drawn only where a hero is behind something else, so nobody ever loses their character.
render_mode unshaded, shadows_disabled, depth_draw_never, depth_test_inverted;
stencil_mode read, write, compare_not_equal, 1;
uniform vec4 tint : source_color = vec4(1.0);
varying float up;
void vertex() { up = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	// Falling into a pit should still look like falling into a pit.
	if (up < 0.02) discard;
	ALBEDO = tint.rgb * (0.82 + 0.18 * step(0.5, fract((FRAGCOORD.x + FRAGCOORD.y) / 9.0)));
	ALPHA = 0.88;
}
