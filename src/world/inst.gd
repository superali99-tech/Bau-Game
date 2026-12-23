class_name Inst
extends RefCounted
## Schlanke Darstellungsinstanzen direkt am RenderingServer (ohne Knoten).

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

## Achsen so scheren, dass das Bauteil entlang +z um "rise" je Meter ansteigt.
static func sheared(rot: int, p: Vector3, rise: float) -> Transform3D:
	var b := Basis(Vector3.UP, rot * PI * 0.5)
	b.z += Vector3(0, rise, 0)
	return Transform3D(b, p)
