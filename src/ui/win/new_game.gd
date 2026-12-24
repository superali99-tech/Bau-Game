class_name WinNew
extends Win
## Neue Partie: Modus, Karte, Schwierigkeit und Gegner.

const MODES := [["endless", "wreath"], ["creative", "cat_public"], ["sandbox", "store"]]
const MAPS := ["hesperia", "cyclades", "magna"]

var o := {"mode": "endless", "map": "hesperia", "difficulty": 1, "ai": 3, "pirates": true, "events": true, "peaceful": false}
var _mode_btn := {}
var _map_btn := {}
var _desc: Label
var _ai: Label
var _opts: Control
var _ai_row: Control

func _init() -> void:
	super(Loc.t("menu.new"), Vector2(1160, 660), "cat_public")

static func max_ai(map: String) -> int:
	return {"hesperia": 7, "cyclades": 8, "magna": 2}[map]

func build() -> void:
	var sc := Ui.scroll()
	body.add_child(sc)
	var v := Ui.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var h := Ui.hbox(10)
	v.add_child(h)
	for m in MODES:
		var b := Ui.btn(Loc.t("mode." + m[0]), func() -> void:
			o.mode = m[0]
			_sync(), {"icon": m[1], "min": Vector2(0, 62), "fs": 23, "font": Ui.head_bold})
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		_mode_btn[m[0]] = b
	_desc = Ui.para("", 20, Ui.DIM)
	_desc.custom_minimum_size.y = 52
	v.add_child(_desc)
	var mh := Ui.hbox(12)
	v.add_child(mh)
	for m: String in MAPS:
		var b := Ui.tile(Vector2(0, 222), func() -> void:
			o.map = m
			o.ai = mini(o.ai, max_ai(m))
			_sync(), "card", 7)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bv := Ui.vbox(3)
		b.get_child(0).add_child(bv)
		var pic := Ui.icon(load("res://assets/maps/%s/preview.png" % m), 138)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bv.add_child(pic)
		var n := Ui.title(Loc.t("map." + m), 19)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bv.add_child(n)
		var d := Ui.para(Loc.t("map.%s.d" % m), 16, Ui.DIM)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.add_theme_constant_override("line_spacing", -2)
		bv.add_child(d)
		Ui.passive(b)
		mh.add_child(b)
		_map_btn[m] = b
	var g := Ui.grid(2, 24, 6)
	v.add_child(g)
	g.add_child(Ui.label(Loc.t("ui.difficulty"), 21))
	var dc := Ui.choice([Loc.t("diff.0"), Loc.t("diff.1"), Loc.t("diff.2")], o.difficulty, func(i: int) -> void: o.difficulty = i, {"expand": true})
	dc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(dc)
	g.add_child(Ui.label(Loc.t("ui.rivals"), 21))
	_ai_row = Ui.hbox(10)
	g.add_child(_ai_row)
	_ai_row.add_child(Ui.round_btn("minus", func() -> void:
		o.ai = maxi(o.ai - 1, 0)
		_sync(), 52))
	_ai = Ui.label("", 24, Ui.GOLD, Ui.bold)
	_ai.custom_minimum_size.x = 46
	_ai.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ai_row.add_child(_ai)
	_ai_row.add_child(Ui.round_btn("plus", func() -> void:
		o.ai = mini(o.ai + 1, max_ai(o.map))
		_sync(), 52))
	for k in [["pirates", "ui.opt_pirates"], ["events", "ui.opt_events"], ["peaceful", "ui.opt_peace"]]:
		_ai_row.add_child(Ui.check(Loc.t(k[1]), o[k[0]], func(on: bool) -> void: o[k[0]] = on))
	body.add_child(foot_row(self, func(p: Dictionary) -> void:
		var c := o.duplicate()
		c.players = [p]
		c.seed = randi() % 1000000 + 1
		get_meta("main").new_game(c)))
	_sync()

func _sync() -> void:
	for k: String in _mode_btn:
		_mode_btn[k].add_theme_stylebox_override("normal", Frame9.make("btn_on" if k == o.mode else "btn", [16, 8, 16, 8]))
	for k: String in _map_btn:
		_map_btn[k].add_theme_stylebox_override("normal", Frame9.make("card_on" if k == o.map else "card", 7))
	_desc.text = Loc.t("mode.%s.d" % o.mode)
	_ai.text = str(o.ai)

## Name, Farbe und Startknopf; gemeinsam fuer neue Partie und Kampagne.
static func foot_row(x: Win, go: Callable) -> Control:
	var h := Ui.hbox(12)
	var n := LineEdit.new()
	n.text = Cfg.v.name
	n.max_length = 24
	n.placeholder_text = Loc.t("set.name_hint")
	n.custom_minimum_size = Vector2(250, 56)
	n.text_changed.connect(func(s: String) -> void: Cfg.v.name = s.strip_edges())
	h.add_child(n)
	h.add_child(colors(func(i: int) -> void: Cfg.v.color = i, Cfg.v.color))
	h.add_child(Ui.spacer())
	h.add_child(Ui.btn(Loc.t("ui.start"), func() -> void:
		Cfg.save()
		go.call({"name": Cfg.v.name if Cfg.v.name != "" else Loc.t("ui.you_governor"), "color": Cfg.v.color}), {"style": "green", "pad": [26, 8, 26, 8], "min": Vector2(230, 60), "fs": 25, "icon": "play", "icol": Color("f4ffd8")}))
	return h

static func colors(cb: Callable, sel: int, taken := {}) -> Control:
	var h := Ui.hbox(3)
	var l := []
	for i in DB.COLORS.size():
		var b := Ui.btn("", func() -> void:
			for k in l.size():
				l[k].add_theme_stylebox_override("normal", Frame9.make("card_on" if k == i else "slot", 5))
			cb.call(i), {"style": "card", "pad": 5, "min": Vector2(44, 52)})
		b.add_theme_stylebox_override("normal", Frame9.make("card_on" if i == sel else "slot", 5))
		b.disabled = taken.has(i) and i != sel
		var c := ColorRect.new()
		c.color = DB.COLORS[i] if not b.disabled else Color(DB.COLORS[i], 0.2)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.fill(c)
		c.offset_left = 9
		c.offset_top = 9
		c.offset_right = -9
		c.offset_bottom = -9
		b.add_child(c)
		l.append(b)
		h.add_child(b)
	return h
