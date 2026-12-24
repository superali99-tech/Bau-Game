// Himmel mit Sonne, Mond, Sternen und beleuchteten Wolken.
shader_type sky;
render_mode use_quarter_res_pass;
#include "sky.gdshaderinc"

uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
uniform vec3 moon_dir = vec3(-0.4, 0.5, -0.3);
uniform float haze = 0.0;
uniform float cover = 0.45;
uniform float flash = 0.0;
global uniform float pax_time;
global uniform vec4 pax_wind;

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

vec4 clouds(vec3 dir, vec3 sun) {
	if (dir.y < 0.015) {
		return vec4(0.0);
	}
	vec2 uv = dir.xz / (dir.y + 0.16) * 0.115;
	vec2 w = pax_wind.xy * pax_time * 0.0011;
	float base = texture(tex_noise, uv + w).r * 0.62 + texture(tex_noise, uv * 2.7 + w * 1.7).r * 0.27 + texture(tex_noise, uv * 7.1 + w * 2.6).g * 0.11;
	float th = mix(0.72, 0.30, cover);
	float d = smoothstep(th, th + 0.23, base);
	if (d <= 0.001) {
		return vec4(0.0);
	}
	vec2 so = normalize(sun.xz + vec2(1e-4)) * 0.022;
	float shade = texture(tex_noise, uv + w + so).r * 0.62 + texture(tex_noise, (uv + so) * 2.7 + w * 1.7).r * 0.38;
	float lit = clamp(1.05 - (shade - th) * 1.9, 0.25, 1.0);
	float day = smoothstep(-0.12, 0.20, sun.y);
	float dusk = smoothstep(-0.20, 0.02, sun.y) * (1.0 - smoothstep(0.06, 0.40, sun.y));
	float facing = pow(max(dot(dir, sun), 0.0), 6.0);
	vec3 bright = mix(vec3(0.018, 0.024, 0.042), vec3(0.98, 0.97, 0.95), day);
	bright = mix(bright, vec3(1.35, 0.62, 0.30), dusk * (0.45 + 0.55 * facing));
	vec3 dark = mix(vec3(0.007, 0.010, 0.019), vec3(0.44, 0.50, 0.60), day);
	dark = mix(dark, vec3(0.30, 0.17, 0.24), dusk * 0.8);
	vec3 c = mix(dark, bright, lit);
	c += vec3(1.0, 0.75, 0.5) * facing * (1.0 - d) * day * 0.9;
	c = mix(c, vec3(0.30, 0.33, 0.38) * (0.05 + day), haze * 0.75);
	float fade = smoothstep(0.015, 0.16, dir.y);
	return vec4(c, d * fade * mix(0.95, 1.0, haze));
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 sun = normalize(sun_dir);
	if (AT_QUARTER_RES_PASS) {
		vec4 q = clouds(dir, sun);
		COLOR = q.rgb;
		ALPHA = q.a;
	} else {
		vec3 c = sky_gradient(dir.y < 0.0 ? normalize(vec3(dir.x, 0.0, dir.z)) : dir, sun, haze);
		float clear = 1.0 - haze;
		float sd = max(dot(dir, sun), 0.0);
		float vis = smoothstep(-0.09, 0.0, sun.y);
		vec3 sc = mix(vec3(1.0, 0.42, 0.13), vec3(1.0, 0.90, 0.74), smoothstep(0.0, 0.35, sun.y));
		c += sc * (pow(sd, 9.0) * 0.16 + pow(sd, 90.0) * 0.45) * vis * clear;
		if (!AT_CUBEMAP_PASS) {
			c += sc * smoothstep(0.99985, 0.99994, sd) * mix(4.5, 26.0, smoothstep(0.02, 0.35, sun.y)) * vis * clear * step(0.0, dir.y);
		}
		float night = 1.0 - smoothstep(-0.16, 0.05, sun.y);
		if (night > 0.0 && dir.y > 0.0 && !AT_CUBEMAP_PASS) {
			vec3 g = dir * 210.0;
			vec3 id = floor(g);
			float h = hash(id);
			float st = step(0.9965, h) * smoothstep(0.42, 0.10, length(fract(g) - 0.5));
			float tw = 0.65 + 0.35 * sin(pax_time * 2.3 + h * 900.0);
			c += mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.88, 0.70), fract(h * 731.0)) * st * tw * night * clear * smoothstep(0.0, 0.2, dir.y) * 1.6;
			vec3 mo = normalize(moon_dir);
			float md = dot(dir, mo);
			vec3 mc = vec3(0.86, 0.90, 1.0);
			c += mc * smoothstep(0.99955, 0.99965, md) * (0.75 + 0.35 * hash(floor(dir * 300.0))) * 1.8 * night * clear;
			c += mc * (pow(max(md, 0.0), 220.0) * 0.10 + pow(max(md, 0.0), 14.0) * 0.018) * night * clear;
		}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 q = clouds(dir, sun);         // OpenGL kennt keinen verkleinerten Durchgang
#else
		vec4 q = AT_CUBEMAP_PASS ? clouds(dir, sun) : QUARTER_RES_COLOR;
#endif
		c = mix(c, q.rgb, q.a);
		c += vec3(0.7, 0.75, 1.0) * flash * 0.6;
		COLOR = c;
	}
}
