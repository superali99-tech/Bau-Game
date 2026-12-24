extends Node
## Nimmt die Einstellungen des Trailers Bild fuer Bild auf (feste Bildrate, unabhaengig von der Rechenzeit).
## godot --path . --fixed-fps 30 --resolution 1920x1080 res://tests/trailer.tscn -- nomenu=1 shot=hafen dir=/pfad [from=0] [to=90] [step=1]
## Schnitt, Titel und Ton: tools/trailer/schnitt.py

const FPS := 30.0
## Laenge in Bildern; ein Takt der Musik sind 90 Bilder, geschnitten wird auf Schlaege.
const LEN := {"hafen": 90, "bauen": 68, "wachsen": 67, "kolosseum": 67, "strasse": 45, "land": 45, "handel": 45, "forschung": 23, "schlacht": 90, "see": 45, "winter": 22, "nacht": 23, "logo": 120}

var v: WorldView
var w: GameWorld
var main: Main
var shot := ""
var tick := 0.0
var saver: Array = []
var pointer: Node2D

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	shot = _arg("shot", "hafen")
	Loc.lang = 0
	Cfg.v.quality = 2
	Cfg.v.mirror = false
	Cfg.v.auto = false
	Cfg.v.autosave = 0
	var vp := get_viewport()
	vp.disable_3d = true
	await get_tree().process_frame
	await call("_" + shot)
	for id in saver:
		WorkerThreadPool.wait_for_task_completion(id)
	print("FERTIG ", shot)
	get_tree().quit()

# ---------------------------------------------------------------- Helfer

func _look() -> void:
	var vp := get_viewport()
	vp.disable_3d = false
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	# hinter offenen Fenstern sieht man die Welt kaum
	vp.scaling_3d_scale = float(_arg("scale", "0.4" if shot in ["handel", "forschung"] else "0.667"))
	vp.fsr_sharpness = 0.35
	vp.msaa_3d = Viewport.MSAA_2X
	vp.mesh_lod_threshold = 1.0
	v.builds.set_rough(120.0)

## Ansicht ohne Oberflaeche.
func _open(world: GameWorld, day: float, season: float, weather := {}) -> void:
	w = world
	v = WorldView.new()
	add_child(v)
	v.setup(w, 0, {"detail": 2, "mirror": false})
	v.audible = false
	v.fixed_day = day
	v.fixed_season = season
	for k in ["cloud", "rain", "snow", "fog", "storm", "wind"]:
		w.weather[k] = weather.get(k, 0.4 if k in ["cloud", "wind"] else 0.0)
	w.weather_t = 1e9
	v.atm.snap(w.weather)
	v.rig.enabled = false

## Echte Partie mit Oberflaeche.
func _play() -> void:
	main = load("res://src/main.tscn").instantiate()
	main.flat = true
	get_tree().root.add_child(main)
	await get_tree().process_frame
	await main.load_slot("trailer")
	while main._busy:
		await get_tree().process_frame
	v = main.view
	w = Game.w
	v.rig.enabled = false
	main.hud._talks.clear()
	main.hud.notes._open = false
	main.hud.notes.goals()
	for c in main.hud._modal.get_children():
		c.queue_free()

func _cam(p: Vector2, dist: float, pitch: float, yaw: float, fov := 42.0, first := false) -> void:
	var r := v.rig
	r.focus = Vector3(p.x, 0, p.y)
	r._focus = r.focus
	r.dist = dist
	r._dist = dist
	r.pitch = deg_to_rad(pitch)
	r._pitch = r.pitch
	r.yaw = deg_to_rad(yaw)
	r._yaw = r.yaw
	r.cam.fov = fov
	if first:
		r.jump(r.focus, dist)

## Zwischen zwei Kamerastellungen [Ort, Abstand, Neigung, Drehung, Winkel]
func _path(a: Array, b: Array, t: float, first := false) -> void:
	_cam((a[0] as Vector2).lerp(b[0], t), exp(lerpf(log(a[1]), log(b[1]), t)), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t), lerpf(a[4] if a.size() > 4 else 42.0, b[4] if b.size() > 4 else 42.0, t), first)

func _sim(dt: float) -> void:
	tick += dt
	while tick >= GameWorld.DT:
		tick -= GameWorld.DT
		w.tick()

