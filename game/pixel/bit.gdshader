shader_type spatial;
// Particles: single pixels stay square, bigger ones become discs with a lit top left, like drawn puffs.
render_mode unshaded, shadows_disabled;
varying float px;
void vertex() { px = length(MODEL_MATRIX[0].xyz) * 24.0; }
void fragment() {
	vec2 q = (floor(UV * px) + 0.5) / px * 2.0 - 1.0;
	if (px > 3.5 && length(q) > 1.0) discard;
	vec3 c = COLOR.rgb;
	if (px > 4.5) c *= dot(q, vec2(0.6, 0.8)) > 0.42 ? 0.62 : 1.0;
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
