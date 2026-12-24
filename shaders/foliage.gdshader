// Laub, Getreide, Gras (Atlas 4x4) mit Wind und Jahreszeiten.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, depth_prepass_alpha;

uniform sampler2D tex_leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_noise : filter_linear_mipmap, repeat_enable;
uniform float scissor = 0.42;

global uniform float pax_time;
global uniform float pax_snow;
global uniform float pax_season;
global uniform vec4 pax_wind;

varying vec3 v_col;
varying flat int v_sprite;
varying float v_rnd;

void vertex() {
	vec3 c = COLOR.rgb;
	v_col = c * c;
	ivec2 cell = ivec2(clamp(UV * 4.0, vec2(0.0), vec2(3.99)));
	v_sprite = cell.y * 4 + cell.x;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_rnd = fract(sin(dot(floor(MODEL_MATRIX[3].xz), vec2(12.9898, 78.233))) * 43758.5);
	if (v_sprite == 8 || v_sprite == 15) {
		// Getreide waechst im Fruehjahr, reift im Sommer, wird im Herbst geerntet
		float s = pax_season;
		float grow = s < 1.0 ? mix(0.45, 0.85, s) : (s < 2.0 ? mix(0.85, 1.0, s - 1.0) : (s < 3.0 ? mix(1.0, 0.22, smoothstep(0.0, 0.6, s - 2.0)) : mix(0.22, 0.45, s - 3.0)));
		VERTEX.y = mix(0.10, VERTEX.y, grow);
	}
	float w = UV2.x;
	float ph = pax_time * 1.6 + wp.x * 0.35 + wp.z * 0.28;
	float gust = sin(ph) * 0.6 + sin(ph * 2.7 + wp.y) * 0.25 + 0.35;
	VERTEX.xz += (inverse(mat3(MODEL_MATRIX)) * vec3(pax_wind.x, 0.0, pax_wind.y)).xz * gust * w * pax_wind.z * 0.45;
	VERTEX.y += sin(ph * 3.3 + wp.x * 2.0) * w * 0.03 * pax_wind.z;
}

void fragment() {
	vec4 t = texture(tex_leaf, UV);
	vec3 col = t.rgb * v_col;
	float s = pax_season;
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	if (v_sprite == 3 || v_sprite == 9 || v_sprite == 14) {
		// laubabwerfende Arten: Herbstfaerbung
		float au = smoothstep(1.9, 2.5, s) * (1.0 - smoothstep(3.4, 4.0, s));
		vec3 aut = mix(vec3(1.9, 0.95, 0.20), vec3(1.7, 0.45, 0.12), v_rnd) * lum;
		col = mix(col, aut, au * (0.55 + 0.45 * v_rnd));
	} else if (v_sprite == 8 || v_sprite == 15) {
		float green = s < 1.0 ? 1.0 : (s < 1.6 ? 1.0 - smoothstep(0.0, 0.6, s - 1.0) : (s > 3.0 ? smoothstep(3.0, 3.6, s) : 0.0));
		col = mix(col, vec3(0.55, 0.95, 0.22) * lum * 1.15, green * 0.88);
	} else if (v_sprite == 7) {
		float dry = smoothstep(0.7, 1.6, s) * (1.0 - smoothstep(2.6, 3.4, s));
		col = mix(col * vec3(0.72, 1.0, 0.55), col * vec3(1.1, 1.0, 0.72), dry);
	}
	col = mix(col, vec3(0.85, 0.89, 0.95), pax_snow * smoothstep(0.55, 0.95, UV.y < 0.5 ? 0.9 : 0.75) * 0.5);
	ALBEDO = col * vec3(1.35, 1.25, 1.05);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ROUGHNESS = 0.9;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.6;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	BACKLIGHT = col * 0.25;            // OpenGL rechnet das Licht von hinten staerker
#else
	BACKLIGHT = col * 0.55;
#endif
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
