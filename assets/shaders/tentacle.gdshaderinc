// Shape of a boss tentacle (scripts/game/boss_tentacle.gd). The mesh is static and only holds
// indices; everything that moves comes from these uniforms:
//   VERTEX.x = sample along the ribbon, VERTEX.y = lane across it (-0.5 .. 0.5)
const int KNOTS = 22;
const float LAST_KNOT = 21.0;
const float LAST_SAMPLE = 71.0;
const float ROOT_WIDTH = 0.16;
const float TIP_WIDTH = 0.06;
const float TWIST = 1.25;

uniform vec2 start;
uniform vec2 finish;
uniform float time;
uniform float seed;
uniform float scroll;
uniform float wave[KNOTS];
// First and last sample that show; the rest folds onto them.
uniform vec2 shown = vec2(0.0, 71.0);

// Both ends stay pinned; the waveform rides on a slow whole-body sway.
vec3 tentacle_centre(float t) {
	vec2 span = finish - start;
	float span_length = max(0.001, length(span));
	vec2 normal = vec2(-span.y, span.x) / span_length;
	float amplitude = clamp(span_length * 0.06, 0.20, 0.42);
	float sway = sin(time * 0.45 + seed * 1.7) * 0.35;
	float envelope = pow(max(sin(t * PI), 0.0), 0.7);
	float knot = clamp(t * LAST_KNOT - scroll, 0.0, LAST_KNOT);
	int low = min(int(knot), KNOTS - 2);
	float blend = 0.5 - 0.5 * cos((knot - float(low)) * PI);
	float offset = (mix(wave[low], wave[low + 1], blend) + sway) * amplitude * envelope;
	vec2 at = mix(start, finish, t) + normal * offset;
	return vec3(at.x, mix(0.10, 0.16, t) + envelope * 0.30, at.y);
}

vec3 tentacle_ribbon(float sample_index, float lane) {
	float index = clamp(sample_index, shown.x, shown.y);
	float t = index / LAST_SAMPLE;
	vec3 previous = tentacle_centre(max(0.0, index - 1.0) / LAST_SAMPLE);
	vec3 next = tentacle_centre(min(LAST_SAMPLE, index + 1.0) / LAST_SAMPLE);
	vec3 tangent = normalize(next - previous);
	// The ribbon slowly twists about its own length; seen from above it narrows to a line where it
	// turns edge-on, which is what makes it read as flat rather than a tube.
	vec3 side = normalize(vec3(-tangent.z, 0.0, tangent.x));
	float twist = TWIST * sin(t * TAU * 0.9 - time * 0.8 + seed * 2.3);
	side = side * cos(twist) + cross(tangent, side) * sin(twist);
	// Broad at the core, tapering toward the turret, with a slow peristaltic swell.
	float swell = 1.0 + 0.18 * sin(t * TAU * 1.6 - time * 1.8 + seed);
	return tentacle_centre(t) + side * mix(ROOT_WIDTH, TIP_WIDTH, t) * swell * lane;
}