func _find(type: String, fid := 0) -> Building:
	for b: Building in w.buildings.values():
		if b.type == type and b.fid == fid:
			return b
	return null

## Bilder aufnehmen; move(t 0..1, Sekunden) setzt Kamera und Handlung, danach laeuft die Welt ein Bild weiter.
func _take(move: Callable, pre := 0.0, sim := true) -> void:
	var n: int = LEN[shot]
	var from := int(_arg("from", "0"))
	var to := int(_arg("to", str(n)))
	var step := int(_arg("step", "1"))
	var dir := _arg("dir", "user://")
	var dt := 1.0 / FPS
	move.call(0.0, 0.0)
	v.rig._ground = v.rig._h(v.rig._focus)
	if main == null:
		var t := 0.0
		while t < pre:
			if sim:
				_sim(0.1)
			v.update(0.1, w.time + tick, false)
			t += 0.1
	else:
		var t := 0.0
		while t < pre:
			await get_tree().process_frame
			t += dt
	for i in 16:
		v.veg.update_view(v.rig.cam.global_position, v.rig._focus, v.rig.height_above())
	var ready := false
	for i in to:
		var wanted := i >= from and (i - from) % step == 0
		if wanted and not ready:
			_look()
			ready = true
		get_viewport().disable_3d = not wanted
		move.call(float(i) / n, i * dt)
		if main == null:
			if sim:
				_sim(dt)
			v.update(dt, w.time + tick, false)
		await get_tree().process_frame
		if not wanted:
			continue
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var f := "%s/%s_%03d.png" % [dir, shot, i]
		im.convert(Image.FORMAT_RGB8)
		saver.append(WorkerThreadPool.add_task(func() -> void: im.save_png(f)))
		while saver.size() > 3:
			WorkerThreadPool.wait_for_task_completion(saver.pop_front())
		print("%s %d nach %d s" % [shot, i, Time.get_ticks_msec() / 1000])

# ---------------------------------------------------------------- Vorarbeit

## Laufende Partie fuer die Szenen mit Oberflaeche spielen und speichern.
func _vorbereiten() -> void:
	var x := WorldSetup.create({"mode": "endless", "map": "hesperia", "difficulty": 1, "ai": 3, "seed": 3, "players": [{"name": "Marcus Silva", "color": 0}]})
	var bot: Object = load("res://tests/bot.gd").new(x)
	# bis zu einem Sommervormittag spielen, damit die Uhr zur Beleuchtung passt
	while x.time < float(_arg("min", "36")) * 60.0 or absf(x.day() - 0.40) > 0.01:
		x.tick()
		bot.step()
	print("Partie: %d Gebaeude, %d Einwohner, %d Denare, Tag %.2f, Jahreszeit %.2f nach %.0f s" % [x.own(0).size(), x.factions[0].total_pop(), int(x.factions[0].money), x.day(), x.season(), x.time])
	SaveGame.write("trailer", x, "Trailer", null)

## Uebersichtskarte fuer die Wahl der Kamerastellungen ausgeben (ein Zeichen = 8 m).
func _liste() -> void:
	for q in [["stadt", WorldSetup.showcase(4)], ["partie", SaveGame.load_world("trailer")]]:
		var x: GameWorld = q[1]
		print("== %s Zeit %.0f Tag %.2f" % [q[0], x.time, x.day()])
		for z in range(640, 740, 2):
			var l := ""
			for c in range(462, 592, 2):
				var i := z * 1024 + c
				var h := x.map.h[i]
				var ch := "."
				if x.map.type[i] <= 1:
					ch = "~"
				elif x.occ[i] > 0 and x.buildings.has(x.occ[i]):
					ch = (x.buildings[x.occ[i]] as Building).type.substr(0, 1).to_upper()
				elif x.road[i] != 0:
					ch = "="
				elif absf(x.map.h[i + 3] - h) + absf(x.map.h[i + 3072] - h) > 3.0:
					ch = "^"
				elif x.map.veg[i] != 0 and x.bare[i] == 0:
					ch = ","
				l += ch
			print("  %4d %s" % [z * 4, l])

# ---------------------------------------------------------------- Einstellungen

