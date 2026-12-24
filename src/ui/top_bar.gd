class_name TopBar
extends PanelContainer
## Kopfleiste: Geld, Einwohner, Waren, Datum, Wetter, Geschwindigkeit.

const BUILD := ["planks", "stone", "tools", "bricks", "concrete", "marble", "columns"]

var hud: Hud
var _money: Label
var _delta: Label
var _coin: TextureRect
var _pop: Label
var _mood: TextureRect
var _mood_t: Label
var _goods: HBoxContainer
var _chips := {}
var _date: Label
var _hour: Label
var _wx: TextureRect
var _season: TextureRect
var _pause: Button
var _speed: Button
var _list_t := 0.0

func _init(h: Hud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Frame9.make("topbar", [8, 4, 8, 12]))
	var row := Ui.hbox(8)
	add_child(row)
	row.add_child(Ui.btn("", func() -> void: hud.pause_menu(), {"icon": "menu", "min": Vector2(58, 52), "isize": 32, "tip": Loc.t("ui.menu")}))
	var m := Ui.tile(Vector2(164, 52), func() -> void: hud.open("stats"), "slot", 4, {"tip": Loc.t("ui.finance")})
	row.add_child(m)
	var mh := Ui.hbox(6)
	m.get_child(0).add_child(mh)
	_coin = Ui.icon(Icons.good("money"), 38)
	mh.add_child(_coin)
	var mv := Ui.vbox(-6)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mh.add_child(mv)
	_money = Ui.label("0", 23, Ui.TEXT, Ui.bold)
	_delta = Ui.label("", 16, Ui.GOOD)
	mv.add_child(_money)
	mv.add_child(_delta)
	var p := Ui.tile(Vector2(140, 52), func() -> void: hud.open("people"), "slot", 4, {"tip": Loc.t("ui.people")})
	row.add_child(p)
	var ph := Ui.hbox(6)
	p.get_child(0).add_child(ph)
	ph.add_child(Ui.icon(Icons.sym("people"), 34, Ui.GOLD))
	var pv := Ui.vbox(-6)
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	ph.add_child(pv)
	_pop = Ui.label("0", 23, Ui.TEXT, Ui.bold)
	pv.add_child(_pop)
	var pm := Ui.hbox(4)
	pv.add_child(pm)
	_mood = Ui.icon(Icons.sym("happy"), 17)
	_mood_t = Ui.label("", 16)
	pm.add_child(_mood)
	pm.add_child(_mood_t)
	var sc := Ui.scroll(true)
	row.add_child(sc)
	_goods = Ui.hbox(4)
	sc.add_child(_goods)
	var d := Ui.hbox(6)
	row.add_child(d)
	_wx = Ui.icon(Icons.sym("sun"), 32, Ui.GOLD)
	d.add_child(_wx)
	var dv := Ui.vbox(-6)
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.custom_minimum_size.x = 112
	d.add_child(dv)
	_date = Ui.label("", 20, Ui.GOLD, Ui.head_bold)
	_hour = Ui.label("", 16, Ui.DIM)
	dv.add_child(_date)
	dv.add_child(_hour)
	_pause = Ui.btn("", func() -> void: Game.set_pace(Game.speed, not Game.paused), {"icon": "pause", "min": Vector2(56, 52), "tip": Loc.t("ui.pause")})
	_speed = Ui.btn("1×", func() -> void: Game.cycle_speed(), {"icon": "speed2", "min": Vector2(88, 52), "tip": Loc.t("ui.speed"), "isize": 24, "pad": [10, 6, 10, 6]})
	row.add_child(_pause)
	row.add_child(_speed)
	Ui.passive(m)
	Ui.passive(p)
	Game.pace_changed.connect(_pace)
	_pace()

func _pace() -> void:
	_pause.add_theme_stylebox_override("normal", Frame9.make("btn_on" if Game.paused else "btn", [8, 8, 8, 8]))
	_pause.icon = Icons.sym("play" if Game.paused else "pause")
	_speed.text = "%d×" % Game.speed
	var on := Game.can_pace()
	_pause.disabled = not on
	_speed.disabled = not on

## Waren, die gerade eine Rolle spielen.
func wanted() -> Array:
	var f := Game.f()
	var r := []
	for g in BUILD:
		if g in ["planks", "stone", "tools"] or f.amount(g) > 0.5 or f.flow.has(g):
			r.append(g)
	for t in 5:
		if f.houses[t] > 0:
			for part in ["basic", "comfort"]:
				for g in DB.tiers[t][part].goods:
					if not r.has(g):
						r.append(g)
	for g in ["wood", "weapons", "armor"]:
		if f.amount(g) > 0.5 and not r.has(g):
			r.append(g)
	return r

func refresh() -> void:
	var w := Game.w
	var f := Game.f()
	if f == null:
		return
	_money.text = "∞" if f.free_build else Loc.short(f.money)
	_money.add_theme_color_override("font_color", Ui.BAD if f.money < 0.0 else Ui.TEXT)
	var net := f.income - f.expense + f.trade_flow
	_delta.text = "%s%s / min" % ["+" if net >= 0.0 else "", Loc.num(net)]
	_delta.add_theme_color_override("font_color", Ui.GOOD if net >= 0.0 else Ui.BAD)
	_pop.text = Loc.num(f.total_pop())
	var h := f.avg_happy()
	_mood.texture = Ui.happy_icon(h)
	_mood.modulate = Ui.happy_color(h)
	_mood_t.text = "%d %%" % roundi(h)
	_mood_t.add_theme_color_override("font_color", Ui.happy_color(h))
	_date.text = "%s %d" % [Loc.t("month.%d" % w.month()), w.year()]
	_hour.text = "%s · %s" % [Loc.t("season.%d" % (int(w.season()) % 4)), Loc.t("ui.hour", [int(w.day() * 24.0)])]
	var k := w.weather
	var sym := "moon" if w.is_night() else "sun"
	if k.storm > 0.4:
		sym = "storm"
	elif k.rain > 0.2:
		sym = "rain"
	elif k.snow > 0.2:
		sym = "snow"
	elif k.fog > 0.4:
		sym = "fog"
	elif k.cloud > 0.62:
		sym = "cloud"
	_wx.texture = Icons.sym(sym)
	_list_t -= 0.5
	if _list_t <= 0.0:
		_list_t = 4.0
		_rebuild()
	for g: String in _chips:
		var c: Array = _chips[g]
		var v := f.amount(g)
		var fl: Array = f.flow.get(g, [0.0, 0.0])
		c[0].text = "∞" if f.free_build else str(int(v))
		var col := Ui.TEXT
		if v < 1.0:
			col = Ui.BAD
		elif fl[1] > fl[0] and v < (fl[1] - fl[0]) * 3.0:
			col = Ui.WARN
		elif v >= f.capacity - 1.0:
			col = Ui.GOLD
		c[0].add_theme_color_override("font_color", col)

func _rebuild() -> void:
	var l := wanted()
	if l == _chips.keys():
		return
	Ui.clear(_goods)
	_chips = {}
	for g: String in l:
		var t := Ui.tile(Vector2(74, 52), func() -> void: hud.open("trade", g), "slot", 4, {"tip": Loc.good(g)})
		var h := Ui.hbox(3, BoxContainer.ALIGNMENT_CENTER)
		t.get_child(0).add_child(h)
		h.add_child(Ui.icon(Icons.good(g), 33))
		var n := Ui.label("0", 19, Ui.TEXT, Ui.bold)
		h.add_child(n)
		_goods.add_child(t)
		_chips[g] = [n]
		Ui.passive(t)
