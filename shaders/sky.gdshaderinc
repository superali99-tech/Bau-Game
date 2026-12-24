// Gemeinsame Himmelsfarbe fuer Himmel, Wasser und Nebel.
// sun = Richtung zur Sonne, haze = Dunst/Bewoelkung 0..1

vec3 sky_gradient(vec3 dir, vec3 sun, float haze) {
	float up = clamp(dir.y, 0.0, 1.0);
	float day = smoothstep(-0.10, 0.22, sun.y);
	float dusk = smoothstep(-0.22, 0.02, sun.y) * (1.0 - smoothstep(0.05, 0.42, sun.y));
	float low = max(1.0 - up, 1e-4);
	float g = pow(low, 3.2);
	vec3 col_day = mix(vec3(0.085, 0.235, 0.56), vec3(0.50, 0.66, 0.80), g);
	vec3 col_night = mix(vec3(0.0035, 0.0065, 0.018), vec3(0.012, 0.020, 0.042), g);
	vec3 c = mix(col_night, col_day, day);
	vec2 a = normalize(dir.xz + vec2(1e-5));
	vec2 b = normalize(sun.xz + vec2(1e-5));
	float side = clamp(dot(a, b) * 0.5 + 0.5, 0.0, 1.0);
	vec3 warm = mix(vec3(0.38, 0.17, 0.26), vec3(1.30, 0.50, 0.12), pow(side, 1.9));
	c = mix(c, warm * (0.55 + 0.5 * day), dusk * pow(low, 3.4) * 0.94);
	c = mix(c, vec3(0.34, 0.19, 0.32) * (0.3 + day), dusk * pow(low, 1.4) * 0.38);
	float grey = dot(c, vec3(0.3, 0.5, 0.2));
	c = mix(c, vec3(0.62, 0.66, 0.72) * (0.02 + day * 0.52), haze * 0.82);
	return c;
}
