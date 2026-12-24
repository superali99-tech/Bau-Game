class_name WinArmy
extends Win
## Heer und Flotte im Ueberblick.

var _list: VBoxContainer
var _key := ""
var _head: HBoxContainer

func _init() -> void:
	super(Loc.t("win.army"), Vector2(1060, 630), "military")

func build() -> void:
	var w := Game.w
	var f := Game.f()
	_head = Ui.hbox(8)
	body.add_child(_head)
	for q in [["military", "ui.power", func() -> String: return Loc.num(w.mil.power(f.id))], ["people", "ui.soldiers", func() -> String: return Loc.num(_men())],
			["trade", "ui.upkeep", func() -> String: return "−%s / min" % Loc.num(w.mil.upkeep(f))], ["skull", "ui.at_war", func() -> String: return _wars()]]:
		var p := Ui.panel("slot", [12, 6, 12, 7])
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_head.add_child(p)
		var h := Ui.hbox(9)
		p.add_child(h)
		h.add_child(Ui.icon(Icons.sym(q[0]), 30, Ui.GOLD))
		var v := Ui.vbox(-4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(Ui.label(Loc.t(q[1]), 16, Ui.DIM))
		var l := Ui.label("", 20, Ui.TEXT, Ui.bold)
		l.clip_text = true
		v.add_child(l)
		live(func() -> void: l.text = q[2].call())
	var sc := Ui.scroll()
	body.add_child(sc)
	_list = Ui.vbox(6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	var foot := Ui.hbox(10)
	body.add_child(foot)
	foot.add_child(Ui.btn(Loc.t("ui.all_army"), func() -> void: _pick(w.mil.of(f.id).filter(func(s: Squad) -> bool: return not s.def.ship)), {"icon": "target"}))
	foot.add_child(Ui.btn(Loc.t("ui.all_fleet"), func() -> void: _pick(w.mil.of(f.id).filter(func(s: Squad) -> bool: return s.def.ship)), {"icon": "anchor"}))
	foot.add_child(Ui.spacer())
	foot.add_child(Ui.label(Loc.t("ui.army_hint"), 18, Ui.DIM))
	_sync()

func _men() -> int:
	var n := 0
	for s in Game.w.mil.of(Game.me):
		n += s.men()
	return n

func _wars() -> String:
	var o := PackedStringArray()
	for g in Game.w.factions:
		if g.id != Game.me and not g.npc and g.alive and Game.f().at_war(g.id):
			o.append(g.name)
	return ", ".join(o) if o.size() > 0 else Loc.t("ui.nobody")

func _pick(l: Array) -> void:
	if l.is_empty():
		return
	var h := hud
	var ids := l.map(func(s: Squad) -> int: return s.id)
	close()
	h.tools.select(null)
	h.tools.select_squads(ids)
	h.army._goto()

func _sync() -> void:
	var w := Game.w
	var f := Game.f()
	var ids := []
	for s in w.mil.of(f.id):
		ids.append(s.id)
	var camps := []
	for b in w.own(f.id):
		if b.done and (b.def.has("trains") or b.def.has("ships")):
			camps.append(b)
	var key := str(ids) + str(camps.size())
	if key == _key:
		return
	_key = key
	_live.resize(4)
	Ui.clear(_list)
	if camps.size() > 0:
		_list.add_child(Ui.label(Loc.t("ui.camps"), 20, Ui.GOLD, Ui.bold))
		var fl := Ui.flow(6, 6)
		_list.add_child(fl)
		for b: Building in camps:
			var t := Ui.tile(Vector2(196, 66), func() -> void:
				var h := hud
				close()
				h.view.rig.fly_to(Vector3(b.center().x, 0, b.center().y), 130.0)
				h.tools.select(b), "card", 5)
			var h := Ui.hbox(8)
			t.get_child(0).add_child(h)
			h.add_child(Ui.icon(Icons.build(b.type, 1), 56))
			var v := Ui.vbox(-2)
			v.alignment = BoxContainer.ALIGNMENT_CENTER
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(v)
			var bn := Ui.label(Loc.building(b.type), 18, Ui.TEXT, Ui.bold)
			bn.clip_text = true
			v.add_child(bn)
			var s := Ui.label("", 16, Ui.DIM)
			v.add_child(s)
			Ui.passive(t)
			fl.add_child(t)
			live(func() -> void:
				s.text = Loc.t("ui.queue_n", [b.queue.size()]) if b.queue.size() > 0 else Loc.t("ui.ready"))
	else:
		_list.add_child(Ui.para(Loc.t("ui.no_camp"), 20, Ui.DIM))
	var l := w.mil.of(f.id)
	if l.is_empty():
		_list.add_child(Ui.para(Loc.t("ui.no_army"), 20, Ui.DIM))
		return
	_list.add_child(Ui.label(Loc.t("ui.squads"), 20, Ui.GOLD, Ui.bold))
	for s in l:
		_list.add_child(_row(s))

func _row(s: Squad) -> Control:
	var b := Ui.tile(Vector2(0, 66), func() -> void: _pick([s]), "card", 5)
	var h := Ui.hbox(12)
	b.get_child(0).add_child(h)
	h.add_child(Ui.icon(Icons.unit(s.type), 54))
	var n := Ui.label(Loc.t("u." + s.type), 20, Ui.TEXT, Ui.bold)
	n.custom_minimum_size.x = 190
	h.add_child(n)
	var m := Ui.label("", 19, Ui.DIM)
	m.custom_minimum_size.x = 110
	h.add_child(m)
	var pb := Ui.bar(Ui.GOOD, 14)
	h.add_child(pb)
	var st := Ui.label("", 19, Ui.DIM)
	st.custom_minimum_size.x = 190
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(st)
	h.add_child(Ui.icon(Icons.sym("right"), 24, Ui.GOLD))
	Ui.passive(b)
	live(func() -> void:
		m.text = Loc.t("ui.men", [s.men()]) if s.def.men > 1 else ""
		pb.value = clampf(s.hp / s.hp_max, 0.0, 1.0)
		Ui.bar_color(pb, Ui.happy_color(pb.value * 80.0))
		st.text = Loc.t("sq.fight" if s.state == Squad.FIGHT else ("sq.sea" if s.at_sea else ("sq.move" if s.state == Squad.MOVE else "sq.idle")))
		st.add_theme_color_override("font_color", Ui.BAD if s.state == Squad.FIGHT else Ui.DIM))
	return b

func refresh() -> void:
	_sync()
	super.refresh()
