class_name WinCampaign
extends Win
## Kampagne: Vorgeschichte, Kapitelliste, Start.

var _diff := 1

func _init() -> void:
	super(Loc.t("menu.campaign"), Vector2(1100, 650), "wreath")

func build() -> void:
	var h := Ui.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var l := Ui.vbox(10)
	l.custom_minimum_size.x = 420
	h.add_child(l)
	var fh := Ui.hbox(14)
	l.add_child(fh)
	var fr := Ui.panel("slot", 4)
	fr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	fh.add_child(fr)
	fr.add_child(Ui.icon(Ui.portrait("hadrian"), 136))
	var tv := Ui.vbox(4)
	fh.add_child(tv)
	tv.add_child(Ui.title(Loc.t("camp.title"), 23))
	tv.add_child(Ui.label("Anno Domini CXVII", 19, Ui.DIM, Ui.italic))
	l.add_child(Ui.para(Loc.t("camp.text"), 20))
	l.add_child(Ui.label(Loc.t("ui.difficulty"), 20, Ui.DIM))
	l.add_child(Ui.choice([Loc.t("diff.0"), Loc.t("diff.1"), Loc.t("diff.2")], _diff, func(i: int) -> void: _diff = i, {"expand": true, "padx": 8}))
	var sc := Ui.scroll()
	h.add_child(sc)
	var v := Ui.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# weitester Fortschritt aus den Spielstaenden
	var reached := 0
	var last := ""
	for m: Dictionary in SaveGame.list():
		if m.mode == "campaign":
			if last == "":
				last = m.slot
			if str(m.chapter).begins_with("c"):
				reached = maxi(reached, int(str(m.chapter).substr(1)))
	var id: String = DB.campaign.start
	var n := 1
	while id != "" and DB.campaign.chapters.has(id):
		var ch: Dictionary = DB.campaign.chapters[id]
		var p := Ui.panel("card_on" if n == reached else "slot", [12, 8, 12, 8])
		v.add_child(p)
		var r := Ui.hbox(12)
		p.add_child(r)
		r.add_child(Ui.icon(Icons.sym("check" if n < reached else ("target" if n <= maxi(reached, 1) else "lock")), 28, Ui.GOOD if n < reached else (Ui.GOLD if n <= maxi(reached, 1) else Ui.DIM)))
		r.add_child(Ui.para(Loc.t(ch.title), 21, Ui.TEXT if n <= maxi(reached, 1) else Ui.DIM))
		id = ch.get("next", "")
		n += 1
	if last != "":
		l.add_child(Ui.btn(Loc.t("camp.continue"), func() -> void: get_meta("main").load_slot(last), {"icon": "load", "min": Vector2(0, 56)}))
	body.add_child(WinNew.foot_row(self, func(p: Dictionary) -> void:
		get_meta("main").new_game({"mode": "campaign", "map": "hesperia", "difficulty": _diff, "ai": 3, "pirates": true, "seed": randi() % 1000000 + 1, "players": [p]})))