func _hafen() -> void:
	w = SaveGame.from_bytes(FileAccess.get_file_as_bytes("res://assets/maps/menu.pax"))
	_open(w, 0.727, 1.35)
	MenuScene.arrange(v)
	var c := MenuScene.FOCUS * 4.0
	await _take(func(t: float, _s: float) -> void:
		_path([c + Vector2(70, 26), 330.0, 6.5, 92.0, 40.0], [c + Vector2(8, 0), 232.0, 9.5, 79.0, 40.0], t), 3.0, false)

## Eine Karte, drei Zeiten: dieselbe Kamera fuer Bau, Winter und Nacht.
func _wide(t: float, first := false) -> void:
	_path([Vector2(2062, 2792), 372.0, 27.0, 44.0, 42.0], [Vector2(2052, 2792), 300.0, 21.0, 18.0, 42.0], t, first)

func _wachsen() -> void:
	_open(WorldSetup.showcase(4), 0.3, 1.0, {"cloud": 0.35, "wind": 0.4})
	var start := {}
	var c := Vector2(2114, 2850)
	for b: Building in w.buildings.values():
		var big := maxf(b.w, b.d) >= 6.0
		# Haeuser breiten sich vom Hafen her aus, die grossen Bauten wachsen mit dem Paukenschlag
		start[b.id] = [0.55 + fposmod(b.id * 0.618, 1.0) * 0.35, 1.0] if big else [c.distance_to(b.center()) / 330.0 * 1.15 + fposmod(b.id * 0.618, 1.0) * 0.18, 0.55]
	v.people.visible = false
	var items: Dictionary = v.builds.items
	await _take(func(t: float, s: float) -> void:
		_wide(t)
		v.fixed_day = lerpf(0.30, 0.56, t)
		for id: int in items:
			var it: BuildingView.Item = items[id]
			var k := clampf((s - start[id][0]) / start[id][1], 0.0, 1.0)
			it.b.done = k >= 1.0
			it.b.progress = k
			RenderingServer.instance_set_visible(it.rid, k > 0.0)
			v.builds._stage(it)
			v.builds._state(it)
			for r: RID in it.extra:
				RenderingServer.instance_set_visible(r, k > 0.0)
		v.people.visible = s > 1.6, 0.0, false)

func _kolosseum() -> void:
	_open(WorldSetup.showcase(4), 0.70, 0.9, {"cloud": 0.35, "wind": 0.4})
	await _take(func(t: float, _s: float) -> void:
		_path([Vector2(2046, 2806), 236.0, 21.0, 168.0], [Vector2(2030, 2824), 168.0, 13.0, 128.0], t), 12.0)

func _strasse() -> void:
	_open(WorldSetup.showcase(4), 0.44, 1.0, {"cloud": 0.3, "wind": 0.4})
	v.people.limit = 800
	if _arg("suche", "0") == "1":
		_crowded()
		return
	await _take(func(t: float, _s: float) -> void:
		_path([Vector2(1983, 2812), 27.0, 15.0, -9.0, 46.0], [Vector2(1984, 2806), 19.0, 11.0, 10.0, 46.0], t), 45.0)

## Blick auf Strassenhoehe suchen, in dem besonders viele Menschen unterwegs sind.
func _crowded() -> void:
	_cam(Vector2(2060, 2790), 60.0, 20.0, 40.0, 50.0, true)
	for i in 450:
		_sim(0.1)
		v.update(0.1, w.time + tick, false)
	var at: Array = []
	for key in v.people._people:
		var p: PeopleView.Walker = v.people._people[key]
		if p.slot >= 0:
			at.append([v.people.where(p, w.time), p.act])
	var best := []
	for z in range(675, 735):
		for x in range(470, 548):
			if w.road[z * 1024 + x] == 0:
				continue
			var c := Vector2(x * 4.0 + 2.0, z * 4.0 + 2.0)
			for k in 8:
				var a := k * PI / 4.0
				var d := Vector2(-sin(a), -cos(a))
				var sum := 0.0
				for q: Array in at:
					var o: Vector2 = q[0] - c
					var l := o.length()
					if l > 4.0 and l < 34.0 and o.dot(d) > l * 0.9:
						sum += 12.0 / (l + 6.0)
				best.append([sum, c, k * 45])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("unterwegs: ", at.size(), " Tag ", w.day())
	var seen := []
	for q: Array in best:
		if seen.any(func(o: Vector2) -> bool: return o.distance_to(q[1]) < 14.0):
			continue
		seen.append(q[1])
		print("Kamera bei %s Drehung %d Wert %.1f" % [q[1], q[2], q[0]])
		if seen.size() > 11:
			break

