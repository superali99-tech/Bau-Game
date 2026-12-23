// Bodenring fuer ausgewaehlte Trupps und Ziele; schmiegt sich an das Gelaende.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

instance uniform vec4 inst_color : source_color = vec4(1.0, 0.8, 0.35, 1.0);
global uniform sampler2D pax_height : filter_nearest, repeat_disable;
global uniform float pax_time;

float h(vec2 p) {
	vec2 q = clamp(p * 0.25, vec2(0.0), vec2(1022.99));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	return mix(mix(texelFetch(pax_height, i, 0).g, texelFetch(pax_height, i + ivec2(1, 0), 0).g, f.x),
		mix(texelFetch(pax_height, i + ivec2(0, 1), 0).g, texelFetch(pax_height, i + ivec2(1, 1), 0).g, f.x), f.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y = (max(h(w.xz), 0.0) + 0.35 - MODEL_MATRIX[3].y) / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.80, 0.86, r) * (1.0 - smoothstep(0.93, 0.99, r));
	float in_ = (1.0 - smoothstep(0.2, 0.9, r)) * 0.08 + smoothstep(0.3, 0.85, r) * (1.0 - step(0.86, r)) * 0.14;
	ALBEDO = inst_color.rgb * (ring * (0.85 + 0.25 * sin(pax_time * 4.0)) + in_) * inst_color.a;
}
