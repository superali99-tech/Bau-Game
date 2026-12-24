// Bodenbewuchs nahe der Kamera: Buesche werden im Shader um die Kamera herum gekachelt.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D tex_leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_cover : filter_linear, repeat_disable;
uniform sampler2D tex_ground : filter_linear, repeat_disable;
uniform float range = 46.0;
global uniform sampler2D pax_height : filter_nearest, repeat_disable;
global uniform float pax_time;
global uniform float pax_season;
global uniform float pax_snow;
global uniform vec4 pax_wind;
global uniform vec3 pax_cam;
uniform vec3 center = vec3(0.0);

varying vec3 v_tint;

float height_at(vec2 c) {
	vec2 q = clamp(c, vec2(0.0), vec2(1022.999));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	return mix(mix(texelFetch(pax_height, i, 0).r, texelFetch(pax_height, i + ivec2(1, 0), 0).r, f.x),
		mix(texelFetch(pax_height, i + ivec2(0, 1), 0).r, texelFetch(pax_height, i + ivec2(1, 1), 0).r, f.x), f.y);
}

void vertex() {
	vec2 cell = MODEL_MATRIX[3].xz;
	vec2 w = cell + round((center.xz - cell) / (range * 2.0)) * range * 2.0;
	float h = height_at(w * 0.25);
	vec2 muv = (w * 0.25 + 0.5) / 1024.0;
	vec4 cv = textureLod(tex_cover, muv, 0.0);
	vec4 gd = textureLod(tex_ground, muv, 0.0);
	float d = distance(w, center.xz) / range;
	float ok = smoothstep(1.0, 0.72, d) * step(gd.r, 0.22) * step(cv.b, 0.42) * step(cv.a, 0.40) * step(0.7, h) * step(gd.a, 0.3);
	ok *= 0.55 + 0.6 * cv.g;
	vec3 l = mat3(MODEL_MATRIX) * VERTEX * ok;
	float sway = (sin(pax_time * 1.9 + w.x * 0.5 + w.y * 0.37) * 0.6 + sin(pax_time * 4.3 + w.x) * 0.25 + 0.3) * pax_wind.z * 0.20;
	l.xz += pax_wind.xy * sway * UV2.x * 2.0 * ok;
	vec3 p = vec3(w.x, h - 0.03, w.y) + l;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	float s = pax_season;
	float summer = smoothstep(0.7, 1.5, s) * (1.0 - smoothstep(2.4, 3.2, s));
	// etwas dunkler als das Blatt selbst, sonst stehen helle Flecken auf der Wiese
	v_tint = mix(vec3(0.48, 0.66, 0.36), vec3(0.74, 0.70, 0.46), clamp(summer * 0.8 + (1.0 - cv.g) * 0.7 - 0.1, 0.0, 1.0));
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 t = texture(tex_leaf, UV);
	ALBEDO = mix(t.rgb * v_tint, vec3(0.85, 0.89, 0.95), pax_snow * 0.6);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.95;
	BACKLIGHT = ALBEDO * 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
