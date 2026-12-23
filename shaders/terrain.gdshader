// Gelaende: CDLOD-Gitter, Hoehe aus Textur, Schichten nach Bewuchs, Steilheit, Nutzung und Jahreszeit.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_nmap : filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_cover : filter_linear_mipmap, repeat_disable;
// r = Boden abgenutzt/bebaut, g = Wald gerodet, b = Acker, a = frei
uniform sampler2D tex_ground : filter_linear, repeat_disable;
uniform sampler2D tex_overlay : filter_linear, repeat_disable;
uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
uniform float lod_base = 320.0;
uniform float overlay_on = 0.0;
uniform float grid_on = 0.0;
uniform vec3 grid_pos = vec3(0.0);
uniform float grid_radius = 90.0;
uniform bool detail = true;

global uniform sampler2D pax_height : filter_nearest, repeat_disable;
global uniform float pax_time;
global uniform float pax_night;
global uniform float pax_wet;
global uniform float pax_snow;
global uniform float pax_season;
global uniform vec4 pax_wind;
global uniform vec3 pax_cam;
global uniform vec4 pax_sun;

varying vec3 v_wp;

float height_at(vec2 c) {
	vec2 q = clamp(c, vec2(0.0), vec2(1022.999));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	float a = texelFetch(pax_height, i, 0).r;
	float b = texelFetch(pax_height, i + ivec2(1, 0), 0).r;
	float d = texelFetch(pax_height, i + ivec2(0, 1), 0).r;
	float e = texelFetch(pax_height, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz) * 0.25;
	vec2 cell = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xz * 0.25;
	float h0 = height_at(cell);
	float d = distance(pax_cam, vec3(cell.x * 4.0, h0, cell.y * 4.0));
	float r = lod_base * scale;
	float k = clamp((d - r * 0.80) / (r * 0.18), 0.0, 1.0);
	vec2 odd = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 c = cell - odd * k * scale;
	VERTEX.xz -= odd * k;
	VERTEX.y = height_at(c);
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_wp = vec3(c.x * 4.0, VERTEX.y, c.y * 4.0);
}

