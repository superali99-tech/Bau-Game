class_name WinLobby
extends Win
## Mehrspieler: Spiel eroeffnen, suchen, beitreten und Lobby mit bis zu acht Spielern.

var _view: Control
var _ip: LineEdit
var _found: VBoxContainer
var _msg: Label
var _players: VBoxContainer
var _opts: VBoxContainer
var _chat: VBoxContainer
var _line: LineEdit
var _ready_btn: Button
var _save: String = ""
var _adr: Label
var _keep := false

func _init() -> void:
	super(Loc.t("menu.multi"), Vector2(1170, 660), "people")

func build() -> void:
	_view = Control.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_view)
	Net.lobby_changed.connect(_on_lobby)
	Net.found_changed.connect(_fill_found)
	Net.closed.connect(_on_closed)
	Net.chat.connect(_on_chat)
	Net.upnp_done.connect(_on_upnp)
	if Net.active and not Net.playing:
		_lobby()
	else:
		_entry()

func _exit_tree() -> void:
	Net.search(false)
	for c in [[Net.lobby_changed, _on_lobby], [Net.found_changed, _fill_found], [Net.closed, _on_closed], [Net.chat, _on_chat], [Net.upnp_done, _on_upnp]]:
		c[0].disconnect(c[1])
	if Net.active and not Net.playing and not _keep:
		Net.leave()

func _pname() -> String:
	return Cfg.v.name if Cfg.v.name != "" else Loc.t("ui.you_governor")

# ---------------------------------------------------------------- Eingang

func _entry(msg := "") -> void:
	Ui.clear(_view)
	_players = null
	Net.search(true)
	var v := Ui.vbox(12)
	Ui.fill(v)
	_view.add_child(v)
	var top := Ui.hbox(12)
	v.add_child(top)
	var n := LineEdit.new()
	n.text = Cfg.v.name
	n.max_length = 24
	n.placeholder_text = Loc.t("set.name_hint")
	n.custom_minimum_size = Vector2(290, 54)
	n.text_changed.connect(func(s: String) -> void: Cfg.v.name = s.strip_edges())
	top.add_child(n)
	top.add_child(WinNew.colors(func(i: int) -> void: Cfg.v.color = i, Cfg.v.color))
	var h := Ui.hbox(18)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var l := Ui.vbox(10)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	l.add_child(Ui.title(Loc.t("net.create"), 22))
	l.add_child(Ui.para(Loc.t("net.create_tip"), 19, Ui.DIM))
	l.add_child(Ui.btn(Loc.t("net.create_btn"), func() -> void:
		Cfg.save()
		var e := Net.host(_pname(), Cfg.v.color)
		if e != "":
			_msg.text = Loc.t(e)
		else:
			Net.search(false)
			_lobby(), {"style": "green", "pad": [18, 8, 18, 8], "min": Vector2(0, 62), "icon": "crown", "icol": Color("f4ffd8")}))
	l.add_child(Ui.para(Loc.t("net.how"), 18, Ui.DIM))
	var r := Ui.vbox(10)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(r)
	r.add_child(Ui.title(Loc.t("net.join"), 22))
	var sc := Ui.scroll()
	r.add_child(sc)
	_found = Ui.vbox(6)
	_found.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_found)
	var ih := Ui.hbox(8)
	r.add_child(ih)
	_ip = LineEdit.new()
	_ip.placeholder_text = Loc.t("net.ip_hint")
	_ip.text = Cfg.v.last_ip
	_ip.custom_minimum_size.y = 54
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ih.add_child(_ip)
	ih.add_child(Ui.btn(Loc.t("net.connect"), func() -> void: _join(_ip.text), {"min": Vector2(170, 54), "icon": "globe"}))
	_msg = Ui.para(msg, 20, Ui.BAD)
	v.add_child(_msg)
	_fill_found()

func _join(ip: String) -> void:
	Cfg.v.last_ip = ip.strip_edges()
	Cfg.save()
	var e := Net.join(ip, _pname(), Cfg.v.color)
	_msg.add_theme_color_override("font_color", Ui.BAD if e != "" else Ui.GOLD)
	_msg.text = Loc.t(e if e != "" else "net.connecting")

