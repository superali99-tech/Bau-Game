extends Node
## Einstellungen (Autoload "Cfg"), gespeichert in user://settings.cfg.

const FILE := "user://settings.cfg"
## Wird von der Engine vor allem anderen gelesen (project_settings_override).
const RENDERER := "user://renderer.cfg"
const PRESETS := [
	{"mirror": false, "shadows": true, "msaa": 0, "scale": 0.75, "grass": 0.0, "people": 0.6},
	{"mirror": false, "shadows": true, "msaa": 1, "scale": 0.9, "grass": 0.6, "people": 1.0},
	{"mirror": true, "shadows": true, "msaa": 1, "scale": 1.0, "grass": 1.0, "people": 1.0},
	{"mirror": true, "shadows": true, "msaa": 2, "scale": 1.0, "grass": 1.0, "people": 1.2},
]
var v := {
	"lang": -1, "ui_scale": 0.0,
	"quality": -1, "mirror": true, "shadows": true, "msaa": 1, "scale": 1.0, "grass": 1.0, "people": 1.0,
	"auto": true, "api": 0,
	"fullscreen": true, "vsync": true, "fps": 60, "show_fps": false,
	"master": 0.9, "music": 0.65, "sfx": 0.8, "ambience": 0.7,
	"edge_scroll": true, "invert": false, "pan": 1.0,
	"autosave": 5, "hints": true, "name": "", "color": 0, "last_ip": "",
}
signal changed(key: String)

var mobile := false
var rescued := false             ## nach einem Grafikabsturz von selbst auf OpenGL gewechselt
var pacer: Pacer
var _armed := false

func _enter_tree() -> void:
	mobile = OS.has_feature("mobile")
	v.auto = mobile
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		for k in v:
			var x: Variant = c.get_value("pax", k, v[k])
			if typeof(x) == typeof(v[k]) or (x is float and v[k] is int) or (x is int and v[k] is float):
				v[k] = x
	if v.quality < 0:
		preset((0 if Inst.gl else 1) if mobile else (1 if Inst.gl else 2))
	if v.ui_scale <= 0.0:
		v.ui_scale = 1.0 if mobile else 0.78
	if v.lang >= 0:
		Loc.lang = v.lang
	_guard()

func _ready() -> void:
	apply_all()

## Manche Grafiktreiber stuerzen ab, sobald mit Vulkan die erste Szene gezeichnet wird. Darum ist OpenGL
## vorgemerkt, bis die Welt steht (safe); nach einem Absturz startet das Spiel dann von selbst damit.
func _guard() -> void:
	if OS.has_feature("editor") or DisplayServer.get_name() == "headless":
		return
	if Inst.gl and v.api == 0 and FileAccess.file_exists(RENDERER):
		v.api = 1
		rescued = true
		save()
	elif not Inst.gl and v.api == 0:
		_armed = true
		_mark(true)

func safe() -> void:
	if _armed:
		_armed = false
		_mark(false)

func _notification(what: int) -> void:
	# wer das Spiel beim Laden verlaesst, hat keinen Absturz erlebt
	if _armed and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		_mark(false)
	elif _armed and what == NOTIFICATION_APPLICATION_RESUMED:
		_mark(true)

## Beim naechsten Start OpenGL benutzen?
func _mark(on: bool) -> void:
	if on:
		var c := ConfigFile.new()
		c.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
		c.set_value("rendering", "renderer/rendering_method.mobile", "gl_compatibility")
		c.save(RENDERER)
	elif FileAccess.file_exists(RENDERER):
		DirAccess.remove_absolute(RENDERER)

func preset(q: int) -> void:
	v.quality = q
	for k in PRESETS[q]:
		v[k] = PRESETS[q][k]

func save() -> void:
	var c := ConfigFile.new()
	for k in v:
		c.set_value("pax", k, v[k])
	c.save(FILE)

func put(k: String, x: Variant) -> void:
	if v[k] == x:
		return
	if k == "quality":
		preset(x)
	else:
		v[k] = x
	if k == "lang":
		Loc.set_lang(x)
	elif k == "api":
		_armed = false
		_mark(x == 1)
	elif k in ["scale", "auto", "quality"]:
		pacer = null
	apply_all()
	changed.emit(k)

func apply_all() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_factor = v.ui_scale
	win.scaling_3d_scale = pacer.scale if pacer else v.scale
	win.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	win.mesh_lod_threshold = [3.0, 2.0, 1.0, 1.0][clampi(v.quality, 0, 3)]
	win.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(v.msaa, 0, 2)]
	Engine.max_fps = int(v.fps)
	if not mobile and DisplayServer.get_name() != "headless" and not OS.has_feature("editor"):
		var m := DisplayServer.WINDOW_MODE_FULLSCREEN if v.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != m:
			DisplayServer.window_set_mode(m)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v.vsync or mobile else DisplayServer.VSYNC_DISABLED)
	for b in [["Master", "master"], ["Music", "music"], ["Sfx", "sfx"], ["Ambience", "ambience"]]:
		var i := AudioServer.get_bus_index(b[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v[b[1]], 0.0001)))
			AudioServer.set_bus_mute(i, v[b[1]] < 0.01)

## Je Bild, solange die Welt laeuft. Liefert true, wenn die Detailstufe gesenkt wurde.
func pace(dt: float) -> bool:
	if not v.auto or DisplayServer.get_name() == "headless":
		return false
	if pacer == null:
		pacer = Pacer.new(v.scale)
	var hz := DisplayServer.screen_get_refresh_rate()
	var goal := minf(60.0, float(v.fps) if v.fps > 0 else 60.0)
	if pacer.step(dt, minf(goal, hz) if hz > 20.0 else goal, v.scale):
		get_window().scaling_3d_scale = pacer.scale
	if pacer.weak:
		pacer.weak = false
		if v.quality > 0:
			put("quality", v.quality - 1)
			return true
	return false

## Vorgaben fuer WorldView.apply()/setup().
func view_preset() -> Dictionary:
	return {"detail": v.quality, "mirror": v.mirror, "shadows": v.shadows, "grass": v.grass, "people": v.people}
