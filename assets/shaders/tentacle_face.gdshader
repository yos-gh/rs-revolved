shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

#include "res://assets/shaders/tentacle.gdshaderinc"

uniform vec4 face_color : source_color = vec4(0.82, 0.96, 1.0, 0.10);

void vertex() {
	VERTEX = tentacle_ribbon(VERTEX.x, VERTEX.y);
}

void fragment() {
	ALBEDO = face_color.rgb;
	ALPHA = face_color.a;
}
