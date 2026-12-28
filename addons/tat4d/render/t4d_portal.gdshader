shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;

// The picture in an opening. The view is drawn by a camera matched to this one, so each pixel shows the pixel at the
// same place on the screen. The surface is pushed back in depth: a traveller part way through is drawn in front of it.
uniform sampler2D view : source_color, filter_linear, repeat_disable;
uniform vec3 mist : source_color = vec3(0.6, 0.7, 0.75);
uniform float live = 0.0;
uniform float push;                      // T4DPortalView.PUSH

void vertex() {
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 here = PROJECTION_MATRIX * eye;
	vec4 back = PROJECTION_MATRIX * vec4(eye.xyz + normalize(eye.xyz) * push, 1.0);
	POSITION = vec4(here.xy, back.z / back.w * here.w, here.w);
}

void fragment() {
	ALBEDO = mix(mist, texture(view, SCREEN_UV).rgb, live);
}
