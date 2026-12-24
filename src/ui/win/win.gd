class_name Win
extends Control
## Grundlage aller Fenster: Rahmen, Titelschild, Schliessen, laufende Aktualisierung.

signal closed

var hud: Hud                        ## null im Hauptmenue
var id := ""
var panel: PanelContainer
var body: VBoxContainer
var want := Vector2(1100, 620)
var _live: Array[Callable] = []
var _t := 0.0
var _plaque: PanelContainer
var _x: Button

func _init(title: String, size_ := Vector2(1100, 620), sym := "") -> void:
	theme = Ui.theme()
	want = size_
	Ui.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.42)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.fill(dim)
	add_child(dim)
	panel = Ui.panel("panel", [24, 38, 24, 22])
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	body = Ui.vbox(10)
	panel.add_child(body)
	_plaque = Ui.panel("title", [54, 9, 54, 11])
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plaque)
	var h := Ui.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	_plaque.add_child(h)
	if sym != "":
		h.add_child(Ui.icon(Icons.sym(sym), 28, Ui.GOLD))
	h.add_child(Ui.title(title, 25, Color("ffe7b0")))
	_x = Ui.round_btn("close", close, 62, {"tip": Loc.t("ui.close")})
	add_child(_x)

func _ready() -> void:
	resized.connect(_place)
	_place()
	build()
	refresh()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.97, 0.97)
	modulate.a = 0.0
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(panel, "scale", Vector2.ONE, 0.16)
	t.tween_property(self, "modulate:a", 1.0, 0.13)

func _place() -> void:
	var ins := Ui.insets(self)
	var a := Rect2(ins.x, ins.y, size.x - ins.x - ins.z, size.y - ins.y - ins.w)
	var s := Vector2(minf(want.x, a.size.x - 28.0), minf(want.y, a.size.y - 40.0))
	panel.position = (a.position + (a.size - s) * 0.5 + Vector2(0, 10)).round()
	panel.size = s
	var ps := _plaque.get_combined_minimum_size()
	_plaque.size = ps
	_plaque.position = Vector2(panel.position.x + (s.x - ps.x) * 0.5, panel.position.y - ps.y * 0.5 + 6.0).round()
	_x.position = Vector2(panel.position.x + s.x - 44.0, panel.position.y - 20.0)

## Von den Fenstern ueberschrieben.
func build() -> void:
	pass

func live(c: Callable) -> void:
	_live.append(c)
	c.call()

func refresh() -> void:
	for c in _live:
		if c.is_valid():
			c.call()

func _process(dt: float) -> void:
	_t += dt
	if _t > 0.5:
		_t = 0.0
		refresh()

func close() -> void:
	closed.emit()
	queue_free()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		close()
		accept_event()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

## Reiterleiste; cb erhaelt den Index.
static func tabs(items: Array, sel: int, cb: Callable) -> HBoxContainer:
	var h := Ui.hbox(4)
	var g := ButtonGroup.new()
	for i in items.size():
		var it: Array = items[i]
		var b := Ui.btn(it[0], func() -> void: cb.call(i), {"style": "tab", "pad": [18, 8, 18, 8], "min": Vector2(0, 50), "icon": it[1], "isize": 26} if it.size() > 1 else {"style": "tab", "pad": [18, 8, 18, 8], "min": Vector2(0, 50)})
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == sel
		h.add_child(b)
	return h
