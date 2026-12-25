shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

// Instanced crystal shader (green = XP, blue = XP + energy).
// INSTANCE_CUSTOM.r = phase seed (0..1)

uniform vec3 crystal_color : source_color = vec3(0.20, 1.00, 0.50);
uniform float emission_energy = 2.2;
uniform float spin_speed = 1.6;
uniform float bob_height = 0.07;

varying float v_phase;

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	v_phase = phase;
	float spin = TIME * spin_speed + phase * 6.2831853;
	float s = sin(spin);
	float c = cos(spin);
	VERTEX.xz = mat2(vec2(c, -s), vec2(s, c)) * VERTEX.xz;
	VERTEX.y += sin(TIME * 2.1 + phase * 6.2831853) * bob_height;
}

void fragment() {
	ALBEDO = crystal_color;
	ROUGHNESS = 0.22;
	METALLIC = 0.1;
	EMISSION = crystal_color * emission_energy * (0.85 + 0.15 * sin(TIME * 4.0 + v_phase * 6.2831853));
}
