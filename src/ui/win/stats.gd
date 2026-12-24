class_name WinStats
extends Win
## Statistik: Verlauf einer Kennzahl, Finanzen und Vergleich der Statthalter.

const ITEMS := [["people", "ui.inhabitants", 2], ["trade", "ui.treasury", 1], ["stats", "ui.balance", 3], ["wreath", "ui.fame", 4], ["happy", "ui.mood", 5]]

var sel := 0
var tab := 0
var _view: Control
var _chart: Chart
var _cards: Array = []

func _init() -> void:
	super(Loc.t("win.stats"), Vector2(1110, 640), "stats")

func build() -> void:
	body.add_child(Win.tabs([[Loc.t("ui.tab_history"), "stats"], [Loc.t("ui.finance"), "trade"], [Loc.t("ui.tab_compare"), "crown"]], tab, func(i: int) -> void:
		tab = i
		_open()))
	_view = Control.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_view)
	_open()

func _open() -> void:
	_live.clear()
	_cards.clear()
	Ui.clear(_view)
	match tab:
		0: _history()
		1: _finance()
		2: _compare()

func _value(i: int) -> String:
	var f := Game.f()
	match i:
		0: return Loc.num(f.total_pop())
		1: return Loc.short(f.money)
		2: return "%s%s" % ["+" if f.income >= f.expense else "−", Loc.num(absf(f.income - f.expense))]
		3: return Loc.num(f.fame)
	return "%d %%" % roundi(f.avg_happy())

func _history() -> void:
	var v := Ui.vbox(12)
	Ui.fill(v)
	_view.add_child(v)
	var h := Ui.hbox(8)
	v.add_child(h)
	for i in ITEMS.size():
		var b := Ui.tile(Vector2(0, 68), func() -> void: _pick(i), "card", 7)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r := Ui.hbox(9)
		b.get_child(0).add_child(r)
		r.add_child(Ui.icon(Icons.sym(ITEMS[i][0]), 32, Ui.GOLD))
		var q := Ui.vbox(-5)
		q.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_child(q)
		q.add_child(Ui.label(Loc.t(ITEMS[i][1]), 16, Ui.DIM))
		var l := Ui.label("", 22, Ui.TEXT, Ui.bold)
		q.add_child(l)
		live(func() -> void: l.text = _value(i))
		Ui.passive(b)
		h.add_child(b)
		_cards.append(b)
	var p := Ui.panel("slot", [12, 12, 14, 8])
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(p)
	_chart = Chart.new(Vector2(400, 220))
	p.add_child(_chart)
	live(_fill)
	_pick(sel)

func _pick(i: int) -> void:
	sel = i
	for k in _cards.size():
		_cards[k].add_theme_stylebox_override("normal", Frame9.make("card_on" if k == i else "card", 7))
	_fill()

func _fill() -> void:
	var f := Game.f()
	var pts := PackedVector2Array()
	for r: Array in f.hist:
		pts.append(Vector2(r[0], r[ITEMS[sel][2]]))
	pts.append(Vector2(Game.w.time, [f.total_pop(), f.money, f.income - f.expense, f.fame, f.avg_happy()][sel]))
	_chart.fmt = (func(x: float) -> String: return "%d %%" % roundi(x)) if sel == 4 else (func(x: float) -> String: return Loc.short(x) if absf(x) >= 10.0 or x == roundf(x) else Loc.dec(x))
	_chart.set_data(pts)

