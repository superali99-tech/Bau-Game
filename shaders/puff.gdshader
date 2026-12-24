// Rauch, Flammen, Staub, Gischt: zustandslose Teilchen, komplett auf der GPU.
//
// INSTANCE_CUSTOM: x = Phase (Dauerquelle) oder Startzeit (Einzelstoss), y = Lebensdauer (negativ = Einzelstoss),
//                  z = Groesse, w = Art + Zufall
// Arten: 0 Herdrauch, 1 Brandrauch, 2 Flamme, 3 Staubwolke, 4 Funken, 5 Gischt, 6 Konfetti, 7 Dampf, 8 Lichtring
shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform sampler2D tex_p : source_color, filter_linear_mipmap, repeat_disable;

global uniform float pax_time;
global uniform float pax_night;
global uniform vec4 pax_wind;
global uniform vec4 pax_sun;

#include "since.gdshaderinc"

varying vec4 v_col;
varying float v_add;
varying vec2 v_uv;

float h1(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	int kind = int(cd.w);
	float rnd = fract(cd.w);
	float a;
	if (cd.y < 0.0) {
		a = since(pax_time, cd.x) / -cd.y;
	} else {
		a = fract(pax_time / max(cd.y, 0.01) + cd.x);
	}
	bool dead = a < 0.0 || a > 1.0 || cd.z <= 0.0;
	vec3 o = MODEL_MATRIX[3].xyz;
	float life = abs(cd.y);
	float t = a * life;
	float r1 = h1(rnd + 0.13);
	float r2 = h1(rnd + 0.57);
	float r3 = h1(rnd + 0.91);
	vec3 dir = vec3(cos(r1 * 6.283), 0.0, sin(r1 * 6.283));
	float size = cd.z;
	float tile = 1.0;
	vec3 wind = vec3(pax_wind.x, 0.0, pax_wind.y) * pax_wind.z;
	float sun = mix(1.0, 0.13, pax_night);
	float rot = rnd * 6.283;
	v_add = 0.0;
	if (kind == 0 || kind == 1 || kind == 7) {
		float up = kind == 1 ? 2.6 : 1.5;
		o += vec3(0.0, up * t * (1.0 - 0.25 * a), 0.0) + wind * t * (0.7 + 1.4 * a) + dir * (0.25 + a * 1.1) * size * 0.35;
		size *= 0.55 + a * 2.3;
		float dens = smoothstep(0.0, 0.10, a) * pow(1.0 - a, 1.3);
		vec3 c = kind == 1 ? mix(vec3(0.05, 0.045, 0.04), vec3(0.20, 0.19, 0.18), a) : (kind == 7 ? vec3(0.92, 0.94, 0.96) : mix(vec3(0.42, 0.40, 0.38), vec3(0.62, 0.61, 0.60), a));
		v_col = vec4(c * sun, dens * (kind == 1 ? 0.78 : (kind == 7 ? 0.24 : 0.34)));
		rot += a * (r2 - 0.5) * 2.2;
	} else if (kind == 2) {
		o += vec3(0.0, t * 2.4, 0.0) + dir * r2 * size * 0.55 * (1.0 - a * 0.7) + wind * t * 0.35;
		size *= (0.55 + 0.6 * r3) * (1.0 - a * 0.65);
		tile = 2.0;
		rot = (r2 - 0.5) * 0.5;
		v_col = vec4(mix(vec3(2.6, 1.35, 0.42), vec3(1.8, 0.32, 0.06), a) * smoothstep(0.0, 0.15, a) * (1.0 - a), 0.0);
		v_add = 1.0;
	} else if (kind == 3) {
		float e = 1.0 - pow(1.0 - a, 2.5);
		o += dir * e * size * (0.8 + r2 * 1.3) + vec3(0.0, e * size * 0.35 * r3, 0.0) + wind * t * 0.4;
		size *= 0.55 + e * 1.1;
		v_col = vec4(vec3(0.60, 0.53, 0.43) * sun, 0.50 * pow(1.0 - a, 1.6));
	} else if (kind == 4) {
		o += dir * t * (0.5 + r2 * 1.4) + vec3(0.0, t * (2.0 + r3 * 2.0) - 0.4 * t * t, 0.0) + wind * t;
		size = 0.09 + 0.05 * r2;
		tile = 0.0;
		v_col = vec4(vec3(3.0, 1.3, 0.35) * (1.0 - a), 0.0);
		v_add = 1.0;
	} else if (kind == 5) {
		o += dir * t * size * (0.5 + r2) + vec3(0.0, t * (3.2 + r3 * 2.0) * size * 0.4 - 4.9 * t * t * 0.55, 0.0);
		size *= 0.30 + a * 0.55;
		tile = 0.0;
		v_col = vec4(vec3(0.86, 0.92, 0.95) * sun, 0.55 * (1.0 - a));
	} else if (kind == 6) {
		o += dir * (1.5 + r2 * 5.0) * (1.0 - exp(-t * 1.4)) + vec3(0.0, (5.0 + r3 * 5.0) * t - 1.9 * t * t, 0.0) + wind * t;
		size = 0.26 * (1.0 - smoothstep(0.8, 1.0, a));
		tile = -1.0;
		rot += t * 6.0;
		vec3 pal = r2 < 0.33 ? vec3(0.95, 0.25, 0.20) : (r2 < 0.66 ? vec3(1.0, 0.80, 0.25) : vec3(0.95, 0.92, 0.88));
		v_col = vec4(pal * mix(1.0, 0.5, pax_night), 1.0);
	} else {
		size *= 0.3 + a * 1.7;
		tile = 3.0;
		v_col = vec4(vec3(1.0, 0.78, 0.36) * (1.0 - a) * 1.3, 0.0);
		v_add = 1.0;
	}
	vec2 q = VERTEX.xy;
	float cr = cos(rot);
	float sr = sin(rot);
	q = vec2(q.x * cr - q.y * sr, q.x * sr + q.y * cr) * size;
	if (kind == 8) {
		VERTEX = (VIEW_MATRIX * vec4(o + vec3(q.x, 0.3, q.y), 1.0)).xyz;
	} else {
		VERTEX = (VIEW_MATRIX * vec4(o, 1.0)).xyz + vec3(q, 0.0);
	}
	if (dead) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	}
	v_uv = tile < 0.0 ? vec2(-1.0) : vec2((UV.x + tile) * 0.25, UV.y);
}

void fragment() {
	float m = 1.0;
	if (v_uv.x >= 0.0) {
		m = texture(tex_p, v_uv).a;
	}
	if (v_add > 0.5) {
		ALBEDO = v_col.rgb * m;
		ALPHA = 0.0;
	} else {
		ALBEDO = v_col.rgb * v_col.a * m;
		ALPHA = v_col.a * m;
	}
}
