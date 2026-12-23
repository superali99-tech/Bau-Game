@tool
extends EditorScenePostImport
## Entfernt die Platzhaltermaterialien der Modelle. Der Materialname bleibt als Flaechenname erhalten;
## Mats.mesh() weist danach die gemeinsamen Materialien zu. Spart Ladezeit und Speicher.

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
	return scene