func _finance() -> void:
	var w := Game.w
	var f := Game.f()
	var h := Ui.hbox(26)
	Ui.fill(h)
	_view.add_child(h)
	for side in 2:
		var sc := Ui.scroll()
		h.add_child(sc)
		var v := Ui.vbox(5)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
		v.add_child(Ui.title(Loc.t("ui.income" if side == 0 else "ui.expenses"), 22, Ui.GOOD if side == 0 else Ui.WARN))
		if side == 0:
			for t in 5:
				_money_row(v, Icons.build("house", t + 1), Loc.t("ui.tax_of", [Loc.t("t.%d" % (t + 1))]), func() -> float: return f.pop[t] * DB.tiers[t].tax * DB.tax_steps[f.tax[t]] * (1.0 + f.bonus("tax")))
			_money_row(v, Icons.sym("diplomacy"), Loc.t("ui.treaty_income"), func() -> float: return w.dip.trade_income(f))
			_money_row(v, Icons.sym("trade"), Loc.t("ui.trade_flow"), func() -> float: return f.trade_flow)
			_money_row(v, Icons.good("money"), Loc.t("ui.other_income"), func() -> float:
				var s := 0.0
				for t in 5:
					s += f.pop[t] * DB.tiers[t].tax * DB.tax_steps[f.tax[t]] * (1.0 + f.bonus("tax"))
				return f.income - s - w.dip.trade_income(f))
		else:
			var by := {}
			for b in w.own(f.id):
				if b.done and b.def.up > 0.0:
					if not by.has(b.type):
						by[b.type] = [0, 0.0]
					by[b.type][0] += 1
					by[b.type][1] += w.eco.upkeep_of(b)
			_money_row(v, Icons.sym("military"), Loc.t("ui.soldiers"), func() -> float: return -w.mil.upkeep(f))
			var ks := by.keys()
			ks.sort_custom(func(a: String, b: String) -> bool: return by[a][1] > by[b][1])
			for k: String in ks:
				_money_row(v, Icons.build(k, 1), "%d× %s" % [by[k][0], Loc.building(k)], func() -> float: return -by[k][1])

func _money_row(v: VBoxContainer, tex: Texture2D, name_: String, get_: Callable) -> void:
	var r := Ui.hbox(10)
	v.add_child(r)
	r.add_child(Ui.icon(tex, 34))
	var n := Ui.label(name_, 19)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	r.add_child(n)
	var l := Ui.label("", 20, Ui.TEXT, Ui.bold)
	r.add_child(l)
	live(func() -> void:
		var x: float = get_.call()
		r.visible = absf(x) >= 0.05
		l.text = "%s%s" % ["+" if x >= 0.0 else "−", Loc.dec(absf(x), 1)]
		l.add_theme_color_override("font_color", Ui.GOOD if x >= 0.0 else Ui.WARN))

func _compare() -> void:
	var w := Game.w
	var sc := Ui.scroll()
	Ui.fill(sc)
	_view.add_child(sc)
	var g := Ui.grid(6, 18, 9)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(g)
	for k in ["", "ui.governor", "ui.inhabitants", "ui.fame", "ui.power", "ui.islands"]:
		g.add_child(Ui.label(Loc.t(k) if k != "" else "", 18, Ui.GOLD, Ui.bold))
	var l := w.factions.filter(func(f: Faction) -> bool: return not f.npc)
	l.sort_custom(func(a: Faction, b: Faction) -> bool: return a.fame > b.fame)
	for f: Faction in l:
		var fr := Ui.panel("slot", 2, f.color.lightened(0.4))
		fr.add_child(Ui.icon(Ui.governor(f), 58))
		g.add_child(fr)
		var n := Ui.label(f.name, 21, f.color.lightened(0.5), Ui.bold)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(n)
		for q in 4:
			var c := Ui.vbox(1)
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			c.custom_minimum_size.x = 150
			g.add_child(c)
			var x := Ui.label("", 20, Ui.TEXT, Ui.bold)
			c.add_child(x)
			var pb := Ui.bar(f.color.lightened(0.25), 9)
			c.add_child(pb)
			live(func() -> void:
				var get_ := func(o: Faction) -> float:
					return [float(o.total_pop()), o.fame, w.dip.strength(o), float(o.islands.size())][q]
				var mx := 1.0
				for o: Faction in l:
					mx = maxf(mx, get_.call(o))
				x.text = Loc.num(get_.call(f)) if f.alive else "–"
				pb.value = get_.call(f) / mx if f.alive else 0.0)
