class_name BuildBar
extends VBoxContainer
## Untere Leiste: Bauklassen, Baukarten, Werkzeuge und Werkzeuganzeige.

var hud: Hud
var tools: Tools
var cat := ""
var _strip: PanelContainer
var _strip_box: MarginContainer
var _row: HBoxContainer
var _tabs := {}
var _cards := {}
var _bar: PanelContainer
var _tool: PanelContainer
var _tool_live := {}
var _tool_key := ""
var _btns := {}

func _init(h: Hud) -> void:
	hud = h
	tools = h.tools
	add_theme_constant_override("separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	_tool = Ui.panel("box", [14, 10, 14, 10])
	_tool.mouse_filter = Control.MOUSE_FILTER_STOP
	_tool.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tool.visible = false
	add_child(_tool)
	_strip = Ui.panel("box", [10, 9, 10, 9])
	_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	_strip.visible = false
	_strip_box = Ui.margin(0, 0, 0, 0)
	_strip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_box.add_child(_strip)
	add_child(_strip_box)
	var sc := Ui.scroll(true)
	sc.custom_minimum_size.y = 146
	sc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strip.add_child(sc)
	_row = Ui.hbox(6)
	sc.add_child(_row)
	_bar = Ui.panel("bottombar", [8, 12, 8, 5])
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	var row := Ui.hbox(5, BoxContainer.ALIGNMENT_CENTER)
	_bar.add_child(row)
	for c: String in DB.CATS:
		var b := _tab("cat_" + c, Loc.t("c." + c), func() -> void: show_cat("" if cat == c else c))
		row.add_child(b)
		_tabs[c] = b
	row.add_child(Ui.spacer())
	for t in [["raze", "demolish"], ["upgrade", "upgrade"], ["grab", "move"]]:
		var b := _tab(t[1], Loc.t("tool." + t[0]), func() -> void: _tool_btn(t[0]))
		row.add_child(b)
		_btns[t[0]] = b
	tools.changed.connect(_on_tool)

func _tab(sym: String, text: String, cb: Callable) -> Button:
	var b := Ui.tile(Vector2(84, 64), cb, "btn", 3, {"tip": text})
	var v := Ui.vbox(-2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.get_child(0).add_child(v)
	v.add_child(Ui.icon(Icons.sym(sym), 33, Ui.GOLD))
	var l := Ui.label(text, 15, Ui.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	v.add_child(l)
	Ui.passive(b)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.0
	return b

func _hilite(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", Frame9.make("btn_on" if on else "btn", 3))

func _tool_btn(t: String) -> void:
	if tools.mode == t:
		tools.cancel()
	else:
		show_cat("")
		tools.start(t)

## Rechts Platz lassen, damit die Leiste auf niedrigen Bildschirmen keine Knoepfe verdeckt.
func set_gap(px: int) -> void:
	_strip_box.add_theme_constant_override("margin_right", px)

func show_cat(c: String) -> void:
	cat = c
	if tools.active():
		tools.cancel()
	for k: String in _tabs:
		_hilite(_tabs[k], k == c)
	_strip.visible = c != ""
	if c != "":
		_fill()
		hud.close_inspector()

func _fill() -> void:
	Ui.clear(_row)
	_cards = {}
	var f := Game.f()
	var top := 1
	for t in 5:
		if f.houses[t] > 0:
			top = t + 1
	var open := []
	var shut := []
	for id in DB.in_category(cat):
		if DB.buildings[id].get("hidden", false):
			continue
		if Game.w.is_unlocked(f, id):
			open.append(id)
		elif DB.buildings[id].ut <= top + 1:
			shut.append(id)
	for id: String in open + shut:
		_row.add_child(_card(id, open.has(id)))
	(_row.get_parent() as ScrollContainer).scroll_horizontal = 0
	refresh()

func _card(id: String, on: bool) -> Button:
	var d: Dictionary = DB.buildings[id]
	var b := Ui.tile(Vector2(138, 144), func() -> void: _choose(id), "card", 5, {"tip": Loc.building(id)})
	b.disabled = not on
	var v := Ui.vbox(0)
	b.get_child(0).add_child(v)
	var pic := Ui.icon(Icons.build(id, 1), 74, Color.WHITE if on else Color(0.45, 0.42, 0.40))
	if d.kind in ["road", "aqueduct", "wall"]:
		pic.modulate = Ui.GOLD if on else Color(0.5, 0.45, 0.35)
	pic.custom_minimum_size = Vector2(120, 74)
	v.add_child(pic)
	var n := Ui.label(Loc.building(id), 17, Ui.TEXT if on else Ui.DIM, Ui.bold)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n.add_theme_constant_override("line_spacing", -6)
	v.add_child(n)
	var h := Ui.hbox(3, BoxContainer.ALIGNMENT_CENTER)
	v.add_child(h)
	if on:
		h.add_child(Ui.icon(Icons.good("money"), 18))
		var c := Ui.label(Loc.num(Game.w.cost_of(Game.f(), d).get("money", 0.0)), 16, Ui.TEXT)
		h.add_child(c)
		_cards[id] = [b, c]
	else:
		h.add_child(Ui.icon(Icons.sym("lock"), 16, Ui.DIM))
		h.add_child(Ui.label("%d %s" % [d.un, Loc.t("t.%d" % d.ut)] if d.un > 0 else Loc.t("t.%d" % d.ut), 15, Ui.DIM))
	Ui.passive(b)
	return b

func _choose(id: String) -> void:
	var k: String = DB.buildings[id].kind
	if k in ["road", "aqueduct", "wall"]:
		tools.start(id)
	else:
		tools.start("place", id)

func refresh() -> void:
	var f := Game.f()
	if f == null:
		return
	if _strip.visible:
		for id: String in _cards:
			var ok := f.can_pay(Game.w.cost_of(f, DB.buildings[id]))
			_cards[id][1].add_theme_color_override("font_color", Ui.TEXT if ok else Ui.BAD)
	if _tool.visible:
		_update_tool()

## Nach Freischaltungen neu aufbauen.
func rebuild() -> void:
	if cat != "":
		_fill()

# ---------------------------------------------------------------- Werkzeuganzeige

func _on_tool() -> void:
	for t: String in _btns:
		_hilite(_btns[t], tools.mode == t)
	var on := tools.active()
	_tool.visible = on
	_strip.visible = cat != "" and not on
	hud.tool_changed(on)
	if not on:
		_tool_key = ""
		return
	var key := tools.mode + "/" + tools.type + ("t" if tools.touch else "m")
	if key != _tool_key:
		_tool_key = key
		_build_tool()
	_update_tool()

func _build_tool() -> void:
	Ui.clear(_tool)
	_tool_live = {}
	var h := Ui.hbox(14)
	_tool.add_child(h)
	var m := tools.mode
	var pic: Texture2D
	var name_ := ""
	var text := ""
	if m in ["place", "move"]:
		pic = Icons.build(tools.type, tools.tier)
		name_ = Loc.building(tools.type)
		text = Loc.t("bd." + tools.type)
	elif m in Tools.PATHS:
		pic = Icons.sym(m)
		name_ = Loc.building(m)
		text = Loc.t("tool.path_touch" if tools.touch else "tool.path_mouse")
	else:
		pic = Icons.sym({"raze": "demolish", "upgrade": "upgrade", "grab": "move", "rally": "goal"}.get(m, "info"))
		name_ = Loc.t("tool." + m)
		text = Loc.t("tool.%s_hint" % m)
	var ic := Ui.icon(pic, 76, Color.WHITE if m in ["place", "move"] else Ui.GOLD)
	ic.custom_minimum_size = Vector2(100 if m in ["place", "move"] else 64, 76)
	h.add_child(ic)
	var v := Ui.vbox(1)
	v.custom_minimum_size.x = 420
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var top := Ui.hbox(12)
	v.add_child(top)
	top.add_child(Ui.title(name_, 22))
	var st := Ui.label("", 18, Ui.GOOD)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(st)
	_tool_live.status = st
	var d := Ui.para(text, 17, Ui.DIM)
	d.max_lines_visible = 2
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	d.add_theme_constant_override("line_spacing", -4)
	v.add_child(d)
	var c := Ui.hbox(12)
	v.add_child(c)
	_tool_live.cost = c
	_tool_live.cost_key = ""
	if m == "place" and tools.type == "house" and Game.f().all_unlocked:
		v.add_child(Ui.choice(["I", "II", "III", "IV", "V"], tools.tier - 1, func(i: int) -> void:
			tools.tier = i + 1
			tools._preview(), {"padx": 12}))
	if m in Tools.PATHS and tools.touch:
		h.add_child(Ui.round_btn("undo", tools.undo_segment, 70, {"tip": Loc.t("ui.undo")}))
	if m in ["place", "move"]:
		h.add_child(Ui.round_btn("rotate", tools.rotate_piece, 74, {"tip": Loc.t("ui.rotate")}))
	h.add_child(Ui.round_btn("close", func() -> void: tools.cancel(), 74, {"style": "round_red", "icol": Color("ffe9c8"), "tip": Loc.t("ui.cancel")}))
	var ok := Ui.round_btn("check", tools.confirm, 82, {"style": "round_green", "icol": Color("f4ffd8"), "tip": Loc.t("ui.confirm")})
	h.add_child(ok)
	_tool_live.ok = ok

func _update_tool() -> void:
	if not _tool_live.has("status"):
		return
	var st: Label = _tool_live.status
	var i := tools.info
	var t := PackedStringArray()
	var col := Ui.GOOD
	if tools.err != "":
		t.append(Loc.t(tools.err))
		col = Ui.BAD
	else:
		if i.has("site"):
			t.append(Loc.t("ui.site", [roundi(i.site * 100.0)]))
			if i.site < 0.6:
				col = Ui.WARN
		if i.has("houses"):
			t.append(Loc.t("ui.reach", [i.houses]))
		if i.get("road", true) == false:
			t.append(Loc.t("ui.noroad"))
			col = Ui.WARN
		if i.has("len"):
			t.append(Loc.t("ui.cells", [i.len]))
		if i.get("count", 0) > 0:
			t.append(Loc.t("ui.marked", [i.count]))
	st.text = "  ·  ".join(t)
	st.add_theme_color_override("font_color", col)
	var f := Game.f()
	var key := str(tools.cost) + str(int(f.money / 100.0))
	if key != _tool_live.cost_key:
		_tool_live.cost_key = key
		Ui.clear(_tool_live.cost)
		if not tools.cost.is_empty():
			var r := Ui.cost_row(tools.cost, f, 24, 18)
			r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_tool_live.cost.add_child(r)
	_tool_live.ok.visible = tools.needs_confirm()
	_tool_live.ok.disabled = tools.err != "" and tools.mode != "raze" and not (tools.mode in Tools.PATHS and tools.err != "err.cost")
