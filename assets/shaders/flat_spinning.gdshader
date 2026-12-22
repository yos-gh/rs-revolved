shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// flat_transparent for batched pieces that spin on their own: INSTANCE_CUSTOM.x is the angle.
uniform vec4 face_color : source_color = vec4(0.2, 0.9, 1.0, 0.28);

void vertex() {
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	VERTEX.xz = vec2(c * VERTEX.x + s * VERTEX.z, c * VERTEX.z - s * VERTEX.x);
}

void fragment() {
	ALBEDO = face_color.rgb;
	ALPHA = face_color.a;
}
