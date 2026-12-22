// Shared by the shaders that draw models baked by scripts/core/model_baker.gd. A baked mesh holds
// every translucent face and additive line of a model in one surface, drawn with premultiplied
// blending so a single draw call can mix both blend modes:
//   CUSTOM0 = colour and alpha of the original material
//   CUSTOM1 = (additive 0/1, whiten on hit, alpha on hit (< 0: does not react), extra)

// An unshaded surface goes through these two approximations on its way to the screen.
vec3 engine_to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 engine_to_srgb(vec3 c) {
	return max(vec3(1.055) * pow(max(c, vec3(0.0)), vec3(0.416666667)) - vec3(0.055), vec3(0.0));
}

// The ALBEDO that reaches the screen as (what `color` would show) * alpha, which is what the
// blend unit adds for an ordinary mix or add material.
vec3 premultiplied_albedo(vec3 color, float alpha) {
	vec3 shown = engine_to_srgb(engine_to_linear(color)) * alpha;
	vec3 target = pow((shown + vec3(0.055)) / 1.055, vec3(2.4));
	// Newton steps on the cubic above; it is convex, so starting high converges quickly.
	vec3 c = shown + vec3(0.03);
	for (int i = 0; i < 4; i++) {
		c -= (engine_to_linear(c) - target) / (c * (c * 0.915918033 + 1.364342222) + 0.012522878);
	}
	return c;
}
