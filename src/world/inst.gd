class_name Inst
extends RefCounted
## Schlanke Darstellungsinstanzen direkt am RenderingServer (ohne Knoten).

## OpenGL-Ausweichdarstellung fuer Geraete ohne brauchbares Vulkan. Dort sind Instanzdaten nur
## halbgenau und Instanzwerte reichen fuer hoechstens 256 Objekte.
static var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"

static func make(mesh: Mesh, xf: Transform3D, scenario: RID, shadows := true, layer := 1) -> RID:
	var r := RenderingServer.instance_create2(mesh.get_rid(), scenario)
	RenderingServer.instance_set_transform(r, xf)
	if layer != 1:
		RenderingServer.instance_set_layer_mask(r, layer)
	if not shadows:
		RenderingServer.instance_geometry_set_cast_shadows_setting(r, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	return r

static func param(r: RID, key: StringName, v: Variant) -> void:
	RenderingServer.instance_geometry_set_shader_parameter(r, key, v)

static func far(r: RID, end: float) -> void:
	RenderingServer.instance_geometry_set_visibility_range(r, 0.0, end, 0.0, end * 0.08, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)

static func free_all(a: Array) -> void:
	for r: RID in a:
		RenderingServer.free_rid(r)
	a.clear()

## Netzschar mit Instanzdaten (INSTANCE_CUSTOM); alle Plaetze sind zunaechst unter der Erde versteckt.
static func crowd(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = gl          # OpenGL malt sonst schwarz
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, HIDDEN)
		if gl:
			mm.set_instance_color(i, Color.WHITE)
	return mm

const HIDDEN := Transform3D(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001), Vector3(8, -60, 8))

## Startzeit fuer INSTANCE_CUSTOM; Gegenstueck zu since() in shaders/since.gdshaderinc.
static func stamp(t: float) -> float:
	return fposmod(t, 256.0) if gl else t

## Kennzahl mit Zufallsanteil hinter dem Komma so ablegen, dass Halbgenauigkeit sie nicht aufrundet.
static func code(x: float) -> float:
	return floorf(x) + minf(x - floorf(x), 0.86) if gl else x

## Achsen so scheren, dass das Bauteil entlang +z um "rise" je Meter ansteigt.
static func sheared(rot: int, p: Vector3, rise: float) -> Transform3D:
	var b := Basis(Vector3.UP, rot * PI * 0.5)
	b.z += Vector3(0, rise, 0)
	return Transform3D(b, p)