func _fill_found() -> void:
	if _found == null or not is_instance_valid(_found) or _players != null:
		return
	Ui.clear(_found)
	if Net.found.is_empty():
		_found.add_child(Ui.para(Loc.t("net.searching"), 19, Ui.DIM))
	for ip: String in Net.found:
		var g: Dictionary = Net.found[ip]
		var b := Ui.tile(Vector2(0, 70), func() -> void: _join(ip), "card", 8)
		var h := Ui.hbox(10)
		b.get_child(0).add_child(h)
		h.add_child(Ui.icon(Icons.sym("crown"), 34, Ui.GOLD))
		var v := Ui.vbox(-3)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(Ui.label(str(g.get("name", "?")).left(24), 20, Ui.TEXT, Ui.bold))
		var map: String = str(g.get("map", "cyclades"))
		v.add_child(Ui.label("%s  ·  %s  ·  %d/8%s" % [Loc.t("mode.coop" if g.get("coop", false) else "mode.multi"), Loc.t("map." + map), int(g.get("n", 1)), "  ·  " + Loc.t("net.running") if g.get("run", false) else ""], 17, Ui.DIM))
		h.add_child(Ui.icon(Icons.sym("right"), 26, Ui.GOLD))
		Ui.passive(b)
		_found.add_child(b)

# ---------------------------------------------------------------- Lobby

func _lobby() -> void:
	Ui.clear(_view)
	var h := Ui.hbox(18)
	Ui.fill(h)
	_view.add_child(h)
	var l := Ui.vbox(8)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	_adr = Ui.para("", 19, Ui.GOLD)
	l.add_child(_adr)
	if Net.hosting:
		_adr.text = Loc.t("net.address", [", ".join(Net.my_addresses())])
		l.add_child(Ui.btn(Loc.t("net.open_port"), func() -> void:
			Net.open_internet()
			_adr.text = Loc.t("net.opening"), {"icon": "globe", "min": Vector2(0, 46), "fs": 19}))
	var sc := Ui.scroll()
	l.add_child(sc)
	_players = Ui.vbox(6)
	_players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_players)
	var chsc := Ui.scroll()
	chsc.custom_minimum_size.y = 96
	chsc.size_flags_vertical = Control.SIZE_FILL
	l.add_child(chsc)
	_chat = Ui.vbox(0)
	_chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chsc.add_child(_chat)
	_line = LineEdit.new()
	_line.placeholder_text = Loc.t("net.chat_hint")
	_line.max_length = 160
	_line.custom_minimum_size.y = 48
	_line.text_submitted.connect(func(s: String) -> void:
		Net.say(s)
		_line.clear())
	l.add_child(_line)
	var r := Ui.vbox(9)
	r.custom_minimum_size.x = 430
	h.add_child(r)
	var osc := Ui.scroll()
	r.add_child(osc)
	_opts = Ui.vbox(9)
	_opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	osc.add_child(_opts)
	_ready_btn = Ui.btn("", _go, {"style": "green", "pad": [18, 8, 18, 8], "min": Vector2(0, 64), "fs": 25, "icon": "check", "icol": Color("f4ffd8")})
	r.add_child(_ready_btn)
	r.add_child(Ui.btn(Loc.t("net.leave"), func() -> void:
		Net.leave()
		_entry(), {"icon": "exit", "min": Vector2(0, 50)}))
	_on_lobby()

func _go() -> void:
	if Net.hosting:
		var b := PackedByteArray()
		if _save != "":
			var w := SaveGame.load_world(_save)
			if w:
				b = SaveGame.to_bytes(w)
				w.dispose()
		_keep = true
		Net.start(b)
	else:
		var me := Net.player(Net.my_id())
		Net.update_me(_pname(), int(me.get("color", 0)), not me.get("ready", false))

func _on_lobby() -> void:
	if Net.playing or not Net.active or Net.players.is_empty():
		return
	if _players == null:
		Net.search(false)
		_lobby()
		return
	Ui.clear(_players)
	var taken := {}
	for p: Dictionary in Net.players:
		taken[int(p.color)] = true
	for p: Dictionary in Net.players:
		var mine: bool = p.id == Net.my_id()
		var pn := Ui.panel("card_on" if mine else "slot", [12, 6, 12, 6])
		_players.add_child(pn)
		var v := Ui.vbox(4)
		pn.add_child(v)
		var h := Ui.hbox(10)
		v.add_child(h)
		var c := ColorRect.new()
		c.color = DB.COLORS[int(p.color)]
		c.custom_minimum_size = Vector2(26, 26)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(c)
		var n := Ui.label(p.name, 21, Ui.TEXT, Ui.bold)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		if p.id == 1:
			h.add_child(Ui.icon(Icons.sym("crown"), 24, Ui.GOLD))
		h.add_child(Ui.icon(Icons.sym("check" if p.ready else "clock"), 24, Ui.GOOD if p.ready else Ui.DIM))
		if mine:
			v.add_child(WinNew.colors(func(i: int) -> void: Net.update_me(_pname(), i, p.ready), int(p.color), taken))
	_fill_opts()
	var me := Net.player(Net.my_id())
	if Net.hosting:
		_ready_btn.text = Loc.t("net.start") if Net.all_ready() else Loc.t("net.wait_ready")
		_ready_btn.disabled = not Net.all_ready()
	else:
		_ready_btn.text = Loc.t("net.not_ready" if me.get("ready", false) else "net.ready")

