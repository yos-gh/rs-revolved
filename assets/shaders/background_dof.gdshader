shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Composites the separately rendered background tunnel with a soft depth-of-field blur.
// The tunnel is flattened into the playfield, so depth is estimated from the distance to
// its vanishing point: the far end (small rings) gets the widest blur.

uniform sampler2D bg_tex : source_color, filter_linear, repeat_disable;
uniform vec2 vanish_world = vec2(0.0);
uniform float near_radius = 24.0;
uniform float ring_squash = 0.58;
uniform float far_blur_px = 2.4;
uniform float near_blur_px = 0.7;
uniform float px_scale = 1.0;
uniform float far_fade = 0.10;

// Gaussian-weighted Vogel disc: point i of n sits at radius t = sqrt(i / n), turned by i golden
// angles, with weight exp(-2.2 t^2). xy = offset, z = weight; all weights and CENTRE_WEIGHT sum to 1.
const float CENTRE_WEIGHT = 0.19935426;
const vec3 TAPS[11] = {
	vec3(-0.22232508, 0.20366799, 0.16321746),
	vec3(0.03727845, -0.42476876, 0.13363115),
	vec3(0.31774683, 0.41444448, 0.10940794),
	vec3(-0.59380457, -0.10503567, 0.08957564),
	vec3(0.56885970, -0.36186198, 0.07333833),
	vec3(-0.19173049, 0.71322785, 0.06004435),
	vec3(-0.36767661, -0.70793894, 0.04916015),
	vec3(0.80105589, 0.29254433, 0.04024893),
	vec3(-0.83610202, 0.34513076, 0.03295304),
	vec3(0.40412130, -0.86358374, 0.02697966),
	vec3(0.29928386, 0.95416412, 0.02208908)
};

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 d = (world_xz - vanish_world) * vec2(1.0, 1.0 / ring_squash);
	// Ring radius grows with depth^2.8, so invert that to recover a 0 (far) .. 1 (near) depth.
	float depth = pow(clamp(length(d) / near_radius, 0.0, 1.0), 1.0 / 2.8);
	float radius = mix(far_blur_px, near_blur_px, smoothstep(0.0, 0.75, depth)) * px_scale;
	vec2 texel = 1.0 / vec2(textureSize(bg_tex, 0));

	// The centre dominates so each wire keeps a sharp core and only gains a soft halo. The
	// viewport is cleared to transparent black, so colour is premultiplied and can be averaged
	// directly.
	vec4 acc = texture(bg_tex, SCREEN_UV) * CENTRE_WEIGHT;
	vec2 reach = radius * texel;
	for (int i = 0; i < TAPS.length(); i++) {
		acc += texture(bg_tex, SCREEN_UV + TAPS[i].xy * reach) * TAPS[i].z;
	}

	ALBEDO = acc.rgb / max(acc.a, 1e-4);
	ALPHA = acc.a * (1.0 - far_fade * (1.0 - depth));
}
