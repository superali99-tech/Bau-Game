class_name Inspector
extends LivePanel
## Rechte Tafel: Einzelheiten zum gewaehlten Gebaeude oder Buerger.

const WHY := {"fire": "fire", "paused": "pause", "road": "road", "store": "store", "staff": "people", "aqueduct": "aqueduct", "water": "water"}

var hud: Hud
var b: Building
var p: PeopleView.Walker
var follow := false
var _body: VBoxContainer
var _key := ""

func _init(h: Hud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Frame9.make("panel", [18, 16, 16, 16]))
	custom_minimum_size.x = 384
	visible = false

func show_item(what: Variant) -> void:
	b = what if what is Building else null
	p = what if what is PeopleView.Walker else null
	follow = false
	visible = b != null or p != null
	_key = ""
	if visible:
		refresh()

func _state_key() -> String:
	if b:
		return "%d/%d/%d/%s/%s/%s/%d/%s" % [b.id, b.level, b.tier, b.done, b.paused, b.ruin, b.queue.size(), b.hp < Game.w.max_hp(b) * 0.98]
	return "p%d" % p.seed_

func refresh() -> void:
	if not visible or Game.w == null:
		return
	if b and not Game.w.buildings.has(b.id):
		show_item(null)
		return
	var k := _state_key()
	if k != _key:
		_key = k
		_build()
	super.refresh()

func _build() -> void:
	reset_live()
	Ui.clear(self)
	var root := Ui.vbox(6)
	add_child(root)
	if p:
		_person(root)
		return
	var mine := b.fid == Game.me
	_header(root)
	var sc := Ui.scroll()
	root.add_child(sc)
	_body = Ui.vbox(9)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_body)
	_status()
	if not mine:
		_foreign()
		return
	if b.done and not b.ruin:
		if b.is_house():
			_house()
		else:
			_work()
		if b.def.has("trains") or b.def.has("ships"):
			_train()
	_buttons(root)

func _header(root: VBoxContainer) -> void:
	var h := Ui.hbox(10)
	root.add_child(h)
	var pic := Ui.icon(Icons.build(b.type, maxi(b.tier, 1)), 74)
	pic.custom_minimum_size = Vector2(92, 70)
	h.add_child(pic)
	var v := Ui.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var t := Ui.title(Loc.t("t.%d.h" % b.tier) if b.is_house() else Loc.building(b.type), 21)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_constant_override("line_spacing", -7)
	v.add_child(t)
	var s := Ui.hbox(4)
	v.add_child(s)
	if b.is_house():
		s.add_child(Ui.label(Loc.t("t.%d" % b.tier), 18, Ui.TIER[b.tier - 1], Ui.bold))
	elif not Game.w.upgrade_cost(Game.f(), b).is_empty() or b.level > 1:
		for i in 3:
			s.add_child(Ui.icon(Icons.sym("star"), 20, Ui.GOLD if i < b.level else Color(0.4, 0.35, 0.3)))
	if b.fid != Game.me:
		s.add_child(Ui.label(Game.w.factions[b.fid].name, 18, Game.w.factions[b.fid].color.lightened(0.4)))
	h.add_child(Ui.btn("", func() -> void: hud.tools.select(null), {"icon": "close", "min": Vector2(50, 50), "isize": 24}))
	root.add_child(Ui.rule())