func _fill_opts() -> void:
	Ui.clear(_opts)
	var o := Net.opts
	if not Net.hosting:
		_opts.add_child(Ui.title(Loc.t("mode.coop" if o.coop else "mode.multi"), 22))
		_opts.add_child(Ui.para(Loc.t("mode.coop.d" if o.coop else "mode.multi.d"), 19, Ui.DIM))
		_opts.add_child(Ui.icon(load("res://assets/maps/%s/preview.png" % o.map), 190))
		for t in ["%s: %s" % [Loc.t("ui.map"), Loc.t("map." + o.map)], "%s: %s" % [Loc.t("ui.difficulty"), Loc.t("diff.%d" % int(o.difficulty))], "%s: %d" % [Loc.t("ui.rivals"), int(o.ai)]]:
			_opts.add_child(Ui.label(t, 20))
		return
	_opts.add_child(Ui.choice([Loc.t("mode.multi"), Loc.t("mode.coop")], 1 if o.coop else 0, func(i: int) -> void: Net.set_opts({"coop": i == 1}), {"expand": true, "padx": 8}))
	_opts.add_child(Ui.para(Loc.t("mode.coop.d" if o.coop else "mode.multi.d"), 18, Ui.DIM))
	_opts.add_child(Ui.choice(WinNew.MAPS.map(func(m: String) -> String: return Loc.t("map." + m)), WinNew.MAPS.find(o.map), func(i: int) -> void: Net.set_opts({"map": WinNew.MAPS[i]}), {"expand": true, "padx": 4, "fs": 18}))
	_opts.add_child(Ui.icon(load("res://assets/maps/%s/preview.png" % o.map), 126))
	_opts.add_child(Ui.choice([Loc.t("diff.0"), Loc.t("diff.1"), Loc.t("diff.2")], int(o.difficulty), func(i: int) -> void: Net.set_opts({"difficulty": i}), {"expand": true, "padx": 4, "fs": 19}))
	var free := WinNew.max_ai(o.map) + 1 - (1 if o.coop else Net.players.size())
	var h := Ui.hbox(8)
	_opts.add_child(h)
	var l := Ui.label(Loc.t("ui.rivals"), 20)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(Ui.round_btn("minus", func() -> void: Net.set_opts({"ai": maxi(int(o.ai) - 1, 0)}), 48))
	var a := Ui.label(str(mini(int(o.ai), maxi(free, 0))), 23, Ui.GOLD, Ui.bold)
	a.custom_minimum_size.x = 40
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(a)
	h.add_child(Ui.round_btn("plus", func() -> void: Net.set_opts({"ai": mini(int(o.ai) + 1, maxi(free, 0))}), 48))
	_opts.add_child(Ui.check(Loc.t("ui.opt_pirates"), o.pirates, func(on: bool) -> void: Net.set_opts({"pirates": on})))
	_opts.add_child(Ui.check(Loc.t("ui.opt_peace"), o.peaceful, func(on: bool) -> void: Net.set_opts({"peaceful": on})))
	var saves := SaveGame.list().filter(func(m: Dictionary) -> bool: return m.mode in ["multi", "coop"])
	if saves.size() > 0:
		_opts.add_child(Ui.check(Loc.t("net.resume", [saves[0].get("title", ""), int(saves[0].year)]), _save != "", func(on: bool) -> void: _save = saves[0].slot if on else ""))

func _on_chat(who: String, text: String) -> void:
	if _players == null:
		return
	_chat.add_child(Ui.para("%s: %s" % [who, text] if who != "" else Loc.t("net.left", [text]), 18, Ui.TEXT if who != "" else Ui.DIM))
	while _chat.get_child_count() > 40:
		var c := _chat.get_child(0)
		_chat.remove_child(c)
		c.queue_free()
	await get_tree().process_frame
	if is_instance_valid(_chat):
		(_chat.get_parent() as ScrollContainer).scroll_vertical = 99999

func _on_closed(reason: String) -> void:
	_entry(Loc.t(reason))

func _on_upnp(ok: bool, address: String) -> void:
	if _adr and is_instance_valid(_adr):
		_adr.text = Loc.t("net.public", [address]) if ok else Loc.t("net.no_upnp")
