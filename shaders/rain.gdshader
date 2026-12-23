// Regen und Schnee: Tropfen fallen in einem Wuerfel, der der Kamera folgt.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float box = 34.0;
uniform float speed = 26.0;
uniform float snow = 0.0;
uniform float amount = 1.0;
uniform vec3 color : source_color = vec3(0.75, 0.82, 0.92);
global uniform float pax_time;
global uniform vec4 pax_wind;
varying float v_a;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 wind = vec3(pax_wind.x, 0.0, pax_wind.y) * pax_wind.z * mix(7.0, 2.6, snow);
	vec3 vel = vec3(0.0, -speed, 0.0) + wind;
	vec3 p = o + vel * pax_time;
	p.xz += snow * vec2(sin(pax_time * 1.3 + o.x * 3.0), cos(pax_time * 1.1 + o.z * 3.0)) * 0.6;
	p = mod(p - cam + box * 0.5, box) + cam - box * 0.5;
	vec3 dir = snow > 0.5 ? normalize(cross(vec3(0.0, 1.0, 0.0), cam - p) + 1e-4) : normalize(vel);
	vec3 side = normalize(cross(dir, cam - p) + 1e-5);
	vec3 up = snow > 0.5 ? normalize(cross(cam - p, dir)) : dir;
	vec2 sz = snow > 0.5 ? vec2(0.030, 0.030) : vec2(0.007, 0.42);
	vec3 a = snow > 0.5 ? dir : side;
	vec3 w = p + a * VERTEX.x * sz.x * 2.0 + up * VERTEX.y * sz.y * 2.0;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	float d = distance(p, cam);
	v_a = smoothstep(box * 0.5, box * 0.3, d) * smoothstep(1.0, 3.0, d) * step(INSTANCE_CUSTOM.x, amount);
}

void fragment() {
	float e = 1.0;
	if (snow > 0.5) {
		e = smoothstep(0.5, 0.2, distance(UV, vec2(0.5)));
	}
	ALBEDO = color;
	ALPHA = v_a * e * mix(0.32, 0.85, snow);
}
