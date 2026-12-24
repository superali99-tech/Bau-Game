class_name Ui
extends RefCounted
## Bausteine und Farben der Oberflaeche.

const TEXT := Color("f1e6cc")
const DIM := Color("bda98a")
const GOLD := Color("e9c46f")
const GOOD := Color("a4d675")
const BAD := Color("f07a5c")
const WARN := Color("f2b552")
const TIER := [Color("c9b28a"), Color("d08a4e"), Color("7fae6d"), Color("6f9fd0"), Color("b783d8")]

const S := 18
const N := 21
const L := 25
const XL := 31

static var _theme: Theme
static var body: Font
static var bold: Font
static var italic: Font
static var head: Font
static var head_bold: Font

static func theme() -> Theme:
	if _theme:
		return _theme
	body = _font("AlegreyaSans-Regular")
	bold = _font("AlegreyaSans-Bold")
	italic = _font("AlegreyaSans-Italic")
	head = _font("Cinzel-Regular")
	head_bold = _font("Cinzel-Bold")
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = N
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_constant("line_spacing", "Label", -1)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", body)
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font("italics_font", "RichTextLabel", italic)
	t.set_font_size("normal_font_size", "RichTextLabel", N)
	t.set_font_size("bold_font_size", "RichTextLabel", N)
	t.set_font_size("italics_font_size", "RichTextLabel", N)
	t.set_stylebox("panel", "PanelContainer", Frame9.make("panel", [20, 18, 20, 18]))
	_button(t, "Button", "btn", [16, 8, 16, 8])
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", TEXT)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.55))
	t.set_color("icon_disabled_color", "Button", Color(1, 1, 1, 0.35))
	t.set_font("font", "Button", bold)
	t.set_font_size("font_size", "Button", N)
	t.set_constant("h_separation", "Button", 8)
	t.set_stylebox("normal", "LineEdit", Frame9.make("slot", [12, 8, 12, 8]))
	t.set_stylebox("focus", "LineEdit", Frame9.make("card_hover", [12, 8, 12, 8], Color(1, 1, 1, 0.35)))
	t.set_stylebox("read_only", "LineEdit", Frame9.make("slot", [12, 8, 12, 8]))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_color("font_placeholder_color", "LineEdit", Color(DIM, 0.7))
	t.set_stylebox("slider", "HSlider", Frame9.make("bar", [6, 7, 6, 7]))
	t.set_stylebox("grabber_area", "HSlider", Frame9.make("bar_fill", [6, 7, 6, 7], GOLD))
	t.set_stylebox("grabber_area_highlight", "HSlider", Frame9.make("bar_fill", [6, 7, 6, 7], GOLD.lightened(0.2)))
	for i in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(i, "HSlider", _scaled("knob", 34))
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, StyleBoxEmpty.new())
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(g, sb, Frame9.make("grab", [5, 5, 5, 5], Color(1, 1, 1, 0.75 if g == "grabber" else 1.0)))
	t.set_stylebox("background", "ProgressBar", Frame9.make("bar", 0))
	t.set_stylebox("fill", "ProgressBar", Frame9.make("bar_fill", 0, GOLD))
	t.set_stylebox("panel", "TooltipPanel", Frame9.make("tip", [14, 9, 14, 9]))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", S)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_constant("scroll_deadzone", "ScrollContainer", 12)
	_theme = t
	return t

static func _font(n: String) -> Font:
	return load("res://assets/fonts/%s.ttf" % n)

