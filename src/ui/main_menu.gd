class_name MainMenu
extends Control
## Hauptmenue vor lebender Stadtkulisse.

var main: Node
var _box: VBoxContainer
var _modal: Control
var _layer: Control
var win: Win
var _fps: Label

func _init(m: Node) -> void:
	main = m
	theme = Ui.theme()
	Ui.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_modal = Control.new()
	Loc.changed.connect(rebuild)
	resized.connect(rebuild)
	rebuild()

func _exit_tree() -> void:
	Loc.changed.disconnect(rebuild)

func rebuild() -> void:
	if _layer:
		_layer.queue_free()
	if win:
		win.queue_free()
		win = null
	_layer = Control.new()
	Ui.fill(_layer)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	# Verlauf hinter der Knopfspalte
	var g := TextureRect.new()
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gr.colors = PackedColorArray([Color(0.03, 0.02, 0.02, 0.80), Color(0.03, 0.02, 0.02, 0.42), Color(0, 0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.width = 128
	gt.height = 4
	g.texture = gt
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_layer.add_child(g)
	var ins := Ui.insets(self)
	g.offset_right = 640 + ins.x
	var h := size.y if size.y > 10.0 else 720.0
	var tight := h < 760.0
	var col := Ui.vbox(5 if tight else 9)
	col.position = Vector2(ins.x + (46 if tight else 70), 0)
	col.size = Vector2(430, h)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_layer.add_child(col)
	var t := Ui.ring_text(Ui.title("PAX ROMANA", 58 if tight else 68, Color("ffdf92")), Color(0.1, 0.03, 0.01, 0.85), 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var st := Ui.ring_text(Ui.title("EMPIRE OF ROME", 23 if tight else 26, Color("f3dcae")), Color(0.1, 0.03, 0.01, 0.8), 8)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(st)
	col.add_child(Ui.rule())
	var saves := SaveGame.list()
	var bh := 58.0 if tight else 64.0
	_btn(col, "menu.continue", "play", bh, func() -> void: main.load_slot(saves[0].slot), saves.is_empty())
	_btn(col, "menu.new", "cat_public", bh, func() -> void: open(WinNew.new()))
	_btn(col, "menu.campaign", "wreath", bh, func() -> void: open(WinCampaign.new()))
	_btn(col, "menu.multi", "people", bh, func() -> void: open(WinLobby.new()))
	_btn(col, "menu.load", "load", bh, func() -> void:
		var x := WinSaves.new()
		x.chosen.connect(func(s: String) -> void: main.load_slot(s))
		open(x), saves.is_empty())
	_btn(col, "menu.settings", "gear", bh, func() -> void: open(WinSettings.new()))
	_btn(col, "menu.quit", "exit", bh, func() -> void: main.quit())
	# Ecke rechts unten
	var r := Ui.hbox(8)
	r.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	r.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	r.grow_vertical = Control.GROW_DIRECTION_BEGIN
	r.offset_right = -18 - ins.z
	r.offset_bottom = -14 - ins.w
	_layer.add_child(r)
	r.add_child(Ui.ring_text(Ui.label("v" + str(ProjectSettings.get_setting("application/config/version", "")), 17, Color("e8d9b8")), Color(0, 0, 0, 0.7), 5))
	r.add_child(Ui.btn("DE" if Loc.lang == 1 else "EN", func() -> void:
		Cfg.put("lang", 1 - Loc.lang)
		Cfg.save(), {"icon": "globe", "min": Vector2(104, 52)}))
	r.add_child(Ui.btn("", func() -> void: open(WinHelp.new()), {"icon": "help", "min": Vector2(56, 52), "tip": Loc.t("ui.help")}))

func _btn(col: VBoxContainer, key: String, sym: String, h: float, cb: Callable, off := false) -> void:
	var b := Ui.btn(Loc.t(key), cb, {"style": "plate", "pad": [64, 6, 64, 8], "min": Vector2(0, h), "fs": 25 if h < 60.0 else 28, "font": Ui.head_bold, "icon": sym, "isize": 28, "col": Color("ffe9bd")})
	b.disabled = off
	col.add_child(b)

func open(x: Win) -> void:
	if win:
		win.close()
	win = x
	x.set_meta("main", main)
	x.closed.connect(func() -> void:
		if win == x:
			win = null)
	_layer.add_child(x)
	Sfx.play("open", -8.0)

## Zurueck-Taste: true, wenn ein Fenster geschlossen wurde.
func back() -> bool:
	if win:
		win.close()
		win = null
		return true
	return false
