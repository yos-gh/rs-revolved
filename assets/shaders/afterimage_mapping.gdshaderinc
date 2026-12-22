// Placement of tunnel afterimages (after the original's shadow()): each object is shrunk around
// its own origin and the origin is pulled toward the tunnel's vanishing point. Doing it here lets
// the afterimage reuse the source's transforms with no per-frame script work.
global uniform vec2 afterimage_vanish;

uniform float pull = 0.3333333;
uniform float shrink = 0.4;
uniform float height = -5.965;
// Parts of a jointed model all shrink around the model's origin instead of their own.
uniform bool use_model_origin = false;
uniform vec2 model_origin = vec2(0.0);

vec3 afterimage_position(mat4 model, vec3 vertex) {
	vec3 origin = use_model_origin ? vec3(model_origin.x, 0.0, model_origin.y) : model[3].xyz;
	vec3 rel = ((model * vec4(vertex, 1.0)).xyz - origin) * shrink;
	vec2 mapped = mix(origin.xz, afterimage_vanish, pull);
	return vec3(mapped.x + rel.x, height + rel.y, mapped.y + rel.z);
}
