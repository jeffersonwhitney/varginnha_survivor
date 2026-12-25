shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

// Instanced horde shader for real enemy models (HordeRenderer + EnemyModelData).
// Keeps the model look (albedo texture or vertex colours) and still supports the
// per-instance hit flash from INSTANCE_CUSTOM.r.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform bool use_vertex_color = false;
uniform vec3 base_color : source_color = vec3(1.0);
uniform float flash_strength = 2.2;

varying float v_flash;

void vertex() {
	v_flash = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec3 base = base_color;
	if (use_texture) {
		base *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	ALBEDO = base;
	ROUGHNESS = 0.82;
	METALLIC = 0.0;
	EMISSION = vec3(1.0, 0.82, 0.55) * v_flash * flash_strength;
}
