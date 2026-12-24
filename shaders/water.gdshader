// Meer und Fluesse: Tiefe aus der Hoehenkarte, Brandung, Sonnenglitzern, Spiegelung.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;
#include "sky.gdshaderinc"

uniform sampler2D tex_water : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_depth : filter_linear, repeat_disable;
uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_mirror : filter_linear, repeat_disable;
uniform float mirror_on = 0.0;
uniform bool river = false;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
uniform float haze = 0.0;
uniform float storm = 0.0;

global uniform float pax_time;
global uniform float pax_night;
global uniform vec4 pax_wind;

varying vec3 v_wp;
varying float v_along;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_along = UV.y;
}

void fragment() {
	vec2 p = v_wp.xz;
	float dist = length(VERTEX);
	vec2 muv = (p * 0.25 + 0.5) / 1024.0;
	float bed = texture(tex_depth, muv).r;
	vec2 edge = max(abs(muv - 0.5) - 0.497, vec2(0.0));
	bed = mix(bed, -40.0, clamp(max(edge.x, edge.y) * 200.0, 0.0, 1.0));
	float depth = max(v_wp.y - bed, 0.0);
	float t = pax_time;

	vec2 n = vec2(0.0);
	float amp = 0.50 + pax_wind.z * 0.5 + storm * 1.2;
	float nearw = 1.0 - smoothstep(60.0, 420.0, dist);
	float foam_tex;
	if (river) {
		vec2 uv = vec2(UV.x * 1.3, v_along * 0.09);
		vec4 a = texture(tex_water, uv - vec2(0.0, t * 0.075));
		vec4 b = texture(tex_water, uv * vec2(1.7, 1.6) - vec2(0.03, t * 0.105));
		n = (a.rg + b.rg - 1.0) * 0.9;
		foam_tex = a.a * b.a * 2.0;
	} else {
		vec2 w = pax_wind.xy;
		vec4 a = texture(tex_water, p * 0.105 + w * t * 0.035);
		vec4 b = texture(tex_water, p.yx * 0.061 - w.yx * t * 0.021 + 0.37);
		vec4 c = texture(tex_water, p * 0.0175 + w * t * 0.0085);
		vec4 d = texture(tex_water, p.yx * 0.0041 + w.yx * t * 0.0032);
		n = (a.rg - 0.5) * 0.62 * nearw + (b.rg - 0.5) * 0.75 * mix(0.35, 1.0, nearw) + (c.rg - 0.5) * 0.95 + (d.rg - 0.5) * 0.65;
		n *= amp * mix(1.0, 0.62, smoothstep(300.0, 2500.0, dist));
		foam_tex = a.a * 0.55 + b.a * 0.65;
	}
	vec3 wn = normalize(vec3(-n.x, 1.45, -n.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	// Farbe nach Tiefe
	vec3 shallow = river ? vec3(0.055, 0.170, 0.145) : vec3(0.006, 0.200, 0.235);
	vec3 deep = river ? vec3(0.020, 0.080, 0.085) : vec3(0.0025, 0.030, 0.070);
	float k = 1.0 - exp(-depth * (river ? 0.55 : 0.135));
	vec3 col = mix(shallow, deep, k);
	float big = texture(tex_noise, p * 0.0009 + 0.2).r;
	col *= 0.80 + 0.42 * big;
	float alpha = 1.0 - exp(-depth * (river ? 1.25 : 0.66));
	alpha = mix(alpha, 1.0, smoothstep(7.0, 16.0, depth));

	// Brandung
	float foam = 0.0;
	if (!river) {
		float ph = depth * 2.1 + t * 0.62 + texture(tex_noise, p * 0.011).r * 6.0;
		float line = smoothstep(0.62, 1.0, sin(ph)) * smoothstep(1.9, 0.30, depth);
		foam = line * smoothstep(0.28, 0.72, foam_tex + 0.12) * 0.85;
		foam = max(foam, smoothstep(0.42, 0.05, depth) * smoothstep(0.22, 0.6, foam_tex + 0.15) * 0.9);
		foam += smoothstep(1.0 - storm * 0.38, 1.32, foam_tex * 1.15 + (big - 0.5) * 0.8) * (0.01 + pax_wind.z * 0.10 + storm) * smoothstep(2.0, 7.0, depth);
	} else {
		foam = smoothstep(0.55, 1.1, foam_tex) * 0.28 + smoothstep(0.30, 0.03, depth) * smoothstep(0.2, 0.7, foam_tex) * 0.5;
	}
	foam = clamp(foam, 0.0, 1.0) * smoothstep(0.0, 0.06, depth);
	col = mix(col, vec3(0.86, 0.91, 0.93), foam);
	alpha = max(alpha, foam);

	// Spiegelung: Kamerabild oder berechneter Himmel
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 r = reflect(vdir, normalize(vec3(wn.x * 0.55, wn.y, wn.z * 0.55)));
	r.y = abs(r.y);
	vec3 refl = sky_gradient(r, normalize(sun_dir), haze);
	if (mirror_on > 0.5 && !river) {
		vec2 suv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + wn.xz * vec2(0.055, 0.085);
		vec4 m = texture(tex_mirror, clamp(suv, vec2(0.002), vec2(0.998)));
		refl = m.rgb;
	}
	RADIANCE = vec4(refl, 1.0);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = mix(mix(0.07, 0.30, smoothstep(50.0, 2600.0, dist)), 0.85, foam);
	SPECULAR = 0.42;
}
