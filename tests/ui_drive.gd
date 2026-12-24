extends Node
## Bedient das echte Hauptprogramm per Skript und macht Bilder.
## -- do="wait:60,shot:menu,new:endless:hesperia:6,open:trade,shot:trade" dir=/pfad touch=1
## lazy=1 zeichnet die Welt nur fuer Bilder, no3d=1 nie (ohne Grafikkarte viel schneller).
## Befehle: wait:N (Bilder) | shot:NAME | new:MODUS:KARTE[:MINUTEN] | show (Kulissenstadt als Partie) | open:FENSTER[:ARG] | mwin:new|campaign|multi|saves|settings|help
##   close | cat:RUBRIK | place:TYP | tool:NAME | sel:TYP | tap:x:y | drag:x1:y1:x2:y2 | key:NAME | cam:dist:pitch:yaw | on:TYP | day:x | season:x | run:SEKUNDEN | save | load | menu | money:N | talk_off | lang:0|1

var main: Main
var _dir := ""
var _i := 0
var _fails := 0

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	_dir = _arg("dir", "user://")
	if _arg("lang", "") != "":
		Loc.lang = int(_arg("lang", "0"))
	if _arg("mobile", "0") == "1":
		Cfg.mobile = true
	for kv in _arg("cfg", "").split(";", false):
		Cfg.v[kv.get_slice("=", 0)] = str_to_var(kv.get_slice("=", 1))
	Cfg.apply_all()
	main = load("res://src/main.tscn").instantiate()
	main.flat = _arg("no3d", "0") == "1" or _arg("lazy", "0") == "1"
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await _idle()
	var t := Time.get_ticks_msec()
	print("Menue bereit nach %d ms" % t)
	for c in _arg("do", "").split(",", false):
		var a := c.split(":")
		t = Time.get_ticks_msec()
		await _run(a)
		if Time.get_ticks_msec() - t > 1500:
			print("%s: %d ms" % [c, Time.get_ticks_msec() - t])
	print("FERTIG, Fehler: %d" % _fails)
	get_tree().quit(_fails)

func _idle() -> void:
	await get_tree().process_frame
	while main._busy or (main.view == null and _arg("nomenu", "0") == "0"):
		await get_tree().process_frame
	await _frames(1)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _touch(p: Vector2, on: bool, idx := 0) -> void:
	if main.hud:
		main.hud.tools.tap_ms = 1000000      # ohne Grafikkarte dauert ein Bild Sekunden
	if _arg("touch", "0") == "1":
		var e := InputEventScreenTouch.new()
		e.index = idx
		e.position = _px(p)
		e.pressed = on
		Input.parse_input_event(e)
	else:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = _px(p)
		e.global_position = e.position
		e.pressed = on
		Input.parse_input_event(e)

func _move(p: Vector2, rel: Vector2, idx := 0) -> void:
	if _arg("touch", "0") == "1":
		var e := InputEventScreenDrag.new()
		e.index = idx
		e.position = _px(p)
		e.relative = rel * _scale()
		Input.parse_input_event(e)
	else:
		var e := InputEventMouseMotion.new()
		e.position = _px(p)
		e.global_position = e.position
		e.relative = rel * _scale()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(e)

## UI-Koordinaten -> Fensterpixel
func _scale() -> float:
	return float(get_window().size.x) / get_viewport().get_visible_rect().size.x

func _px(p: Vector2) -> Vector2:
	return p * _scale()

