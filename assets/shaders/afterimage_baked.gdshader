shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Tunnel afterimage of a baked model (see baked_model.gdshaderinc and afterimage.gdshaderinc).
#include "res://assets/shaders/baked_model.gdshaderinc"
#include "res://assets/shaders/afterimage_mapping.gdshaderinc"

uniform float opacity = 0.5;

varying flat vec4 surface;

void vertex() {
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(afterimage_position(MODEL_MATRIX, VERTEX), 1.0);
	float alpha = CUSTOM0.a * opacity;
	// The pass keeps its own coverage; an additive line covers alpha squared, as plain adding does.
	surface = vec4(premultiplied_albedo(CUSTOM0.rgb, alpha), CUSTOM1.x > 0.5 ? alpha * alpha : alpha);
	if (CUSTOM1.w < 0.0) {
		// Part of the model that casts no afterimage.
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	ALBEDO = surface.rgb;
	ALPHA = surface.a;
}
