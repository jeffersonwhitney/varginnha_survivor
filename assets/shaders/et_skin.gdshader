shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

// ET player skin: base albedo texture (Meshy export) + loadout tint + rim light.
// `LoadoutConfig.skin_id` picks a preset in Consts.SKIN_PRESETS and drives tint/rim.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 rim_color : source_color = vec3(0.25, 0.95, 0.55);
uniform float rim_strength : hint_range(0.0, 4.0) = 0.9;
uniform float rim_power : hint_range(0.5, 8.0) = 2.6;
uniform float brightness : hint_range(0.0, 2.0) = 1.0;
// 0 = normal look, 1 = full red damage flash (driven by Player._update_hurt).
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 base = tex * tint * brightness;
	ALBEDO = mix(base, vec3(0.95, 0.10, 0.08), hurt * 0.72);
	ROUGHNESS = 0.72;
	METALLIC = 0.0;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	vec3 rim_emission = rim_color * rim * rim_strength;
	EMISSION = mix(rim_emission, vec3(1.0, 0.22, 0.16) * 2.4, hurt);
}
