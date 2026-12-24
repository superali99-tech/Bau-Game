class_name WinGoals
extends Win
## Rang, Ruhm, Kapitelziele, Auftrag und Inseln des Archipels.

func _init() -> void:
	super(Loc.t("win.goals"), Vector2(1090, 640), "wreath")

func build() -> void:
	var w := Game.w
	var f := Game.f()
	var h := Ui.hbox(18)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	# Raenge
	var l := Ui.vbox(6)
	l.custom_minimum_size.x = 390
	h.add_child(l)
	var top := Ui.hbox(12)
	l.add_child(top)
	top.add_child(Ui.icon(Icons.sym("wreath"), 72, Ui.GOLD))
	var tv := Ui.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(tv)
	var rn := Ui.title("", 25)
	tv.add_child(rn)
	var ft := Ui.label("", 19)
	tv.add_child(ft)
	var pb := Ui.bar(Ui.GOLD, 14)
	tv.add_child(pb)
	live(func() -> void:
		rn.text = Loc.t("rank.%d" % f.rank)
		var a: float = Events.RANKS[f.rank]
		var last: bool = f.rank + 1 >= Events.RANKS.size()
		var b: float = Events.RANKS[mini(f.rank + 1, Events.RANKS.size() - 1)]
		ft.text = Loc.t("ui.fame_n", [Loc.num(f.fame)]) if last else Loc.t("ui.fame_of", [Loc.num(f.fame), Loc.num(b)])
		pb.value = 1.0 if last else clampf((f.fame - a) / (b - a), 0.0, 1.0))
	l.add_child(Ui.para(Loc.t("ui.fame_tip"), 18, Ui.DIM))
	var ranks := Ui.vbox(2)
	l.add_child(ranks)
	for i in range(Events.RANKS.size() - 1, -1, -1):
		var r := Ui.hbox(8)
		ranks.add_child(r)
		var ic := Ui.icon(Icons.sym("star"), 20)
		r.add_child(ic)
		var n := Ui.label(Loc.t("rank.%d" % i), 19)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		r.add_child(Ui.label(str(Events.RANKS[i]), 18, Ui.DIM))
		live(func() -> void:
			ic.modulate = Ui.GOLD if i <= f.rank else Color(0.4, 0.36, 0.3)
			n.add_theme_color_override("font_color", Ui.GOLD if i == f.rank else (Ui.TEXT if i < f.rank else Ui.DIM)))
	# Rechte Seite
	var sc := Ui.scroll()
	h.add_child(sc)
	var v := Ui.vbox(9)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	if w.story.on:
		var ch := w.story.current()
		v.add_child(Ui.title(Loc.t(ch.title), 22))
		var gb := Ui.vbox(4)
		v.add_child(gb)
		var last := [""]
		live(func() -> void:
			if str(w.story.progress) == last[0] or not w.story.on:
				return
			last[0] = str(w.story.progress)
			Ui.clear(gb)
			var gl: Array = w.story.current().get("goals", [])
			for i in gl.size():
				var p: Array = w.story.progress[i] if i < w.story.progress.size() else [0.0, 1.0]
				var r := Ui.hbox(8)
				gb.add_child(r)
				var ok: bool = p[0] >= p[1]
				r.add_child(Ui.icon(Icons.sym("check" if ok else "target"), 22, Ui.GOOD if ok else Ui.GOLD))
				r.add_child(Ui.para(Loc.t(gl[i].text), 20, Ui.DIM if ok else Ui.TEXT))
				if p[1] > 1.0:
					r.add_child(Ui.label("%s / %s" % [Loc.short(floorf(p[0])), Loc.short(p[1])], 19, Ui.GOLD, Ui.bold)))
		var bt := Ui.hbox(8)
		v.add_child(bt)
		if ch.get("talk", []).size() > 0:
			bt.add_child(Ui.btn(Loc.t("ui.reread"), func() -> void:
				var hd := hud
				close()
				hd._on_chapter(ch), {"icon": "chat", "min": Vector2(0, 48), "fs": 19}))
		if w.cfg.get("mode", "") != "campaign":
			bt.add_child(Ui.btn(Loc.t("ui.skip_tutorial"), func() -> void:
				hud.confirm(Loc.t("ui.skip_ask"), func() -> void:
					Game.send({"do": "story", "act": "skip"})
					close()), {"min": Vector2(0, 48), "fs": 19}))
		v.add_child(Ui.rule())
	# Inseln
	v.add_child(Ui.title(Loc.t("ui.archipelago"), 22))
	v.add_child(Ui.para(Loc.t("ui.islands_tip"), 18, Ui.DIM))
	var fl := Ui.flow(6, 6)
	v.add_child(fl)
	var isles: Array = w.map.islands.duplicate()
	isles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cells > b.cells)
	for isl: Dictionary in isles:
		var rid := int(isl.rid)
		var t := Ui.tile(Vector2(300, 66), func() -> void:
			var hd := hud
			close()
			hd.view.rig.fly_to(Vector3(isl.center[0] * 4.0, 0, isl.center[1] * 4.0), 520.0), "card", 5)
		var q := Ui.hbox(8)
		t.get_child(0).add_child(q)
		var fi := Ui.icon(Icons.sym("home"), 30)
		q.add_child(fi)
		var iv := Ui.vbox(-4)
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		iv.alignment = BoxContainer.ALIGNMENT_CENTER
		q.add_child(iv)
		var nm := Ui.label(str(isl.get("name", "Insula " + Loc.roman(rid + 1))), 18, Ui.TEXT, Ui.bold)
		nm.clip_text = true
		iv.add_child(nm)
		var ow := Ui.label("", 16, Ui.DIM)
		ow.clip_text = true
		iv.add_child(ow)
		var kinds := []
		for d: Dictionary in w.map.deposits:
			if int(d.island) == rid and not kinds.has(d.type):
				kinds.append(d.type)
		var ki := Ui.hbox(0)
		q.add_child(ki)
		for k: String in kinds.slice(0, 5):
			ki.add_child(Ui.icon(Icons.good({"iron": "iron_ore", "copper": "copper_ore", "tin": "tin_ore", "gold": "gold_ore"}.get(k, k)), 23))
		Ui.passive(t)
		fl.add_child(t)
		live(func() -> void:
			var o: int = w.owner.get(rid, -1)
			ow.text = Loc.t("ui.free_island") if o < 0 else w.factions[o].name
			fi.modulate = Color(0.55, 0.5, 0.45) if o < 0 else w.factions[o].color.lightened(0.35))
