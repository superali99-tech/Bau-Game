extends Node3D
## Misst den Aufbau einzelner Gebaeudenetze (erste Nutzung kostet Uebersetzungszeit).
func _ready() -> void:
	var sc := get_world_3d().scenario
	var sum := 0.0
	for k in ["house1_a", "house2_a", "house3_a", "house4_a", "temple", "colosseum", "forum", "market", "bakery", "tavern"]:
		var t := Time.get_ticks_usec()
		var m := Mats.mesh(k)
		var a := Time.get_ticks_usec()
		var r := Inst.make(m, Transform3D(), sc)
		var b := Time.get_ticks_usec()
		RenderingServer.force_sync()
		var c := Time.get_ticks_usec()
		print("%s laden %.1f, instanz %.1f, sync %.1f ms, Flaechen %d, Format %d" % [k, (a - t) / 1000.0, (b - a) / 1000.0, (c - b) / 1000.0, m.get_surface_count(), (m as ArrayMesh).surface_get_format(0)])
	get_tree().quit()