func _land() -> void:
	_open(WorldSetup.showcase(4), 0.31, 1.75, {"cloud": 0.35, "wind": 0.5, "fog": 0.05})
	await _take(func(t: float, _s: float) -> void:
		_path([Vector2(2264, 2680), 66.0, 19.0, 112.0, 44.0], [Vector2(2254, 2686), 52.0, 14.0, 92.0, 44.0], t), 20.0)

## Winter und Nacht liegen auf einer durchgehenden Kamerafahrt: harter Schnitt, gleiche Stelle.
func _above(t: float) -> void:
	_path([Vector2(2042, 2812), 176.0, 25.0, 156.0], [Vector2(2046, 2806), 128.0, 19.0, 132.0], t)

func _winter() -> void:
	_open(WorldSetup.showcase(4), 0.42, 3.4, {"cloud": 0.35, "snow": 0.6, "wind": 0.5})
	await _take(func(t: float, _s: float) -> void: _above(t * 0.49), 8.0)

func _nacht() -> void:
	_open(WorldSetup.showcase(4), 0.742, 1.2, {"cloud": 0.35, "wind": 0.3})
	await _take(func(t: float, _s: float) -> void:
		v.fixed_day = lerpf(0.742, 0.792, t)
		_above(0.49 + t * 0.51), 8.0)

## Eigener Mauszeiger, denn der des Betriebssystems ist auf Bildern nicht zu sehen.
func _pointer() -> void:
	var l := CanvasLayer.new()
	l.layer = 120
	add_child(l)
	pointer = Node2D.new()
	l.add_child(pointer)
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 25), Vector2(5.8, 19.6), Vector2(10, 29), Vector2(14.4, 27.2), Vector2(10.3, 18), Vector2(18, 17.6)])
	var ring := PackedVector2Array(pts)
	ring.append(pts[0])
	var line := Line2D.new()
	line.points = ring
	line.width = 4.0
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.default_color = Color(0.08, 0.05, 0.03, 0.95)
	pointer.add_child(line)
	var fill := Polygon2D.new()
	fill.polygon = pts
	fill.color = Color("ffe9b8")
	pointer.add_child(fill)

func _bauen() -> void:
	await _play()
	_pointer()
	var f := Game.f()
	f.money = 12480.0
	for g in ["planks", "stone", "tools", "bricks"]:
		f.stock[g] = f.capacity
	Game.w.weather = {"cloud": 0.3, "rain": 0.0, "snow": 0.0, "fog": 0.0, "storm": 0.0, "wind": 0.4}
	Game.w.weather_t = 1e9
	v.atm.snap(Game.w.weather)
	var spots: Array = []
	for x in range(521, 548):
		if spots.size() < 5 and (spots.is_empty() or x >= spots[-1].x + 3) and w.can_place(f, "house", x, 701, 2) == "":
			spots.append(Vector2i(x, 701))
	print("Bauplaetze ", spots)
	var tools: Tools = main.hud.tools
	main.hud.build.show_cat("housing")
	tools.start("place", "house")
	tools.auto_rot = false
	tools.rot = 2
	var beat := [0.36, 0.74, 1.12, 1.50, 1.88]
	var state := {"k": 0}
	await _take(func(t: float, s: float) -> void:
		_path([Vector2(2104, 2806), 128.0, 33.0, 22.0], [Vector2(2112, 2805), 112.0, 29.0, 10.0], t)
		v.rig._place()
		var k: int = state.k
		if k < spots.size():
			var g: Vector2i = spots[k]
			var a := v.rig.cam.unproject_position(Vector3(g.x * 4.0 + 6.0, w.map.height(g.x * 4.0 + 6.0, g.y * 4.0 + 6.0), g.y * 4.0 + 6.0))
			var from: Vector2 = a + Vector2(-160, 110)
			if k > 0:
				var o: Vector2i = spots[k - 1]
				from = v.rig.cam.unproject_position(Vector3(o.x * 4.0 + 6.0, w.map.height(o.x * 4.0 + 6.0, o.y * 4.0 + 6.0), o.y * 4.0 + 6.0))
			var t0: float = beat[k - 1] + 0.06 if k > 0 else 0.0
			var u := clampf((s - t0) / (beat[k] - t0 - 0.05), 0.0, 1.0)
			pointer.position = from.lerp(a, smoothstep(0.0, 1.0, u))
			pointer.scale = Vector2.ONE * (0.86 if s > beat[k] - 0.04 else 1.0)
			tools._aim(pointer.position)
			tools.rot = 2
			if s >= beat[k]:
				tools._commit_place()
				state.k = k + 1
				state.t = s
		elif tools.active() and s > state.t + 0.12:
			tools.cancel()
			pointer.position += Vector2(3, 5)
		for b: Building in w.own(0):
			if not b.done:
				b.progress = minf(b.progress + 1.0 / FPS / 0.85, 1.0), 1.5)