func _run(a: PackedStringArray) -> void:
	var w := Game.w
	match a[0]:
		"wait":
			await _frames(int(a[1]))
		"idle":
			await _idle()
		"shot":
			if _arg("lazy", "0") == "1":
				get_viewport().disable_3d = false
				await _frames(2)
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.save_png("%s/%s.png" % [_dir, a[1]])
			if _arg("lazy", "0") == "1":
				get_viewport().disable_3d = true
		"new":
			var cfg := {"mode": a[1], "map": a[2], "difficulty": 1, "ai": int(_arg("ai", "3")), "seed": 3, "players": [{"name": "Marcus Silva", "color": 0}]}
			if a.size() > 3 and float(a[3]) > 0.0:
				var x := WorldSetup.create(cfg)
				var bot: Object = load("res://tests/bot.gd").new(x)
				for i in int(float(a[3]) * 300.0):
					x.tick()
					bot.step()
				SaveGame.write("test_ui", x, "Testlauf", null)
				await main.load_slot("test_ui")
				SaveGame.erase("test_ui")
			else:
				await main.new_game(cfg)
			await _idle()
		"show":
			var x := WorldSetup.showcase(4)
			x.cfg.mode = "endless"
			SaveGame.write("test_ui", x, "Testlauf", null)
			await main.load_slot("test_ui")
			SaveGame.erase("test_ui")
			await _idle()
		"open":
			main.hud.open(a[1], (int(a[2]) if a[2].is_valid_int() else a[2]) if a.size() > 2 else null)
			await _frames(3)
		"mwin":
			main.menu.open({"new": func() -> Win: return WinNew.new(), "campaign": func() -> Win: return WinCampaign.new(), "multi": func() -> Win: return WinLobby.new(), "saves": func() -> Win: return WinSaves.new(), "settings": func() -> Win: return WinSettings.new(), "help": func() -> Win: return WinHelp.new()}[a[1]].call())
			await _frames(3)
		"tab":
			var x: Win = main.hud.win if main.hud else main.menu.win
			x.set("tab", int(a[1]))
			x._open()
			await _frames(3)
		"close":
			if main.hud and main.hud.win:
				main.hud.win.close()
			elif main.menu and main.menu.win:
				main.menu.win.close()
		"cat":
			main.hud.build.show_cat(a[1])
		"place":
			main.hud.build._choose(a[1])
		"cancel":
			main.hud.tools.cancel()
		"tool":
			main.hud.tools.start(a[1], a[2] if a.size() > 2 else "")
		"sel":
			for b in w.own(Game.me):
				if b.type == a[1]:
					main.hud.tools.select(b)
					break
			await _frames(3)
		"on":
			for b in w.own(Game.me):
				if b.type == a[1]:
					main.view.rig.jump(Vector3(b.center().x, 0, b.center().y), main.view.rig.dist)
					break
		"cam":
			var r := main.view.rig
			r.dist = float(a[1])
			r.pitch = deg_to_rad(float(a[2]))
			r.yaw = deg_to_rad(float(a[3]))
			r._pitch = r.pitch
			r._yaw = r.yaw
			r.jump(r.focus, r.dist)
		"state":
			print("Rubrik ", main.hud.build.cat, " Werkzeug ", main.hud.tools.mode, "/", main.hud.tools.type, " Fenster ", main.hud.win.id if main.hud.win else "-", " Rect ", get_viewport().get_visible_rect().size, " Zelle ", main.hud.tools.cell, " Fehler '", main.hud.tools.err, "' Vorschau ", main.hud.tools.ghost._mi.visible, " ", main.hud.tools.ghost._mi.global_position, " ", main.hud.tools.ghost._model, " Blick ", main.view.rig.focus)
		"who":
			_under(main.ui, Vector2(float(a[1]), float(a[2])), "")
		"btn":
			# btn:SCHLUESSEL - oberster sichtbarer Knopf mit diesem Text oder Hinweis
			var b := _find_btn(get_tree().root, Loc.t(a[1]))
			if b == null:
				print("Knopf fehlt: ", a[1])
				_fails += 1
				return
			await _tap_at(b.get_global_rect().get_center())
		"wtap":
			await _tap_at(_cell(int(a[1]), int(a[2])))
		"wdrag":
			await _drag_to(_cell(int(a[1]), int(a[2])), _cell(int(a[3]), int(a[4])))
		"build":
			# build:TYP[:ANZAHL] - ganzer Ablauf: Rubrik, Karte, Bauplatz antippen, bestaetigen
			for i in (int(a[2]) if a.size() > 2 else 1):
				await _build(a[1])
		"path":
			# path:ART:TYP - Weg vom Tor des letzten Gebaeudes TYP zum naechsten Wegstueck
			await _path(a[1], a[2])
		"goto":
			for b: Building in w.own(Game.me):
				if b.type == a[1]:
					main.view.rig.jump(Vector3(b.center().x, 0, b.center().y), 110.0)
			await _frames(2)
		"btap":
			# btap:TYP - letztes eigenes Gebaeude dieser Art antippen
			var b := _last(a[1])
			if b:
				main.view.rig.jump(Vector3(b.center().x, 0, b.center().y), 110.0)
				await _frames(2)
				await _tap_at(main.view.rig.cam.unproject_position(b.pos3() + Vector3(0, 2.5, 0)))
		"tap":
			var p := Vector2(float(a[1]), float(a[2]))
			_touch(p, true)
			await _frames(2)
			_touch(p, false)
			await _frames(3)
		"drag":
			await _drag_to(Vector2(float(a[1]), float(a[2])), Vector2(float(a[3]), float(a[4])))
		"key":
			var e := InputEventKey.new()
			e.keycode = OS.find_keycode_from_string(a[1])
			e.physical_keycode = e.keycode
			e.pressed = true
			Input.parse_input_event(e)
			await _frames(2)
		"day":
			main.view.fixed_day = float(a[1])
		"season":
			main.view.fixed_season = float(a[1])
		"weather":
			for i in range(1, a.size(), 2):
				w.weather[a[i]] = float(a[i + 1])
			w.weather_t = 1e9
			main.view.atm.snap(w.weather)
		"run":
			for i in int(float(a[1]) * 5.0):
				w.tick()
			await _frames(2)
		"money":
			Game.f().money = float(a[1])
		"army":
			var hb := w.market.main_harbor(Game.f())
			var q := w.mil.nav.front(hb, -60.0)
			for t in ["legion", "archers", "cavalry", "auxilia"]:
				w.mil.spawn(Game.me, t, q.x, q.y)
				q.x += 20.0
			await _frames(3)
		"all":
			main.hud.tools.select_squads(w.mil.of(Game.me).map(func(s: Squad) -> int: return s.id))
			await _frames(3)
		"save":
			Game.save_to("test_ui", "Testlauf", true)
			await _frames(3)
		"load":
			await main.load_slot("test_ui")
			await _idle()
		"menu":
			await main.to_menu()
			await _idle()
		"talk_off":
			for c in main.hud._modal.get_children():
				if c is Dialogs.Talk:
					c._finish() if c.has_method("_finish") else c.queue_free()
			await _frames(3)
		"lang":
			Cfg.v.lang = int(a[1])
			Loc.set_lang(int(a[1]))
			await _frames(3)
		"expect":
			# expect:buildings:>:5
			var v: float = 0.0
			match a[1]:
				"buildings": v = w.own(Game.me).size()
				"money": v = Game.f().money
				"pop": v = Game.f().total_pop()
				"roads": v = w.road.size() - w.road.count(0)
				"hold": v = Game.hold
				"time": v = w.time
				"saves": v = SaveGame.list().size()
				"win": v = 1.0 if main.hud.win and main.hud.win.id == a[4] else 0.0
				"sel": v = 1.0 if main.hud.tools.sel and main.hud.tools.sel.type == a[4] else 0.0
				"squads": v = main.hud.tools.squads.size()
				_: v = w.count(Game.me, a[1])
			var ok: bool = {">": v > float(a[3]), "<": v < float(a[3]), "=": v == float(a[3])}[a[2]]
			print("expect %s = %s %s" % [":".join(a.slice(1)), v, "ok" if ok else "FEHLER"])
			if not ok:
				_fails += 1
		"print":
			var f := Game.f()
			print("Zeit %.0f Geld %.0f Einwohner %d Gebaeude %d Werkzeug %s Auswahl %s" % [w.time, f.money, f.total_pop(), w.own(Game.me).size(), main.hud.tools.mode if main.hud else "-", str(main.hud.tools.sel) if main.hud else "-"])
		_:
			print("unbekannt: ", a)

