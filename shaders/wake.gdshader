// Kielwasser: V-foermige Gischtspur hinter Schiffen. UV.y = 0 am Bug, 1 am Ende.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
instance uniform float inst_speed = 0.0;
global uniform float pax_time;
global uniform float pax_night;

varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float y = UV.y;
	float arm = 1.0 - smoothstep(0.0, 0.16 + y * 0.10, abs(x - (0.18 + y * 0.70)));
	float mid = (1.0 - smoothstep(0.0, 0.34 + y * 0.1, x)) * 0.75;
	float n = texture(tex_noise, v_w.xz * 0.055 + pax_time * 0.01).g * 0.7 + texture(tex_noise, v_w.zx * 0.16 - pax_time * 0.02).b * 0.6;
	float a = max(arm * 0.8, mid) * smoothstep(0.35, 0.95, n + 0.28 * (1.0 - y));
	a *= smoothstep(0.0, 0.10, y) * pow(1.0 - y, 1.2) * inst_speed;
	ALBEDO = vec3(0.86, 0.92, 0.94) * mix(1.0, 0.16, pax_night);
	ALPHA = clamp(a, 0.0, 0.85);
}
