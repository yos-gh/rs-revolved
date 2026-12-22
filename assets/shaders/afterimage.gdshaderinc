// Afterimage of a plain one-colour mesh; the mix and add variants differ only in blend mode.
#include "res://assets/shaders/afterimage_mapping.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0);

void vertex() {
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(afterimage_position(MODEL_MATRIX, VERTEX), 1.0);
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