## Alle Bedienflaechen unter einem Punkt, in Zeichenreihenfolge.
func _under(n: Node, p: Vector2, pre: String) -> void:
	for c in n.get_children():
		if c is Control and not c.visible:
			continue
		if c is Control and c.get_global_rect().has_point(p) and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			print("   %s%s %s %s Filter %d %s" % [pre, c.get_class(), c.name, c.get_global_rect(), c.mouse_filter, c.get_script().resource_path.get_file() if c.get_script() else ""])
		_under(c, p, pre + " ")

func _tap_at(p: Vector2) -> void:
	_move(p, Vector2.ONE)
	_touch(p, true)
	await _frames(2)
	_touch(p, false)
	await _frames(3)

func _drag_to(p: Vector2, q: Vector2) -> void:
	_touch(p, true)
	await _frames(2)
	for i in 10:
		_move(p.lerp(q, (i + 1) / 10.0), (q - p) / 10.0)
		await _frames(1)
	await _frames(2)
	_touch(q, false)
	await _frames(3)

func _cell(x: int, z: int) -> Vector2:
	return main.view.rig.cam.unproject_position(Vector3(x * 4.0 + 2.0, Game.w.map.height(x * 4.0 + 2.0, z * 4.0 + 2.0), z * 4.0 + 2.0))

