class_name Ghost
extends Node3D
## Vorschau beim Bauen: Gebaeudemodell, Wegzellen und Markierungen.

const OK := Color(0.45, 1.0, 0.42)
const NO := Color(1.0, 0.25, 0.18)
const MONEY := Color(1.0, 0.72, 0.25)

var map: MapData
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _leaf: ShaderMaterial
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _model := ""

func setup(m: MapData) -> void:
	map = m
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/ghost.gdshader")
	_mat.set_shader_parameter("tex_albedo", Mats.tex("building_albedo"))
	_leaf = _mat.duplicate()
	_leaf.set_shader_parameter("leaf", true)
	_leaf.set_shader_parameter("tex_leaf", Mats.tex("foliage"))
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.visible = false
	add_child(_mi)
	var box := BoxMesh.new()
	box.size = Vector3(3.7, 0.5, 3.7)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.disable_receive_shadows = true
	box.material = sm
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)

func model(name_: String, xf: Transform3D, col: Color) -> void:
	if name_ != _model:
		_model = name_
		_mi.mesh = Mats.mesh(name_) if name_ != "" and Mats.has_model(name_) else null
		for i in _mi.mesh.get_surface_count() if _mi.mesh else 0:
			_mi.set_surface_override_material(i, _leaf if _mi.mesh.surface_get_material(i) == Mats.foliage else _mat)
	_mi.visible = _mi.mesh != null
	_mi.transform = xf
	_mat.set_shader_parameter("col", col)
	_leaf.set_shader_parameter("col", col)

func hide_model() -> void:
	_mi.visible = false

func _cell_xf(x: int, z: int, lift: float, s := 1.0) -> Transform3D:
	var a := map.height(x * 4.0 + 0.4, z * 4.0 + 0.4)
	var b := map.height(x * 4.0 + 3.6, z * 4.0 + 0.4)
	var c := map.height(x * 4.0 + 0.4, z * 4.0 + 3.6)
	var d := map.height(x * 4.0 + 3.6, z * 4.0 + 3.6)
	var h := (a + b + c + d) * 0.25
	var u := Vector3(3.2, ((b + d) - (a + c)) * 0.5, 0) / 3.2
	var v := Vector3(0, ((c + d) - (a + b)) * 0.5, 3.2) / 3.2
	return Transform3D(Basis(u * s, Vector3.UP, v * s), Vector3(x * 4.0 + 2.0, maxf(h, 0.0) + lift, z * 4.0 + 2.0))

## Zellen einfaerben: [[index, Farbe], ...]
func cells(list: Array) -> void:
	var n := list.size()
	if _mm.instance_count < n:
		_mm.instance_count = maxi(n + 32, 64)
	_mm.visible_instance_count = n
	for i in n:
		var c: int = list[i][0]
		_mm.set_instance_transform(i, _cell_xf(c % MapData.SIZE, c / MapData.SIZE, 0.35))
		_mm.set_instance_color(i, Color(list[i][1], 0.55))
	_mmi.visible = n > 0

## Gebaeude als durchsichtige Kaesten markieren: [[Building, Farbe], ...]
func boxes(list: Array) -> void:
	var n := list.size()
	if _mm.instance_count < n:
		_mm.instance_count = maxi(n + 32, 64)
	_mm.visible_instance_count = n
	for i in n:
		var b: Building = list[i][0]
		var h := 9.0 if b.def.kind != "wall" else 5.5
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(b.w * 4.0 / 3.7, h / 0.5, b.d * 4.0 / 3.7)), b.pos3() + Vector3(0, h * 0.5 - 0.3, 0)))
		_mm.set_instance_color(i, Color(list[i][1], 0.32))
	_mmi.visible = n > 0

func clear() -> void:
	_mi.visible = false
	_mmi.visible = false
