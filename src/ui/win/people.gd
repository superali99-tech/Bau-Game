class_name WinPeople
extends Win
## Bevoelkerung: fuenf Staende mit Beduerfnissen, Arbeitskraft, Steuern und Stimmung.

const MOOD := ["base", "basic", "comfort", "tax", "beauty", "glory", "idle", "fest", "events"]

var sel := 0
var _side: VBoxContainer
var _main: VBoxContainer
var _cards: Array = []
var _fixed := -1

func _init() -> void:
	super(Loc.t("win.people"), Vector2(1130, 640), "people")

func build() -> void:
	var f := Game.f()
	for t in 5:
		if f.pop[t] > 0:
			sel = t
	var h := Ui.hbox(16)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	_side = Ui.vbox(6)
	_side.custom_minimum_size.x = 270
	h.add_child(_side)
	var sc := Ui.scroll()
	h.add_child(sc)
	_main = Ui.vbox(9)
	_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_main)
	for t in 5:
		_side.add_child(_card(t))
	_side.add_child(Ui.spacer())
	_side.add_child(_fest())
	_show(sel)

func _card(t: int) -> Control:
	var f := Game.f()
	var b := Ui.tile(Vector2(0, 78), func() -> void: _show(t), "card", 6)
	var h := Ui.hbox(9)
	b.get_child(0).add_child(h)
	h.add_child(Ui.icon(Icons.build("house", t + 1), 62))
	var v := Ui.vbox(-3)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var n := Ui.label(Loc.t("t.%d" % (t + 1)), 20, Ui.TIER[t].lightened(0.15), Ui.bold)
	n.clip_text = true
	v.add_child(n)
	var r := Ui.hbox(5)
	v.add_child(r)
	var p := Ui.label("", 18)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(p)
	var mi := Ui.icon(null, 22)
	r.add_child(mi)
	var ml := Ui.label("", 18, Ui.TEXT, Ui.bold)
	r.add_child(ml)
	Ui.passive(b)
	live(func() -> void:
		p.text = "%s / %s" % [Loc.num(f.pop[t]), Loc.num(f.pop_max[t])]
		var on: bool = f.houses[t] > 0
		mi.visible = on
		ml.text = "%d %%" % roundi(f.happy[t]) if on else "–"
		mi.texture = Ui.happy_icon(f.happy[t])
		mi.modulate = Ui.happy_color(f.happy[t])
		b.modulate.a = 1.0 if on else 0.6)
	_cards.append(b)
	return b

func _fest() -> Control:
	var f := Game.f()
	var b := Ui.tile(Vector2(0, 84), func() -> void: Game.send({"do": "fest"}), "red", 8, {"tip": Loc.t("ui.fest_tip")})
	var v := Ui.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.get_child(0).add_child(v)
	var h := Ui.hbox(8, BoxContainer.ALIGNMENT_CENTER)
	v.add_child(h)
	h.add_child(Ui.icon(Icons.sym("music"), 26, Ui.GOLD))
	var l := Ui.label(Loc.t("ui.fest"), 21, Ui.TEXT, Ui.bold)
	h.add_child(l)
	var slot := Ui.hbox(0, BoxContainer.ALIGNMENT_CENTER)
	v.add_child(slot)
	var last := [""]
	live(func() -> void:
		b.disabled = f.fest_wait > 0.0
		l.text = Loc.t("ui.fest_on", [Ui.time(f.fest)]) if f.fest > 0.0 else (Loc.t("ui.fest_wait", [Ui.time(f.fest_wait)]) if f.fest_wait > 0.0 else Loc.t("ui.fest"))
		var c := Game.w.ev.fest_cost(f)
		var key := str(f.missing(c)) + str(int(c.money / 10.0)) + str(b.disabled)
		if key != last[0]:
			last[0] = key
			Ui.clear(slot)
			if not b.disabled:
				for g: String in c:
					var a := Ui.amount(g, roundf(c[g]), not f.missing(c).has(g), 22, 16)
					slot.add_child(a)
				slot.add_theme_constant_override("separation", 8)
			Ui.passive(b))
	return b

