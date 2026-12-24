shader_type spatial;
// Durchsichtige Bauvorschau: gruen erlaubt, rot verboten.
render_mode blend_mix, depth_draw_always, cull_back, shadows_disabled, specular_disabled;
uniform vec4 col : source_color = vec4(0.4, 1.0, 0.4, 1.0);

void fragment() {
	float fr = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float g = dot(COLOR.rgb, vec3(0.33)) * COLOR.a;
	ALBEDO = col.rgb * (0.35 + 0.65 * g);
	EMISSION = col.rgb * (0.10 + fr * 0.45);
	ROUGHNESS = 1.0;
	ALPHA = clamp(0.62 + fr * 0.3, 0.0, 1.0);
}
