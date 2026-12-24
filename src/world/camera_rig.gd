class_name CameraRig
extends Node3D
## Strategiekamera: schwenken, drehen, neigen, stufenlos zoomen bis auf Strassenebene.
## Maus/Tastatur und Mehrfingergesten; Eingaben kommen ueber handle_input().

const MIN_DIST := 5.0
const MAX_DIST := 1300.0

var map: MapData
var cam: Camera3D
var focus := Vector3(2048, 0, 2048)
var yaw := deg_to_rad(28.0)
var pitch := deg_to_rad(46.0)
var dist := 190.0
var bounds := Rect2(60, 60, 3970, 3970)
var enabled := true
var edge_scroll := true
var one_finger := true          ## ein Finger schwenkt die Karte (aus, solange ein Werkzeug zieht)
var pan_speed := 1.0
var invert_rotate := false

var _focus := focus
var _yaw := yaw
var _pitch := pitch
var _dist := dist
var _ground := 0.0
var _rot := false
var _drag := false
var _drag_from := Vector3.ZERO
var _touch := {}
var _pinch_dist := 0.0
var _pinch_ang := 0.0
var _pinch_mid := Vector2.ZERO
var _vel := Vector2.ZERO
var _fly := {}
var gesture := false            ## laufende Mehrfingergeste oder Schwenk
var moved_px := 0.0

signal moved

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 42.0
	cam.near = 0.5
	cam.far = 14000.0
	add_child(cam)
	cam.make_current()

func jump(p: Vector3, d := -1.0) -> void:
	focus = p
	_focus = p
	if d > 0.0:
		dist = d
		_dist = d
	_ground = _h(p)
	_place()

func fly_to(p: Vector3, d := -1.0) -> void:
	focus = Vector3(p.x, 0, p.z)
	if d > 0.0:
		dist = d

func _h(p: Vector3) -> float:
	return maxf(map.height(p.x, p.z), 0.0) if map else 0.0

func zoom(f: float, at: Variant = null) -> void:
	var old := dist
	dist = clampf(dist * f, MIN_DIST, MAX_DIST)
	if at is Vector3 and f != 1.0:
		var k := 1.0 - dist / old
		if k > 0.0:
			focus += (Vector3(at.x, 0, at.z) - Vector3(focus.x, 0, focus.z)) * k
	_clamp()

func pan(v: Vector2) -> void:
	var s := sin(yaw)
	var c := cos(yaw)
	focus.x += v.x * c + v.y * s
	focus.z += -v.x * s + v.y * c
	_clamp()

func rotate_by(a: float) -> void:
	yaw = wrapf(yaw + a, -PI, PI)

func tilt_by(a: float) -> void:
	pitch = clampf(pitch + a, deg_to_rad(4.0), deg_to_rad(88.0))

func _clamp() -> void:
	focus.x = clampf(focus.x, bounds.position.x, bounds.end.x)
	focus.z = clampf(focus.z, bounds.position.y, bounds.end.y)

func ray(screen: Vector2) -> Array:
	return [cam.project_ray_origin(screen), cam.project_ray_normal(screen)]

func pick(screen: Vector2) -> Variant:
	if map == null:
		return null
	return map.raycast(cam.project_ray_origin(screen), cam.project_ray_normal(screen))

func height_above() -> float:
	return maxf(cam.global_position.y - _ground, 1.0)

func handle_input(e: InputEvent) -> bool:
	if not enabled:
		return false
	if e is InputEventMouseButton:
		if _touch.size() > 0:
			return false
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom(pow(0.87, maxf(e.factor, 1.0)), pick(e.position))
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom(pow(1.0 / 0.87, maxf(e.factor, 1.0)))
				return true
			MOUSE_BUTTON_MIDDLE:
				_rot = e.pressed
				return true
	elif e is InputEventMouseMotion:
		if _rot:
			if Input.is_key_pressed(KEY_SHIFT):
				pan(-e.relative * dist * 0.0016)
			else:
				var k := -1.0 if invert_rotate else 1.0
				rotate_by(-e.relative.x * 0.0052 * k)
				tilt_by(e.relative.y * 0.0040)
			return true
	elif e is InputEventScreenTouch:
		if e.pressed:
			_touch[e.index] = e.position
			_vel = Vector2.ZERO
			if _touch.size() == 1:
				moved_px = 0.0
		else:
			_touch.erase(e.index)
			if _touch.is_empty():
				gesture = false
		_start_pinch()
	elif e is InputEventScreenDrag:
		if not _touch.has(e.index):
			return false
		_touch[e.index] = e.position
		if _touch.size() == 1:
			if not one_finger:
				return false
			moved_px += e.relative.length()
			if moved_px > 14.0:
				gesture = true
			if gesture:
				_pan_screen(e.position - e.relative, e.position)
				return true
		elif _touch.size() == 2:
			gesture = true
			_update_pinch()
			return true
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / maxf(e.factor, 0.2))
		return true
	elif e is InputEventPanGesture:
		pan(e.delta * dist * 0.02)
		return true
	return false

