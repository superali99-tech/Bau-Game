class_name WinTrade
extends Win
## Handel: Warenbestand mit Preisen und Regeln, dazu Handelsschiffe mit Routenkarte.

const CATS := ["", "build", "raw", "food", "goods", "luxury", "war", "import"]

var tab := 0
var good := "wood"
var cat := ""
var ship := -1
var _start: Variant
var _view: Control
var _grid: HFlowContainer
var _info: VBoxContainer
var _tiles := {}
var _map: TradeMap
var _list: VBoxContainer
var _cfg: VBoxContainer
var _key := ""
var _n0 := 0
var _pick := ""                   ## "sell"/"buy": Auswahl offener Waren

func _init(arg: Variant = null) -> void:
	super(Loc.t("win.trade"), Vector2(1180, 650), "trade")
	_start = arg

func build() -> void:
	if _start is String and DB.goods.has(_start):
		good = _start
	elif _start is String and _start == "ships":
		tab = 1
	body.add_child(Win.tabs([[Loc.t("ui.tab_goods"), "store"], [Loc.t("ui.tab_ships"), "ship"]], tab, func(i: int) -> void:
		tab = i
		_open_tab()))
	_view = Control.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_view)
	_open_tab()

func _open_tab() -> void:
	_live.clear()
	Ui.clear(_view)
	_tiles = {}
	_key = ""
	if tab == 0:
		_goods()
	else:
		_ships()

# ---------------------------------------------------------------- Waren

func _goods() -> void:
	var h := Ui.hbox(16)
	Ui.fill(h)
	_view.add_child(h)
	var l := Ui.vbox(8)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var fsc := Ui.scroll(true)
	fsc.size_flags_vertical = Control.SIZE_FILL
	fsc.custom_minimum_size.y = 46
	l.add_child(fsc)
	var names := []
	for c in CATS:
		names.append(Loc.t("ui.all") if c == "" else Loc.t("gc." + c))
	var ch := Ui.choice(names, CATS.find(cat), func(i: int) -> void:
		cat = CATS[i]
		_fill_goods(), {"fs": 18, "padx": 11})
	fsc.add_child(ch)
	var sc := Ui.scroll()
	l.add_child(sc)
	_grid = Ui.flow(6, 6)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_grid)
	var p := Ui.panel("slot", [16, 12, 16, 12])
	p.custom_minimum_size.x = 366
	h.add_child(p)
	var isc := Ui.scroll()
	p.add_child(isc)
	_info = Ui.vbox(8)
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	isc.add_child(_info)
	_fill_goods()

func _fill_goods() -> void:
	var f := Game.f()
	_live.clear()
	Ui.clear(_grid)
	_tiles = {}
	for g: String in DB.good_ids:
		if cat != "" and DB.goods[g].cat != cat:
			continue
		var b := Ui.tile(Vector2(108, 92), func() -> void: _select(g), "card", 5, {"tip": Loc.good(g)})
		var v := Ui.vbox(1)
		b.get_child(0).add_child(v)
		var top := Ui.hbox(0)
		v.add_child(top)
		var ic := Ui.icon(Icons.good(g), 50)
		ic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(ic)
		var side := Ui.vbox(0)
		top.add_child(side)
		var tr := Ui.icon(null, 18)
		side.add_child(tr)
		var ru := Ui.icon(null, 20)
		side.add_child(ru)
		var pb := Ui.bar(Ui.GOLD, 7)
		var n := Ui.label("", 18, Ui.TEXT, Ui.bold)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		v.add_child(pb)
		Ui.passive(b)
		_grid.add_child(b)
		_tiles[g] = b
		live(func() -> void:
			var x := f.amount(g)
			n.text = str(int(x))
			n.add_theme_color_override("font_color", Ui.TEXT if x >= 1.0 else Ui.DIM)
			pb.value = x / maxf(f.capacity, 1.0)
			Ui.bar_color(pb, Ui.GOOD if x >= f.capacity - 1.0 else Ui.GOLD)
			var fl: Array = f.flow.get(g, [0.0, 0.0])
			var d: float = fl[0] - fl[1]
			tr.texture = Icons.sym("up" if d > 0.05 else "down") if absf(d) > 0.05 else null
			tr.modulate = Ui.GOOD if d > 0.05 else Ui.BAD
			var r: Array = f.rules.get(g, [0, 0])
			ru.texture = Icons.sym("trade") if int(r[0]) > 0 else null
			ru.modulate = Ui.GOOD if int(r[0]) == 1 else Ui.WARN)
	_n0 = _live.size()
	_select(good if _tiles.has(good) else (_tiles.keys()[0] if _tiles.size() > 0 else good))

