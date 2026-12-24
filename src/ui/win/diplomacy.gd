class_name WinDiplomacy
extends Win
## Verhandlungen mit den anderen Statthaltern.

const SYM := {"trade": "trade", "nap": "hand", "ally": "wreath", "peace": "heart", "tribute": "crown"}

var who := -1
var _side: VBoxContainer
var _main: VBoxContainer
var _cards := {}
var _fixed := 0
var _gold := 0.0
var _key := ""
var _say := ""

func _init(arg: Variant = null) -> void:
	super(Loc.t("win.diplomacy"), Vector2(1130, 640), "diplomacy")
	if arg is int:
		who = arg

func build() -> void:
	var f := Game.f()
	var h := Ui.hbox(16)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var sc := Ui.scroll()
	sc.custom_minimum_size.x = 310
	sc.size_flags_horizontal = Control.SIZE_FILL
	h.add_child(sc)
	_side = Ui.vbox(6)
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_side)
	var msc := Ui.scroll()
	h.add_child(msc)
	_main = Ui.vbox(9)
	_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msc.add_child(_main)
	for g in Game.w.factions:
		if g.id != f.id and not g.npc:
			if who < 0 or f.offers.size() > 0 and f.offers[0].from == g.id:
				who = g.id
			_side.add_child(_card(g))
	_fixed = _live.size()
	if who < 0:
		_main.add_child(Ui.para(Loc.t("ui.alone"), 22, Ui.DIM))
		return
	Game.done.connect(_on_done)
	Game.refused.connect(_on_no)
	_show(who)

func _exit_tree() -> void:
	if Game.done.is_connected(_on_done):
		Game.done.disconnect(_on_done)
		Game.refused.disconnect(_on_no)

func _on_done(c: Dictionary) -> void:
	if c.do == "offer":
		_say = "dip.yes"
		_key = ""
	elif c.do == "gift":
		_say = "dip.thanks"
		_key = ""

func _on_no(err: String, c: Dictionary) -> void:
	if c.get("do", "") == "offer":
		_say = err
		_key = ""

func _card(g: Faction) -> Control:
	var f := Game.f()
	var b := Ui.tile(Vector2(0, 82), func() -> void:
		_say = ""
		_show(g.id), "card", 6)
	var h := Ui.hbox(10)
	b.get_child(0).add_child(h)
	var fr := Ui.panel("slot", 2, g.color.lightened(0.45))
	h.add_child(fr)
	fr.add_child(Ui.icon(Ui.governor(g), 62))
	var v := Ui.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var n := Ui.label(g.name, 19, g.color.lightened(0.45), Ui.bold)
	n.clip_text = true
	v.add_child(n)
	var st := Ui.label("", 17, Ui.DIM)
	v.add_child(st)
	var pb := Ui.bar(Ui.GOOD, 9)
	v.add_child(pb)
	Ui.passive(b)
	_cards[g.id] = b
	live(func() -> void:
		var r: float = f.relation.get(g.id, 0.0)
		pb.value = (r + 100.0) / 200.0
		Ui.bar_color(pb, Ui.BAD if r < -20.0 else (Ui.WARN if r < 20.0 else Ui.GOOD))
		b.modulate.a = 1.0 if g.alive else 0.45
		st.text = Loc.t("dip.gone") if not g.alive else _status(g)
		st.add_theme_color_override("font_color", Ui.BAD if f.at_war(g.id) else Ui.DIM))
	return b

func _status(g: Faction) -> String:
	var t: Dictionary = Game.f().treaty.get(g.id, {})
	if t.get("war", false):
		return Loc.t("tr.war")
	var o := PackedStringArray()
	for k in ["ally", "nap", "trade"]:
		if t.get(k, false):
			o.append(Loc.t("tr." + k))
	return ", ".join(o) if o.size() > 0 else Loc.t("tr.none")

