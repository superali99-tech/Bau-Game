class_name Dialogs
extends RefCounted
## Gespraeche, Rueckfragen und Schlussbild.

## Kurze Rueckfrage mit Ja/Nein.
class Ask:
	extends Control

	var _yes: Callable
	var _no: Callable

	func _init(text: String, yes: Callable, no := Callable(), yes_text := "", no_text := "") -> void:
		_yes = yes
		_no = no
		theme = Ui.theme()
		Ui.fill(self)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.5)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.fill(dim)
		add_child(dim)
		var c := CenterContainer.new()
		Ui.fill(c)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		var p := Ui.panel("panel", [30, 26, 30, 24])
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		c.add_child(p)
		var v := Ui.vbox(18)
		v.custom_minimum_size.x = 470
		p.add_child(v)
		var l := Ui.para(text, 23)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var h := Ui.hbox(16, BoxContainer.ALIGNMENT_CENTER)
		v.add_child(h)
		if no_text != "-":
			h.add_child(Ui.btn(no_text if no_text != "" else Loc.t("ui.cancel"), func() -> void: _end(false), {"min": Vector2(170, 58)}))
		h.add_child(Ui.btn(yes_text if yes_text != "" else Loc.t("ui.yes"), func() -> void: _end(true), {"style": "red" if yes_text == "" else "green", "pad": [16, 8, 16, 8], "min": Vector2(170, 58)}))

	func _end(ok: bool) -> void:
		queue_free()
		var c := _yes if ok else _no
		if c.is_valid():
			c.call()

	func _unhandled_key_input(e: InputEvent) -> void:
		if e.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_end(false)

## Gespraech mit Portraet; Tippen blaettert weiter.
class Talk:
	extends Control

	var lines: Array = []            ## [[Sprecher-Id, Text], ...]
	var _done: Callable
	var _i := -1
	var _face: TextureRect
	var _name: Label
	var _text: Label
	var _shown := 0.0

	func _init(l: Array, done: Callable, title := "") -> void:
		lines = l
		_done = done
		theme = Ui.theme()
		Ui.fill(self)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var g := TextureRect.new()
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.72)])
		var gt := GradientTexture2D.new()
		gt.gradient = gr
		gt.fill_from = Vector2(0, 0.25)
		gt.fill_to = Vector2(0, 1)
		gt.width = 8
		gt.height = 128
		g.texture = gt
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.fill(g)
		add_child(g)
		var m := Ui.margin(40, 0, 40, 26)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.fill(m)
		add_child(m)
		var v := Ui.vbox(0)
		v.alignment = BoxContainer.ALIGNMENT_END
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(v)
		if title != "":
			var t := Ui.ring_text(Ui.title(title, 38), Color(0, 0, 0, 0.8), 8)
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(t)
			var sp := Control.new()
			sp.custom_minimum_size.y = 22
			v.add_child(sp)
		var p := Ui.panel("panel", [20, 20, 26, 18])
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(p)
		var h := Ui.hbox(22)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(h)
		var fr := Ui.panel("slot", 5)
		h.add_child(fr)
		_face = Ui.icon(null, 176)
		fr.add_child(_face)
		var tv := Ui.vbox(6)
		tv.custom_minimum_size = Vector2(730, 176)
		h.add_child(tv)
		_name = Ui.title("", 24)
		tv.add_child(_name)
		_text = Ui.para("", 24)
		_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tv.add_child(_text)
		var foot := Ui.hbox(10)
		tv.add_child(foot)
		foot.add_child(Ui.btn(Loc.t("ui.skip"), func() -> void: _end(), {"min": Vector2(130, 48), "fs": 19}))
		foot.add_child(Ui.spacer())
		foot.add_child(Ui.btn(Loc.t("ui.next"), func() -> void: _next(), {"style": "green", "min": Vector2(170, 48), "icon": "right", "icol": Color("f4ffd8"), "isize": 22, "pad": [16, 6, 16, 6]}))

	func _ready() -> void:
		_next()

	func _next() -> void:
		if _i >= 0 and _text.visible_ratio < 1.0:
			_shown = 1e9
			return
		_i += 1
		if _i >= lines.size():
			_end()
			return
		var who: String = lines[_i][0]
		_face.texture = Ui.portrait(who)
		_name.text = Loc.lang_pick(DB.campaign.speakers.get(who, [who, who]))
		_text.text = lines[_i][1]
		_text.visible_ratio = 0.0
		_shown = 0.0

	func _process(dt: float) -> void:
		if _text.visible_ratio < 1.0:
			_shown += dt * 62.0
			_text.visible_ratio = clampf(_shown / maxf(_text.text.length(), 1.0), 0.0, 1.0)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_next()

	func _unhandled_key_input(e: InputEvent) -> void:
		if not e.pressed or e.is_echo():
			return
		get_viewport().set_input_as_handled()
		if e.keycode == KEY_ESCAPE:
			_end()
		elif e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_next()

	func _end() -> void:
		if is_queued_for_deletion():
			return
		queue_free()
		if _done.is_valid():
			_done.call()

## Schlussbild nach Sieg oder Niederlage.
class Finale:
	extends Control

	func _init(hud: Hud, won: bool, text: String, stats: Array) -> void:
		theme = Ui.theme()
		Ui.fill(self)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var dim := ColorRect.new()
		dim.color = Color(0.03, 0.02, 0.01, 0.62)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.fill(dim)
		add_child(dim)
		var c := CenterContainer.new()
		Ui.fill(c)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		var p := Ui.panel("panel", [46, 30, 46, 30])
		c.add_child(p)
		var v := Ui.vbox(14)
		v.custom_minimum_size.x = 640
		p.add_child(v)
		v.add_child(Ui.icon(Icons.sym("wreath" if won else "skull"), 104, Ui.GOLD if won else Ui.BAD))
		var t := Ui.title(Loc.t("ui.victory" if won else "ui.defeat"), 46)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		v.add_child(Ui.meander(14))
		var l := Ui.para(text, 23)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var g := Ui.grid(4, 26, 4)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(g)
		for s: Array in stats:
			g.add_child(Ui.label(s[0], 20, Ui.DIM))
			g.add_child(Ui.label(s[1], 21, Ui.TEXT, Ui.bold))
		var h := Ui.hbox(16, BoxContainer.ALIGNMENT_CENTER)
		v.add_child(h)
		h.add_child(Ui.btn(Loc.t("ui.to_menu"), func() -> void: hud.main.to_menu(), {"min": Vector2(230, 60)}))
		h.add_child(Ui.btn(Loc.t("ui.play_on"), func() -> void: queue_free(), {"style": "green", "pad": [16, 8, 16, 8], "min": Vector2(230, 60)}))
