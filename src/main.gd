class_name Main
extends Node
## Hauptprogramm: Menue mit lebender Kulisse, Laden, Partie, Rueckkehr.

const MENU_CITY := "res://assets/maps/menu.pax"

var view: WorldView
var hud: Hud
var menu: MainMenu
var ui: CanvasLayer
var _load: Loading
var _busy := false
var _menu_t := 0.0
var _mus_t := 0.0
var _cam: SubViewport
var _shown := 0.0
var flat := false                ## nur fuer Oberflaechentests: Welt nicht zeichnen

func _ready() -> void:
	get_tree().auto_accept_quit = false
	RenderingServer.set_default_clear_color(Color("120c08"))
	ui = CanvasLayer.new()
	add_child(ui)
	Net.begin.connect(_net_begin)
	Net.snapshot.connect(_net_snapshot)
	Net.closed.connect(_net_closed)
	Cfg.changed.connect(_on_cfg)
	var a := _args()
	if a.has("probe"):
		_probe(maxf(float(a.probe), 1.0))
	if a.has("load"):
		load_slot(a.load)
	elif a.has("start"):
		new_game({"mode": a.start, "map": a.get("map", "hesperia"), "difficulty": 1, "ai": int(a.get("ai", "3")), "seed": int(a.get("seed", "3")), "players": [{"name": "Marcus", "color": 0}]})
	elif not a.has("nomenu"):
		to_menu()

# ---------------------------------------------------------------- Ablauf

func _begin_load(text: String) -> void:
	_busy = true
	if _load == null or not is_instance_valid(_load) or _load.is_queued_for_deletion():
		_load = Loading.new(text)
		ui.add_child(_load)
	_load.move_to_front()
	# unter dem Ladebild muss die Welt nicht gezeichnet werden
	get_viewport().disable_3d = true
	# zwei Bilder, damit das Ladebild sicher sichtbar ist
	await get_tree().process_frame
	await get_tree().process_frame

func _end_load() -> void:
	_load.set_progress(1.0)
	if OS.has_environment("PAX_TIME"):
		print("  Welt steht: %d ms" % Time.get_ticks_msec())
	get_viewport().disable_3d = flat
	# erste Bilder der Welt noch verdeckt zeichnen, dabei entstehen die Shader
	await get_tree().process_frame
	await get_tree().process_frame
	_load.fade_out()
	_load = null
	_busy = false

func _step(x: float) -> void:
	_load.set_progress(0.35 + x * 0.6)
	if OS.has_environment("PAX_TIME"):
		print("  Laden %d %%: %d ms" % [int(x * 100.0), Time.get_ticks_msec()])
	await get_tree().process_frame

func _clear() -> void:
	for n: Node in [hud, menu, view]:
		if n and is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	hud = null
	menu = null
	view = null
	Game.detach()
	Sfx.silence()

## Rechenarbeit im Nebenfaden, das Ladebild laeuft weiter.
func _in_thread(job: Callable) -> Variant:
	var box := []
	var id := WorkerThreadPool.add_task(func() -> void: box.append(job.call()), true)
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	return box[0] if box.size() > 0 else null

func to_menu(msg := "") -> void:
	if _busy:
		return
	await _begin_load("PAX ROMANA")
	_keep_progress()
	Net.leave()
	_clear()
	_load.set_progress(0.05)
	var w: GameWorld = await _in_thread(func() -> GameWorld:
		var x: GameWorld = null
		if FileAccess.file_exists(MENU_CITY):
			x = SaveGame.from_bytes(FileAccess.get_file_as_bytes(MENU_CITY))
		return x if x else WorldSetup.showcase(4))
	_load.set_progress(0.35)
	Game.attach(w, 0)
	view = WorldView.new()
	add_child(view)
	await view.setup(w, 0, Cfg.view_preset(), _step)
	view.audible = false
	MenuScene.arrange(view)
	_menu_t = 0.0
	menu = MainMenu.new(self)
	ui.add_child(menu)
	ui.move_child(menu, 0)
	Sfx.playlist(["theme"])
	await _end_load()
	if msg == "" and Cfg.rescued:
		Cfg.rescued = false
		msg = "ui.rescued"
	if msg != "":
		menu.add_child(Dialogs.Ask.new(Loc.t(msg), Callable(), Callable(), Loc.t("ui.ok"), "-"))

func new_game(cfg: Dictionary) -> void:
	await _enter(func() -> GameWorld: return WorldSetup.create(cfg), 0)

func load_slot(slot: String) -> void:
	var head := SaveGame.read_head(slot)
	if head.is_empty():
		return
	Game.slot = "" if slot.begins_with("auto") or slot in ["exit", "quick"] else slot
	Game.title = head.get("title", "")
	var me := int(head.get("me", 0))
	await _enter(func() -> GameWorld:
		var w := SaveGame.load_world(slot)
		if w:
			# Mehrspielerstand allein fortsetzen: andere Menschen uebernimmt die KI
			for f in w.factions:
				if not f.ai and not f.npc and f.id != me and f.alive:
					w.execute_system({"do": "ai", "fid": f.id, "on": true})
		return w, me)

