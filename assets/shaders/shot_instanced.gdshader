shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// Instanced projectile/tracer shader (see ProjectileFx).
// INSTANCE_CUSTOM.rgb = weapon colour, .a = fade (0..1).
// `intensity` pushes the colour over the glow threshold of the atmosphere.

uniform float intensity = 2.6;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	ALBEDO = v_custom.rgb * intensity;
	ALPHA = v_custom.a;
}