func _show(id: int) -> void:
	who = id
	for k: int in _cards:
		_cards[k].add_theme_stylebox_override("normal", Frame9.make("card_on" if k == id else "card", 6))
	_live.resize(_fixed)
	Ui.clear(_main)
	var w := Game.w
	var f := Game.f()
	var g := w.factions[id]
	var h := Ui.hbox(16)
	_main.add_child(h)
	var fr := Ui.panel("slot", 4)
	fr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(fr)
	fr.add_child(Ui.icon(Ui.governor(g), 150))
	var v := Ui.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Ui.title(g.name, 26, g.color.lightened(0.5)))
	v.add_child(Ui.para(Loc.t("persona." + g.persona) if g.ai and g.persona != "" else Loc.t("persona.human"), 19, Ui.DIM))
	var say := Ui.para("", 20, Ui.GOLD)
	say.add_theme_font_override("font", Ui.italic)
	v.add_child(say)
	say.text = "„%s“" % Loc.t(_say if _say != "" else _greet(g))
	# Vergleich
	var gr := Ui.grid(4, 18, 2)
	v.add_child(gr)
	for q in [["people", "ui.inhabitants", func() -> String: return Loc.num(g.total_pop())], ["wreath", "ui.fame", func() -> String: return Loc.num(g.fame)],
			["military", "ui.power", func() -> String: return "%s (%s)" % [Loc.num(w.dip.strength(g)), Loc.t("ui.you", [Loc.num(w.dip.strength(f))])]], ["home", "ui.islands", func() -> String: return str(g.islands.size())]]:
		var a := Ui.hbox(6)
		a.add_child(Ui.icon(Icons.sym(q[0]), 22, Ui.GOLD))
		a.add_child(Ui.label(Loc.t(q[1]), 18, Ui.DIM))
		gr.add_child(a)
		var l := Ui.label("", 19, Ui.TEXT, Ui.bold)
		gr.add_child(l)
		live(func() -> void: l.text = q[2].call())
	# Beziehung
	var rh := Ui.hbox(10)
	_main.add_child(rh)
	rh.add_child(Ui.label(Loc.t("ui.relation"), 19, Ui.DIM))
	var pb := Ui.bar(Ui.GOOD, 16)
	rh.add_child(pb)
	var rl := Ui.label("", 20, Ui.TEXT, Ui.bold)
	rl.custom_minimum_size.x = 60
	rh.add_child(rl)
	live(func() -> void:
		var r: float = f.relation.get(id, 0.0)
		pb.value = (r + 100.0) / 200.0
		Ui.bar_color(pb, Ui.BAD if r < -20.0 else (Ui.WARN if r < 20.0 else Ui.GOOD))
		rl.text = "%s%d" % ["+" if r >= 0.0 else "−", absi(roundi(r))])
	if not g.alive:
		return
	for o: Dictionary in f.offers:
		if o.from == id:
			_main.add_child(_offer(o, g))
	_main.add_child(Ui.rule())
	# Gold beilegen
	var gh := Ui.hbox(12)
	_main.add_child(gh)
	gh.add_child(Ui.icon(Icons.good("money"), 30))
	var gl := Ui.label("", 20, Ui.TEXT, Ui.bold)
	gl.custom_minimum_size.x = 210
	gh.add_child(gl)
	var mx := clampf(floorf(f.money / 100.0) * 100.0, 100.0, 20000.0)
	_gold = minf(_gold, mx)
	var sl := Ui.slider(0.0, mx, _gold, 50.0 if mx < 4000.0 else 250.0, func(x: float) -> void:
		_gold = x
		refresh())
	gh.add_child(sl)
	var gift := Ui.btn(Loc.t("ui.gift"), func() -> void: Game.send({"do": "gift", "to": id, "gold": _gold}), {"icon": "gift", "min": Vector2(150, 52)})
	gh.add_child(gift)
	live(func() -> void:
		gl.text = Loc.t("ui.add_gold", [Loc.num(_gold)])
		gift.disabled = _gold < 50.0 or f.money < _gold)
	var war := f.at_war(id)
	var fl := Ui.grid(2, 10, 8)
	_main.add_child(fl)
	for k in (["peace", "tribute"] if war else ["trade", "nap", "ally", "tribute"]):
		fl.add_child(_treaty(g, k))
	if not war:
		var wb := Ui.btn(Loc.t("ui.declare_war"), func() -> void:
			hud.confirm(Loc.t("ui.war_ask", [g.name]), func() -> void: Game.send({"do": "declare", "to": id})), {"style": "red", "pad": [18, 8, 18, 8], "icon": "military", "icol": Color("ffe0c0")})
		wb.size_flags_horizontal = Control.SIZE_SHRINK_END
		_main.add_child(wb)
	_key = _state()

