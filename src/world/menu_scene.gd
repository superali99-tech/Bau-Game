class_name MenuScene
extends RefCounted
## Kulisse des Hauptmenues: Abendlicht ueber der Hafenstadt, Schiffe, langsame Kamerafahrt.

static var _home := Vector2.ZERO
static var _dir := Vector2(0, 1)

static func arrange(v: WorldView) -> void:
	var w := v.w
	var f := w.factions[0]
	var hb := w.market.main_harbor(f)
	_home = hb.center()
	var out := w.mil.nav.front(hb, 260.0)
	_dir = (out - _home).normalized()
	v.fixed_day = 0.722
	v.fixed_season = 1.35
	w.weather = {"cloud": 0.5, "rain": 0.0, "snow": 0.0, "fog": 0.04, "storm": 0.0, "wind": 0.45}
	w.weather_t = 1e9
	v.atm.snap(w.weather)
	v.rig.enabled = false
	var side := _dir.orthogonal()
	var base := _home + _dir * 170.0
	var fleet := [["ship_trader", 90.0, 6.0, 0.0], ["ship_cog", 150.0, 5.0, 300.0], ["ship_trader", 230.0, 7.0, 700.0], ["ship_trireme", 60.0, 9.0, 420.0], ["ship_cog", 300.0, 5.5, 900.0], ["ship_trader", 190.0, 6.5, 1200.0], ["ship_liburna", 260.0, 8.0, 150.0]]
	var cols := [Color(0.62, 0.10, 0.08), Color(0.82, 0.70, 0.48), Color(0.18, 0.30, 0.46), Color(0.62, 0.10, 0.08), Color(0.36, 0.44, 0.26), Color(0.78, 0.48, 0.16), Color(0.45, 0.10, 0.12)]
	for i in fleet.size():
		var e: Array = fleet[i]
		if not Mats.has_model(e[0]):
			continue
		var pts := PackedVector2Array()
		var a: Vector2 = base + _dir * float(e[1])
		var s := side * (1.0 if i % 2 == 0 else -1.0)
		for k in 13:
			var t := k / 12.0
			pts.append(a + s * lerpf(-900.0, 900.0, t) + _dir * sin(t * PI * 2.0 + i) * 24.0)
		var free := true
		for p in pts:
			if w.map.height(p.x, p.y) > -1.0 and p.distance_to(a) < 700.0:
				free = false
		if free or i < 3:
			v.ships.ambient("menu%d" % i, e[0], pts, e[2], e[3], cols[i])
	animate(v, 0.0)
	v.update(0.016, w.time, false)

static func animate(v: WorldView, t: float) -> void:
	var r := v.rig
	var ang := atan2(_dir.x, _dir.y) + 0.42 + sin(t * 0.021) * 0.30
	r.yaw = ang
	r.pitch = deg_to_rad(15.0 + sin(t * 0.016 + 1.0) * 3.0)
	r.dist = 330.0 + sin(t * 0.027) * 45.0
	var c := _home - _dir * 60.0 + _dir.orthogonal() * (sin(t * 0.019) * 40.0 - 30.0)
	r.focus = Vector3(c.x, 0, c.y)
	if t < 0.05:
		r._yaw = r.yaw
		r._pitch = r.pitch
		r.jump(r.focus, r.dist)
