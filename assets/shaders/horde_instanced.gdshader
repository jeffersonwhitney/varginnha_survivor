shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

// Instanced horde shader (one MultiMesh per enemy archetype).
// INSTANCE_CUSTOM layout (see HordeRenderer):
//   r = hit flash (0..1)
//   g = bob phase seed (0..1)
//   b = colour variant seed (0..1)
//   a = movement state (0 = idle, 1 = moving)

uniform vec3 base_color : source_color = vec3(0.34, 0.37, 0.31);
uniform float color_variation = 0.10;
uniform float bob_speed = 6.0;
uniform float bob_amplitude = 0.06;
uniform float lean_amount = 0.10;
uniform float flash_strength = 2.2;

varying float v_flash;
varying float v_variant;

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float moving = step(0.5, cd.a);
	float phase = TIME * bob_speed + cd.g * 6.2831853;
	float bob = sin(phase) * bob_amplitude * moving;
	VERTEX.y += bob;
	VERTEX.z += sin(phase) * lean_amount * moving * max(VERTEX.y, 0.0);
	v_flash = cd.r;
	v_variant = cd.b;
}

void fragment() {
	float variation = 1.0 + (v_variant - 0.5) * 2.0 * color_variation;
	ALBEDO = base_color * variation;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	EMISSION = vec3(1.0, 0.82, 0.55) * v_flash * flash_strength;
}