func _status() -> void:
	var h := Ui.hbox(8)
	_body.add_child(h)
	var ic := Ui.icon(Icons.sym("check"), 26, Ui.GOOD)
	var l := Ui.para("", 19)
	h.add_child(ic)
	h.add_child(l)
	var pb := Ui.bar(Ui.GOLD, 14)
	_body.add_child(pb)
	live(func() -> void:
		var txt := Loc.t("st.ok")
		var sym := "check"
		var col := Ui.GOOD
		pb.visible = false
		if b.ruin:
			txt = Loc.t("st.ruin")
			sym = "skull"
			col = Ui.BAD
		elif not b.done:
			txt = Loc.t("st.build", [int(b.progress * 100.0)])
			sym = "work"
			col = Ui.GOLD
			pb.visible = true
			pb.value = b.progress
		elif b.fire > 0.0:
			txt = Loc.t("why.fire")
			sym = "fire"
			col = Ui.BAD
		elif b.is_house() or b.def.passive:
			txt = Loc.t("bd." + b.type) if b.def.passive else Loc.t("st.house_road") if b.dist < 0.0 else Loc.t("st.lived")
			sym = "home"
			col = Ui.WARN if b.is_house() and b.dist < 0.0 else Ui.GOOD
		elif b.why != "" and b.fid == Game.me:
			txt = Loc.t("why.input", [Loc.good(b.why.get_slice(".", 2))]) if b.why.begins_with("why.input.") else Loc.t(b.why)
			var k: String = b.why.get_slice(".", 1)
			sym = WHY.get(k, "info")
			col = Ui.WARN
		l.text = txt
		l.add_theme_color_override("font_color", col if col != Ui.GOOD else Ui.TEXT)
		ic.texture = Icons.sym(sym)
		ic.modulate = col)
	if b.hp < Game.w.max_hp(b) * 0.98:
		var hh := Ui.hbox(8)
		_body.add_child(hh)
		hh.add_child(Ui.icon(Icons.sym("heart"), 22, Ui.BAD))
		var hb := Ui.bar(Ui.BAD, 14)
		hh.add_child(hb)
		live(func() -> void: hb.value = clampf(b.hp / Game.w.max_hp(b), 0.0, 1.0))
		if b.fid == Game.me:
			hh.add_child(Ui.btn(Loc.t("ui.repair"), func() -> void: Game.send({"do": "repair", "id": b.id}), {"icon": "repair", "min": Vector2(0, 44), "fs": 18, "isize": 22}))

func _line(sym: Variant, name_: String, get_: Callable) -> void:
	var h := Ui.hbox(8)
	_body.add_child(h)
	h.add_child(Ui.icon(Icons.sym(sym) if sym is String else sym, 24, Ui.GOLD if sym is String else Color.WHITE))
	var n := Ui.label(name_, 19, Ui.DIM)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	var v := Ui.label("", 20, Ui.TEXT, Ui.bold)
	h.add_child(v)
	live(func() -> void:
		var r: Variant = get_.call()
		if r is Array:
			v.text = r[0]
			v.add_theme_color_override("font_color", r[1])
		else:
			v.text = str(r))

func _work() -> void:
	var w := Game.w
	var f := Game.f()
	var d := b.def
	if d.time > 0.0:
		var row := Ui.hbox(6, BoxContainer.ALIGNMENT_CENTER)
		var box := Ui.panel("slot", [8, 6, 8, 6])
		box.add_child(row)
		_body.add_child(box)
		for g: String in d.in:
			row.add_child(_store_tile(g, true))
		if not d.in.is_empty():
			row.add_child(Ui.icon(Icons.sym("right"), 26, Ui.GOLD))
		for g: String in d.out:
			row.add_child(_store_tile(g, false))
		var pb := Ui.bar(Ui.GOOD, 10)
		_body.add_child(pb)
		live(func() -> void: pb.value = b.t / d.time)
		_line("stats", Loc.t("ui.eff"), func() -> Variant: return ["%d %%" % roundi(b.eff * 100.0), Ui.happy_color(b.eff * 70.0)])
		for g: String in d.out:
			_line(Icons.good(g), Loc.t("ui.per_min", [Loc.t("ui.money") if g == "money" else Loc.good(g)]), func() -> Variant: return Loc.dec(w.eco.rate_of(b, g), 1))
	if d.wt > 0:
		_line("people", Loc.t("t.%d" % d.wt), func() -> Variant:
			var need := w.eco.workers_of(b)
			var have := roundi(need * f.ratio[d.wt - 1])
			return ["%d / %d" % [have, need], Ui.GOOD if have >= need else Ui.WARN])
	if d.up > 0.0:
		_line(Icons.good("money"), Loc.t("ui.upkeep"), func() -> Variant: return "−%s / min" % Loc.dec(w.eco.upkeep_of(b), 0))
	if d.has("store"):
		_line("store", Loc.t("ui.capacity"), func() -> Variant: return "%d" % int(f.capacity))
		_body.add_child(Ui.btn(Loc.t("ui.open_store"), func() -> void: hud.open("trade"), {"icon": "store", "min": Vector2(0, 48)}))
	if d.has("service") or d.has("water_dist"):
		var kind: String = "s." + d.service[0] if d.has("service") else "s.water2"
		_line("home", Loc.t(kind), func() -> Variant: return Loc.t("ui.reach", [hud.tools._houses_in(b.center() / 4.0, w.ppl.radius_of(b))]))
	if d.has("fame"):
		_line("wreath", Loc.t("ui.fame"), func() -> Variant: return "+%d" % int(d.fame))
	if d.has("happy"):
		_line("happy", Loc.t("ui.mood"), func() -> Variant: return "+%s" % Loc.dec(d.happy, 0))
	if d.has("store") or d.time <= 0.0:
		_body.add_child(Ui.para(Loc.t("bd." + b.type), 17, Ui.DIM))

