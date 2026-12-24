// Ferne Baeume: der Kamera zugewandte Karte aus dem gebackenen Atlas (8x4, je zwei Blickwinkel).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;

uniform sampler2D tex_imp : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 dims[16];
global uniform float pax_season;
global uniform float pax_snow;
global uniform float pax_time;
global uniform vec4 pax_wind;
global uniform vec4 pax_sun;
uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_tint;
varying flat float v_autumn;
varying float v_y;

void vertex() {
	int k = int(INSTANCE_CUSTOM.x + 0.5);
	float rnd = INSTANCE_CUSTOM.y;
	float sc = length(MODEL_MATRIX[1].xyz);
	float s = dims[k].x * sc;
	vec3 c = MODEL_MATRIX[3].xyz + vec3(0.0, dims[k].y * sc, 0.0);
	vec3 f;
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		f = normalize(INV_VIEW_MATRIX[2].xyz);
	} else {
		f = normalize(CAMERA_POSITION_WORLD - c);
	}
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f) + vec3(1e-5, 0.0, 0.0));
	vec3 u = cross(f, r);
	float x = VERTEX.x * (rnd > 0.5 ? 1.0 : -1.0);
	vec3 w = c + r * VERTEX.x * s + u * VERTEX.y * s;
	w.xz += pax_wind.xy * (VERTEX.y + 0.5) * sin(pax_time * 1.4 + c.x * 0.3 + c.z * 0.2) * pax_wind.z * 0.18 * sc;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	vec3 n = normalize(r * UV.x * 0.0 + r * (UV.x - 0.5) * 1.9 + u * (0.5 - UV.y) * 1.3 + vec3(0.0, 0.75, 0.0) + f * 0.35);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float row = f.y > 0.52 + (rnd - 0.5) * 0.14 ? 1.0 : 0.0;
	vec2 cell = vec2(float(k % 8), float(k / 8) * 2.0 + row);
	vec2 q = vec2(x + 0.5, UV.y);
	UV = (cell + clamp(q, 0.004, 0.996)) / vec2(8.0, 4.0);
	v_y = q.y;
	float cs = textureLod(tex_noise, (c.xz - pax_wind.xy * pax_time * 7.0) * 0.00052, 0.0).r;
	float shade = 1.0 - 0.30 * smoothstep(0.46, 0.70, cs) * pax_sun.w;
	v_tint = mix(vec3(0.80, 0.86, 0.78), vec3(1.16, 1.10, 0.96), fract(rnd * 7.7)) * shade;
	float se = pax_season;
	float au = smoothstep(1.9, 2.5, se) * (1.0 - smoothstep(3.4, 4.0, se));
	v_autumn = (k == 4 || k == 5 || k == 7) ? au * (0.45 + 0.55 * rnd) : 0.0;
}

void fragment() {
	vec4 t = texture(tex_imp, UV);
	vec3 c = t.rgb * v_tint;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(1.8, 0.78, 0.18) * l, v_autumn * step(c.r * 0.9, c.g));
	c = mix(c, vec3(0.82, 0.87, 0.94), pax_snow * smoothstep(0.75, 0.15, v_y) * 0.6);
	// Kontrast der Krone und unten im Eigenschatten
	c *= mix(0.70, 1.16, smoothstep(0.02, 0.20, l));
	ALBEDO = c * vec3(1.86, 1.52, 0.90) * mix(1.16, 0.52, v_y);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.95;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL rechnet das Licht von hinten staerker; auf den Farbton der nahen Baeume abgestimmt
	ALBEDO *= vec3(0.60, 0.70, 0.98);
#else
	BACKLIGHT = c * 0.5;
#endif
}