func _treaty(g: Faction, k: String) -> Control:
	var f := Game.f()
	var p := Ui.panel("slot", [12, 8, 12, 8])
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := Ui.hbox(10)
	p.add_child(h)
	h.add_child(Ui.icon(Icons.sym(SYM[k]), 34, Ui.GOLD))
	var v := Ui.vbox(-3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Ui.label(Loc.t("tr." + k), 19, Ui.TEXT, Ui.bold))
	var s := Ui.label("", 16, Ui.DIM)
	s.clip_text = true
	v.add_child(s)
	var on: bool = f.treaty.get(g.id, {}).get(k, false)
	if on:
		s.text = Loc.t("tr.active")
		s.add_theme_color_override("font_color", Ui.GOOD)
		h.add_child(Ui.btn(Loc.t("ui.cancel_treaty"), func() -> void:
			hud.confirm(Loc.t("ui.cancel_ask", [Loc.t("tr." + k)]), func() -> void: Game.send({"do": "cancel", "to": g.id, "kind": k})), {"min": Vector2(120, 48), "fs": 18, "pad": [10, 6, 10, 6]}))
		return p
	var b := Ui.btn(Loc.t("ui.demand" if k == "tribute" else "ui.propose"), func() -> void: Game.send({"do": "offer", "to": g.id, "kind": k, "gold": _gold if k != "tribute" else 0.0}), {"style": "green", "min": Vector2(120, 48), "fs": 18, "pad": [10, 6, 10, 6]})
	h.add_child(b)
	live(func() -> void:
		if not g.ai:
			s.text = Loc.t("dip.human")
			return
		var x := Game.w.dip.willingness(g, f, k, _gold if k != "tribute" else 0.0)
		s.text = Loc.t("dip.likely" if x >= 0.0 else ("dip.maybe" if x > -12.0 else "dip.unlikely"))
		s.add_theme_color_override("font_color", Ui.GOOD if x >= 0.0 else (Ui.WARN if x > -12.0 else Ui.BAD))
		b.disabled = f.brain.get("ask%d" % g.id, 0.0) > Game.w.time)
	return p

func _offer(o: Dictionary, g: Faction) -> Control:
	var p := Ui.panel("card_on", [14, 10, 14, 10])
	var h := Ui.hbox(12)
	p.add_child(h)
	h.add_child(Ui.icon(Icons.sym(SYM.get(o.kind, "help")), 34, Ui.GOLD))
	h.add_child(Ui.para(offer_text(o, g), 20))
	h.add_child(Ui.btn(Loc.t("ui.decline"), func() -> void: Game.send({"do": "answer", "id": o.id, "yes": false}), {"min": Vector2(130, 52)}))
	h.add_child(Ui.btn(Loc.t("ui.accept"), func() -> void: Game.send({"do": "answer", "id": o.id, "yes": true}), {"style": "green", "pad": [14, 8, 14, 8], "min": Vector2(130, 52)}))
	return p

static func offer_text(o: Dictionary, g: Faction) -> String:
	var t := ""
	if int(o.get("target", -1)) >= 0:
		t = Game.w.factions[int(o.target)].name
	var s := Loc.t("offer." + o.kind, {"f": g.name, "v": Loc.num(o.gold), "t": t})
	if o.gold > 0.0 and o.kind != "tribute":
		s += " " + Loc.t("offer.gold", [Loc.num(o.gold)])
	return s

func _greet(g: Faction) -> String:
	var r := Game.w.dip.rel(Game.me, g.id)
	if Game.f().at_war(g.id):
		return "greet.war"
	return "greet.good" if r > 35.0 else ("greet.ok" if r > -10.0 else "greet.bad")

func _state() -> String:
	var f := Game.f()
	var o := []
	for x: Dictionary in f.offers:
		o.append(x.id)
	return "%s|%s|%s|%s" % [f.treaty.get(who, {}), o, Game.w.factions[who].alive, _say]

func refresh() -> void:
	super.refresh()
	if who >= 0 and _key != _state():
		_show(who)
