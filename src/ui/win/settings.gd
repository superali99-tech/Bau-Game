class_name WinSettings
extends Win
## Einstellungen: Grafik, Ton, Steuerung, Spiel.

var tab := 0
var _view: VBoxContainer

func _init() -> void:
	super(Loc.t("ui.settings"), Vector2(980, 640), "gear")

func build() -> void:
	body.add_child(Win.tabs([[Loc.t("set.video"), "monitor"], [Loc.t("set.audio"), "sound"], [Loc.t("set.input"), "mouse"], [Loc.t("set.game"), "globe"]], tab, func(i: int) -> void:
		tab = i
		_open()))
	var sc := Ui.scroll()
	body.add_child(sc)
	var m := Ui.margin(10, 4, 22, 4)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	_view = Ui.vbox(10)
	m.add_child(_view)
	_open()

func _exit_tree() -> void:
	Cfg.save()

func _row(key: String, c: Control, tip := "") -> void:
	var h := Ui.hbox(16)
	_view.add_child(h)
	var v := Ui.vbox(-1)
	v.custom_minimum_size.x = 330
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Ui.label(Loc.t(key), 21))
	if tip != "":
		var t := Ui.para(Loc.t(tip), 16, Ui.DIM)
		t.add_theme_constant_override("line_spacing", -3)
		v.add_child(t)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)

func _pct(k: String, lo: float, hi: float, step := 0.05) -> Control:
	var h := Ui.hbox(12)
	var l := Ui.label("%d %%" % roundi(Cfg.v[k] * 100.0), 20, Ui.GOLD, Ui.bold)
	l.custom_minimum_size.x = 74
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(Ui.slider(lo, hi, Cfg.v[k], step, func(x: float) -> void:
		l.text = "%d %%" % roundi(x * 100.0)
		if k != "ui_scale":
			Cfg.put(k, x)))
	if k == "ui_scale":
		# erst beim Loslassen anwenden, sonst wandert der Regler unter dem Finger weg
		var s: HSlider = h.get_child(0)
		s.drag_ended.connect(func(_c: bool) -> void: Cfg.put(k, s.value))
	h.add_child(l)
	return h

func _bool(k: String) -> Control:
	return Ui.check("", Cfg.v[k], func(on: bool) -> void: Cfg.put(k, on))

func _open() -> void:
	Ui.clear(_view)
	match tab:
		0:
			_row("set.quality", Ui.choice([Loc.t("set.low"), Loc.t("set.mid"), Loc.t("set.high"), Loc.t("set.ultra")], int(Cfg.v.quality), func(i: int) -> void:
				Cfg.put("quality", i)
				_open(), {"expand": true, "padx": 8}), "set.quality_tip")
			_row("set.scale", _pct("scale", 0.5, 1.5 if not Cfg.mobile else 1.0), "set.scale_tip")
			_row("set.auto", _bool("auto"), "set.auto_tip")
			_row("set.msaa", Ui.choice([Loc.t("ui.off"), "2×", "4×"], int(Cfg.v.msaa), func(i: int) -> void: Cfg.put("msaa", i), {"expand": true}))
			_row("set.shadows", _bool("shadows"))
			_row("set.mirror", _bool("mirror"), "set.mirror_tip")
			_row("set.grass", _pct("grass", 0.0, 1.5))
			_row("set.people", _pct("people", 0.3, 2.0))
			var fps := [30, 60, 120, 0] if not Cfg.mobile else [30, 45, 60, 0]
			_row("set.fps", Ui.choice(fps.map(func(x: int) -> String: return Loc.t("set.unlimited") if x == 0 else str(x)), maxi(fps.find(int(Cfg.v.fps)), 0), func(i: int) -> void: Cfg.put("fps", fps[i]), {"expand": true, "padx": 8}))
			if not Cfg.mobile:
				_row("set.fullscreen", _bool("fullscreen"))
				_row("set.vsync", _bool("vsync"))
			_row("set.show_fps", _bool("show_fps"))
			_row("set.api", Ui.choice(["Vulkan", "OpenGL"], 1 if Inst.gl and Cfg.v.api == 0 else int(Cfg.v.api), func(i: int) -> void: Cfg.put("api", i), {"expand": true}), "set.api_tip")
		1:
			for k in ["master", "music", "sfx", "ambience"]:
				_row("set." + k, _pct(k, 0.0, 1.0))
		2:
			_row("set.pan", _pct("pan", 0.3, 2.5, 0.1))
			_row("set.invert", _bool("invert"))
			if not Cfg.mobile:
				_row("set.edge_scroll", _bool("edge_scroll"))
			_view.add_child(Ui.rule())
			for i in 9:
				var k := "keys.%d" % i
				var h := Ui.hbox(16)
				_view.add_child(h)
				var a := Ui.label(Loc.t(k + ".k"), 19, Ui.GOLD, Ui.bold)
				a.custom_minimum_size.x = 330
				h.add_child(a)
				h.add_child(Ui.para(Loc.t(k), 19))
		3:
			_row("set.lang", Ui.choice(["Deutsch", "English"], Loc.lang, func(i: int) -> void: Cfg.put("lang", i), {"expand": true}), "set.lang_tip" if hud else "")
			_row("set.ui_scale", _pct("ui_scale", 0.6, 1.3))
			var a := [0, 2, 5, 10]
			_row("set.autosave", Ui.choice([Loc.t("ui.off"), "2 min", "5 min", "10 min"], maxi(a.find(int(Cfg.v.autosave)), 0), func(i: int) -> void: Cfg.put("autosave", a[i]), {"expand": true, "padx": 8}))
			var n := LineEdit.new()
			n.text = Cfg.v.name
			n.max_length = 24
			n.placeholder_text = Loc.t("set.name_hint")
			n.custom_minimum_size.y = 52
			n.text_changed.connect(func(s: String) -> void: Cfg.v.name = s.strip_edges())
			_row("set.name", n)
