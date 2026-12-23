class_name Atmosphere
extends Node3D
## Sonne, Mond, Himmel, Nebel und Niederschlag in Abhaengigkeit von Tageszeit, Jahreszeit und Wetter.

var env: Environment
var sky: Sky
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var sun_dir := Vector3(0.4, 0.6, 0.3)
var night := 0.0
var haze := 0.0
var shadow_scale := 1.0
var _we: WorldEnvironment
var _rain: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _t := 0.0
var _sky_dir := Vector3.DOWN
var _sky_state := Vector3(-1, -1, 0)
var _sky_wait := 0.0
var _flash := 0.0
var _next_flash := 6.0
var _cur := {"cloud": 0.4, "rain": 0.0, "snow": 0.0, "fog": 0.0, "storm": 0.0, "wind": 0.45, "wet": 0.0, "white": 0.0}
var fixed_time := false

signal thunder(distance: float)

func setup() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("tex_noise", Mats.noise)
	sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	_we = WorldEnvironment.new()
	_we.environment = env
	add_child(_we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = load("res://shaders/rain.gdshader")
	_rain = MultiMeshInstance3D.new()
	_rain.material_override = _rain_mat
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3(-9999, -999, -9999), Vector3(20000, 3000, 20000))
	_rain.layers = 2
	add_child(_rain)
	set_rain_count(1400)

func set_rain_count(n: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(r.randf(), r.randf(), r.randf()) * 34.0))
		mm.set_instance_custom_data(i, Color(r.randf(), 0, 0, 0))
	_rain.multimesh = mm

static func sun_direction(day: float, season: float) -> Vector3:
	var a := (day - 0.25) * TAU
	var tilt := deg_to_rad(50.0 + 15.0 * cos((season - 1.5) * PI * 0.5))
	return Vector3(cos(a), sin(a) * sin(tilt), sin(a) * cos(tilt)).normalized()

func snap(weather: Dictionary) -> void:
	for k in weather:
		if _cur.has(k):
			_cur[k] = weather[k]
	_cur.wet = weather.get("rain", 0.0)
	_cur.white = weather.get("snow", 0.0)

