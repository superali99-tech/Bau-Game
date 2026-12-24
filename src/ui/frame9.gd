class_name Frame9
extends StyleBox
## Neunteiliger Rahmen aus dem gemeinsamen Atlas assets/ui/frames.png.
## Alle Rahmen teilen sich eine Textur und werden dadurch zusammen gezeichnet.

static var _tex: Texture2D
static var _meta := {}

var region := Rect2()
var m := PackedFloat32Array([0, 0, 0, 0])      ## Raender in Pixeln der Textur: links, oben, rechts, unten
var k := 0.5                                   ## Einheiten je Pixel
var tint := Color.WHITE
var grow := 0.0

static func make(id: String, pad: Variant = null, tint_ := Color.WHITE, grow_ := 0.0) -> Frame9:
	if _tex == null:
		_tex = load("res://assets/ui/frames.png")
		_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/frames.json"))
	if not _meta.r.has(id):
		# Rahmen ohne eigenes Bild fuer Zeiger/Druck: Grundbild getoent
		tint_ *= Color(1.22, 1.18, 1.12) if id.ends_with("_hover") else Color(0.80, 0.78, 0.76)
		id = id.trim_suffix("_hover").trim_suffix("_press").trim_suffix("_on")
	var a: Array = _meta.r[id]
	var f := Frame9.new()
	f.region = Rect2(a[0], a[1], a[2], a[3])
	f.m = PackedFloat32Array([a[4], a[5], a[6], a[7]])
	f.k = _meta.scale
	f.tint = tint_
	f.grow = grow_
	if pad == null:
		for i in 4:
			f.set_content_margin(i as Side, maxf(a[4 + i] * f.k * 0.6, 2.0))
	elif pad is Array:
		for i in 4:
			f.set_content_margin(i as Side, pad[i])
	else:
		f.set_content_margin_all(pad)
	return f

## Einzelbild ohne Streckung (Regler, Haken ...).
static func image(id: String) -> AtlasTexture:
	make(id)
	var a: Array = _meta.r[id]
	var t := AtlasTexture.new()
	t.atlas = _tex
	t.region = Rect2(a[0], a[1], a[2], a[3])
	t.filter_clip = true
	return t

func _draw(ci: RID, rect: Rect2) -> void:
	rect = rect.grow(grow)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var tex := _tex.get_rid()
	if m[0] + m[1] + m[2] + m[3] <= 0.0:
		RenderingServer.canvas_item_add_texture_rect_region(ci, rect, tex, region, tint)
		return
	var s := k * minf(1.0, minf(rect.size.x / maxf((m[0] + m[2]) * k, 0.01), rect.size.y / maxf((m[1] + m[3]) * k, 0.01)))
	var dx := [rect.position.x, rect.position.x + m[0] * s, rect.end.x - m[2] * s, rect.end.x]
	var dy := [rect.position.y, rect.position.y + m[1] * s, rect.end.y - m[3] * s, rect.end.y]
	var sx := [region.position.x, region.position.x + m[0], region.end.x - m[2], region.end.x]
	var sy := [region.position.y, region.position.y + m[1], region.end.y - m[3], region.end.y]
	for j in 3:
		var h: float = dy[j + 1] - dy[j]
		if h <= 0.01:
			continue
		for i in 3:
			var w: float = dx[i + 1] - dx[i]
			if w <= 0.01:
				continue
			RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(dx[i], dy[j], w, h), tex, Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j]), tint)