static func _scaled(id: String, px: int) -> Texture2D:
	var a := Frame9.image(id)
	var im := a.get_image()
	if im.is_compressed():
		im.decompress()
	im.resize(px, px, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(im)

static func _button(t: Theme, type: String, base: String, pad: Array) -> void:
	t.set_stylebox("normal", type, Frame9.make(base, pad))
	t.set_stylebox("hover", type, Frame9.make(base + "_hover", pad))
	t.set_stylebox("pressed", type, Frame9.make("btn_on" if base == "btn" else base + "_press", pad))
	t.set_stylebox("hover_pressed", type, Frame9.make("btn_on" if base == "btn" else base + "_press", pad))
	t.set_stylebox("disabled", type, Frame9.make("btn_off", pad))

# ---------------------------------------------------------------- Bausteine

static func label(text := "", size := N, col := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if font:
		l.add_theme_font_override("font", font)
	return l

static func para(text: String, size := N, col := TEXT) -> Label:
	var l := label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return l

static func title(text: String, size := L, col := GOLD) -> Label:
	theme()
	var l := label(text, size, col, head_bold)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

static func icon(tex: Texture2D, size := 32.0, col := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func hbox(sep := 8, align := BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.alignment = align
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b

static func vbox(sep := 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b

static func grid(cols: int, h := 8, v := 8) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", h)
	g.add_theme_constant_override("v_separation", v)
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	return g

static func flow(h := 8, v := 8) -> HFlowContainer:
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", h)
	g.add_theme_constant_override("v_separation", v)
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	return g

static func margin(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	for x in [["left", l], ["top", t], ["right", r], ["bottom", b]]:
		m.add_theme_constant_override("margin_" + x[0], x[1])
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	return m

static func spacer(expand := true) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func panel(style := "panel", pad: Variant = null, tint := Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Frame9.make(style, pad, tint))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p

static func scroll(horizontal := false) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if horizontal else ScrollContainer.SCROLL_MODE_DISABLED
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if horizontal else ScrollContainer.SCROLL_MODE_AUTO
	s.scroll_deadzone = 14
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s

static func rule() -> Control:
	var r := TextureRect.new()
	r.texture = Frame9.image("rule")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(40, 14)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func meander(h := 12.0) -> Control:
	var r := TextureRect.new()
	var a := Frame9.image("meander")
	r.texture = ImageTexture.create_from_image(_img(a, int(24.0 / 14.0 * h * 2.0), int(h * 2.0)))
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(0, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func _img(a: AtlasTexture, w: int, h: int) -> Image:
	var im := a.get_image()
	if im.is_compressed():
		im.decompress()
	im.resize(w, h, Image.INTERPOLATE_LANCZOS)
	return im

## Knopf. o: icon, style (btn|red|green|card|plate), fs, min (Vector2), tip, toggle, snd
static func btn(text: String, cb: Callable, o := {}) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var st: String = o.get("style", "btn")
	var pad: Variant = o.get("pad", [16, 8, 16, 8] if text != "" else [8, 8, 8, 8])
	if st != "btn" or o.has("pad") or text == "":
		style(b, st, pad)
	if o.has("icon"):
		b.icon = o.icon if o.icon is Texture2D else Icons.sym(o.icon)
		b.add_theme_constant_override("icon_max_width", o.get("isize", 30))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text == "" else HORIZONTAL_ALIGNMENT_LEFT
		if not (o.icon is Texture2D):
			for c in ["icon_normal_color", "icon_hover_color", "icon_focus_color"]:
				b.add_theme_color_override(c, o.get("icol", GOLD))
			b.add_theme_color_override("icon_pressed_color", Color("fff2c8"))
			b.add_theme_color_override("icon_hover_pressed_color", Color("fff2c8"))
	if o.has("fs"):
		b.add_theme_font_size_override("font_size", o.fs)
	if o.has("font"):
		b.add_theme_font_override("font", o.font)
	if o.has("col"):
		for c in ["font_color", "font_hover_color"]:
			b.add_theme_color_override(c, o.col)
	b.custom_minimum_size = o.get("min", Vector2(0, 52))
	if o.has("tip"):
		b.tooltip_text = o.tip
	b.toggle_mode = o.get("toggle", false)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	if cb.is_valid():
		if b.toggle_mode:
			b.toggled.connect(cb)
		else:
			b.pressed.connect(cb)
	var snd: String = o.get("snd", "click")
	b.pressed.connect(func() -> void: Sfx.play(snd, -6.0))
	return b

static func style(b: Button, st: String, pad: Variant) -> void:
	var on := st + "_press"
	var hover := st + "_hover"
	var off := "btn_off"
	match st:
		"btn": on = "btn_on"
		"card":
			on = "card_on"
			off = "card_off"
		"round":
			on = "round_on"
			off = "round_off"
		"round_green", "round_red":
			on = st
			hover = st
			off = "round_off"
		"tab":
			on = "tab_on"
			hover = "tab"
		"plate": off = "plate_off"
	b.add_theme_stylebox_override("normal", Frame9.make(st, pad))
	b.add_theme_stylebox_override("hover", Frame9.make(hover, pad))
	b.add_theme_stylebox_override("pressed", Frame9.make(on, pad))
	b.add_theme_stylebox_override("hover_pressed", Frame9.make(on, pad))
	b.add_theme_stylebox_override("disabled", Frame9.make(off, pad))

static func round_btn(sym: String, cb: Callable, size := 68.0, o := {}) -> Button:
	o.icon = sym
	o.style = o.get("style", "round")
	o.pad = 0
	o.min = Vector2(size, size)
	o.isize = int(size * o.get("k", 0.52))
	return btn("", cb, o)

static func check(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", body)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var e := StyleBoxEmpty.new()
		e.set_content_margin_all(4)
		b.add_theme_stylebox_override(s, e)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.icon = Frame9.image("check_on" if on else "check")
	b.add_theme_constant_override("icon_max_width", 34)
	b.custom_minimum_size.y = 48
	b.toggled.connect(func(v: bool) -> void:
		b.icon = Frame9.image("check_on" if v else "check")
		Sfx.play("click", -6.0)
		cb.call(v))
	return b

static func slider(lo: float, hi: float, v: float, step: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.custom_minimum_size = Vector2(200, 44)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		s.value_changed.connect(cb)
	return s

static func bar(col := GOLD, h := 16.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.max_value = 1.0
	p.step = 0.0
	p.custom_minimum_size = Vector2(60, h)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("fill", Frame9.make("bar_fill", 0, col))
	return p

static func bar_color(p: ProgressBar, col: Color) -> void:
	var s: Frame9 = p.get_theme_stylebox("fill")
	if s.tint != col:
		s.tint = col
		p.queue_redraw()

## Auswahl zwischen wenigen Werten als Reihe von Knoepfen.
static func choice(items: Array, sel: int, cb: Callable, o := {}) -> HBoxContainer:
	var h := hbox(4)
	var g := ButtonGroup.new()
	for i in items.size():
		var b := btn(str(items[i]), func() -> void: cb.call(i), {"style": "btn", "pad": [o.get("padx", 14), 7, o.get("padx", 14), 7], "fs": o.get("fs", N), "min": Vector2(o.get("w", 0), 48)})
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == sel
		if o.get("expand", false):
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	return h

## Warenmenge: Symbol + Zahl. Fehlt die Ware, wird die Zahl rot.
static func amount(g: String, v: float, ok := true, size := 26.0, fs := S) -> HBoxContainer:
	var h := hbox(3)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.tooltip_text = Loc.t("ui.money") if g == "money" else Loc.good(g)
	h.add_child(icon(Icons.good(g), size))
	h.add_child(label(Loc.num(v) if absf(v) >= 10.0 or v == roundf(v) else Loc.dec(v), fs, TEXT if ok else BAD, bold))
	return h

static func cost_row(c: Dictionary, f: Faction = null, size := 26.0, fs := S) -> HFlowContainer:
	var h := flow(10, 2)
	for g: String in c:
		var have := INF if f == null or f.free_build else (f.money if g == "money" else f.amount(g))
		h.add_child(amount(g, c[g], have >= c[g], size, fs))
	return h

## Knopf mit frei gestaltbarem Inhalt; der Inhalt ist das erste Kind.
static func tile(size: Vector2, cb: Callable, st := "card", pad := 6, o := {}) -> Button:
	o.style = st
	o.pad = pad
	o.min = size
	var b := btn("", cb, o)
	var m := margin(pad, pad, pad, pad)
	fill(m)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	return b

## Kinder reichen Klicks an den Knopf darunter durch.
static func passive(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		passive(c)

static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

static func fill(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	return c

## Ausgesparte Raender (Kameraloch, runde Ecken) in Einheiten der Oberflaeche: links, oben, rechts, unten.
static func insets(c: CanvasItem) -> Vector4:
	if not Cfg.mobile:
		return Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x < 1.0 or safe.size.x < 1.0:
		return Vector4.ZERO
	var k := c.get_viewport_rect().size / win
	var r := Vector4(maxf(safe.position.x, 0.0) * k.x, maxf(safe.position.y, 0.0) * k.y, maxf(win.x - safe.end.x, 0.0) * k.x, maxf(win.y - safe.end.y, 0.0) * k.y)
	return Vector4(minf(r.x, 90.0), minf(r.y, 40.0), minf(r.z, 90.0), minf(r.w, 40.0))

static var _faces := {}

static func portrait(who: String) -> Texture2D:
	if not _faces.has(who):
		var p := "res://assets/ui/portraits/%s.webp" % who
		_faces[who] = load(p) if ResourceLoader.exists(p) else Icons.sym("person")
	return _faces[who]

## Portraet zu einem Statthalter; Mitspieler ohne Portraet bekommen das Buergerzeichen.
static func governor(f: Faction) -> Texture2D:
	if f.npc:
		return portrait("pirate")
	if not f.ai and f.persona == "":
		return portrait("hadrian")
	return portrait(f.name.get_slice(" ", f.name.get_slice_count(" ") - 1).to_lower())

static func ring_text(l: Label, col := Color(0, 0, 0, 0.85), w := 5) -> Label:
	l.add_theme_color_override("font_outline_color", col)
	l.add_theme_constant_override("outline_size", w)
	return l

static func happy_color(h: float) -> Color:
	return BAD if h < 35.0 else (WARN if h < 52.0 else GOOD)

static func happy_icon(h: float) -> Texture2D:
	return Icons.sym("sad" if h < 35.0 else ("neutral" if h < 52.0 else "happy"))

static func time(sec: float) -> String:
	var s := int(maxf(sec, 0.0))
	return "%d:%02d" % [s / 60, s % 60]
