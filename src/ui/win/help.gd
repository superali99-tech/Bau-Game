class_name WinHelp
extends Win
## Kurzanleitung und Mitwirkende.

const PAGES := [["help.start", "home"], ["help.economy", "store"], ["help.people", "people"], ["help.war", "military"], ["help.control", "hand"], ["help.about", "info"]]

var tab := 0
var _view: VBoxContainer

func _init(page := 0) -> void:
	tab = page
	super(Loc.t("ui.help"), Vector2(1080, 640), "help")

func build() -> void:
	var h := Ui.hbox(18)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var l := Ui.vbox(6)
	l.custom_minimum_size.x = 250
	h.add_child(l)
	var g := ButtonGroup.new()
	for i in PAGES.size():
		var b := Ui.btn(Loc.t(PAGES[i][0]), func() -> void:
			tab = i
			_open(), {"icon": PAGES[i][1], "min": Vector2(0, 58)})
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == tab
		l.add_child(b)
	var sc := Ui.scroll()
	h.add_child(sc)
	_view = Ui.vbox(10)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_view)
	_open()

func _open() -> void:
	Ui.clear(_view)
	var key: String = PAGES[tab][0]
	_view.add_child(Ui.title(Loc.t(key), 26))
	var i := 1
	while Loc.has("%s.%d" % [key, i]):
		var r := Ui.hbox(12)
		_view.add_child(r)
		var ic := Ui.icon(Icons.sym("right"), 20, Ui.GOLD)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		ic.custom_minimum_size.y = 26
		r.add_child(ic)
		r.add_child(Ui.para(Loc.t("%s.%d" % [key, i], {"v": ProjectSettings.get_setting("application/config/version", "")}), 20))
		i += 1
	if key == "help.control":
		for k in 9:
			var h := Ui.hbox(16)
			_view.add_child(h)
			var a := Ui.label(Loc.t("keys.%d.k" % k), 19, Ui.GOLD, Ui.bold)
			a.custom_minimum_size.x = 300
			h.add_child(a)
			h.add_child(Ui.para(Loc.t("keys.%d" % k), 19))
