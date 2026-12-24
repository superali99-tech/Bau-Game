class_name Notes
extends VBoxContainer
## Linke Spalte: Ziele des Kapitels, Auftrag und Meldungen.

const SYM := {"alert": "fire", "trade": "trade", "diplomacy": "diplomacy", "research": "research", "quest": "goal", "build": "cat_public", "unlock": "lock", "military": "military", "rank": "wreath", "info": "info", "chat": "chat"}
const LIFE := {"alert": 18.0, "quest": 16.0, "diplomacy": 16.0, "chat": 20.0}
const MAX := 5

var hud: Hud
var _goals: PanelContainer
var _goal_box: VBoxContainer
var _quest: PanelContainer
var _quest_key := ""
var _quest_time: Label
var _quest_btn: Button
var _list: VBoxContainer
var _open := true
var limit := MAX

func _init(h: Hud) -> void:
	hud = h
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = 316
	_goals = Ui.panel("box", [12, 8, 12, 9])
	_goals.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_goals)
	_goal_box = Ui.vbox(3)
	_goals.add_child(_goal_box)
	_quest = Ui.panel("box", [12, 8, 12, 9])
	_quest.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_quest)
	_list = Ui.vbox(5)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list)
	Game.w.note.connect(_on_note)
	Game.w.story.goals_changed.connect(goals)
	goals()

