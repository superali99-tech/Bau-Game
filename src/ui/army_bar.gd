class_name ArmyBar
extends LivePanel
## Leiste fuer ausgewaehlte Truppen.

var hud: Hud
var _key := ""

func _init(h: Hud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Frame9.make("box", [12, 9, 12, 9]))
	visible = false
	hud.tools.army_changed.connect(update_sel)

func update_sel() -> void:
	visible = hud.tools.squads.size() > 0 or hud.tools.box_mode
	_key = ""
	refresh()

func refresh() -> void:
	if not visible or Game.w == null:
		return
	var ids := hud.tools.squads.keys()
	var k := str(ids) + str(hud.tools.box_mode)
	if k != _key:
		_key = k
		_build(ids)
	super.refresh()

func _build(ids: Array) -> void:
	reset_live()
	Ui.clear(self)
	var h := Ui.hbox(8)
	add_child(h)
	var by := {}
	for id: int in ids:
		var s: Squad = Game.w.mil.squads.get(id)
		if s:
			if not by.has(s.type):
				by[s.type] = []
			by[s.type].append(s)
	for u: String in by:
		var l: Array = by[u]
		var t := Ui.tile(Vector2(92, 92), func() -> void:
			hud.tools.select_squads(l.map(func(s: Squad) -> int: return s.id)), "card", 4, {"tip": Loc.t("u." + u)})
		var v := Ui.vbox(0)
		t.get_child(0).add_child(v)
		v.add_child(Ui.icon(Icons.unit(u), 54))
		var pb := Ui.bar(Ui.GOOD, 9)
		v.add_child(pb)
		var n := Ui.label("", 16, Ui.TEXT, Ui.bold)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		Ui.passive(t)
		h.add_child(t)
		live(func() -> void:
			var hp := 0.0
			var mx := 0.0
			var men := 0
			for s: Squad in l:
				hp += maxf(s.hp, 0.0)
				mx += s.hp_max
				men += s.men()
			pb.value = hp / maxf(mx, 1.0)
			Ui.bar_color(pb, Ui.happy_color(pb.value * 75.0))
			n.text = "%d×  %d" % [l.size(), men] if DB.units[u].men > 1 else "%d×" % l.size())
	if ids.is_empty():
		h.add_child(Ui.label(Loc.t("ui.box_hint"), 19, Ui.DIM))
	var tools := hud.tools
	var pk := func() -> PackedInt32Array: return PackedInt32Array(tools.squads.keys())
	for q in [["target", "ui.all_army", func() -> void: tools.select_squads(Game.w.mil.of(Game.me).map(func(s: Squad) -> int: return s.id))],
			["stop", "ui.army_stop", func() -> void: Game.send({"do": "stop", "ids": pk.call()})],
			["merge", "ui.army_merge", func() -> void: Game.send({"do": "merge", "ids": pk.call()})],
			["disband", "ui.army_disband", func() -> void: hud.confirm(Loc.t("ui.disband_ask"), func() -> void: Game.send({"do": "disband", "ids": pk.call()}))],
			["zoom", "ui.army_goto", func() -> void: _goto()]]:
		h.add_child(Ui.btn("", q[2], {"icon": q[0], "min": Vector2(60, 60), "tip": Loc.t(q[1])}))
	h.add_child(Ui.btn("", func() -> void: tools._army_clear(), {"icon": "close", "min": Vector2(60, 60), "tip": Loc.t("ui.cancel"), "icol": Ui.BAD}))

func _goto() -> void:
	for id: int in hud.tools.squads:
		var s: Squad = Game.w.mil.squads.get(id)
		if s:
			hud.view.rig.fly_to(Vector3(s.x, 0, s.z), minf(hud.view.rig.dist, 120.0))
			return
