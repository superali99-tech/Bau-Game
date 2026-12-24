shader_type spatial;
// Bauvorschau: das echte Gebaeude, eingefaerbt - gruen erlaubt, rot verboten, gelb zu teuer.
render_mode cull_back, shadows_disabled, specular_disabled;

uniform vec4 col : source_color = vec4(0.4, 1.0, 0.4, 1.0);
uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform bool leaf = false;
global uniform float pax_time;

varying flat int v_layer;
varying vec3 v_col;

void vertex() {
	v_layer = int(UV2.x + 0.5);
	vec3 c = COLOR.rgb;
	v_col = c * (c * (c * 0.305306 + 0.682171) + 0.012522);
}

void fragment() {
	vec3 c = v_col;
	if (leaf) {
		vec4 t = texture(tex_leaf, UV);
		if (t.a < 0.42) {
			discard;
		}
		c = t.rgb * COLOR.rgb * COLOR.rgb;
	} else if (v_layer <= 19) {
		c *= texture(tex_albedo, vec3(UV, float(v_layer))).rgb;
	}
	c *= 0.45 + 0.55 * COLOR.a;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	float fr = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float pulse = 0.85 + 0.15 * sin(pax_time * 4.0);
	ALBEDO = mix(c, col.rgb * (l * 1.5 + 0.03), 0.55);
	EMISSION = col.rgb * (0.05 + l * 0.12 + fr * 0.40) * pulse;
	ROUGHNESS = 1.0;
}
