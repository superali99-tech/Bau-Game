class_name MenuScene
extends RefCounted
## Kulisse des Hauptmenues: Abendlicht ueber der Hafenstadt, Schiffe, langsame Kamerafahrt.

const FOCUS := Vector2(523.0, 721.5)      ## Zellen, Hafenfront von assets/maps/menu.pax
## Fahrtrouten in Kartenzellen: [Modell, Tempo, Vorsprung, Farbe, Punkte]
const EAST := [[640, 756], [613, 748], [580, 740], [560, 731], [543, 723], [531, 727], [534, 744], [527, 766], [500, 780], [470, 792], [430, 812], [400, 806]]
const WEST := [[400, 800], [440, 806], [474, 786], [505, 774], [530, 760], [548, 744], [572, 737], [600, 742], [640, 748], [700, 745]]
const SOUTH := [[620, 852], [600, 832], [562, 822], [549, 800], [548, 770], [541, 742], [534, 727], [545, 731], [558, 745], [590, 744], [640, 750]]
const LANES := [
	["ship_trader", 6.0, 330.0, Color(0.62, 0.10, 0.08), EAST],
	["ship_cog", 5.0, 700.0, Color(0.82, 0.70, 0.48), EAST],
	["ship_trader", 5.5, 1040.0, Color(0.36, 0.44, 0.26), EAST],
	["ship_trireme", 8.0, 520.0, Color(0.62, 0.10, 0.08), WEST],
	["ship_liburna", 7.0, 760.0, Color(0.45, 0.10, 0.12), WEST],
	["ship_cog", 5.5, 60.0, Color(0.78, 0.48, 0.16), WEST],
	["ship_trader", 6.5, 420.0, Color(0.18, 0.30, 0.46), SOUTH],
	["ship_cog", 5.0, 660.0, Color(0.70, 0.62, 0.50), SOUTH],
	["ship_trader", 6.0, 60.0, Color(0.55, 0.16, 0.12), SOUTH],
]

static func arrange(v: WorldView) -> void:
	var w := v.w
	v.fixed_day = 0.727
	v.fixed_season = 1.35
	w.weather = {"cloud": 0.55, "rain": 0.0, "snow": 0.0, "fog": 0.03, "storm": 0.0, "wind": 0.42}
	w.weather_t = 1e9
	v.atm.snap(w.weather)
	v.rig.enabled = false
	for i in LANES.size():
		var e: Array = LANES[i]
		if not Mats.has_model(e[0]):
			continue
		var pts := PackedVector2Array()
		for q: Array in e[4]:
			pts.append(Vector2(q[0], q[1]) * 4.0)
		v.ships.ambient("menu%d" % i, e[0], pts, e[1], e[2], e[3])
	animate(v, 0.0)
	v.update(0.016, w.time, false)

static func animate(v: WorldView, t: float) -> void:
	var r := v.rig
	r.yaw = deg_to_rad(85.0 + sin(t * 0.045) * 5.0)
	r.pitch = deg_to_rad(10.5 + sin(t * 0.031 + 0.6) * 1.6)
	r.dist = 268.0 + sin(t * 0.038 + 1.0) * 24.0
	var c := FOCUS * 4.0
	r.focus = Vector3(c.x, 0, c.y)
	if t < 0.05:
		r._yaw = r.yaw
		r._pitch = r.pitch
		r.jump(r.focus, r.dist)
