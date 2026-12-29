// The rock look, shared by rock.gdshader (one stone per mesh, its tint in its material) and rock_merged.gdshader
// (many stones in one mesh, RockFactory.merge: each vertex carries its stone's tint in CUSTOM0).
uniform vec4 tint : source_color = vec4(0.52, 0.50, 0.45, 1.0);

#ifdef ROCK_MERGED
varying flat vec3 stone_tint;

void vertex() {
	stone_tint = CUSTOM0.rgb;
}
#endif

void fragment() {
#ifdef ROCK_MERGED
	vec3 colour = stone_tint;
#else
	vec3 colour = tint.rgb;
#endif
	float grain = sin((MODEL_MATRIX[3].x + VERTEX.x) * 17.0 + (MODEL_MATRIX[3].z + VERTEX.z) * 11.0) * 0.025;
	float top = smoothstep(0.25, 0.8, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);   // world up, not view up
	float lichen = top * smoothstep(0.55, 0.9, sin(MODEL_MATRIX[3].x * 2.0 + MODEL_MATRIX[3].z * 1.7) * 0.5 + 0.5) * 0.07;
	ALBEDO = colour * COLOR.rgb * (1.0 + grain + lichen);
	ROUGHNESS = 1.0;
}
