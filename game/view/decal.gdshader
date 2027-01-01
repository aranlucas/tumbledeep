shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// One flat quad for every mark on the floor. mode: 0 filling danger circle, 1 thin ring, 2 slash arc, 3 charge lane, 4 player ring, 5 summoning swirl, 6 shockwave, 7 wave crest, 8 sheltered floor
instance uniform int mode = 0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
instance uniform float p = 0.0;
instance uniform float arc = 1.2;
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float a = 0.0;
	vec3 c = tint.rgb;
	float px = max(fwidth(q.x), fwidth(q.y));
	if (mode == 0) {
		// A bright rim with a dark line either side of it reads on every floor colour.
		float rim = (1.0 - d) / px;
		if (rim > 0.0) {
			a = 0.28 + (d < p ? 0.34 : 0.0);
			if (rim < 4.0) { bool lit = rim > 1.0 && rim < 3.0; a = 1.0; c = lit ? mix(tint.rgb, vec3(1.0, 0.85, 0.45), 0.6) : vec3(0.028, 0.016, 0.03); }
		}
	} else if (mode == 1) {
		a = smoothstep(p - 0.09, p - 0.03, d) * (1.0 - smoothstep(p + 0.01, p + 0.04, d));
	} else if (mode == 2) {
		float ang = abs(atan(q.x, q.y));
		float sweep = 1.0 - smoothstep(arc * 0.5 - 0.15, arc * 0.5, ang);
		float band = smoothstep(0.35 + p * 0.4, 0.8 + p * 0.1, d) * (1.0 - smoothstep(0.95, 1.0, d));
		a = sweep * band * (1.0 - p);
	} else if (mode == 3) {
		float side = step(abs(q.x), 1.0);
		float head = 1.0 - smoothstep(p * 2.0 - 1.05, p * 2.0 - 1.0, q.y);
		float chev = step(0.5, fract(UV.y * 6.0 - abs(q.x) * 0.5 - TIME * 2.5));
		a = side * (0.18 + head * (0.25 + 0.25 * chev)) * (1.0 - smoothstep(0.8, 1.0, UV.y));
		float rim = (1.0 - abs(q.x)) / fwidth(q.x);
		if (rim > 0.0 && rim < 2.5 && UV.y < 0.92) { a = 0.9; c = rim > 1.0 ? mix(tint.rgb, vec3(1.0, 0.85, 0.45), 0.4) : vec3(0.028, 0.016, 0.03); }
	} else if (mode == 4) {
		a = smoothstep(0.62, 0.7, d) * (1.0 - smoothstep(0.9, 1.0, d)) + (1.0 - smoothstep(0.65, 0.7, d)) * 0.2;
	} else if (mode == 6) {
		float rim = (1.0 - d) / px;
		if (rim > 0.0 && rim < 8.0) { a = 1.0; c = rim < 1.0 || rim > 7.0 ? vec3(0.028, 0.016, 0.03) : rim < 3.0 ? mix(tint.rgb, vec3(1.0, 0.85, 0.45), 0.6) : tint.rgb; }
	} else if (mode == 7) {
		// The front runs along +x: a ragged white lip, then foam thinning out behind it.
		float row = floor(UV.y * 2.0 * arc * 12.0);
		float front = 0.86 + 0.08 * sin(row * 0.7 + TIME * 5.0) + 0.05 * sin(row * 1.9 - TIME * 7.0);
		float back = (front - q.x) * 0.55;
		if (back > 0.0) {
			float spot = step(0.5, fract(sin(dot(floor(q / (px * 2.0)), vec2(12.99, 78.23))) * 4375.5));
			a = back < 0.07 ? 1.0 : back < 0.45 ? 0.75 : 0.5 * step(back, 0.95 - spot * 0.35);
			c = back < 0.07 || (spot > 0.5 && back < 0.3) ? vec3(1.0) : back < 0.45 ? tint.rgb : tint.rgb * 0.75;
		}
	} else if (mode == 8) {
		float edge = max(abs(q.x), abs(q.y));
		a = 0.34 + 0.2 * step(0.5, fract((q.x + q.y) * 1.5 - TIME * 0.8));
		if (edge > 1.0 - 2.5 * px) a = 0.9;
		a *= p;
	} else {
		float s = sin(atan(q.y, q.x) * 3.0 + d * 9.0 - TIME * 9.0);
		a = (1.0 - smoothstep(0.8, 1.0, d)) * (0.35 + 0.4 * smoothstep(-0.2, 0.4, s)) * min(1.0, p * 3.0);
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0) * tint.a;
}
