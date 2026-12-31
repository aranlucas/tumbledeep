shader_type spatial;
// Sprite outlines. Actors write an id into ROUGHNESS; scenery writes 1. Whatever is behind an actor's edge turns to ink.
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D info : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec4 ink : source_color = vec4(0.18, 0.133, 0.184, 1.0);
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
uniform vec2 last = vec2(639.0, 359.0);
float id(ivec2 p) { p = clamp(p, ivec2(0), ivec2(last)); return texelFetch(info, p, 0).a; }
float z(ivec2 p) { return texelFetch(depth_tex, p, 0).r; }
void fragment() {
	ivec2 p = ivec2(FRAGCOORD.xy);
	float me = id(p); float mz = z(p);
	float a = 0.0;
	ivec2 dirs[4] = { ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1) };
	for (int i = 0; i < 4; i++) {
		float o = id(p + dirs[i]);
		// Reversed depth: larger is nearer.
		if (o < 0.93 && abs(o - me) > 0.012 && (me > 0.93 || z(p + dirs[i]) > mz)) a = 1.0;
	}
	if (a < 0.5) discard;
	ALBEDO = ink.rgb;
}
