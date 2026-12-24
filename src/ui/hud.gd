class_name Hud
extends Control
## Spieloberflaeche: setzt Leisten, Tafeln, Fenster und Gespraeche zusammen.

const SIDE := [["people", "people"], ["trade", "trade"], ["research", "research"], ["diplomacy", "diplomacy"], ["army", "military"], ["goals", "wreath"], ["stats", "stats"]]

const HOLDS := ["pause", "saves", "settings", "help"]     ## diese Fenster halten das Einzelspiel an

var main: Node
var view: WorldView
var tools: Tools
var overlay: Overlay
var top: TopBar
var build: BuildBar
var notes: Notes
var inspector: Inspector
var army: ArmyBar
var mini: Minimap
var win: Win
var _switching := false
var _mini_box: PanelContainer
var _side: VBoxContainer
var _side_btn := {}
var _badge := {}
var _modal: Control
var _toast: Label
var _toast_t := 0.0
var _net: Label
var _fps: Label
var _chat: LineEdit
var _t := 0.0
var _phase := 0
var _talks: Array = []
var _talking := false
var _ended := false

func _init(m: Node, v: WorldView) -> void:
	main = m
	view = v
	name = "Hud"
	theme = Ui.theme()
	Ui.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	tools = Tools.new()
	add_child(tools)
	tools.setup(view)
	overlay = Overlay.new(self)
	add_child(overlay)
	notes = Notes.new(self)
	add_child(notes)
	build = BuildBar.new(self)
	add_child(build)
	army = ArmyBar.new(self)
	add_child(army)
	inspector = Inspector.new(self)
	add_child(inspector)
	_side = Ui.vbox(5)
	add_child(_side)
	for s in SIDE:
		var b := Ui.round_btn(s[1], func() -> void: open(s[0]), 62, {"tip": Loc.t("win." + s[0])})
		_side.add_child(b)
		_side_btn[s[0]] = b
		var d := Label.new()
		d.add_theme_stylebox_override("normal", Frame9.make("halo", 0, Color(1, 1, 1, 0)))
		d.add_theme_font_override("font", Ui.bold)
		d.add_theme_font_size_override("font_size", 20)
		d.add_theme_color_override("font_color", Color("ffdf8a"))
		Ui.ring_text(d, Color("7a1f14"), 14)
		d.position = Vector2(44, -6)
		d.visible = false
		b.add_child(d)
		_badge[s[0]] = d
	_mini_box = Ui.panel("box", 7)
	_mini_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_mini_box)
	mini = Minimap.new(self)
	_mini_box.add_child(mini)
	var mb := Ui.hbox(6)
	mb.name = "MiniButtons"
	add_child(mb)
	mb.add_child(Ui.round_btn("home", _home, 46, {"tip": Loc.t("ui.go_home")}))
	mb.add_child(Ui.round_btn("zoom", func() -> void: mini.zoom = 1.0 if mini.zoom > 1.0 else 3.2, 46, {"tip": Loc.t("ui.map_zoom")}))
	mb.add_child(Ui.round_btn("rotate", func() -> void: view.rig.rotate_by(PI * 0.25), 46, {"tip": Loc.t("ui.cam_rotate")}))
	top = TopBar.new(self)
	add_child(top)
	_toast = Ui.ring_text(Ui.label("", 24, Ui.TEXT, Ui.bold), Color(0, 0, 0, 0.85), 9)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	_net = Ui.ring_text(Ui.title("", 24), Color(0, 0, 0, 0.85), 9)
	_net.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_net)
	_fps = Ui.ring_text(Ui.label("", 16, Ui.DIM), Color(0, 0, 0, 0.7), 5)
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fps)
	_modal = Control.new()
	_modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.fill(_modal)
	add_child(_modal)
	tools.picked.connect(func(x: Variant) -> void:
		inspector.show_item(x)
		_place())
	tools.menu_wanted.connect(pause_menu)
	tools.army_changed.connect(_place)
	Game.refused.connect(_on_refused)
	Game.saved.connect(_on_saved)
	Net.chat.connect(_on_chat)
	var w := Game.w
	w.story.chapter_started.connect(_on_chapter)
	w.story.chapter_done.connect(_on_chapter_done)
	w.ended.connect(_on_ended)
	resized.connect(_place)
	_place()
	_refresh()

