@tool
extends EditorScenePostImport
## Entfernt die Platzhaltermaterialien der Modelle. Der Materialname bleibt als Flaechenname erhalten;
## Mats.mesh() weist danach die gemeinsamen Materialien zu. Spart Ladezeit und Speicher.
## Gebaeude bekommen ausserdem einen groben Schattenkoerper (Metawert "lite", siehe BuildingView).

const SKIP := [5, 7]             ## Kennungen im Netz (UV2.y): Feuer, Feldfrucht (waechst im Shader)
const SHARE := 0.24              ## hoechstens dieser Anteil der Dreiecke
const BIG := 22000               ## Ecken; Grossbauten verloeren sonst ganze Raenge
const INSET := 0.14              ## Meter; sonst wirft der grobe Koerper Schatten auf das eigene Dach

func _post_import(scene: Node) -> Object:
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var m := (n as MeshInstance3D).mesh as ArrayMesh
		if m == null:
			continue
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			if mat:
				m.surface_set_name(i, mat.resource_name)
			m.surface_set_material(i, null)
		if get_source_file().contains("/buildings/"):
			var lite := _lite(m)
			if lite:
				m.set_meta("lite", lite)
	return scene

func _lite(m: ArrayMesh) -> ArrayMesh:
	var s := -1
	for i in m.get_surface_count():
		if not m.surface_get_name(i).begins_with("fol"):
			s = i
			break
	if s < 0:
		return null
	var a := m.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var full := idx.size()
	if full < 900:
		return null
	var d := RenderingServer.mesh_get_surface(m.get_rid(), s)
	for l: Dictionary in d.get("lods", []):
		var raw: PackedByteArray = l.index_data
		var k := PackedInt32Array()
		if d.vertex_count <= 65536:
			k.resize(raw.size() / 2)
			for i in k.size():
				k[i] = raw.decode_u16(i * 2)
		else:
			k = raw.to_int32_array()
		if k.size() < 36:
			break
		idx = k
		if k.size() <= full * (0.52 if full > BIG else SHARE):
			break
	# nur benutzte Ecken behalten, gleiche Orte zusammenlegen
	var box := m.get_aabb()
	var mid := box.get_center()
	var f := Vector3(maxf(box.size.x - 2.0 * INSET, 0.1) / maxf(box.size.x, 0.1), maxf(box.size.y - INSET, 0.1) / maxf(box.size.y, 0.1), maxf(box.size.z - 2.0 * INSET, 0.1) / maxf(box.size.z, 0.1))
	var at := {}
	var out := PackedVector3Array()
	var tri := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if u.size() > 0 and roundi(u[idx[t]].y) in SKIP:
			continue
		var c := PackedInt32Array()
		for e in 3:
			var p := v[idx[t + e]]
			var key := p.snapped(Vector3.ONE * 0.01)
			if not at.has(key):
				at[key] = out.size()
				out.append(Vector3(mid.x + (p.x - mid.x) * f.x, box.position.y + (p.y - box.position.y) * f.y, mid.z + (p.z - mid.z) * f.z))
			c.append(at[key])
		if c[0] != c[1] and c[1] != c[2] and c[0] != c[2]:
			tri.append_array(c)
	if tri.size() < 36:
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out
	arr[Mesh.ARRAY_INDEX] = tri
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return r
