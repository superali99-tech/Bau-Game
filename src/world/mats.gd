extends Node
## Gemeinsame Materialien und Netzbibliothek (Autoload "Mats").
##
## Alle Gebaeude, Requisiten und Einheiten teilen sich zwei Materialien, damit der
## Renderer gleiche Netze buendeln kann. Netze werden beim ersten Zugriff geladen.

const GROUPS := ["buildings", "nature", "units"]

var building: ShaderMaterial
var foliage: ShaderMaterial
var unit: ShaderMaterial
var unit_slope: ShaderMaterial
var plain := StandardMaterial3D.new()  ## fuer Schattenkoerper
var noise: Texture2D
var water_tex: Texture2D
var quality := "hi"
var _meshes := {}
var _own := {}

func _enter_tree() -> void:
	var want_lo := OS.has_feature("mobile")
	var has_hi := ResourceLoader.exists("res://assets/textures/building_albedo_hi.webp")
	quality = "lo" if (want_lo or not has_hi) else "hi"
	noise = load("res://assets/textures/noise.png")
	water_tex = load("res://assets/textures/water.png")
	building = ShaderMaterial.new()
	building.shader = load("res://shaders/building.gdshader")
	building.set_shader_parameter("tex_noise", noise)
	foliage = ShaderMaterial.new()
	foliage.shader = load("res://shaders/foliage.gdshader")
	foliage.set_shader_parameter("tex_noise", noise)
	unit = ShaderMaterial.new()
	unit.shader = load("res://shaders/unit.gdshader")
	unit_slope = unit.duplicate()
	unit_slope.set_shader_parameter("slope", 1.0)
	apply_quality(quality)

func tex(base: String) -> Texture:
	var p := "res://assets/textures/%s_%s.webp" % [base, quality]
	if not ResourceLoader.exists(p):
		p = "res://assets/textures/%s_%s.webp" % [base, "lo" if quality == "hi" else "hi"]
	return load(p)

func apply_quality(q: String) -> void:
	quality = q
	building.set_shader_parameter("tex_albedo", tex("building_albedo"))
	building.set_shader_parameter("tex_normal", tex("building_normal"))
	foliage.set_shader_parameter("tex_leaf", tex("foliage"))
	_own.clear()

## Nur OpenGL: eigenes Material je Bannerfarbe statt Instanzwerten; row = Ruderschlag.
func own(base: ShaderMaterial, team: Color, row := 0.7) -> ShaderMaterial:
	var k := [base, team, row]
	if not _own.has(k):
		var m: ShaderMaterial = base.duplicate()
		m.set_shader_parameter("own", 1.0)
		m.set_shader_parameter("own_team", team)
		m.set_shader_parameter("own_state", Vector4(1000.0, 0.0, row, 0.5))
		_own[k] = m
	return _own[k]

## Liefert das Netz eines Modells mit den gemeinsamen Materialien.
func mesh(model: String) -> Mesh:
	if _meshes.has(model):
		return _meshes[model]
	var found: Mesh = null
	for g in GROUPS:
		var p := "res://assets/models/%s/%s.glb" % [g, model]
		if ResourceLoader.exists(p):
			var root: Node = (load(p) as PackedScene).instantiate()
			for n in root.find_children("*", "MeshInstance3D", true, false):
				found = (n as MeshInstance3D).mesh
				break
			root.free()
			break
	if found == null:
		push_warning("Modell fehlt: " + model)
		found = BoxMesh.new()
	else:
		for i in found.get_surface_count():
			var id := (found as ArrayMesh).surface_get_name(i)
			if id.begins_with("fol"):
				found.surface_set_material(i, foliage)
			elif id.begins_with("unit"):
				var tall := model.begins_with("cart") or model.begins_with("cavalry") or model.begins_with("ballista")
				found.surface_set_material(i, unit_slope if tall else unit)
			else:
				found.surface_set_material(i, building)
	_meshes[model] = found
	return found

func has_model(model: String) -> bool:
	for g in GROUPS:
		if ResourceLoader.exists("res://assets/models/%s/%s.glb" % [g, model]):
			return true
	return false
