class_name Loading
extends Control
## Ladebild mit Fortschritt und Hinweis.

var _bar: ProgressBar
var _to := 0.0

func _init(text := "") -> void:
	theme = Ui.theme()
	Ui.fill(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("120c08")
	Ui.fill(bg)
	add_child(bg)
	var p := "res://assets/ui/loading.webp"
	if ResourceLoader.exists(p):
		var t := TextureRect.new()
		t.texture = load(p)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		Ui.fill(t)
		add_child(t)
	var m := Ui.margin(60, 40, 60, 34)
	Ui.fill(m)
	add_child(m)
	var v := Ui.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_END
	m.add_child(v)
	var t1 := Ui.ring_text(Ui.title(text if text != "" else "PAX ROMANA", 40), Color(0, 0, 0, 0.8), 10)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var tip := Ui.para(Loc.t("tip.%d" % (randi() % 12)), 22, Color("f6ead0"))
	Ui.ring_text(tip, Color(0, 0, 0, 0.8), 7)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)
	_bar = Ui.bar(Ui.GOLD, 18)
	_bar.custom_minimum_size.x = 640
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_bar)

func set_progress(x: float) -> void:
	_to = maxf(_to, x)
	_bar.value = _to

func _process(dt: float) -> void:
	_bar.value = move_toward(_bar.value, minf(_to + 0.05, 1.0), dt * 0.02)

func fade_out() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.passive(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.6)
	t.tween_callback(queue_free)