func _enter(maker: Callable, me: int) -> void:
	if _busy:
		return
	await _begin_load("PAX ROMANA")
	_clear()
	var fresh_menu := false
	_load.set_progress(0.05)
	var w: GameWorld = await _in_thread(maker)
	if w == null:
		fresh_menu = true
	else:
		_load.set_progress(0.35)
		await _show_world(w, me)
	await _end_load()
	if fresh_menu:
		to_menu("ui.load_failed")
		return
	_started()

func _show_world(w: GameWorld, me: int) -> void:
	Game.attach(w, me)
	view = WorldView.new()
	add_child(view)
	await view.setup(w, me, Cfg.view_preset(), _step)
	_apply_input()
	var f := Game.f()
	var hb := w.market.main_harbor(f)
	var c := Vector2(2048, 2048)
	if hb:
		c = hb.center()
	elif w.own(me).size() > 0:
		c = w.own(me)[0].center()
	view.rig.yaw = deg_to_rad(24.0)
	view.rig._yaw = view.rig.yaw
	view.rig.jump(Vector3(c.x, 0, c.y), 330.0)
	view.rig.dist = 165.0
	hud = Hud.new(self, view)
	ui.add_child(hud)
	ui.move_child(hud, 0)
	view.update(0.016, w.time, false)

func _started() -> void:
	Game.running = true
	_mus_t = 0.0
	if Net.active:
		Net.ready_to_play()
	var w := Game.w
	if w.story.on and w.time < 1.0:
		hud._on_chapter(w.story.current())
	elif w.time < 1.0:
		hud.toast(Loc.t("ui.welcome", [Game.f().name]), Ui.GOLD)
	await get_tree().create_timer(1.5).timeout
	if hud:
		take_thumb()

## Beim Verlassen den Stand sichern; "Spiel fortsetzen" macht dort weiter.
func _keep_progress() -> void:
	if hud and Game.running and Game.f() and Game.f().alive and (not Net.active or Net.hosting) and Game.w.time > 20.0:
		Game.save_to("exit", "", true)

func quit() -> void:
	_keep_progress()
	Cfg.save()
	Net.leave()
	get_tree().quit()

# ---------------------------------------------------------------- Netzspiel

func _net_begin() -> void:
	while _busy:
		await get_tree().process_frame
	await _enter(Net.build_world, Net.my_fid())

func _net_snapshot(w: GameWorld) -> void:
	while _busy:
		await get_tree().process_frame
	var cam := []
	if view and hud:
		cam = [view.rig.focus, view.rig.dist, view.rig.yaw, view.rig.pitch]
	await _begin_load(Loc.t("net.sync"))
	_clear()
	_load.set_progress(0.35)
	await _show_world(w, Net.my_fid())
	if cam.size() > 0:
		view.rig.yaw = cam[2]
		view.rig.pitch = cam[3]
		view.rig.jump(cam[0], cam[1])
	await _end_load()
	Game.running = true

func _net_closed(reason: String) -> void:
	if hud:
		to_menu(reason)

# ---------------------------------------------------------------- Laufend

func _process(dt: float) -> void:
	if view == null or view.rig == null or view.army == null or Game.w == null or _busy and hud == null and menu == null:
		return
	if menu:
		_menu_t += dt
		MenuScene.animate(view, _menu_t)
		view.update(dt, Game.w.time + _menu_t, false)
	elif hud:
		var typing := get_viewport().gui_get_focus_owner() is LineEdit
		view.update(dt, Game.sim_time(), not typing and hud.win == null)
	if not _busy:
		_shown += dt
		if _shown > 3.0:
			Cfg.safe()
			if Cfg.pace(dt) and hud:
				hud.toast(Loc.t("ui.lowered"), Ui.WARN)
	_sound(dt)

