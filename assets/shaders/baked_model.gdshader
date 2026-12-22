shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/baked_model.gdshaderinc"

// Damage reaction of the parts that have one (boss turret bodies).
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float wear_dim : hint_range(0.0, 1.0) = 1.0;

varying flat vec4 surface;

void vertex() {
	vec3 color = CUSTOM0.rgb;
	float alpha = CUSTOM0.a;
	if (CUSTOM1.z >= 0.0) {
		color = mix(color, vec3(1.0), CUSTOM1.y * flash);
		alpha = mix(alpha, CUSTOM1.z, flash) * wear_dim;
	}
	surface = vec4(premultiplied_albedo(color, alpha), alpha * (1.0 - CUSTOM1.x));
}

void fragment() {
	ALBEDO = surface.rgb;
	ALPHA = surface.a;
}
