class_name GlState
extends RefCounted
## Nur OpenGL: Farben und Zustand aller Gebaeude als Texturen.
##
## Der Speicher fuer Instanzwerte reicht dort nur fuer 256 Objekte. Deshalb steht in einer Karte je Zelle
## die Platznummer des Gebaeudes, und eine kleine Datentextur haelt je Platz Tuenche, Banner und Zustand.
## Der Gebaeude-Shader schlaegt beides ueber seinen Mittelpunkt nach. Platz 0 bedeutet "kein Gebaeude".

const W := 64
const N := MapData.SIZE

var _map := Image.create_empty(N, N, false, Image.FORMAT_RG8)
var _dat := Image.create_empty(W * 3, W, false, Image.FORMAT_RGBAH)
var _map_tex: ImageTexture
var _dat_tex: ImageTexture
var _slot := {}                 ## Gebaeude-Id -> [Platz, Zelle]
var _free := PackedInt32Array()
var _map_dirty := false
var _dat_dirty := false

func _init() -> void:
	for i in range(W * W - 1, 0, -1):
		_free.append(i)
	_map_tex = ImageTexture.create_from_image(_map)
	_dat_tex = ImageTexture.create_from_image(_dat)
	Mats.building.set_shader_parameter("tex_slot", _map_tex)
	Mats.building.set_shader_parameter("tex_state", _dat_tex)

func put(id: int, center: Vector3, tint: Color, team: Color) -> void:
	if not _slot.has(id):
		if _free.is_empty():
			return
		var k := _free[_free.size() - 1]
		_free.remove_at(_free.size() - 1)
		var c := Vector2i(clampi(floori(center.x * 0.25 + 0.01), 0, N - 1), clampi(floori(center.z * 0.25 + 0.01), 0, N - 1))
		_slot[id] = [k, c]
		_map.set_pixelv(c, Color8(k & 255, k >> 8, 0))
		_map_dirty = true
	_write(id, 0, tint.srgb_to_linear())
	_write(id, 1, team.srgb_to_linear())

func state(id: int, s: Vector4) -> void:
	_write(id, 2, Color(s.x, s.y, s.z, s.w))

func drop(id: int) -> void:
	if not _slot.has(id):
		return
	var s: Array = _slot[id]
	_map.set_pixelv(s[1], Color8(0, 0, 0))
	_free.append(s[0])
	_slot.erase(id)
	_map_dirty = true

func _write(id: int, part: int, c: Color) -> void:
	if _slot.has(id):
		var k: int = _slot[id][0]
		_dat.set_pixel((k % W) * 3 + part, k / W, c)
		_dat_dirty = true

## Einmal je Bild aufrufen.
func flush() -> void:
	if _map_dirty:
		_map_tex.update(_map)
		_map_dirty = false
	if _dat_dirty:
		_dat_tex.update(_dat)
		_dat_dirty = false
