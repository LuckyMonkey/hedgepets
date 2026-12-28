shader_type sky;

// The sky over a habitat (scripts/garden/habitats/): a soft gradient, a sun, a few clouds, and treelines going back into
// the haze, so the woods seem to go on past the trees that are really there. One draw, no textures.
uniform vec3 top : source_color = vec3(0.36, 0.6, 0.8);
uniform vec3 low : source_color = vec3(0.85, 0.9, 0.85);
uniform vec3 trees : source_color = vec3(0.3, 0.42, 0.34);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
uniform float sun = 1.0;
uniform float clouds = 0.5;
uniform float turn = 0.0;
uniform float woods = 1.0;               // 0: no ground and no treelines, sky below as well as above

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = low;
	} else {
		vec3 d = EYEDIR;
		float up = mix(abs(d.y), max(d.y, 0.0), woods);
		COLOR = mix(low, top, smoothstep(0.0, 0.7, up));
		float a = atan(d.x, d.z) + turn;
		float c = noise(a * 5.0 + 3.0) * noise(a * 2.0 + up * 9.0) * smoothstep(0.12, 0.3, up) * smoothstep(0.75, 0.4, up);
		COLOR = mix(COLOR, vec3(1.0), smoothstep(0.3, 0.6, c) * clouds);
		float s = max(dot(d, normalize(sun_dir)), 0.0);
		COLOR += vec3(1.0, 0.92, 0.72) * sun * (smoothstep(0.9975, 0.9985, s) + pow(s, 24.0) * 0.22);
		for (float k = 0.0; k < 3.0 * woods; k += 1.0) {                    // far treeline first, the near one darkest
			float w = a * (26.0 - k * 6.0) + k * 17.0;
			float crown = abs(fract(w) - 0.5) * 2.0;
			float h = 0.17 - k * 0.045 + noise(a * 3.0 + k * 9.0) * 0.07 + (1.0 - crown) * (0.02 + 0.03 * hash(floor(w)));
			COLOR = mix(COLOR, mix(low, trees, 0.3 + k * 0.25), step(d.y, h));
		}
	}
}