func _select(g: String) -> void:
	good = g
	for k: String in _tiles:
		_tiles[k].add_theme_stylebox_override("normal", Frame9.make("card_on" if k == g else "card", 5))
	_live.resize(_n0)
	Ui.clear(_info)
	var f := Game.f()
	var m := Game.w.market
	var h := Ui.hbox(12)
	_info.add_child(h)
	h.add_child(Ui.icon(Icons.good(g), 74))
	var v := Ui.vbox(-2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var t := Ui.title(Loc.good(g), 23)
	v.add_child(t)
	v.add_child(Ui.label(Loc.t("gc." + DB.goods[g].cat), 17, Ui.DIM))
	var ph := Ui.hbox(6)
	v.add_child(ph)
	ph.add_child(Ui.icon(Icons.good("money"), 22))
	var pl := Ui.label("", 21, Ui.TEXT, Ui.bold)
	ph.add_child(pl)
	var pd := Ui.label("", 18)
	ph.add_child(pd)
	var ch := Chart.new(Vector2(320, 74), true)
	ch.zero = false
	ch.ref = DB.price(g)
	ch.fmt = func(x: float) -> String: return Loc.dec(x, 1)
	_info.add_child(ch)
	live(func() -> void:
		pl.text = Loc.dec(m.price(g), 1)
		var k: float = m.mult.get(g, 1.0) - 1.0
		pd.text = "%s%d %%" % ["+" if k >= 0.0 else "−", absi(roundi(k * 100.0))]
		pd.add_theme_color_override("font_color", Ui.GOOD if k > 0.03 else (Ui.BAD if k < -0.03 else Ui.DIM))
		var pts := PackedVector2Array()
		var a: Array = m.hist.get(g, [])
		for i in a.size():
			pts.append(Vector2(i * 20.0, a[i] * DB.price(g)))
		pts.append(Vector2(a.size() * 20.0, m.price(g)))
		ch.set_data(pts))
	var bal := Ui.hbox(8)
	_info.add_child(bal)
	for q in 2:
		var bx := Ui.vbox(-4)
		bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bal.add_child(bx)
		bx.add_child(Ui.label(Loc.t("ui.made" if q == 0 else "ui.used"), 16, Ui.DIM))
		var bl := Ui.label("", 20, Ui.GOOD if q == 0 else Ui.WARN, Ui.bold)
		bx.add_child(bl)
		live(func() -> void:
			var fl: Array = f.flow.get(g, [0.0, 0.0])
			bl.text = "%s / min" % Loc.dec(fl[q], 1))
	_chain(g)
	# Regeln fuer fremde Kaufleute
	_info.add_child(Ui.label(Loc.t("ui.rule"), 19, Ui.GOLD, Ui.bold))
	var r: Array = f.rules.get(g, [0, 0.0])
	var lim := [float(r[1]) if int(r[0]) > 0 else roundf(minf(f.capacity, 500.0) * 0.4)]
	var mode := [int(r[0])]
	var txt := Ui.label("", 18)
	var sl := Ui.slider(0.0, maxf(minf(f.capacity, 600.0), 10.0), lim[0], 5.0, Callable())
	var show := func() -> void:
		sl.visible = mode[0] > 0
		txt.visible = mode[0] > 0
		txt.text = Loc.t("ui.keep" if mode[0] == 1 else "ui.fill_to", [int(lim[0])])
	var send := func() -> void:
		Game.send({"do": "rule", "good": g, "mode": mode[0], "limit": lim[0]})
	_info.add_child(Ui.choice([Loc.t("ui.rule_off"), Loc.t("ui.sell"), Loc.t("ui.buy")], mode[0], func(i: int) -> void:
		mode[0] = i
		show.call()
		send.call(), {"expand": true, "padx": 6, "fs": 19}))
	_info.add_child(txt)
	_info.add_child(sl)
	sl.value_changed.connect(func(x: float) -> void:
		lim[0] = x
		show.call())
	sl.drag_ended.connect(func(_c: bool) -> void: send.call())
	show.call()
	# Soforthandel
	var now := Ui.hbox(8)
	_info.add_child(now)
	var sb := Ui.btn("", func() -> void: Game.send({"do": "sell_now", "good": g, "amount": 10}), {"fs": 18, "min": Vector2(0, 50), "pad": [8, 6, 8, 6], "tip": Loc.t("ui.now_tip")})
	var bb := Ui.btn("", func() -> void: Game.send({"do": "buy_now", "good": g, "amount": 10}), {"fs": 18, "min": Vector2(0, 50), "pad": [8, 6, 8, 6], "tip": Loc.t("ui.now_tip")})
	for b: Button in [sb, bb]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		now.add_child(b)
	live(func() -> void:
		sb.text = Loc.t("ui.sell10", [Loc.num(m.sell_price(f, g) * 7.5)])
		bb.text = Loc.t("ui.buy10", [Loc.num(m.buy_price(f, g) * 13.5)])
		sb.disabled = f.amount(g) < 1.0
		bb.disabled = f.money < m.buy_price(f, g) * 13.5 or f.amount(g) >= f.capacity - 1.0)

## Woher kommt die Ware, wer braucht sie?
func _chain(g: String) -> void:
	var src := []
	var use := []
	for id: String in DB.build_ids:
		var d: Dictionary = DB.buildings[id]
		if d.out.has(g):
			src.append(id)
		if d.in.has(g):
			use.append(id)
	for q in [["ui.from", src], ["ui.for", use]]:
		if q[1].is_empty() and q[0] == "ui.from":
			q[1] = ["harbor"]
		if q[1].is_empty():
			continue
		var h := Ui.hbox(6)
		_info.add_child(h)
		var l := Ui.label(Loc.t(q[0]), 17, Ui.DIM)
		l.custom_minimum_size.x = 96
		h.add_child(l)
		var fl := Ui.flow(4, 4)
		fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(fl)
		for id: String in q[1].slice(0, 8):
			var p := Ui.panel("card", 3)
			p.tooltip_text = Loc.building(id)
			p.mouse_filter = Control.MOUSE_FILTER_PASS
			p.add_child(Ui.icon(Icons.build(id, 1), 42, Color.WHITE if Game.w.is_unlocked(Game.f(), id) else Color(0.5, 0.5, 0.5)))
			fl.add_child(p)
	var tiers := []
	for t in 5:
		for part in ["basic", "comfort"]:
			if DB.tiers[t][part].goods.has(g):
				tiers.append(Loc.t("t.%d" % (t + 1)))
	if tiers.size() > 0:
		_info.add_child(Ui.para(Loc.t("ui.needed_by", [", ".join(tiers)]), 17, Ui.DIM))

# ---------------------------------------------------------------- Schiffe

func _ships() -> void:
	var f := Game.f()
	var h := Ui.hbox(14)
	Ui.fill(h)
	_view.add_child(h)
	var l := Ui.vbox(6)
	l.custom_minimum_size.x = 290
	h.add_child(l)
	var sc := Ui.scroll()
	l.add_child(sc)
	_list = Ui.vbox(6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	var v := Ui.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_map = TradeMap.new()
	v.add_child(_map)
	_map.city_picked.connect(_on_city)
	_cfg = Ui.vbox(6)
	_cfg.custom_minimum_size.y = 168
	v.add_child(_cfg)
	if ship < 0 and f.routes.size() > 0:
		ship = f.routes[0].id
	live(_sync_ships)

func _route() -> Dictionary:
	for r: Dictionary in Game.f().routes:
		if r.id == ship:
			return r
	return {}

func _sync_ships() -> void:
	var f := Game.f()
	var ids := []
	for r: Dictionary in f.routes:
		ids.append([r.id, r.city, r.id == ship])
	var key := str(ids)
	if key != _key:
		_key = key
		_live.clear()
		_list_ships()
		_live.append(_sync_ships)
		_config()

func _list_ships() -> void:
	Ui.clear(_list)
	var f := Game.f()
	if f.routes.is_empty():
		_list.add_child(Ui.para(Loc.t("ui.no_ships"), 19, Ui.DIM))
		var yards := []
		for b in Game.w.own(f.id):
			if b.type == "shipyard":
				yards.append(b)
		_list.add_child(Ui.btn(Loc.t("ui.goto_yard" if yards.size() > 0 else "ui.build_yard"), func() -> void:
			var hd := hud
			close()
			if yards.size() > 0:
				hd.view.rig.fly_to(Vector3(yards[0].center().x, 0, yards[0].center().y), 120.0)
				hd.tools.select(yards[0])
			elif Game.w.is_unlocked(f, "shipyard"):
				hd.tools.start("place", "shipyard")
			else:
				hd.toast(Loc.t("err.locked"), Ui.WARN), {"icon": "anchor"}))
		return
	for r: Dictionary in f.routes:
		var b := Ui.tile(Vector2(0, 86), func() -> void:
			ship = r.id
			_pick = ""
			_key = ""
			_sync_ships(), "card_on" if r.id == ship else "card", 7)
		if r.id == ship:
			b.add_theme_stylebox_override("normal", Frame9.make("card_on", 7))
		var h := Ui.hbox(9)
		b.get_child(0).add_child(h)
		h.add_child(Ui.icon(Icons.unit(r.type), 62))
		var v := Ui.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(Ui.label(Loc.t("u." + r.type), 19, Ui.TEXT, Ui.bold))
		var s := Ui.label("", 17, Ui.DIM)
		s.clip_text = true
		v.add_child(s)
		var pb := Ui.bar(Ui.GOLD, 8)
		v.add_child(pb)
		var e := Ui.label("", 16, Ui.GOOD)
		v.add_child(e)
		Ui.passive(b)
		_list.add_child(b)
		live(func() -> void:
			s.text = Loc.t("ui.ship_idle") if r.city == "" else Loc.t("ui.ship_%d" % int(r.state), [Loc.t("city." + r.city)])
			s.add_theme_color_override("font_color", Ui.WARN if r.city == "" else Ui.DIM)
			pb.value = Market.route_progress(r)
			e.text = Loc.t("ui.ship_profit", [Loc.num(r.last), int(r.trips)]) if int(r.trips) > 0 else "")

func _on_city(id: String) -> void:
	var r := _route()
	if r.is_empty():
		return
	if r.city != id:
		if Game.send({"do": "route", "id": r.id, "city": id, "sell": r.sell, "buy": r.buy}) != "" and not Net.active:
			_map.city = r.city
			return
	_key = ""

func _config() -> void:
	Ui.clear(_cfg)
	var r := _route()
	_map.ship = ship
	_map.city = r.get("city", "")
	if r.is_empty():
		return
	if r.city == "":
		var l := Ui.para(Loc.t("ui.pick_city"), 22, Ui.GOLD)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cfg.add_child(l)
		return
	var c: Dictionary = DB.cities[r.city]
	if _pick != "":
		_picker(r)
		return
	var f := Game.f()
	var top := Ui.hbox(10)
	_cfg.add_child(top)
	top.add_child(Ui.title(Loc.t("city." + r.city), 21))
	top.add_child(Ui.label(Loc.t("ui.trip", [Ui.time(Game.w.market.travel_time(f, r.type, r.city) * 2.0 + 26.0), int(DB.units[r.type].hold)]), 18, Ui.DIM))
	top.add_child(Ui.spacer())
	top.add_child(Ui.btn("", func() -> void: hud.confirm(Loc.t("ui.scrap_ask"), func() -> void: Game.send({"do": "route_del", "id": r.id})), {"icon": "demolish", "min": Vector2(48, 44), "isize": 22, "tip": Loc.t("ui.scrap"), "icol": Ui.BAD}))
	var h := Ui.hbox(12)
	_cfg.add_child(h)
	for q in [["sell", "ui.sell_there", c.buy], ["buy", "ui.buy_there", c.sell]]:
		var p := Ui.panel("slot", [10, 6, 10, 8])
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(p)
		var v := Ui.vbox(4)
		p.add_child(v)
		v.add_child(Ui.label(Loc.t(q[1]), 17, Ui.DIM))
		var fl := Ui.flow(5, 5)
		v.add_child(fl)
		for e: Array in r[q[0]]:
			var b := Ui.tile(Vector2(76, 70), func() -> void: _change(q[0], e[0], -10), "card", 4, {"tip": Loc.t("ui.less", [Loc.good(e[0])])})
			var bv := Ui.vbox(-3)
			b.get_child(0).add_child(bv)
			bv.add_child(Ui.icon(Icons.good(e[0]), 40))
			var n := Ui.label("%d" % int(e[1]), 17, Ui.TEXT, Ui.bold)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bv.add_child(n)
			Ui.passive(b)
			fl.add_child(b)
		fl.add_child(Ui.btn("", func() -> void:
			_pick = q[0]
			_config(), {"icon": "plus", "min": Vector2(70, 70)}))

func _change(kind: String, g: String, d: int) -> void:
	var r := _route()
	if r.is_empty():
		return
	var l: Array = r[kind].duplicate(true)
	var sum := 0.0
	for e: Array in l:
		sum += e[1]
	var hold: float = DB.units[r.type].hold
	if d > 0:
		d = int(minf(d, hold - sum))
		if d <= 0:
			hud.toast(Loc.t("ui.hold_full"), Ui.WARN)
			return
	var hit := false
	for i in range(l.size() - 1, -1, -1):
		if l[i][0] == g:
			hit = true
			l[i][1] = l[i][1] + d
			if l[i][1] <= 0:
				l.remove_at(i)
	if not hit and d > 0:
		l.append([g, float(d)])
	var o := {"do": "route", "id": r.id, "city": r.city, "sell": r.sell, "buy": r.buy}
	o[kind] = l
	Game.send(o)
	if Net.active:
		_key = ""
	else:
		_config()

## Warenauswahl fuer eine Ladung; Lohnendes zuerst.
func _picker(r: Dictionary) -> void:
	var f := Game.f()
	var m := Game.w.market
	var top := Ui.hbox(10)
	_cfg.add_child(top)
	top.add_child(Ui.label(Loc.t("ui.pick_" + _pick, [Loc.t("city." + r.city)]), 19, Ui.GOLD, Ui.bold))
	top.add_child(Ui.spacer())
	top.add_child(Ui.btn(Loc.t("ui.done"), func() -> void:
		_pick = ""
		_config(), {"style": "green", "pad": [14, 5, 14, 5], "min": Vector2(120, 42), "fs": 19}))
	var l := []
	for g: String in DB.good_ids:
		var k := m.city_factor(r.city, g)
		if _pick == "sell" and (f.amount(g) >= 1.0 or f.flow.has(g)) or _pick == "buy" and (k < 0.9 or f.flow.has(g)):
			l.append([k if _pick == "sell" else -k, g])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var sc := Ui.scroll(true)
	sc.custom_minimum_size.y = 112
	_cfg.add_child(sc)
	var h := Ui.hbox(5)
	sc.add_child(h)
	if l.is_empty():
		h.add_child(Ui.label(Loc.t("ui.nothing_to_sell"), 19, Ui.DIM))
	for e: Array in l:
		var g: String = e[1]
		var b := Ui.tile(Vector2(92, 104), func() -> void: _change(_pick, g, 10), "card", 4, {"tip": Loc.good(g)})
		var v := Ui.vbox(-2)
		b.get_child(0).add_child(v)
		v.add_child(Ui.icon(Icons.good(g), 44))
		var pr := m.city_price(r.city, g)
		var good_deal: bool = (pr > DB.price(g) * 1.15) if _pick == "sell" else (pr < DB.price(g) * 0.85)
		var ph := Ui.hbox(2, BoxContainer.ALIGNMENT_CENTER)
		v.add_child(ph)
		ph.add_child(Ui.icon(Icons.good("money"), 17))
		ph.add_child(Ui.label(Loc.dec(pr, 0), 17, Ui.GOOD if good_deal else Ui.TEXT, Ui.bold))
		var have := 0
		for x: Array in r[_pick]:
			if x[0] == g:
				have = int(x[1])
		var n := Ui.label(Loc.t("ui.loaded", [have]) if have > 0 else Loc.t("ui.stock_n", [int(f.amount(g))]), 15, Ui.GOLD if have > 0 else Ui.DIM)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		Ui.passive(b)
		h.add_child(b)
