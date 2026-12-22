// Flight of one box of a debris burst (scripts/game/enemy_debris.gd). Every box travels in a
// straight line while it turns and shrinks, so the instance only holds where it starts and ends:
//   MODEL_MATRIX columns = start position, end position, start rotation, added rotation
//   INSTANCE_CUSTOM = box size, flight time      COLOR = end scale x and z, look index
global uniform float effect_clock;

uniform float spawn_time;
uniform float fade_time = 1.0;
// Colour (as in a source_color uniform) and starting alpha of each look.
uniform vec4 looks[4];

mat3 debris_rotation(vec3 euler) {
	vec3 c = cos(euler);
	vec3 s = sin(euler);
	return mat3(vec3(c.y, 0.0, -s.y), vec3(0.0, 1.0, 0.0), vec3(s.y, 0.0, c.y))
		* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c.x, s.x), vec3(0.0, -s.x, c.x))
		* mat3(vec3(c.z, s.z, 0.0), vec3(-s.z, c.z, 0.0), vec3(0.0, 0.0, 1.0));
}

float debris_progress(vec4 custom) {
	return clamp((effect_clock - spawn_time) / custom.w, 0.0, 1.0);
}

vec3 debris_size(vec4 custom, vec4 packed, float progress) {
	return custom.xyz * mix(vec3(1.0), vec3(packed.x, 0.18, packed.y), progress);
}

vec4 debris_look(vec4 packed) {
	vec4 look = looks[int(packed.z + 0.5)];
	look.a *= 1.0 - clamp((effect_clock - spawn_time) / fade_time, 0.0, 1.0);
	return look;
}
