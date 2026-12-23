extends Node3D
## Misst, wie lange die einzelnen Teile der Weltansicht zum Aufbau brauchen.
func _ready() -> void:
	var w := WorldSetup.showcase(4)
	var t := Time.get_ticks_usec()
	var lap := func(n: String) -> void:
		print("%-12s %6.1f ms" % [n, (Time.get_ticks_usec() - t) / 1000.0])
		t = Time.get_ticks_usec()
	var ter := TerrainView.new(); add_child(ter); ter.setup(w.map); lap.call("Gelaende")
	t = Time.get_ticks_usec()
	var a := Atmosphere.new(); add_child(a); a.setup(); print("Atmos %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	var wa := WaterView.new(); add_child(wa); wa.setup(w.map, ter.depth_tex); print("Wasser %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	var fx := FxView.new(); add_child(fx); print("Fx %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	var m := ModuleView.new(); add_child(m); m.setup(w, ter); print("Module %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	var b := BuildingView.new(); add_child(b); b.setup(w, ter, fx); print("Gebaeude %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	for q: Building in w.buildings.values():
		b.vent(b.items[q.id].model, b.items[q.id].mesh) if b.items.has(q.id) else null
	print("Rauch %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	var v := VegetationView.new(); add_child(v); v.setup(w.map, w.has_vegetation, ter.ground_tex); print("Pflanzen setup %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	v.build_all(); print("Pflanzen bau %.1f" % ((Time.get_ticks_usec() - t) / 1000.0)); t = Time.get_ticks_usec()
	get_tree().quit()