func _store_tile(g: String, input: bool) -> Control:
	var v := Ui.vbox(-3)
	v.add_child(Ui.icon(Icons.good(g), 44))
	var l := Ui.label("", 17, Ui.TEXT, Ui.bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	v.tooltip_text = Loc.t("ui.money") if g == "money" else Loc.good(g)
	live(func() -> void:
		var x: float = b.inv.get(g, 0.0) if input else b.out.get(g, 0.0)
		l.text = "+%s" % Loc.dec(b.def.out[g], 0) if g == "money" else str(int(x))
		l.add_theme_color_override("font_color", Ui.BAD if input and x < b.def.in[g] else Ui.TEXT))
	return v

func _house() -> void:
	var f := Game.f()
	var t := b.tier - 1
	var tr: Dictionary = DB.tiers[t]
	_line("people", Loc.t("ui.inhabitants"), func() -> Variant: return "%d / %d" % [b.pop, tr.house])
	_line("happy", Loc.t("ui.mood"), func() -> Variant: return ["%d %%" % roundi(f.happy[t]), Ui.happy_color(f.happy[t])])
	for part in ["basic", "comfort"]:
		_body.add_child(Ui.label(Loc.t("ui.need_" + part), 18, Ui.GOLD, Ui.bold))
		var fl := Ui.flow(6, 6)
		_body.add_child(fl)
		for s: String in tr[part].services:
			fl.add_child(need_tile(Icons.sym(service_sym(s)), Loc.t("s." + s + ("2" if tr[part].services[s] > 1 else "")), func() -> float: return 1.0 if b.sv.get(s, 0) >= tr[part].services[s] or f.free_build else 0.0, true, live))
		for g: String in tr[part].goods:
			fl.add_child(need_tile(Icons.good(g), Loc.good(g), func() -> float: return f.sat[t].get(g, 0.0) if b.sv.get("market", 0) > 0 and b.dist >= 0.0 else 0.0, false, live))
	if t < 4:
		var hint := Ui.para("", 17, Ui.DIM)
		_body.add_child(hint)
		live(func() -> void:
			hint.text = Loc.t("ui.up_ready" if b.can_up else "ui.up_wait", [Loc.t("t.%d" % (t + 2))])
			hint.add_theme_color_override("font_color", Ui.GOOD if b.can_up else Ui.DIM))

static func service_sym(s: String) -> String:
	return {"market": "store", "water": "water", "religion": "cat_public", "tavern": "cat_crafts", "safety": "cat_military", "bath": "water", "education": "research", "culture": "music", "health": "heart", "entertainment": "star", "justice": "trade"}.get(s, "info")

## Bedarfskachel mit kleinem Balken darunter.
static func need_tile(tex: Texture2D, name_: String, get_: Callable, sym: bool, live_: Callable) -> Control:
	var v := Ui.vbox(2)
	v.tooltip_text = name_
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	var box := Ui.panel("slot", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := Ui.icon(tex, 36, Ui.GOLD if sym else Color.WHITE)
	box.add_child(ic)
	v.add_child(box)
	var pb := Ui.bar(Ui.GOOD, 8)
	pb.custom_minimum_size.x = 44
	v.add_child(pb)
	live_.call(func() -> void:
		var x: float = get_.call()
		pb.value = maxf(x, 0.06)
		Ui.bar_color(pb, Ui.BAD if x < 0.35 else (Ui.WARN if x < 0.85 else Ui.GOOD))
		ic.self_modulate.a = 1.0 if x > 0.3 else 0.5)
	return v

func _train() -> void:
	var w := Game.w
	var f := Game.f()
	_body.add_child(Ui.label(Loc.t("ui.ships" if b.def.has("ships") else "ui.train"), 18, Ui.GOLD, Ui.bold))
	var units: Array = b.def.get("trains", []) + b.def.get("ships", [])
	for u: String in units:
		var on := w.mil.unit_unlocked(f, u)
		var t := Ui.tile(Vector2(0, 74), func() -> void: Game.send({"do": "train", "b": b.id, "unit": u}), "card", 6, {"tip": Loc.t("ud." + u)})
		t.disabled = not on
		var h := Ui.hbox(8)
		t.get_child(0).add_child(h)
		h.add_child(Ui.icon(Icons.unit(u), 60, Color.WHITE if on else Color(0.5, 0.5, 0.5)))
		var v := Ui.vbox(-1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		var d: Dictionary = DB.units[u]
		v.add_child(Ui.label(Loc.t("u." + u) + (" (%d)" % d.men if d.men > 1 else ""), 19, Ui.TEXT if on else Ui.DIM, Ui.bold))
		if on:
			var slot := Ui.hbox(0)
			v.add_child(slot)
			var last := [""]
			live(func() -> void:
				var c := w.mil.train_cost(f, u)
				var key := str(f.missing(c))
				if key != last[0]:
					last[0] = key
					Ui.clear(slot)
					var r := Ui.cost_row(c, f, 21, 16)
					r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					slot.add_child(r)
					Ui.passive(slot))
		else:
			v.add_child(Ui.label("%d %s" % [int(d.unlock[1]), Loc.t("t.%d" % int(d.unlock[0]))], 17, Ui.DIM))
		Ui.passive(t)
		_body.add_child(t)
	if b.queue.size() > 0:
		var h := Ui.hbox(8)
		_body.add_child(h)
		h.add_child(Ui.icon(Icons.unit(b.queue[0][0]), 40))
		var pb := Ui.bar(Ui.GOLD, 14)
		h.add_child(pb)
		h.add_child(Ui.label("×%d" % b.queue.size(), 19))
		h.add_child(Ui.btn("", func() -> void: Game.send({"do": "untrain", "b": b.id}), {"icon": "close", "min": Vector2(44, 44), "isize": 20}))
		live(func() -> void:
			if b.queue.size() > 0:
				pb.value = 1.0 - b.queue[0][1] / maxf(b.queue[0][2], 0.1))
	if b.def.has("trains"):
		_body.add_child(Ui.btn(Loc.t("tool.rally"), func() -> void: hud.tools.start("rally", b), {"icon": "goal", "min": Vector2(0, 46), "fs": 18}))

func _buttons(root: VBoxContainer) -> void:
	root.add_child(Ui.rule())
	var w := Game.w
	var f := Game.f()
	var h := Ui.hbox(6, BoxContainer.ALIGNMENT_CENTER)
	var up := w.upgrade_cost(f, b)
	if b.done and not up.is_empty():
		var c := Ui.hbox(8)
		root.add_child(c)
		var ub := Ui.btn("", func() -> void: Game.send({"do": "upgrade", "ids": PackedInt32Array([b.id])}), {"icon": "upgrade", "style": "green", "pad": 8, "min": Vector2(62, 56), "tip": Loc.t("ui.upgrade"), "icol": Color("f4ffd8")})
		c.add_child(ub)
		var v := Ui.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_child(v)
		var l := Ui.label("", 16, Ui.DIM)
		var slot := Ui.hbox(0)
		v.add_child(slot)
		v.add_child(l)
		var last := [""]
		live(func() -> void:
			var e := w.upgrade_err(f, b)
			ub.disabled = e != ""
			l.text = "" if e == "" or e == "err.cost" else Loc.t(e)
			l.visible = l.text != ""
			var key := str(f.missing(up)) + "x"
			if key != last[0]:
				last[0] = key
				Ui.clear(slot)
				var r := Ui.cost_row(up, f, 23, 17)
				r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				slot.add_child(r))
	root.add_child(h)
	if b.done and b.def.kind != "wall" and b.def.kind != "gate" and not b.is_house() and (b.def.time > 0.0 or b.def.has("service")):
		h.add_child(Ui.btn("", func() -> void: Game.send({"do": "pause", "ids": PackedInt32Array([b.id]), "on": not b.paused}), {"icon": "play" if b.paused else "pause", "min": Vector2(62, 56), "tip": Loc.t("ui.resume" if b.paused else "ui.halt")}))
	if b.def.kind != "wall" and b.def.kind != "gate":
		h.add_child(Ui.btn("", func() -> void: hud.tools.start("move", b), {"icon": "move", "min": Vector2(62, 56), "tip": Loc.t("tool.move")}))
	h.add_child(Ui.btn("", func() -> void: hud.tools.start("place" if b.def.kind != "wall" else "wall", b.type), {"icon": "pipette", "min": Vector2(62, 56), "tip": Loc.t("ui.copy")}))
	h.add_child(Ui.btn("", func() -> void: hud.confirm(Loc.t("ui.raze_ask", [Loc.building(b.type)]), func() -> void: Game.send({"do": "raze", "ids": PackedInt32Array([b.id]), "cells": PackedInt32Array()})), {"icon": "demolish", "min": Vector2(62, 56), "tip": Loc.t("tool.raze"), "icol": Ui.BAD}))

func _foreign() -> void:
	var f := Game.w.factions[b.fid]
	_body.add_child(Ui.para(Loc.t("bd." + b.type), 18, Ui.DIM))
	if not f.npc:
		_body.add_child(Ui.btn(Loc.t("ui.diplomacy"), func() -> void: hud.open("diplomacy", b.fid), {"icon": "diplomacy"}))

# ---------------------------------------------------------------- Buerger

func _person(root: VBoxContainer) -> void:
	var pv := hud.view.people
	var h := Ui.hbox(10)
	root.add_child(h)
	h.add_child(Ui.icon(Icons.sym("person"), 54, Ui.TIER[clampi(p.tier - 1, 0, 4)]))
	var v := Ui.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var t := Ui.title(pv.name_of(p), 21)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_constant_override("line_spacing", -7)
	v.add_child(t)
	v.add_child(Ui.label(Loc.t("ui.child") if p.sex == 2 else Loc.t("t.%d" % p.tier), 18, Ui.DIM))
	h.add_child(Ui.btn("", func() -> void: hud.tools.select(null), {"icon": "close", "min": Vector2(50, 50), "isize": 24}))
	root.add_child(Ui.rule())
	_body = Ui.vbox(9)
	root.add_child(_body)
	_line("home", Loc.t("ui.home"), func() -> Variant: return Loc.t("t.%d.h" % p.home.tier) if p.home and p.home.tier > 0 else "–")
	_line("work", Loc.t("ui.job"), func() -> Variant: return Loc.building(p.job.type) if p.job else (Loc.t("ui.child_job") if p.sex == 2 else Loc.t("ui.nojob")))
	var l := Ui.para("", 20, Ui.TEXT)
	_body.add_child(l)
	live(func() -> void:
		if p.gone or p.slot < 0:
			l.text = Loc.t("act.inside")
			return
		var a := p.act if p.act != "walk" else p.next_act
		var where := Loc.building(p.place.type) if p.place else ""
		var s := Loc.t("act." + a, {"b": where if where != "" else (Loc.building(p.job.type) if p.job else "")})
		l.text = Loc.t("act.way", {"a": s}) if p.act == "walk" else s)
	var row := Ui.hbox(6)
	_body.add_child(row)
	row.add_child(Ui.btn(Loc.t("ui.follow"), func(on: bool) -> void: follow = on, {"icon": "eye", "toggle": true}))
	row.add_child(Ui.btn("", func() -> void: hud.tools.select(p.home), {"icon": "home", "min": Vector2(56, 52)}))

func _process(_dt: float) -> void:
	if follow and p and visible:
		if p.gone or p.slot < 0:
			return
		var q := hud.view.people.where(p, Game.sim_time())
		var rig := hud.view.rig
		rig.focus = Vector3(q.x, 0, q.y)
		rig.dist = minf(rig.dist, 14.0)