func _sound(dt: float) -> void:
	var w := Game.w
	var rig := view.rig
	var h := rig.height_above()
	var near := clampf(1.0 - h / 420.0, 0.0, 1.0)
	var f := rig._focus
	var c := Vector2i(clampi(int(f.x / 4.0), 2, 1021), clampi(int(f.z / 4.0), 2, 1021))
	var wet := 0
	var wood := 0
	for q in [[0, 0], [14, 0], [-14, 0], [0, 14], [0, -14], [28, 28], [-28, 28], [28, -28], [-28, -28]]:
		var x := clampi(c.x + q[0], 0, 1023)
		var z := clampi(c.y + q[1], 0, 1023)
		var i := z * 1024 + x
		if w.map.type[i] <= 1:
			wet += 1
		if w.map.veg[i] != 0 and w.bare[i] == 0:
			wood += 1
	var night := view.atm.night
	var rain: float = view.atm._cur.rain
	var crowd := clampf(view.people.count() / 160.0, 0.0, 1.0) * near
	Sfx.ambience({
		"sea": clampf(wet / 5.0, 0.0, 1.0) * lerpf(0.35, 0.9, near),
		"wind": clampf(0.12 + h / 900.0 + view.atm._cur.wind * 0.18, 0.0, 0.8),
		"birds": clampf(wood / 5.0, 0.15, 1.0) * near * (1.0 - night) * (1.0 - rain) * (0.35 if int(w.season()) % 4 == 3 else 1.0),
		"crickets": near * night * (1.0 - rain) * (0.0 if int(w.season()) % 4 == 3 else 0.7),
		"city": crowd * lerpf(1.0, 0.35, night),
		"rain": clampf(rain * 1.3, 0.0, 1.0),
	}, dt)
	_mus_t -= dt
	if hud and _mus_t <= 0.0:
		_mus_t = 6.0
		var fight := false
		for s in w.mil.list:
			if s.state == Squad.FIGHT and (s.fid == Game.me or w.mil.hostile(Game.me, s.fid)):
				fight = true
				break
		if fight:
			_mus_t = 40.0
			Sfx.playlist(["war"])
		elif w.is_night():
			Sfx.playlist(["night", "day2"])
		else:
			Sfx.playlist(["day1", "day2", "day3"])

## Vorschaubild fuer Spielstaende ueber eine zweite kleine Kamera, ohne Oberflaeche.
func take_thumb() -> void:
	if view == null or DisplayServer.get_name() == "headless":
		return
	if _cam == null:
		_cam = SubViewport.new()
		_cam.size = Vector2i(400, 225)
		_cam.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_cam.positional_shadow_atlas_size = 0
		add_child(_cam)
		var c := Camera3D.new()
		_cam.add_child(c)
	_cam.world_3d = get_viewport().world_3d
	var cam: Camera3D = _cam.get_child(0)
	cam.global_transform = view.rig.cam.global_transform
	cam.fov = view.rig.cam.fov
	cam.near = view.rig.cam.near
	cam.far = view.rig.cam.far
	cam.make_current()
	_cam.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if _cam and Game.w:
		var im := _cam.get_texture().get_image()
		if im and not im.is_empty():
			im.convert(Image.FORMAT_RGB8)
			Game.thumb = im

func _on_cfg(k: String) -> void:
	if view and k in ["quality", "mirror", "shadows", "grass", "people"]:
		view.apply(Cfg.view_preset())
	_apply_input()
	if hud and k == "ui_scale":
		hud._place()

func _apply_input() -> void:
	if view and view.rig:
		view.rig.pan_speed = Cfg.v.pan
		view.rig.edge_scroll = Cfg.v.edge_scroll and not Cfg.mobile
		view.rig.invert_rotate = Cfg.v.invert

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		# Android darf das Spiel im Hintergrund jederzeit beenden
		_keep_progress()
		Cfg.save()
	elif what == NOTIFICATION_APPLICATION_RESUMED and hud and not Net.active and not Game.paused:
		Game.set_pace(Game.speed, true)

## Zurueck-Taste des Telefons.
func _back() -> void:
	if _busy:
		return
	if menu:
		if not menu.back():
			menu.add_child(Dialogs.Ask.new(Loc.t("ui.quit_ask"), quit))
	elif hud:
		if hud.win:
			hud.win.close()
		elif hud.tools.active():
			hud.tools.cancel()
		elif hud.build.cat != "":
			hud.build.show_cat("")
		elif hud.inspector.visible:
			hud.tools.select(null)
		else:
			hud.pause_menu()

## Fehlersuche auf fremden Geraeten: alle n Sekunden Kennwerte ins Protokoll und ein Bild nach user://.
## Zaehlt echte Zeit, denn die Engine kuerzt sehr lange Bilder.
func _probe(n: float) -> void:
	print("PAX: %s, %s, %s, OpenGL %s" % [OS.get_name(), OS.get_model_name(), RenderingServer.get_video_adapter_name(), Inst.gl])
	for k in 60:
		var t := Time.get_ticks_msec()
		var f := Engine.get_frames_drawn()
		while Time.get_ticks_msec() - t < n * 1000.0:
			await get_tree().process_frame
		print("PAX: Bild %d nach %d s, %.2f Bilder/s, Menue %s, Partie %s, Aufloesung %.2f, %d MB" % [k, Time.get_ticks_msec() / 1000, (Engine.get_frames_drawn() - f) * 1000.0 / (Time.get_ticks_msec() - t), menu != null, hud != null, get_window().scaling_3d_scale, OS.get_static_memory_usage() / 1048576])
		if DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png("user://probe_%d.png" % k)

## Startwerte von der Befehlszeile (Entwicklung und Tests): -- start=endless map=hesperia | load=<Platz> | nomenu=1 | probe=<Sekunden>
func _args() -> Dictionary:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		if kv.size() == 2:
			a[kv[0]] = kv[1]
	return a