func _rich() -> void:
	var f := Game.f()
	f.money = 48350.0
	f.capacity = 240.0
	var i := 0
	for g: String in DB.good_ids:
		i += 1
		f.stock[g] = float(18 + (i * 53) % 215)

func _handel() -> void:
	await _play()
	_pointer()
	_rich()
	var f := Game.f()
	var plan := [["trader", "alexandria", [["wine", 30]], [["papyrus", 20]], 1, 0.62], ["trader", "massilia", [["olive_oil", 25]], [["tin_ore", 20]], 3, 0.4], ["cog", "byzantium", [["ceramics", 20]], [["silk", 12]], 1, 0.35], ["cog", "carthago", [["tunics", 20]], [["ivory", 6]], 3, 0.7]]
	for q: Array in plan:
		w.market.add_ship(f, q[0])
		var r: Dictionary = f.routes[-1]
		w.market.command(f, {"do": "route", "id": r.id, "city": q[1], "sell": q[2], "buy": q[3]})
		r.state = q[4]
		r.len = w.market.travel_time(f, q[0], q[1])
		r.t = r.len * q[5]
		r.trips = 7
		r.earned = 640.0
		r.last = 640.0
		r.profit = 4480.0
	var win: Array = []
	var state := {"n": 0}
	await _take(func(t: float, s: float) -> void:
		_path([Vector2(2104, 2806), 150.0, 33.0, 22.0], [Vector2(2104, 2806), 140.0, 33.0, 18.0], t)
		if win.is_empty():
			main.hud.open("trade", "bricks")
			win.append(main.hud.win)
			return
		var x: WinTrade = win[0]
		var a: Vector2 = x._tiles["bricks"].get_global_rect().get_center() if x._tiles.has("bricks") else Vector2.ZERO
		if s < 0.42:
			var b: Vector2 = x._tiles["olive_oil" if x._tiles.has("olive_oil") else "wool"].get_global_rect().get_center()
			state.b = b
			pointer.position = (a + Vector2(40, 60)).lerp(b, smoothstep(0.05, 0.33, s))
		elif state.n == 0:
			state.n = 1
			x._select("wool")
		elif s < 0.75:
			var tab: Vector2 = x.body.get_child(0).get_global_rect().position + Vector2(230, 24)
			pointer.position = (state.b as Vector2).lerp(tab, smoothstep(0.46, 0.70, s))
		elif state.n == 1:
			state.n = 2
			x.tab = 1
			x._open_tab(), 0.6)

func _forschung() -> void:
	await _play()
	_rich()
	print("Fluss ", Game.f().flow)
	var f := Game.f()
	for id in ["plough", "rotation", "irrigation", "breeding", "apprentices", "workshops2", "mining", "surveying", "paved_roads", "cranes", "arches", "weights", "horrea", "census", "drill", "camp", "steel"]:
		f.techs[id] = true
	f.tech_now = "domes" if f.techs.has("opus") else "opus"
	f.tech_pts = 310.0
	var win: Array = []
	await _take(func(t: float, _s: float) -> void:
		_path([Vector2(2104, 2806), 150.0, 33.0, 22.0], [Vector2(2104, 2806), 140.0, 33.0, 18.0], t)
		f.tech_rate = 42.0
		if win.is_empty():
			main.hud.open("research")
			win.append(main.hud.win), 0.6)

