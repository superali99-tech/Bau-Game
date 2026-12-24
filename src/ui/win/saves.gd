class_name WinSaves
extends Win
## Spielstaende speichern, laden und loeschen.

signal chosen(slot: String)

var saving := false
var _list: VBoxContainer
var _name: LineEdit

func _init(save_ := false) -> void:
	saving = save_
	super(Loc.t("ui.save" if save_ else "ui.load"), Vector2(960, 640), "save" if save_ else "load")

func build() -> void:
	if saving:
		var h := Ui.hbox(10)
		body.add_child(h)
		_name = LineEdit.new()
		_name.placeholder_text = Loc.t("ui.save_name")
		_name.max_length = 32
		_name.custom_minimum_size.y = 54
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name.text = Game.title if Game.title != "" else "%s, %d" % [Loc.t("mode." + Game.w.cfg.get("mode", "endless")), Game.w.year()]
		h.add_child(_name)
		h.add_child(Ui.btn(Loc.t("ui.save_new"), func() -> void: _write("s%d" % int(Time.get_unix_time_from_system())), {"icon": "save", "style": "green", "pad": [18, 8, 18, 8], "min": Vector2(230, 54), "icol": Color("f4ffd8")}))
	var sc := Ui.scroll()
	body.add_child(sc)
	_list = Ui.vbox(7)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	Game.saved.connect(_on_saved)
	_fill()

func _exit_tree() -> void:
	if Game.saved.is_connected(_on_saved):
		Game.saved.disconnect(_on_saved)

func _on_saved(_s: String, _ok: bool) -> void:
	_fill()

func _write(slot: String) -> void:
	Game.title = _name.text.strip_edges()
	Game.slot = slot
	Game.save_to(slot, Game.title)

func _fill() -> void:
	Ui.clear(_list)
	var l := SaveGame.list()
	if l.is_empty():
		_list.add_child(Ui.para(Loc.t("ui.no_saves"), 22, Ui.DIM))
	for m: Dictionary in l:
		var auto: bool = m.slot.begins_with("auto") or m.slot in ["exit", "quick"]
		if saving and auto:
			continue
		_list.add_child(_row(m, auto))

func _row(m: Dictionary, auto: bool) -> Control:
	var p := Ui.panel("slot", [8, 7, 12, 7])
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := Ui.hbox(14)
	p.add_child(h)
	var fr := Ui.panel("card", 3)
	h.add_child(fr)
	var t := Ui.icon(ImageTexture.create_from_image(m.thumb) if m.has("thumb") else Icons.sym("cat_public"), 84)
	t.custom_minimum_size = Vector2(150, 84)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if m.has("thumb") else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fr.add_child(t)
	var v := Ui.vbox(-1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var name_: String = m.get("title", "")
	if auto:
		name_ = Loc.t("ui.slot_quick" if m.slot == "quick" else "ui.slot_auto")
	elif name_ == "":
		name_ = Loc.t("mode." + m.mode)
	var n := Ui.label(name_, 22, Ui.TEXT, Ui.bold)
	n.clip_text = true
	v.add_child(n)
	v.add_child(Ui.label("%s  ·  %s %d  ·  %s" % [Loc.t("mode." + m.mode), Loc.t("month.%d" % int(m.month)), int(m.year), Loc.t("ui.pop_n", [Loc.num(m.pop)])], 18, Ui.DIM))
	var d := Time.get_datetime_dict_from_unix_time(int(m.stamp) + int(Time.get_time_zone_from_system().bias) * 60)
	v.add_child(Ui.label(("%02d.%02d.%d, %02d:%02d" if Loc.lang == 0 else "%02d/%02d/%d, %02d:%02d") % [d.day, d.month, d.year, d.hour, d.minute], 17, Ui.DIM))
	if saving:
		h.add_child(Ui.btn(Loc.t("ui.overwrite"), func() -> void:
			_ask(Loc.t("ui.overwrite_ask", [name_]), func() -> void: _write(m.slot)), {"icon": "save", "min": Vector2(180, 56)}))
	else:
		h.add_child(Ui.btn(Loc.t("ui.load"), func() -> void: _load(m.slot), {"icon": "load", "style": "green", "pad": [16, 8, 16, 8], "min": Vector2(150, 56), "icol": Color("f4ffd8")}))
	h.add_child(Ui.btn("", func() -> void:
		_ask(Loc.t("ui.delete_ask", [name_]), func() -> void:
			SaveGame.erase(m.slot)
			_fill()), {"icon": "demolish", "min": Vector2(56, 56), "tip": Loc.t("ui.delete"), "icol": Ui.BAD}))
	return p

func _load(slot: String) -> void:
	if hud:
		_ask(Loc.t("ui.load_ask"), func() -> void: chosen.emit(slot))
	else:
		chosen.emit(slot)

func _ask(text: String, yes: Callable) -> void:
	add_child(Dialogs.Ask.new(text, yes))
