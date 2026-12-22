shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;

// The bright rims of a tentacle and the specks of light it carries from the core to the turret.
#include "res://assets/shaders/tentacle.gdshaderinc"

const float PULSE_SPEED = 2.4;

uniform vec4 rim_color : source_color = vec4(0.82, 0.96, 1.0, 0.30);
uniform vec4 pulse_color : source_color = vec4(0.90, 1.0, 1.0, 0.90);

varying flat float is_pulse;

void vertex() {
	// UV2.x = the speck's place in the row (0 .. 1), or negative on the rims.
	is_pulse = step(0.0, UV2.x);
	if (is_pulse < 0.5) {
		VERTEX = tentacle_ribbon(VERTEX.x, VERTEX.y);
	} else {
		float cycle = max(0.5, distance(start, finish) / PULSE_SPEED);
		float progress = fract(time / cycle + UV2.x);
		float position = progress * LAST_SAMPLE;
		float low = min(floor(position), LAST_SAMPLE - 1.0);
		vec3 at = mix(tentacle_centre(low / LAST_SAMPLE), tentacle_centre((low + 1.0) / LAST_SAMPLE), position - low);
		// Specks only travel along a whole tentacle.
		float whole = step(shown.x, 0.0) * step(LAST_SAMPLE, shown.y);
		VERTEX = at + vec3(0.0, 0.02, 0.0) + VERTEX * max(0.001, sin(progress * PI)) * whole;
	}
}

void fragment() {
	vec4 color = is_pulse > 0.5 ? pulse_color : rim_color;
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