## Karte so verschieben, dass der Punkt unter a nach b wandert (Bildkoordinaten).
func drag_to(a: Vector2, b: Vector2) -> void:
	_vel = Vector2.ZERO
	_pan_screen(a, b)

func _pan_screen(a: Vector2, b: Vector2) -> void:
	# Punkt unter dem Finger festhalten
	var pl := Plane(Vector3.UP, _ground)
	var ra: Variant = pl.intersects_ray(cam.project_ray_origin(a), cam.project_ray_normal(a))
	var rb: Variant = pl.intersects_ray(cam.project_ray_origin(b), cam.project_ray_normal(b))
	if ra != null and rb != null:
		var d: Vector3 = ra - rb
		d = d.limit_length(dist * 0.6)
		focus += Vector3(d.x, 0, d.z)
		_focus += Vector3(d.x, 0, d.z)
		_clamp()

func _start_pinch() -> void:
	if _touch.size() == 2:
		var p := _touch.values()
		_pinch_dist = maxf(p[0].distance_to(p[1]), 1.0)
		_pinch_ang = (p[1] - p[0]).angle()
		_pinch_mid = (p[0] + p[1]) * 0.5

func _update_pinch() -> void:
	var p := _touch.values()
	var d := maxf(p[0].distance_to(p[1]), 1.0)
	var a: float = (p[1] - p[0]).angle()
	var mid: Vector2 = (p[0] + p[1]) * 0.5
	zoom(clampf(_pinch_dist / d, 0.7, 1.4), pick(mid) if d > _pinch_dist else null)
	rotate_by(wrapf(a - _pinch_ang, -PI, PI))
	tilt_by((mid.y - _pinch_mid.y) * -0.0032)
	_pan_screen(Vector2(_pinch_mid.x, mid.y), mid)
	_pinch_dist = d
	_pinch_ang = a
	_pinch_mid = mid

func update_view(dt: float, allow_keys := true) -> void:
	if enabled and allow_keys:
		var v := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			v.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			v.x += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			v.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			v.y += 1
		if edge_scroll and v == Vector2.ZERO and not DisplayServer.is_touchscreen_available() and get_window().has_focus():
			var vp := get_viewport()
			var mp := vp.get_mouse_position()
			var sz := vp.get_visible_rect().size
			if mp.x >= 0 and mp.y >= 0 and mp.x <= sz.x and mp.y <= sz.y:
				if mp.x < 4:
					v.x -= 1
				elif mp.x > sz.x - 5:
					v.x += 1
				if mp.y < 4:
					v.y -= 1
				elif mp.y > sz.y - 5:
					v.y += 1
		_vel = _vel.lerp(v.limit_length(1.0), 1.0 - exp(-dt * 10.0))
		if _vel.length() > 0.01:
			pan(_vel * dt * (12.0 + dist * 0.95) * pan_speed * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0))
		if Input.is_key_pressed(KEY_Q):
			rotate_by(-dt * 1.6)
		if Input.is_key_pressed(KEY_E):
			rotate_by(dt * 1.6)
		if Input.is_key_pressed(KEY_PAGEUP):
			zoom(exp(-dt * 1.8))
		if Input.is_key_pressed(KEY_PAGEDOWN):
			zoom(exp(dt * 1.8))
	var k := 1.0 - exp(-dt * 11.0)
	_focus = _focus.lerp(focus, k)
	_yaw = lerp_angle(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch, k)
	_dist = exp(lerpf(log(_dist), log(dist), k))
	_ground = lerpf(_ground, _h(_focus), 1.0 - exp(-dt * 6.0))
	_place()

func _place() -> void:
	# nahe am Boden flacher blicken, damit man durch die Strassen schaut
	var near := 1.0 - smoothstep(6.0, 42.0, _dist)
	var p := lerpf(_pitch, minf(_pitch, deg_to_rad(9.0)), near)
	var tgt := Vector3(_focus.x, _ground + lerpf(0.0, 2.1, near), _focus.z)
	var d := Vector3(sin(_yaw) * cos(p), sin(p), cos(_yaw) * cos(p))
	var pos := tgt + d * _dist
	if map:
		pos.y = maxf(pos.y, _h(pos) + 1.65)
	if cam:
		cam.global_position = pos
		cam.look_at(tgt, Vector3.UP)
		cam.near = clampf(_dist * 0.012, 0.08, 4.0)
	moved.emit()