func _exit_tree() -> void:
	for c in [[Game.refused, _on_refused], [Game.saved, _on_saved], [Net.chat, _on_chat]]:
		if c[0].is_connected(c[1]):
			c[0].disconnect(c[1])

# ---------------------------------------------------------------- Anordnung

func _place() -> void:
	if top == null or size.x < 10.0:
		return
	var i := Ui.insets(self)
	var w := size.x
	var h := size.y
	top.position = Vector2.ZERO
	top.size = Vector2(w, 0)
	var ts: StyleBox = top.get_theme_stylebox("panel")
	ts.content_margin_left = 8 + i.x
	ts.content_margin_right = 8 + i.z
	ts.content_margin_top = 4 + i.y
	var ty := top.get_combined_minimum_size().y - 4.0
	var ms := 206.0
	_mini_box.position = Vector2(i.x + 4, h - ms - 4 - i.w)
	_mini_box.size = Vector2(ms, ms)
	var mb: Control = get_node("MiniButtons")
	mb.position = Vector2(i.x + 14, h - ms - 62 - i.w)
	build.position = Vector2(i.x + ms + 2, 0)
	build.size = Vector2(w - i.x - i.z - ms - 2, h - i.w)
	notes.position = Vector2(i.x + 8, ty + 6)
	notes.size = Vector2(316, 0)
	notes.limit = clampi(int((h - ms - 62 - ty - 240.0) / 58.0), 2, Notes.MAX)
	_side.position = Vector2(w - i.z - 68, ty + 6)
	build.set_gap(72 if ty + 6 + _side.get_combined_minimum_size().y > h - i.w - 250.0 else 0)
	inspector.position = Vector2(w - i.z - 76 - 384, ty + 6)
	inspector.size = Vector2(384, minf(h - ty - 92 - i.w, 640.0))
	army.reset_size()
	army.position = Vector2(i.x + ms + 60, h - i.w - 88 - army.get_combined_minimum_size().y)
	_toast.position = Vector2(0, ty + 26)
	_toast.size = Vector2(w, 40)
	_net.position = Vector2(0, h * 0.42)
	_net.size = Vector2(w, 40)
	_fps.position = Vector2(w - i.z - 210, h - 104 - i.w)

func tool_changed(on: bool) -> void:
	if on and win:
		_switching = true
		win.close()
		_switching = false
	get_node("MiniButtons").visible = not on

func close_inspector() -> void:
	if tools.sel or tools.sel_walker:
		tools.select(null)

# ---------------------------------------------------------------- Fenster

func open(id: String, arg: Variant = null) -> void:
	var was := win.id if win else ""
	if win:
		_switching = true
		win.close()
		_switching = false
		win = null
	if was == id and arg == null:
		return
	if tools.active():
		tools.cancel()
	var x: Win = null
	match id:
		"people": x = WinPeople.new()
		"trade": x = WinTrade.new(arg)
		"research": x = WinResearch.new()
		"diplomacy": x = WinDiplomacy.new(arg)
		"army": x = WinArmy.new()
		"goals": x = WinGoals.new()
		"stats": x = WinStats.new()
		"help": x = WinHelp.new()
		"settings": x = WinSettings.new()
		"saves":
			x = WinSaves.new(arg == "save")
			x.chosen.connect(func(s: String) -> void: main.load_slot(s))
	if x:
		show_win(x, id)
		if was == "pause":
			# Unterfenster des Pausemenues fuehren dorthin zurueck
			x.closed.connect(func() -> void:
				if not _switching and win == null:
					pause_menu())

func show_win(x: Win, id: String) -> void:
	x.hud = self
	x.id = id
	win = x
	if id in HOLDS:
		Game.hold += 1
		x.tree_exited.connect(func() -> void: Game.hold = maxi(Game.hold - 1, 0))
	x.closed.connect(func() -> void:
		if win == x:
			win = null)
	_modal.add_child(x)
	Sfx.play("open", -8.0)

