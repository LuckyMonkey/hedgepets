shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The land inside a ball (scripts/garden/habitats/ball_world.gd): painted by its vertex colours, with round holes where
// the tubes go through. A hole's matrix carries the ball's space to the tube's: x right, y up from its floor, z along it.
uniform mat4 hole_a;
uniform mat4 hole_b;
uniform float radius = 1.8;
uniform float from = 2.4;
varying vec3 at;

bool gone(mat4 hole) {
	vec3 q = (hole * vec4(at, 1.0)).xyz;
	return q.z > from && length(q.xy - vec2(0.0, radius)) < radius;
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	if (gone(hole_a) || gone(hole_b)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
