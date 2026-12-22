shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "res://assets/shaders/debris.gdshaderinc"

uniform float glow[4];

varying flat vec4 look;
varying flat float look_glow;

void vertex() {
	float progress = debris_progress(INSTANCE_CUSTOM);
	mat3 rotation = debris_rotation(MODEL_MATRIX[2].xyz + MODEL_MATRIX[3].xyz * progress);
	vec3 centre = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, progress);
	vec3 world = centre + rotation * (VERTEX * debris_size(INSTANCE_CUSTOM, COLOR, progress));
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (rotation * NORMAL));
	look = debris_look(COLOR);
	look_glow = glow[int(COLOR.z + 0.5)];
}

void fragment() {
	ALBEDO = look.rgb;
	ROUGHNESS = 0.65;
	EMISSION = look.rgb * look_glow;
	ALPHA = look.a;
}
