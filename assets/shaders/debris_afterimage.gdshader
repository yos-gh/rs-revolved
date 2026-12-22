shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Tunnel afterimage of a debris burst. Additive so thin debris reads as light on the tunnel
// instead of a dull dark tint.
#include "res://assets/shaders/debris.gdshaderinc"
#include "res://assets/shaders/afterimage_mapping.gdshaderinc"

uniform float opacity = 0.5;

varying flat vec4 look;

void vertex() {
	float progress = debris_progress(INSTANCE_CUSTOM);
	mat3 rotation = debris_rotation(MODEL_MATRIX[2].xyz + MODEL_MATRIX[3].xyz * progress);
	mat4 piece = mat4(1.0);
	piece[3].xyz = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, progress);
	vec3 corner = rotation * (VERTEX * debris_size(INSTANCE_CUSTOM, COLOR, progress));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(afterimage_position(piece, corner), 1.0);
	look = debris_look(COLOR);
}

void fragment() {
	ALBEDO = look.rgb;
	ALPHA = look.a * opacity;
}
