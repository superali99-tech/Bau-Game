// Gebaeude, Requisiten, Schiffe: ein Material fuer alles.
// UV2.x = Texturschicht, UV2.y = Kennung; COLOR.a = Umgebungsverdeckung.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform sampler2DArray tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
uniform float normal_strength = 1.0;

global uniform float pax_time;
global uniform float pax_night;
global uniform float pax_wet;
global uniform float pax_snow;
global uniform float pax_season;
global uniform vec4 pax_wind;

// Zustand: x = Bauhoehe in Metern (alles darueber wird flach gedrueckt), y = Schaden, z = Beleuchtungsgrad, w = Zufall
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// OpenGL: Instanzwerte reichen nur fuer 256 Objekte, sie stehen deshalb in Texturen (gl_state.gd)
uniform sampler2D tex_slot : filter_nearest, repeat_disable, hint_default_black;
uniform sampler2D tex_state : filter_nearest, repeat_disable, hint_default_black;
uniform float own = 0.0;
uniform vec4 own_team : source_color = vec4(0.55, 0.06, 0.05, 1.0);
uniform vec4 own_state = vec4(1000.0, 0.0, 0.7, 0.5);
varying flat vec4 v_tint;
varying flat vec4 v_team;
varying flat vec4 v_state;
#define TINT v_tint
#define TEAM v_team
#define STATE v_state
#else
instance uniform vec4 inst_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 inst_team : source_color = vec4(0.55, 0.06, 0.05, 1.0);
instance uniform vec4 inst_state = vec4(1000.0, 0.0, 0.7, 0.5);
#define TINT inst_tint
#define TEAM inst_team
#define STATE inst_state
#endif

varying flat ivec2 v_id;
varying vec3 v_col;
varying vec3 v_wpos;
varying float v_up;

float crop_height(float s) {
	return s < 1.0 ? mix(0.35, 0.85, s) : (s < 2.0 ? mix(0.85, 1.0, s - 1.0) : (s < 3.0 ? mix(1.0, 0.12, smoothstep(0.0, 0.6, s - 2.0)) : mix(0.12, 0.35, s - 3.0)));
}

void vertex() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	v_tint = vec4(1.0);
	v_team = own_team;
	v_state = own_state;
	if (own < 0.5) {
		vec2 sl = texelFetch(tex_slot, ivec2(clamp(floor(MODEL_MATRIX[3].xz * 0.25 + 0.01), vec2(0.0), vec2(1023.0))), 0).rg;
		int k = int(sl.x * 255.0 + 0.5) + int(sl.y * 255.0 + 0.5) * 256;
		if (k > 0) {
			ivec2 at = ivec2((k % 64) * 3, k / 64);
			v_tint = texelFetch(tex_state, at, 0);
			v_team = texelFetch(tex_state, at + ivec2(1, 0), 0);
			v_state = texelFetch(tex_state, at + ivec2(2, 0), 0);
		}
	}
