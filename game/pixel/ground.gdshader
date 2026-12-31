shader_type spatial;
// Painted scenery. Texels are exactly one screen pixel. Light only steps them between lit, shaded and lamp-lit.
render_mode specular_disabled, ambient_light_disabled, cull_disabled;
uniform sampler2D paint : source_color, filter_nearest, repeat_enable;
uniform vec4 liquid_a : source_color = vec4(0.0);
uniform vec4 liquid_b : source_color = vec4(0.0);
uniform vec4 liquid_c : source_color = vec4(0.0);
uniform vec3 shade = vec3(0.60, 0.58, 0.78);
void fragment() {
	vec4 t = texture(paint, UV);
	vec3 c = t.rgb;
	ROUGHNESS = 1.0;
	if (t.a < 0.5) {
		vec2 p = floor(UV * vec2(textureSize(paint, 0)));
		float s = floor(TIME * 5.0) / 5.0;
		float w = sin(p.x * 0.16 + s * 1.1) + sin(p.y * 0.31 - s * 0.9 + p.x * 0.05) + sin((p.x + p.y) * 0.11 + s * 0.7);
		c = w > 1.75 ? liquid_c.rgb : w > 0.7 ? liquid_b.rgb : liquid_a.rgb;
		EMISSION = c * 0.35;
	}
	ALBEDO = c;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += mix(shade, vec3(1.0), step(0.5, ATTENUATION));
	else {
		float a = ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (a > 0.42 ? 0.30 : a > 0.16 ? 0.16 : a > 0.05 ? 0.07 : 0.0);
	}
}