func pause_menu() -> void:
	if win:
		win.close()
		win = null
		return
	main.take_thumb()
	show_win(WinPause.new(), "pause")

func confirm(text: String, yes: Callable) -> void:
	_modal.add_child(Dialogs.Ask.new(text, yes))

func toast(text: String, col := Ui.TEXT) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", col)
	_toast.modulate.a = 1.0
	_toast_t = 2.6

func _home() -> void:
	var hb := Game.w.market.main_harbor(Game.f())
	if hb:
		view.rig.fly_to(Vector3(hb.center().x, 0, hb.center().y), clampf(view.rig.dist, 110.0, 240.0))

# ---------------------------------------------------------------- Ereignisse

func _on_refused(err: String, _c: Dictionary) -> void:
	toast(Loc.t(err), Ui.BAD if err.begins_with("err.") else Ui.WARN)
	Sfx.play("error", -7.0, 0.2)

func _on_saved(slot: String, ok: bool) -> void:
	toast(Loc.t(("ui.autosaved" if slot.begins_with("auto") else "ui.saved") if ok else "ui.save_failed"), Ui.GOOD if ok else Ui.BAD)

func _on_chat(who: String, text: String) -> void:
	if who == "":
		notes.push("chat", Loc.t("net.left", [text]))
	else:
		notes.push("chat", "%s: %s" % [who, text])
		Sfx.play("chime", -10.0, 0.5)

func _lines(l: Array) -> Array:
	var r := []
	for x: Array in l:
		r.append([x[0], Loc.t(x[1], {"n": Game.f().name})])
	return r

func _on_chapter(ch: Dictionary) -> void:
	if ch.get("talk", []).size() > 0:
		talk(_lines(ch.talk), Loc.t(ch.title))
	notes.goals()

func _on_chapter_done(ch: Dictionary) -> void:
	Sfx.stinger("fanfare")
	var r := PackedStringArray()
	for g: String in ch.get("reward", {}):
		r.append("+%s %s" % [Loc.num(ch.reward[g]), Loc.t("ui.money") if g == "money" else (Loc.t("ui.fame") if g == "fame" else Loc.good(g))])
	notes.push("quest", Loc.t("ui.chapter_done", [Loc.t(ch.title)]) + (("\n" + ", ".join(r)) if r.size() > 0 else ""))
	if ch.get("end", []).size() > 0:
		talk(_lines(ch.end))
	if ch.get("next", "") == "" and Game.w.cfg.get("mode", "") == "campaign":
		_ended = true
		talk([], "", func() -> void: finale(true, Loc.t("ui.campaign_won")))

## Gespraeche laufen nacheinander und halten das Einzelspiel an.
func talk(lines: Array, title := "", after := Callable()) -> void:
	_talks.append([lines, title, after])
	if not _talking:
		_next_talk()

func _next_talk() -> void:
	if _talks.is_empty():
		_talking = false
		return
	_talking = true
	var t: Array = _talks.pop_front()
	if t[0].is_empty():
		if t[2].is_valid():
			t[2].call()
		_next_talk()
		return
	if tools.active():
		tools.cancel()
	Game.hold += 1
	_modal.add_child(Dialogs.Talk.new(t[0], func() -> void:
		Game.hold = maxi(Game.hold - 1, 0)
		if t[2].is_valid():
			t[2].call()
		_next_talk(), t[1]))

func _on_ended(fid: int, won: bool) -> void:
	if _ended or fid != Game.me:
		return
	_ended = true
	finale(won, Loc.t("ui.win_text" if won else "ui.lose_text"))