#endif
	v_id = ivec2(int(UV2.x + 0.5), int(UV2.y + 0.5));
	vec3 c = COLOR.rgb;
	v_col = c * c * (c * 0.305306 + 0.682171) + c * 0.012522;
	if (v_id.y == 4 || v_id.y == 6) {
		float amp = v_id.y == 6 ? 0.10 : 0.035;
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float ph = pax_time * (2.2 + pax_wind.z * 3.0) + wp.x * 1.7 + wp.z * 1.3 + wp.y * 0.9;
		VERTEX += NORMAL * sin(ph) * amp * (0.4 + pax_wind.z);
	}
	if (v_id.y == 8) {
		// Riemen: Ausschlag waechst mit dem Abstand vom Rumpf, STATE.z = Fahrt
		float d = max(abs(VERTEX.x) - 2.2, 0.0) * STATE.z;
		float ph = pax_time * 2.4;
		VERTEX.y += (0.10 + sin(ph) * 0.30) * d;
		VERTEX.z += cos(ph) * 0.55 * d;
	}
	if (v_id.y == 7) {
		// Feldfruechte: Halmhoehe folgt der Jahreszeit
		VERTEX.y *= mix(0.25, 1.0, crop_height(pax_season));
	}
	VERTEX.y = min(VERTEX.y, STATE.x);
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	int layer = v_id.x;
	int flag = v_id.y;
	float ao = COLOR.a;
	if (layer > 19) {
		// Wasserbecken
		vec2 q = v_wpos.xz * 0.35;
		vec3 n = texture(tex_noise, q + pax_time * 0.013).rgb + texture(tex_noise, q.yx * 1.3 - pax_time * 0.017).rgb - 1.0;
		ALBEDO = vec3(0.035, 0.115, 0.125) * (0.5 + ao * 0.5);
		ROUGHNESS = 0.06;
		SPECULAR = 0.6;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(n.x * 0.12, 0.0, n.y * 0.12, 0.0)).xyz);
	} else {
		vec4 a = texture(tex_albedo, vec3(UV, float(layer)));
		vec3 nt = texture(tex_normal, vec3(UV, float(layer))).rgb;
		vec3 col = a.rgb * v_col;
		if (flag == 2) {
			col *= TINT.rgb;
		} else if (flag == 6) {
			col = a.rgb * TEAM.rgb;
		} else if (flag == 7) {
			// jung gruen, im Sommer gelb, nach der Ernte Stoppeln
			float s = pax_season;
			float green = s < 1.0 ? 1.0 : (s < 1.7 ? 1.0 - smoothstep(0.1, 0.7, s - 1.0) : (s > 3.0 ? smoothstep(3.0, 3.6, s) : 0.0));
			float lum = dot(col, vec3(0.3, 0.55, 0.15));
			col = mix(col, vec3(0.50, 0.92, 0.22) * lum, green * 0.85);
		}
		float rough = a.a;
		if (layer == 4) {
			// jedes Dach etwas anders gebrannt und verwittert
			col *= mix(vec3(0.80, 0.78, 0.80), vec3(1.08, 1.00, 0.92), fract(STATE.w * 5.7));
		}
		float macro = texture(tex_noise, v_wpos.xz * 0.021 + v_wpos.y * 0.013).a;
		col *= 0.88 + 0.24 * macro;
		// Naesse und Schnee
		float up = clamp(v_up, 0.0, 1.0);
		col *= 1.0 - pax_wet * 0.32 * (0.5 + 0.5 * up);
		rough = mix(rough, rough * 0.42, pax_wet * (0.35 + 0.65 * up));
		float sn = pax_snow * smoothstep(0.45, 0.80, up + (macro - 0.5) * 0.35) * smoothstep(0.25, 0.7, ao);
		col = mix(col, vec3(0.86, 0.90, 0.96), sn);
		// Schaden / Russ
		col *= 1.0 - STATE.y * 0.72 * smoothstep(0.2, 0.75, macro + 0.15);
		METALLIC = layer == 13 ? 0.82 : 0.0;
		ALBEDO = col;
		ROUGHNESS = clamp(rough, 0.05, 1.0);
		SPECULAR = 0.42;
		vec3 nm = vec3(nt.rg, 1.0);
		NORMAL_MAP = nm;
		NORMAL_MAP_DEPTH = normal_strength;
		AO = ao * mix(1.0, nt.b, 0.6);
		AO_LIGHT_AFFECT = 0.38;
		if (flag == 1) {
			vec2 id = floor(v_wpos.xz * 0.9 + v_wpos.y * 0.37);
			float lit = step(hash21(id + STATE.w * 17.0), STATE.z);
			float fl = 0.88 + 0.12 * sin(pax_time * 5.0 + id.x * 3.1 + id.y * 1.7);
			EMISSION = vec3(1.0, 0.53, 0.19) * pax_night * lit * fl * 1.9;
			ROUGHNESS = 0.35;
		} else if (flag == 5) {
			float f = 0.75 + 0.25 * sin(pax_time * 11.0 + v_wpos.x * 3.0) + 0.15 * sin(pax_time * 23.0 + v_wpos.z * 5.0);
			EMISSION = v_col * f * (2.2 + pax_night * 2.6);
		}
	}
}
