// Pfeile und Bolzen: Wurfparabel auf der GPU.
// MODEL_MATRIX[3] = Start, MODEL_MATRIX[0] = Weg zum Ziel; INSTANCE_CUSTOM: x Startzeit, y Flugdauer, z Scheitelhoehe, w Dicke
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;

global uniform float pax_sim;
global uniform float pax_night;

#include "since.gdshaderinc"

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float t = since(pax_sim, cd.x);
	float a = t / max(cd.y, 0.01);
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 w = MODEL_MATRIX[0].xyz;
	float k = clamp(a, 0.0, 1.0);
	vec3 p = o + w * k + vec3(0.0, cd.z * 4.0 * k * (1.0 - k), 0.0);
	vec3 v = normalize(w + vec3(0.0, cd.z * 4.0 * (1.0 - 2.0 * k), 0.0));
	vec3 s = normalize(cross(v, vec3(0.0, 1.0, 0.01)));
	vec3 u = cross(s, v);
	vec3 q = p + v * VERTEX.z * (0.7 + cd.w) + (s * VERTEX.x + u * VERTEX.y) * cd.w;
	if (a < 0.0 || t > cd.y + 2.5) {
		q = vec3(0.0, -1.0e5, 0.0);
	}
	VERTEX = (VIEW_MATRIX * vec4(q, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.20, 0.14, 0.09);
	ROUGHNESS = 0.9;
}