func _show(t: int) -> void:
	sel = t
	for i in 5:
		_cards[i].add_theme_stylebox_override("normal", Frame9.make("card_on" if i == t else "card", 6))
	# laufende Aktualisierungen der alten Tafel verwerfen, die der Seitenleiste behalten
	if _fixed < 0:
		_fixed = _live.size()
	_live.resize(_fixed)
	Ui.clear(_main)
	var f := Game.f()
	var w := Game.w
	var tr: Dictionary = DB.tiers[t]
	var head := Ui.hbox(10)
	_main.add_child(head)
	var ti := Ui.title(Loc.t("t.%d" % (t + 1)), 26, Ui.TIER[t].lightened(0.2))
	ti.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ti)
	if t < 4:
		var ck := Ui.check(Loc.t("ui.auto_up"), f.auto_up[t], func(on: bool) -> void: Game.send({"do": "auto_up", "tier": t, "on": on}))
		ck.tooltip_text = Loc.t("ui.auto_up_tip")
		head.add_child(ck)
	_main.add_child(Ui.para(Loc.t("ui.tier_%d" % (t + 1)), 19, Ui.DIM))
	# Kennzahlen
	var st := Ui.hbox(8)
	_main.add_child(st)
	st.add_child(_stat("home", Loc.t("ui.houses"), func() -> Array: return [Loc.num(f.houses[t]), Ui.TEXT]))
	st.add_child(_stat("work", Loc.t("ui.workforce"), func() -> Array: return ["%d / %d" % [mini(f.pop[t], f.need[t]), f.need[t]], Ui.TEXT if f.pop[t] >= f.need[t] else Ui.WARN]))
	st.add_child(_stat("person", Loc.t("ui.free_hands"), func() -> Array: return [Loc.num(maxi(f.pop[t] - f.need[t], 0)), Ui.TEXT]))
	st.add_child(_stat("trade", Loc.t("ui.taxes"), func() -> Array: return ["+" + Loc.dec(f.pop[t] * tr.tax * DB.tax_steps[f.tax[t]] * (1.0 + f.bonus("tax")), 0) + " / min", Ui.GOOD]))
	# Steuern
	_main.add_child(_sub("ui.tax_rate"))
	var names := []
	for q in DB.tax_steps:
		names.append("%d %%" % roundi(q * 100.0))
	_main.add_child(Ui.choice(names, f.tax[t], func(i: int) -> void: Game.send({"do": "tax", "tier": t, "step": i}), {"expand": true, "padx": 6, "fs": 19}))
	var cols := Ui.hbox(18)
	_main.add_child(cols)
	var left := Ui.vbox(7)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := Ui.vbox(3)
	right.custom_minimum_size.x = 340
	cols.add_child(right)
	for part in ["basic", "comfort"]:
		left.add_child(_sub("ui.need_" + part))
		var fl := Ui.flow(7, 7)
		left.add_child(fl)
		for s: String in tr[part].services:
			var lv: int = tr[part].services[s]
			fl.add_child(Inspector.need_tile(Icons.sym(Inspector.service_sym(s)), Loc.t("s." + s + ("2" if lv > 1 else "")), func() -> float: return _covered(t, s, lv), true, live))
		for g: String in tr[part].goods:
			fl.add_child(Inspector.need_tile(Icons.good(g), Loc.good(g), func() -> float: return 1.0 if f.free_build else f.sat[t].get(g, 0.0), false, live))
	right.add_child(_sub("ui.mood"))
	for k: String in MOOD:
		var r := Ui.hbox(8)
		right.add_child(r)
		var n := Ui.label(Loc.t("mood." + k), 18, Ui.DIM)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		var v := Ui.label("", 18, Ui.TEXT, Ui.bold)
		r.add_child(v)
		live(func() -> void:
			var x: float = f.mood[t].get(k, 0.0)
			r.visible = absf(x) >= 0.5 or k in ["base", "basic", "comfort", "tax"]
			v.text = "%s%d" % ["+" if x >= 0.0 else "−", absi(roundi(x))]
			v.add_theme_color_override("font_color", Ui.GOOD if x > 0.5 else (Ui.BAD if x < -0.5 else Ui.DIM)))
	var pb := Ui.bar(Ui.GOOD, 16)
	right.add_child(pb)
	live(func() -> void:
		pb.value = f.happy[t] / 100.0
		Ui.bar_color(pb, Ui.happy_color(f.happy[t])))

func _covered(t: int, s: String, lv: int) -> float:
	var n := 0
	var ok := 0
	if Game.f().free_build:
		return 1.0
	for b in Game.w.own(Game.me):
		if b.tier == t + 1 and b.done:
			n += 1
			if b.sv.get(s, 0) >= lv:
				ok += 1
	return float(ok) / n if n > 0 else 0.0

func _sub(key: String) -> Label:
	return Ui.label(Loc.t(key), 20, Ui.GOLD, Ui.bold)

func _stat(sym: String, name_: String, get_: Callable) -> Control:
	var p := Ui.panel("slot", [10, 6, 10, 7])
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := Ui.hbox(8)
	p.add_child(h)
	h.add_child(Ui.icon(Icons.sym(sym), 28, Ui.GOLD))
	var v := Ui.vbox(-4)
	h.add_child(v)
	v.add_child(Ui.label(name_, 16, Ui.DIM))
	var l := Ui.label("", 20, Ui.TEXT, Ui.bold)
	v.add_child(l)
	live(func() -> void:
		var r: Array = get_.call()
		l.text = r[0]
		l.add_theme_color_override("font_color", r[1]))
	return p
