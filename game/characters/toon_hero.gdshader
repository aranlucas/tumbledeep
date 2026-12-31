shader_type spatial;
// Everything that moves. Four hard light steps with cool shadows, and an id in ROUGHNESS that the outline pass reads.
render_mode specular_disabled, ambient_light_disabled;
stencil_mode write, compare_always, 1;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D paint : source_color, filter_nearest, hint_default_white;
uniform float glow = 0.0;
uniform float fill = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
instance uniform float warning = 0.0;
instance uniform float hit = 0.0;
instance uniform float oid = 0.4;

void fragment() {
	vec3 c = base_color.rgb * COLOR.rgb * texture(paint, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = oid;
	EMISSION = c * glow + vec3(max(hit, flash)) + vec3(0.9, 0.12, 0.05) * warning;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float n = dot(NORMAL, LIGHT) * 0.5 + 0.5;
		n *= mix(0.72, 1.0, step(0.5, ATTENUATION));
		vec3 band = n > 0.86 ? vec3(1.12) : n > 0.58 ? vec3(0.96, 0.95, 0.97) : n > 0.36 ? vec3(0.70, 0.66, 0.80) : vec3(0.48, 0.42, 0.62);
		DIFFUSE_LIGHT += band;
	} else DIFFUSE_LIGHT += LIGHT_COLOR / PI * (ATTENUATION > 0.3 ? 0.26 : ATTENUATION > 0.1 ? 0.12 : 0.0);
}
