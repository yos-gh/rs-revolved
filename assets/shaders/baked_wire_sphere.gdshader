shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The boss core's cage, baked into one mesh; CUSTOM1.w is the line's index, so the script can
// flicker every line on its own with one uniform array.
const int MAX_LINES = 24;

uniform vec4 line_colors[MAX_LINES];

varying flat vec4 line_color;

void vertex() {
	line_color = line_colors[int(CUSTOM1.w + 0.5)];
}

void fragment() {
	ALBEDO = line_color.rgb;
	ALPHA = line_color.a;
}