## Je Bild aufrufen. day/season aus der Spieluhr, weather = Zielwerte.
func apply(day: float, season: float, weather: Dictionary, dt: float) -> void:
	_t += dt
	for k in ["cloud", "rain", "snow", "fog", "storm", "wind"]:
		_cur[k] = lerpf(_cur[k], weather.get(k, 0.0), 1.0 - exp(-dt * 0.25))
	_cur.wet = move_toward(_cur.wet, clampf(_cur.rain * 1.6, 0.0, 1.0), dt * (0.10 if _cur.rain > 0.15 else 0.025))
	_cur.white = move_toward(_cur.white, clampf(_cur.snow * 1.4, 0.0, 1.0), dt * (0.05 if _cur.snow > 0.1 else 0.02))
	sun_dir = sun_direction(day, season)
	var sy := sun_dir.y
	night = 1.0 - smoothstep(-0.10, 0.16, sy)
	haze = clampf(_cur.rain * 0.85 + _cur.fog * 0.55 + maxf(0.0, _cur.cloud - 0.7) * 1.6, 0.0, 1.0)
	var moon := Vector3(-sun_dir.x * 0.9, maxf(0.35, -sy * 0.8 + 0.15), 0.42).normalized()

	RenderingServer.global_shader_parameter_set("pax_time", _t)
	RenderingServer.global_shader_parameter_set("pax_night", night)
	RenderingServer.global_shader_parameter_set("pax_wet", _cur.wet)
	RenderingServer.global_shader_parameter_set("pax_snow", _cur.white)
	RenderingServer.global_shader_parameter_set("pax_season", season)
	RenderingServer.global_shader_parameter_set("pax_wind", Vector4(0.80, 0.60, _cur.wind, 0))
	var cs := (1.0 - night) * (1.0 - haze) * smoothstep(0.15, 0.5, _cur.cloud)
	RenderingServer.global_shader_parameter_set("pax_sun", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, cs))

	# Licht
	var up := smoothstep(-0.02, 0.24, sy)
	var use_sun := sy > -0.04
	var ld := sun_dir if use_sun else moon
	ld.y = maxf(ld.y, 0.10)
	sun.look_at_from_position(Vector3.ZERO, -ld.normalized(), Vector3.UP if absf(ld.y) < 0.98 else Vector3.RIGHT)
	var clear := 1.0 - haze * 0.80
	if use_sun:
		sun.light_color = Color(1.0, 0.47, 0.20).lerp(Color(1.0, 0.93, 0.82), smoothstep(0.02, 0.42, sy))
		sun.light_energy = 2.55 * up * clear
	else:
		sun.light_color = Color(0.58, 0.70, 1.0)
		sun.light_energy = 0.26 * smoothstep(-0.05, -0.16, sy) * clear
	sun.light_angular_distance = 0.0
	# Umgebungslicht
	env.ambient_light_sky_contribution = lerpf(0.92, 0.25, night)
	env.ambient_light_color = Color(0.20, 0.29, 0.52)
	env.ambient_light_energy = lerpf(1.12, 0.52, night) * lerpf(1.0, 0.92, haze)
	env.tonemap_exposure = lerpf(1.12, 1.45, night)
	# Dunst
	var hc := horizon_color(sun_dir, haze)
	env.fog_light_color = hc
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.10 * (1.0 - night) * clear
	env.fog_density = lerpf(0.000105, 0.0021, _cur.fog) + _cur.rain * 0.00042
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = clampf(_cur.fog * 0.9, 0.0, 0.9)

	# Blitze
	_flash = move_toward(_flash, 0.0, dt * 3.5)
	if _cur.storm > 0.5:
		_next_flash -= dt
		if _next_flash <= 0.0:
			_next_flash = randf_range(4.0, 15.0)
			_flash = randf_range(0.6, 1.0)
			thunder.emit(randf_range(0.2, 1.0))
	if _flash > 0.0:
		sun.light_energy += _flash * 1.6

	# Himmel nur bei merklicher Aenderung neu spiegeln
	_sky_wait -= dt
	var st := Vector3(haze, _cur.cloud, _flash)
	if (_sky_dir.angle_to(sun_dir) > 0.006 or st.distance_to(_sky_state) > 0.01) and _sky_wait <= 0.0 or _flash > 0.0:
		_sky_dir = sun_dir
		_sky_state = st
		_sky_wait = 0.25
		sky_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_mat.set_shader_parameter("moon_dir", moon)
		sky_mat.set_shader_parameter("haze", haze)
		sky_mat.set_shader_parameter("cover", _cur.cloud)
		sky_mat.set_shader_parameter("flash", _flash)

	# Niederschlag
	var amount: float = maxf(_cur.rain, _cur.snow)
	_rain.visible = amount > 0.03
	if _rain.visible:
		var sn: float = 1.0 if _cur.snow > _cur.rain else 0.0
		_rain_mat.set_shader_parameter("snow", sn)
		_rain_mat.set_shader_parameter("speed", 2.4 if sn > 0.5 else 27.0)
		_rain_mat.set_shader_parameter("amount", amount)
		_rain_mat.set_shader_parameter("color", Color(0.75, 0.82, 0.92) * lerpf(1.0, 0.25, night))

func rain_level() -> float:
	return _cur.rain

func storm_level() -> float:
	return _cur.storm

func wind_level() -> float:
	return _cur.wind

## Entspricht sky_gradient() im Shader knapp ueber dem Horizont.
static func horizon_color(s: Vector3, hz: float) -> Color:
	var day := smoothstep(-0.10, 0.22, s.y)
	var dusk := smoothstep(-0.22, 0.02, s.y) * (1.0 - smoothstep(0.05, 0.42, s.y))
	var c := Color(0.012, 0.020, 0.042).lerp(Color(0.46, 0.62, 0.77), day)
	c = c.lerp(Color(0.62, 0.29, 0.21) * (0.55 + 0.5 * day), dusk * 0.72)
	return c.lerp(Color(0.62, 0.66, 0.72) * (0.02 + day * 0.52), hz * 0.82)

func set_quality(level: int, mobile: bool) -> void:
	# 0 niedrig .. 3 ultra
	var fwd := RenderingServer.get_current_rendering_method() == "forward_plus"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if (mobile or level == 0) else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = level >= 2 and not mobile
	shadow_scale = [0.55, 0.8, 1.0, 1.35][level]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][level], level < 3)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][level])
	env.glow_enabled = level >= 1
	env.ssao_enabled = fwd and level >= 2
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.8
	env.ssil_enabled = fwd and level >= 3
	env.ssil_radius = 5.0
	env.ssil_intensity = 0.7
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	if fwd and level >= 3:
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.6
		env.sdfgi_energy = 0.8
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if level == 0 else Sky.RADIANCE_SIZE_128
	set_rain_count([350, 800, 1600, 2600][level])

func fit_shadows(height_above: float) -> void:
	sun.directional_shadow_max_distance = clampf(height_above * 4.2 + 90.0, 110.0, 1700.0) * shadow_scale