func goals() -> void:
	Ui.clear(_goal_box)
	var s := Game.w.story
	_goals.visible = s.on
	if not s.on:
		return
	var ch := s.current()
	var head := Ui.tile(Vector2(0, 34), func() -> void:
		_open = not _open
		goals(), "slot", 0)
	for q in ["normal", "hover", "pressed", "hover_pressed"]:
		head.add_theme_stylebox_override(q, StyleBoxEmpty.new())
	var hh := Ui.hbox(8)
	head.get_child(0).add_child(hh)
	hh.add_child(Ui.icon(Icons.sym("wreath"), 26, Ui.GOLD))
	var t := Ui.title(Loc.t(ch.title), 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hh.add_child(t)
	hh.add_child(Ui.icon(Icons.sym("up" if _open else "down"), 18, Ui.DIM))
	Ui.passive(head)
	_goal_box.add_child(head)
	if not _open:
		return
	var goals_: Array = ch.get("goals", [])
	for i in goals_.size():
		var g: Dictionary = goals_[i]
		var p: Array = s.progress[i] if i < s.progress.size() else [0.0, 1.0]
		var ok: bool = p[0] >= p[1]
		var r := Ui.hbox(7)
		r.add_child(Ui.icon(Icons.sym("check") if ok else Icons.sym("target"), 19, Ui.GOOD if ok else Ui.GOLD))
		var l := Ui.para(Loc.t(g.text), 18, Ui.DIM if ok else Ui.TEXT)
		l.add_theme_constant_override("line_spacing", -3)
		r.add_child(l)
		if not ok and p[1] > 1.0:
			r.add_child(Ui.label("%s/%s" % [Loc.short(floorf(p[0])), Loc.short(p[1])], 17, Ui.GOLD, Ui.bold))
		if not ok and g.type == "deliver":
			r.add_child(Ui.btn(Loc.t("ui.deliver"), func() -> void: Game.send({"do": "story", "act": "deliver", "good": g.what}), {"min": Vector2(0, 40), "fs": 17, "pad": [10, 4, 10, 4]}))
		_goal_box.add_child(r)

func refresh() -> void:
	var f := Game.f()
	if f == null:
		return
	var q: Dictionary = f.quest
	_quest.visible = not q.is_empty()
	if q.is_empty():
		_quest_key = ""
		return
	var key := "%s%s%s%s" % [q.good, q.qty, q.on, q.from]
	if key != _quest_key:
		_quest_key = key
		Ui.clear(_quest)
		var v := Ui.vbox(4)
		_quest.add_child(v)
		var h := Ui.hbox(8)
		v.add_child(h)
		h.add_child(Ui.icon(Icons.good(q.good), 38))
		h.add_child(Ui.para(Loc.t("ui.quest_text", {"city": Loc.t("city." + q.from), "q": int(q.qty), "g": Loc.good(q.good)}), 18))
		var b := Ui.hbox(8)
		v.add_child(b)
		b.add_child(Ui.amount("money", q.gold, true, 22, 17))
		b.add_child(Ui.icon(Icons.sym("wreath"), 20, Ui.GOLD))
		b.add_child(Ui.label("+%d" % q.fame, 17))
		_quest_time = Ui.label("", 17, Ui.DIM)
		_quest_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_child(_quest_time)
		_quest_btn = null
		if q.on:
			_quest_btn = Ui.btn(Loc.t("ui.deliver"), func() -> void: Game.send({"do": "quest", "act": "deliver"}), {"style": "green", "min": Vector2(0, 42), "fs": 18, "pad": [12, 4, 12, 4]})
			b.add_child(_quest_btn)
		else:
			b.add_child(Ui.btn("", func() -> void: Game.send({"do": "quest", "act": "decline"}), {"icon": "close", "min": Vector2(44, 42), "isize": 20}))
			b.add_child(Ui.btn(Loc.t("ui.accept"), func() -> void: Game.send({"do": "quest", "act": "accept"}), {"style": "green", "min": Vector2(0, 42), "fs": 18, "pad": [12, 4, 12, 4]}))
	_quest_time.text = Ui.time(q.until - Game.w.time)
	if _quest_btn:
		_quest_btn.disabled = f.amount(q.good) < q.qty

# ---------------------------------------------------------------- Meldungen

static func text(key: String, args: Dictionary) -> String:
	var a := {}
	for k: String in args:
		var v: Variant = args[k]
		if v is String and v.contains(".") and Loc.has(v):
			a[k] = Loc.t(v)
		elif v is Array:
			var l := PackedStringArray()
			for x: Variant in v:
				if x is String:
					l.append(Loc.building(x) if Loc.has("b." + x) else x)
			a[k] = ", ".join(l)
		elif v is Dictionary:
			var l := PackedStringArray()
			for g: String in v:
				l.append("%s%d %s" % ["+" if v[g] > 0 else "−", absi(int(v[g])), Loc.good(g)])
			a[k] = ", ".join(l)
		elif v is float or v is int:
			a[k] = Loc.num(v)
		else:
			a[k] = v
	return Loc.t(key, a)

func _on_note(fid: int, kind: String, key: String, args: Dictionary, pos: Vector2) -> void:
	if fid != Game.me and fid != -1:
		return
	push(kind, text(key, args), pos)
	match kind:
		"alert": Sfx.play("alarm", -3.0, 2.5)
		"rank": Sfx.stinger("fanfare")
		"unlock":
			Sfx.play("unlock", -4.0, 1.0)
			hud.build.rebuild()
		"quest", "research": Sfx.play("chime", -4.0, 0.6)
		"trade", "info": Sfx.play("coins", -9.0, 1.0)
		_: Sfx.play("chime", -6.0, 0.6)

func push(kind: String, txt: String, pos := Vector2.ZERO) -> void:
	while _list.get_child_count() >= limit:
		var o := _list.get_child(0)
		_list.remove_child(o)
		o.queue_free()
	var col := Ui.BAD if kind == "alert" else (Ui.GOOD if kind in ["unlock", "build"] else Ui.GOLD)
	var b := Ui.tile(Vector2(0, 52), func() -> void: _click(kind, pos), "slot", 0)
	b.add_theme_stylebox_override("normal", Frame9.make("note"))
	b.add_theme_stylebox_override("hover", Frame9.make("card_hover"))
	b.add_theme_stylebox_override("pressed", Frame9.make("card_on"))
	var m: MarginContainer = b.get_child(0)
	for s in [["left", 10], ["right", 10], ["top", 5], ["bottom", 6]]:
		m.add_theme_constant_override("margin_" + s[0], s[1])
	var h := Ui.hbox(9)
	m.add_child(h)
	h.add_child(Ui.icon(Icons.sym(SYM.get(kind, "info")), 26, col))
	var l := Ui.para(txt, 18)
	l.add_theme_constant_override("line_spacing", -3)
	l.max_lines_visible = 4
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	Ui.passive(b)
	_list.add_child(b)
	# Hoehe an den Text anpassen
	l.custom_minimum_size.x = 316 - 20 - 9 - 26
	b.custom_minimum_size.y = maxf(46.0, 14.0 + l.get_minimum_size().y)
	b.resized.connect(func() -> void: b.custom_minimum_size.y = maxf(46.0, 12.0 + mini(l.get_line_count(), 4) * float(l.get_line_height())))
	b.modulate.a = 0.0
	var t := b.create_tween()
	t.tween_property(b, "modulate:a", 1.0, 0.25)
	t.tween_interval(LIFE.get(kind, 11.0))
	t.tween_property(b, "modulate:a", 0.0, 0.8)
	t.tween_callback(b.queue_free)

func _click(kind: String, pos: Vector2) -> void:
	if pos != Vector2.ZERO:
		hud.view.rig.fly_to(Vector3(pos.x, 0, pos.y), minf(hud.view.rig.dist, 170.0))
		return
	match kind:
		"trade": hud.open("trade")
		"diplomacy": hud.open("diplomacy")
		"research": hud.open("research")
		"quest", "rank": hud.open("goals")
		"military": hud.open("army")
