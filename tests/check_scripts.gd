extends Node
## Laedt alle Skripte und meldet Uebersetzungsfehler.

func _ready() -> void:
	var bad := 0
	var n := 0
	var st := ["res://src", "res://tests"]
	while st.size() > 0:
		var d: String = st.pop_back()
		for s in DirAccess.get_directories_at(d):
			st.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				n += 1
				var g: GDScript = load(d + "/" + f)
				if g == null or not g.can_instantiate():
					bad += 1
					print("FEHLER ", d, "/", f)
	print("Skripte %d, fehlerhaft %d" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)
