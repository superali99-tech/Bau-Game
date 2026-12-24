// Menschen, Tiere, Karren: Bewegung entlang einer Strecke und Gliederanimation auf der GPU.
//
// INSTANCE_CUSTOM: x = Startzeit, y = Tempo (m/s), z = Streckenlaenge (0 = Stand),
//                  w = Animation + 16 * Farbnummer + Zufallsphase (0..1)
// UV = Drehpunkt (y, z), UV2.x = Koerperteil, UV2.y = Faerbung
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

global uniform float pax_time;
global uniform float pax_sim;
global uniform float pax_wet;
global uniform vec4 pax_wind;
#include "since.gdshaderinc"

global uniform sampler2D pax_height : filter_nearest, repeat_disable;

uniform bool on_ground = true;
uniform float slope = 0.0;
uniform float lift = 0.06;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform vec4 own_team : source_color = vec4(0.55, 0.06, 0.05, 1.0);
#define TEAM own_team
#else
instance uniform vec4 inst_team : source_color = vec4(0.55, 0.06, 0.05, 1.0);
#define TEAM inst_team
#endif

varying vec3 v_col;
varying vec2 v_mat;

const vec3 PALETTE[16] = {
	vec3(1.0, 1.0, 1.0), vec3(1.05, 0.72, 0.55), vec3(0.70, 0.85, 1.05), vec3(0.80, 0.95, 0.70),
	vec3(1.15, 0.95, 0.60), vec3(0.95, 0.55, 0.50), vec3(0.62, 0.66, 0.92), vec3(1.10, 1.05, 0.95),
	vec3(0.70, 0.60, 0.52), vec3(0.92, 0.70, 0.86), vec3(0.58, 0.80, 0.80), vec3(1.20, 0.80, 0.42),
	vec3(0.85, 0.85, 0.85), vec3(0.60, 0.72, 0.56), vec3(1.05, 0.62, 0.40), vec3(0.45, 0.45, 0.50)
};

float walk_height(vec2 p) {
	vec2 q = clamp(p * 0.25, vec2(0.0), vec2(1022.99));
	ivec2 i = ivec2(q);
	vec2 f = q - vec2(i);
	float a = texelFetch(pax_height, i, 0).g;
	float b = texelFetch(pax_height, i + ivec2(1, 0), 0).g;
	float c = texelFetch(pax_height, i + ivec2(0, 1), 0).g;
	float d = texelFetch(pax_height, i + ivec2(1, 1), 0).g;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	int code = int(cd.w);
	int anim = code & 15;
	int pal = (code >> 4) & 15;
	float rnd = fract(cd.w);
	int part = int(UV2.x + 0.5);
	int tint = int(UV2.y + 0.5);
	float adv = 0.0;
	float gait = 0.0;
	float ph = rnd * 6.283;
	if (cd.z > 0.0) {
		adv = clamp(since(pax_sim, cd.x) * cd.y, 0.0, cd.z);
		gait = 1.0;
		ph += adv * 4.2;
	} else if (cd.y > 0.0) {
		gait = min(cd.y, 1.0);
		ph += pax_sim * cd.y * 4.2;
	}
	float t = pax_time + rnd * 20.0;
	// Drehwinkel des Koerperteils
	float a = 0.0;
	float s = sin(ph);
	if (part == 1) {
		a = s * 0.52 * gait;
	} else if (part == 2) {
		a = -s * 0.52 * gait;
	} else if (part == 3) {
		a = -s * 0.40 * gait;
	} else if (part == 4) {
		a = s * 0.40 * gait;
	} else if (part == 5) {
		a = s * 0.07 * gait;
	} else if (part == 6) {
		a = adv / 0.5 + (cd.z > 0.0 ? 0.0 : pax_sim * cd.y / 0.5);
		a = mod(a, 6.2831);
	} else if (part == 7) {
		a = 0.10 + 0.22 * gait + sin(t * 2.6) * 0.06;
	} else if (part == 8) {
		a = sin(t * 0.7) * 0.05;
	} else if (part == 10) {
		a = s * 0.24 * gait;
	} else if (part == 11) {
		a = -s * 0.24 * gait;
	} else if (part == 9) {
		float w = sin(t * 7.0) * 0.55;
		float sx = VERTEX.x;
		VERTEX.y += abs(sx) * w;
	}
	if (gait < 0.05) {
		if (anim == 2 && part == 4) {
			a = -1.25 + 0.75 * sin(t * 5.2);
		} else if (anim == 3) {
			if (part == 4) {
				a = -1.35 + 0.95 * sin(t * 6.5);
			} else if (part == 3) {
				a = -0.55 + 0.15 * sin(t * 3.0);
			} else if (part == 1) {
				a = -0.28;
			} else if (part == 2) {
				a = 0.24;
			}
		} else if (anim == 4) {
			if (part == 3) {
				a = -1.40;
			} else if (part == 4) {
				a = -1.25 + 0.30 * smoothstep(0.0, 0.8, fract(t * 0.45));
			}
		} else if (anim == 7) {
			if (part == 3 || part == 4) {
				a = -2.6 + 0.35 * sin(t * 6.0 + float(part));
			}
			VERTEX.y += max(0.0, sin(t * 6.0)) * 0.10;
		}
	}
	if (a != 0.0 && part != 9) {
		float c = cos(a);
		float si = sin(a);
		vec2 q = vec2(VERTEX.y - UV.x, VERTEX.z - UV.y);
		VERTEX.y = UV.x + q.x * c - q.y * si;
		VERTEX.z = UV.y + q.x * si + q.y * c;
		vec2 m = vec2(NORMAL.y, NORMAL.z);
		NORMAL.y = m.x * c - m.y * si;
		NORMAL.z = m.x * si + m.y * c;
	}
	VERTEX.y += abs(cos(ph)) * 0.035 * gait;
	if (anim == 6) {
		// umfallen und liegen bleiben
		float f = smoothstep(0.0, 0.8, since(pax_sim, cd.x)) * 1.5;
		vec2 q = VERTEX.yz;
		VERTEX.y = q.x * cos(f) + q.y * sin(f) + 0.12 * sin(f);
		VERTEX.z = -q.x * sin(f) + q.y * cos(f);
		VERTEX.y -= smoothstep(10.0, 16.0, since(pax_sim, cd.x)) * 0.8;
	}
	if (on_ground) {
		vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, adv, 1.0)).xyz;
		float h = walk_height(o.xz);
		if (slope > 0.0) {
			vec2 d = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xz);
			float g = (walk_height(o.xz + d * 1.2) - walk_height(o.xz - d * 1.2)) / 2.4;
			VERTEX.y += VERTEX.z * g * slope;
		}
		VERTEX.y += h - o.y + lift;
	}
	VERTEX.z += adv;
	vec3 c = COLOR.rgb;
	c = c * c * (c * 0.305306 + 0.682171) + c * 0.012522;
	v_mat = vec2(0.86, 0.0);
	if (tint == 1) {
		vec3 p = PALETTE[pal];
		c *= p * p;
	} else if (tint == 2) {
		c *= mix(vec3(0.62, 0.55, 0.50), vec3(1.12, 1.06, 1.0), fract(rnd * 7.31));
	} else if (tint == 3) {
		c *= TEAM.rgb;
	} else if (tint == 4) {
		v_mat = vec2(0.34, 0.85);
	}
	v_col = c;
}

void fragment() {
	ALBEDO = v_col * (1.0 - pax_wet * 0.25);
	ROUGHNESS = mix(v_mat.x, v_mat.x * 0.6, pax_wet);
	METALLIC = v_mat.y;
	SPECULAR = 0.35;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.4;
}