func _army(fid: int, list: Array, at: Vector2, dir: float) -> Array:
	var ids := []
	for q: Array in list:
		var s := w.mil.spawn(fid, q[0], at.x + q[1] * dir, at.y + q[2])
		s.hx = dir
		s.hz = 0.0
		ids.append(s.id)
	return ids

func _schlacht() -> void:
	await _play()
	_pointer()
	v.fixed_day = 0.66
	v.fixed_season = 0.7
	Game.f().money = 9310.0
	Game.w.weather = {"cloud": 0.4, "rain": 0.0, "snow": 0.0, "fog": 0.0, "storm": 0.0, "wind": 0.5}
	Game.w.weather_t = 1e9
	v.atm.snap(Game.w.weather)
	w.dip.set_treaty(0, 1, "war", true)
	var c := Vector2(1985, 2926)
	var rows := [["legion", 0.0, -14.0], ["legion", 0.0, 0.0], ["legion", 0.0, 14.0], ["legion", 0.0, 28.0], ["auxilia", -2.0, -60.0], ["archers", -17.0, -8.0], ["archers", -17.0, 10.0], ["cavalry", -2.0, -31.0], ["cavalry", -12.0, -46.0]]
	var mine := _army(0, rows, c + Vector2(-24, 0), 1.0)
	var foes := _army(1, rows, c + Vector2(24, 0), -1.0)
	main.hud.tools.select_squads(mine)
	w.execute(0, {"do": "order", "ids": mine, "x": c.x + 14.0, "z": c.y, "attack": true})
	w.execute(1, {"do": "order", "ids": foes, "x": c.x - 14.0, "z": c.y, "attack": true})
	pointer.visible = false
	await _take(func(t: float, s: float) -> void:
		if s < 1.5:
			_path([c + Vector2(4, 0), 104.0, 27.0, -24.0], [c + Vector2(2, 0), 82.0, 22.0, -8.0], s / 1.5)
		else:
			main.hud.visible = false
			main.hud.tools.squads.clear()
			_path([c + Vector2(-2, -4), 40.0, 9.0, -18.0, 30.0], [c + Vector2(0, -1), 31.0, 8.0, 4.0, 30.0], (s - 1.5) / 1.5), 8.4)

func _see() -> void:
	_open(SaveGame.load_world("trailer"), 0.70, 1.2, {"cloud": 0.45, "wind": 0.6})
	w.dip.set_treaty(0, 1, "war", true)
	var c := Vector2(2160, 2905)
	var a := []
	for q in [["trireme", -34.0, 0.0], ["trireme", -46.0, 26.0], ["liburna", -40.0, -24.0]]:
		a.append(w.mil.spawn(0, q[0], c.x + q[1], c.y + q[2]).id)
	var b := []
	for q in [["trireme", 34.0, 6.0], ["liburna", 40.0, 30.0], ["liburna", 38.0, -20.0]]:
		b.append(w.mil.spawn(1, q[0], c.x + q[1], c.y + q[2]).id)
	w.execute(0, {"do": "order", "ids": a, "x": c.x + 20.0, "z": c.y, "attack": true})
	w.execute(1, {"do": "order", "ids": b, "x": c.x - 20.0, "z": c.y, "attack": true})
	await _take(func(t: float, _s: float) -> void:
		_path([c + Vector2(-6, -17), 92.0, 9.0, 34.0], [c + Vector2(0, -19), 74.0, 7.0, 12.0], t), 6.0)

func _logo() -> void:
	w = SaveGame.from_bytes(FileAccess.get_file_as_bytes("res://assets/maps/menu.pax"))
	_open(w, 0.735, 1.35)
	MenuScene.arrange(v)
	v.fixed_day = 0.735
	var c := MenuScene.FOCUS * 4.0
	await _take(func(t: float, _s: float) -> void:
		_path([c + Vector2(0, -10), 300.0, 10.0, 70.0, 40.0], [c + Vector2(0, -10), 270.0, 11.0, 74.0, 40.0], t), 20.0, false)