func finale(won: bool, text: String) -> void:
	var f := Game.f()
	var w := Game.w
	Sfx.stinger("fanfare" if won else "defeat")
	_modal.add_child(Dialogs.Finale.new(self, won, text, [
		[Loc.t("ui.year"), str(w.year())], [Loc.t("ui.inhabitants"), Loc.num(f.total_pop())], [Loc.t("ui.money"), Loc.num(f.money)],
		[Loc.t("ui.fame"), Loc.num(f.fame)], [Loc.t("ui.rank"), Loc.t("rank.%d" % f.rank)], [Loc.t("ui.playtime"), Ui.time(w.time)]]))

# ---------------------------------------------------------------- Laufend

func _process(dt: float) -> void:
	_t += dt
	# alle halbe Sekunde, die Leisten reihum in verschiedenen Bildern
	if _t >= 0.5 / 6.0:
		_t = 0.0
		_phase = (_phase + 1) % 6
		_refresh(_phase)
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)

## Leisten auffrischen; phase waehlt eine davon, -1 alle.
func _refresh(phase := -1) -> void:
	var f := Game.f()
	if f == null:
		return
	if phase >= 0 and phase < 5:
		[top, notes, build, inspector, army][phase].refresh()
		return
	if phase < 0:
		for x in [top, notes, build, inspector, army]:
			x.refresh()
	_set_badge("diplomacy", str(f.offers.size()) if f.offers.size() > 0 else "")
	_set_badge("research", "!" if f.tech_now == "" and f.tech_rate > 0.0 and f.techs.size() < DB.research.size() else "")
	var idle := 0
	for r: Dictionary in f.routes:
		if r.city == "":
			idle += 1
	_set_badge("trade", str(idle) if idle > 0 else "")
	var hungry := false
	for t in 5:
		if f.pop[t] > 0 and f.happy[t] < 35.0:
			hungry = true
	_set_badge("people", "!" if hungry else "")
	_net.text = ""
	if Net.active and Net.waiting:
		_net.text = Loc.t("net.waiting")
	elif Game.paused:
		_net.text = Loc.t("ui.paused")
	_fps.visible = Cfg.v.show_fps
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()

func _set_badge(id: String, text: String) -> void:
	_badge[id].text = text
	_badge[id].visible = text != ""

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or _talking:
		return
	match e.keycode:
		KEY_SPACE:
			if Game.can_pace():
				Game.set_pace(Game.speed, not Game.paused)
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			_step_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_step_speed(-1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
			var c: String = DB.CATS[e.keycode - KEY_1]
			build.show_cat("" if build.cat == c else c)
		KEY_B:
			build.show_cat("" if build.cat != "" else "infra")
		KEY_H, KEY_HOME:
			_home()
		KEY_F1: open("help")
		KEY_F2: open("people")
		KEY_F3: open("trade")
		KEY_F4: open("research")
		KEY_F6: open("diplomacy")
		KEY_F7: open("army")
		KEY_F8: open("goals")
		KEY_F5:
			main.take_thumb()
			Game.save_to("quick", Loc.t("ui.quicksave"))
		KEY_F9:
			if SaveGame.read_head("quick").size() > 0 and not Net.active:
				confirm(Loc.t("ui.quickload_ask"), func() -> void: main.load_slot("quick"))
		KEY_T:
			if Net.active:
				chat_input()
		_:
			return
	get_viewport().set_input_as_handled()

func _step_speed(d: int) -> void:
	if Game.can_pace():
		var i := clampi(Game.SPEEDS.find(Game.speed) + d, 0, Game.SPEEDS.size() - 1)
		Game.set_pace(Game.SPEEDS[i], false)

func chat_input() -> void:
	if _chat:
		return
	_chat = LineEdit.new()
	_chat.placeholder_text = Loc.t("net.chat_hint")
	_chat.max_length = 160
	_chat.position = Vector2(size.x * 0.5 - 300, 90)
	_chat.size = Vector2(600, 54)
	add_child(_chat)
	view.rig.enabled = false
	_chat.grab_focus()
	var fin := func() -> void:
		if _chat:
			_chat.queue_free()
			_chat = null
			view.rig.enabled = true
	_chat.text_submitted.connect(func(s: String) -> void:
		Net.say(s)
		fin.call())
	_chat.focus_exited.connect(fin)
