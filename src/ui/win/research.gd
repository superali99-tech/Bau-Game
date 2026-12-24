class_name WinResearch
extends Win
## Forschungsbaum: vier Zweige, sechs Stufen.

const CARD := Vector2(158, 84)
const GAP := 24.0
const SYMS := ["cat_food", "cat_crafts", "cat_infra", "trade"]
const PCT := ["store", "diplomacy", "level"]

var sel := ""
var _tree: Control
var _cards := {}
var _foot: HBoxContainer
var _key := ""
var _rate: Label
var _fixed := 0

func _init() -> void:
	super(Loc.t("win.research"), Vector2(1190, 660), "research")

func build() -> void:
	var f := Game.f()
	sel = f.tech_now
	if sel == "":
		for id: String in DB.research:
			if Game.w.sci.can_start(f, id):
				sel = id
				break
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.scroll_deadzone = 14
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(sc)
	_tree = Control.new()
	_tree.custom_minimum_size = Vector2(116 + 6 * (CARD.x + 16), SYMS.size() * (CARD.y + GAP))
	_tree.mouse_filter = Control.MOUSE_FILTER_PASS
	_tree.draw.connect(_lines)
	sc.add_child(_tree)
	for b in SYMS.size():
		var v := Ui.vbox(-3)
		v.position = Vector2(0, b * (CARD.y + GAP) + 1)
		v.size = Vector2(108, CARD.y)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(Ui.icon(Icons.sym(SYMS[b]), 34, Ui.GOLD))
		var l := Ui.label(Loc.t("r.%d" % b), 17, Ui.GOLD, Ui.bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", -6)
		v.add_child(l)
		_tree.add_child(v)
	for id: String in DB.research:
		_card(id)
	body.add_child(Ui.rule())
	_foot = Ui.hbox(16)
	_foot.custom_minimum_size.y = 96
	body.add_child(_foot)
	_fixed = _live.size()
	_detail()

func _at(id: String) -> Vector2:
	var d: Dictionary = DB.research[id]
	return Vector2(116 + int(d.t) * (CARD.x + 16), int(d.b) * (CARD.y + GAP) + 2)

func _card(id: String) -> void:
	var f := Game.f()
	var d: Dictionary = DB.research[id]
	var b := Ui.tile(CARD, func() -> void:
		sel = id
		_detail(), "card", 6)
	b.position = _at(id)
	b.size = CARD
	var v := Ui.vbox(0)
	b.get_child(0).add_child(v)
	var n := Ui.para(Loc.t("r." + id), 17)
	n.add_theme_font_override("font", Ui.bold)
	n.add_theme_constant_override("line_spacing", -6)
	n.max_lines_visible = 2
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(n)
	var h := Ui.hbox(4)
	v.add_child(h)
	var ic := Ui.icon(null, 18)
	h.add_child(ic)
	var c := Ui.label("", 16, Ui.DIM)
	h.add_child(c)
	var pb := Ui.bar(Ui.GOLD, 8)
	h.add_child(pb)
	Ui.passive(b)
	_tree.add_child(b)
	_cards[id] = b
	live(func() -> void:
		var done := f.techs.has(id)
		var now := f.tech_now == id
		var q: Array = f.brain.get("techq", [])
		var ok := Game.w.sci.can_start(f, id)
		pb.visible = now
		if now:
			pb.value = f.tech_pts / float(d.cost)
		ic.texture = Icons.sym("check" if done else ("research" if now else ("clock" if q.has(id) else ("star" if ok else "lock"))))
		ic.modulate = Ui.GOOD if done else (Ui.GOLD if now or ok or q.has(id) else Ui.DIM)
		c.text = Loc.t("ui.known") if done else ("" if now else (Loc.roman(q.find(id) + 2) if q.has(id) else str(int(d.cost))))
		n.add_theme_color_override("font_color", Ui.TEXT if done or ok or now else Ui.DIM)
		var st := "card_on" if id == sel else "card"
		b.add_theme_stylebox_override("normal", Frame9.make(st, 6, Color(0.86, 1.0, 0.78) if done else (Color.WHITE if ok or now or q.has(id) else Color(0.62, 0.6, 0.6)))))

func _lines() -> void:
	var f := Game.f()
	for id: String in DB.research:
		var p := _at(id) + Vector2(0, CARD.y * 0.5)
		for r: String in DB.research[id].get("req", []):
			var q := _at(r) + Vector2(CARD.x, CARD.y * 0.5)
			var ok := f.techs.has(r)
			var mx := p.x - 8.0
			var col := Color(Ui.GOOD if ok else Ui.GOLD, 0.85 if ok else 0.35)
			var pts := PackedVector2Array([q, Vector2(mx, q.y), Vector2(mx, p.y), p]) if absf(q.y - p.y) > 2.0 else PackedVector2Array([q, p])
			_tree.draw_polyline(pts, col, 2.5, true)

static func effect(id: String) -> String:
	var o := PackedStringArray()
	var e: Dictionary = DB.research[id].eff
	for k: String in e:
		var v: float = e[k]
		if k == "level":
			o.append("%s %s" % [Loc.t("e.level"), Loc.roman(int(v))])
		elif k in PCT:
			o.append("%s +%d" % [Loc.t("e." + k), int(v)])
		else:
			o.append("%s %s%d %%" % [Loc.t("e." + k), "+" if v > 0.0 else "−", absi(roundi(v * 100.0))])
	return "  ·  ".join(o)

func _detail() -> void:
	_live.resize(_fixed)
	Ui.clear(_foot)
	var f := Game.f()
	if sel == "":
		_foot.add_child(Ui.para(Loc.t("ui.all_known"), 21, Ui.GOOD))
		refresh()
		return
	var d: Dictionary = DB.research[sel]
	var v := Ui.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_foot.add_child(v)
	v.add_child(Ui.title(Loc.t("r." + sel), 22))
	v.add_child(Ui.para(effect(sel), 20, Ui.GOOD))
	var req := PackedStringArray()
	for r: String in d.get("req", []):
		if not f.techs.has(r):
			req.append(Loc.t("r." + r))
	var info := Ui.para("", 18, Ui.DIM)
	v.add_child(info)
	var id := sel
	var act := Ui.btn("", func() -> void: Game.send({"do": "research", "tech": id}), {"style": "green", "pad": [18, 8, 18, 8], "min": Vector2(230, 62), "icon": "research", "icol": Color("f4ffd8")})
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	live(func() -> void:
		var left: float = float(d.cost) - (f.tech_pts if f.tech_now == id else 0.0)
		var t := Loc.t("ui.tech_info", [int(d.cost), Loc.dec(f.tech_rate, 1)])
		if f.techs.has(id):
			t = Loc.t("ui.known")
		elif f.tech_rate <= 0.0:
			t = Loc.t("ui.no_research")
		else:
			t += "  ·  " + Ui.time(left / f.tech_rate * 60.0)
		if req.size() > 0:
			t += "  ·  " + Loc.t("ui.needs", [", ".join(req)])
		info.text = t
		act.visible = not f.techs.has(id)
		act.disabled = f.tech_now == id
		act.text = Loc.t("ui.researching" if f.tech_now == id else ("ui.start_research" if Game.w.sci.can_start(f, id) else "ui.queue_research")))
	_foot.add_child(act)
	refresh()

func refresh() -> void:
	super.refresh()
	var f := Game.f()
	var k := str(f.techs.size()) + f.tech_now
	if k != _key:
		_key = k
		_tree.queue_redraw()