void layer(int id, vec2 uv, vec2 dx, vec2 dy, float w, inout vec3 col, inout vec3 nrm, inout float rough) {
	vec4 a = textureGrad(tex_albedo, vec3(uv, float(id)), dx, dy);
	vec3 n = vec3(0.5, 0.5, 1.0);
	if (detail) {
		n = textureGrad(tex_normal, vec3(uv, float(id)), dx, dy).rgb;
	}
	col += a.rgb * mix(1.0, n.b, 0.5) * w;
	nrm.xy += (n.rg * 2.0 - 1.0) * w;
	rough += a.a * w;
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < 0.0 && v_wp.y < -0.15) {
		discard;
	}
	vec2 p = v_wp.xz;
	vec2 muv = (p * 0.25 + 0.5) / 1024.0;
	float dist = -VERTEX.z;
	vec3 nm = texture(tex_nmap, muv).rgb;
	vec4 cv = texture(tex_cover, muv);
	vec4 gd = texture(tex_ground, muv);
	vec4 nz = texture(tex_noise, p * 0.0137);
	vec4 nf = texture(tex_noise, p * 0.0023);
	vec3 n = vec3(nm.r * 2.0 - 1.0, 0.0, nm.g * 2.0 - 1.0);
	n.y = sqrt(max(0.04, 1.0 - dot(n.xz, n.xz)));
	float jit = nz.g - 0.5;

	// Schichtgewichte von oben nach unten
	float w_rock = smoothstep(0.36, 0.62, cv.b + jit * 0.42 + (nz.r - 0.5) * 0.25);
	float w_sand = smoothstep(0.38, 0.66, cv.a + (nz.r - 0.5) * 0.45 + jit * 0.2);
	w_sand = max(w_sand, 1.0 - smoothstep(0.35, 1.0, v_wp.y + jit * 0.5));
	float w_dirt = smoothstep(0.30, 0.68, gd.r + (nz.r - 0.5) * 0.55 * step(0.02, gd.r));
	float w_forest = smoothstep(0.22, 0.60, cv.r * (1.0 - gd.g) + (nz.r - 0.5) * 0.4) * step(0.03, cv.r);
	float s = pax_season;
	float summer = smoothstep(0.7, 1.5, s) * (1.0 - smoothstep(2.4, 3.2, s));
	float winter = smoothstep(2.7, 3.2, s) * (1.0 - smoothstep(3.7, 4.0, s));
	float dry = clamp(0.92 - cv.g * 1.15 + summer * 0.30 + (nf.a - 0.5) * 0.7 + (nz.a - 0.5) * 0.35, 0.0, 1.0);
	dry = smoothstep(0.22, 0.78, dry);

	// Fernbereich nutzt grobere Kachelung gegen sichtbare Wiederholung
	float far = smoothstep(70.0, 260.0, dist);
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec3 col = vec3(0.0);
	vec3 dn = vec3(0.0, 0.0, 1.0);
	float rough = 0.0;
	float rest = 1.0;

	if (w_rock > 0.01) {
		vec3 wx = dFdx(v_wp);
		vec3 wy = dFdy(v_wp);
		vec2 uv = p;
		vec2 ux = dx;
		vec2 uy = dy;
		vec3 an = abs(n);
		if (an.y < 0.74) {
			if (an.x > an.z) {
				uv = v_wp.zy;
				ux = wx.zy;
				uy = wy.zy;
			} else {
				uv = v_wp.xy;
				ux = wx.xy;
				uy = wy.xy;
			}
		}
		float sc = far > 0.5 ? 0.021 : 0.062;
		layer(3, uv * sc, ux * sc, uy * sc, w_rock, col, dn, rough);
		rest -= w_rock;
	}
	if (rest > 0.02 && w_sand > 0.01) {
		float w = rest * w_sand;
		layer(2, p * 0.16, dx * 0.16, dy * 0.16, w, col, dn, rough);
		rest -= w;
	}
	if (rest > 0.02 && w_dirt > 0.01) {
		float w = rest * w_dirt;
		layer(4, p * 0.17, dx * 0.17, dy * 0.17, w, col, dn, rough);
		rest -= w;
	}
	if (rest > 0.02 && w_forest > 0.01) {
		float w = rest * w_forest;
		layer(5, p * 0.13, dx * 0.13, dy * 0.13, w, col, dn, rough);
		rest -= w;
	}
	if (rest > 0.02) {
		vec3 gc = vec3(0.0);
		vec3 gn = vec3(0.0);
		float gr = 0.0;
		if (far < 0.99) {
			float w = 1.0 - far;
			if (dry < 0.97) {
				layer(0, p * 0.145, dx * 0.145, dy * 0.145, w * (1.0 - dry), gc, gn, gr);
			}
			if (dry > 0.03) {
				layer(1, p * 0.155, dx * 0.155, dy * 0.155, w * dry, gc, gn, gr);
			}
		}
		if (far > 0.01) {
			if (dry < 0.97) {
				layer(0, p.yx * 0.037, dx.yx * 0.037, dy.yx * 0.037, far * (1.0 - dry), gc, gn, gr);
			}
			if (dry > 0.03) {
				layer(1, p.yx * 0.041, dx.yx * 0.041, dy.yx * 0.041, far * dry, gc, gn, gr);
			}
		}
		// Jahreszeit
		vec3 tint = mix(vec3(0.92, 1.05, 0.80), vec3(1.10, 1.00, 0.78), summer);
		tint = mix(tint, vec3(0.96, 0.90, 0.80), winter);
		gc *= tint;
		gc *= mix(0.80, 1.16, nf.r) * mix(0.90, 1.10, nz.a);
		col += gc * rest;
		dn.xy += gn.xy * rest;
		rough += gr * rest;
	}
	col *= mix(0.86, 1.12, nf.a);

	// Schnee auf Gipfeln und bei Winterwetter
	float sn = clamp(pax_snow + winter * smoothstep(120.0, 190.0, v_wp.y + (nz.r - 0.5) * 60.0), 0.0, 1.0);
	sn *= smoothstep(0.55, 0.82, n.y + jit * 0.25) * smoothstep(0.2, 0.75, sn + nz.r * 0.6);
	col = mix(col, vec3(0.86, 0.90, 0.96), sn);
	rough = mix(rough, 0.75, sn);

	// nasser Strand und Regen
	float wet = (1.0 - smoothstep(0.15, 0.85 + 0.25 * sin(pax_time * 0.35 + nf.r * 9.0), v_wp.y)) * 0.9;
	wet = max(wet, pax_wet * 0.65);
	col *= 1.0 - wet * 0.42;
	rough = mix(rough, 0.30, wet * 0.75);

	if (v_wp.y < 0.0) {
		// Lichtnetze auf dem Meeresgrund
		vec2 cu = p * 0.11;
		float ca = texture(tex_noise, cu + pax_time * 0.021).b * texture(tex_noise, cu * 1.31 - pax_time * 0.017).b;
		col *= 0.85 + ca * 1.5 * smoothstep(-9.0, -0.4, v_wp.y) * (1.0 - pax_night);
	}
	// Wolkenschatten
	float cs = texture(tex_noise, (p - pax_wind.xy * pax_time * 7.0) * 0.00052).r;
	col *= 1.0 - 0.30 * smoothstep(0.46, 0.70, cs) * pax_sun.w;

	if (overlay_on > 0.0) {
		vec4 ov = texture(tex_overlay, muv);
		float g = dot(col, vec3(0.3, 0.5, 0.2));
		col = mix(col, mix(vec3(g), ov.rgb, 0.62), ov.a * overlay_on);
	}
	if (grid_on > 0.0) {
		vec2 gp = p * 0.25;
		vec2 gw = fwidth(gp);
		vec2 gl = abs(fract(gp - 0.5) - 0.5) / max(gw, vec2(1e-4));
		float line = 1.0 - min(min(gl.x, gl.y), 1.0);
		line *= 1.0 - smoothstep(0.12, 0.35, max(gw.x, gw.y));
		line *= 1.0 - smoothstep(grid_radius * 0.45, grid_radius, distance(p, grid_pos.xz));
		EMISSION = vec3(1.0, 0.86, 0.55) * line * grid_on * 0.30;
	}
	n = normalize(n + vec3(dn.x, 0.0, dn.y) * (0.55 + 0.35 * w_rock) * (1.0 - 0.6 * far));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.12, 1.0);
	SPECULAR = 0.22 + wet * 0.2;
	AO = nm.b;
	AO_LIGHT_AFFECT = 0.25;
}