func _find_btn(n: Node, text: String) -> Button:
	var kids := n.get_children()
	kids.reverse()
	for c in kids:
		if c is CanvasItem and not c.visible:
			continue
		var x := _find_btn(c, text)
		if x:
			return x
		if c is Button and (c.text == text or c.tooltip_text == text) and not c.disabled:
			return c
	return null

func _last(type: String) -> Building:
	var r: Building = null
	for b: Building in Game.w.own(Game.me):
		if b.type == type:
			r = b
	return r

func _build(type: String) -> void:
	var w := Game.w
	var hud: Hud = main.hud
	var n := w.own(Game.me).size()
	var hb := w.market.main_harbor(Game.f())
	var c := hb.center() / 4.0
	var q := {}
	for r in [14, 30, 60, 110]:
		q = w.find_near(Game.f(), type, int(c.x), int(c.y) - 8, 0, r, true)
		if not q.is_empty():
			break
	if q.is_empty():
		print("Kein Platz fuer ", type)
		_fails += 1
		return
	var d: Dictionary = DB.buildings[type]
	main.view.rig.jump(Vector3(q.x + d.w * 0.5, 0, q.z + d.d * 0.5) * 4.0, 110.0)
	await _frames(2)
	hud.build.show_cat(d.cat)
	await _frames(2)
	if not hud.build._cards.has(type):
		print("Karte fehlt: ", type)
		_fails += 1
		return
	var card: Button = hud.build._cards[type][0]
	var sc: ScrollContainer = hud.build._row.get_parent()
	sc.ensure_control_visible(card)
	await _frames(2)
	await _tap_at(card.get_global_rect().get_center())
	if d.kind in ["road", "aqueduct", "wall"]:
		return
	await _tap_at(_cell(q.x + d.w / 2, q.z + d.d / 2))
	if hud.tools.touch and hud.tools.active():
		await _run(PackedStringArray(["btn", "ui.confirm"]))
	hud.tools.cancel()
	await _frames(1)
	var ok := w.own(Game.me).size() == n + 1
	print("Bau %s: %s" % [type, "ok" if ok else "FEHLER " + hud.tools.err])
	if not ok:
		_fails += 1

func _path(kind: String, type: String) -> void:
	var w := Game.w
	var b := _last(type)
	var d := b.door_cell()
	var best := Vector2i(-1, -1)
	for z in range(-40, 41):
		for x in range(-40, 41):
			var q := d + Vector2i(x, z)
			if q.x > 0 and q.y > 0 and q.x < MapData.SIZE and q.y < MapData.SIZE and w.road[q.y * MapData.SIZE + q.x] != 0 and w.map.region[q.y * MapData.SIZE + q.x] == w.map.region[d.y * MapData.SIZE + d.x]:
				if best.x < 0 or (q - d).length_squared() < (best - d).length_squared():
					best = q
	if best.x < 0:
		print("kein Weg in der Naehe von ", type)
		_fails += 1
		return
	var m := (Vector2(best + d) * 0.5 + Vector2(0.5, 0.5)) * 4.0
	main.view.rig.jump(Vector3(m.x, 0, m.y), 100.0 + (best - d).length() * 6.0)
	await _frames(2)
	await _build(kind)
	await _drag_to(_cell(d.x, d.y), _cell(best.x, best.y))
	var n := w.road.count(0)
	if main.hud.tools.touch:
		await _run(PackedStringArray(["btn", "ui.confirm"]))
	main.hud.tools.cancel()
	await _frames(2)
	print("Weg %s von %s nach %s: %s (Zellen %d)" % [kind, d, best, "ok" if w.road[d.y * MapData.SIZE + d.x] != 0 else "FEHLER", n - w.road.count(0)])
	if w.road[d.y * MapData.SIZE + d.x] == 0:
		_fails += 1
		for z in range(mini(d.y, best.y) - 4, maxi(d.y, best.y) + 5):
			var l := ""
			for x in range(mini(d.x, best.x) - 6, maxi(d.x, best.x) + 7):
				var i := z * MapData.SIZE + x
				l += "D" if Vector2i(x, z) == d else ("Z" if Vector2i(x, z) == best else ("#" if w.occ[i] != 0 else ("=" if w.road[i] != 0 else ("~" if w.map.is_water(x, z) else "."))))
			print("   ", l)
