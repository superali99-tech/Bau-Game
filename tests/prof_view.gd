extends Node3D
## Misst die Rechenzeit der Weltansicht je Bild (ohne Grafikkarte).
func _ready() -> void:
	var w := WorldSetup.showcase(4)
	var v := WorldView.new()
	add_child(v)
	v.setup(w, 0, {"detail": 2, "mirror": false})
	var hb := w.market.main_harbor(w.factions[0]).center()
	v.rig.jump(Vector3(hb.x, 0, hb.y - 160.0), 140.0)
	var parts := {"rig": 0.0, "atm": 0.0, "water": 0.0, "modules": 0.0, "builds": 0.0, "people": 0.0, "ships": 0.0, "army": 0.0, "fx": 0.0, "ter": 0.0, "veg": 0.0, "tick": 0.0}
	var peak := 0.0
	var n := 900
	var sim := w.time
	for i in n:
		var t := Time.get_ticks_usec()
		if i % 6 == 0:
			w.tick()
		var lap := func(k: String) -> void:
			var q := Time.get_ticks_usec()
			parts[k] += q - t
			t = q
		var a := Time.get_ticks_usec()
		sim += 0.0333
		var q := Time.get_ticks_usec(); parts.tick += q - t; t = q
		var dt := 0.0333
		v.rig.update_view(dt, false); q = Time.get_ticks_usec(); parts.rig += q - t; t = q
		var cam := v.rig.cam.global_position
		v.atm.apply(w.day(), w.season(), w.weather, dt); q = Time.get_ticks_usec(); parts.atm += q - t; t = q
		v.water.set_sun(v.atm.sun_dir, 0.0, 0.0); q = Time.get_ticks_usec(); parts.water += q - t; t = q
		v.modules.flush(2); q = Time.get_ticks_usec(); parts.modules += q - t; t = q
		v.builds.update(dt, v.atm._t); q = Time.get_ticks_usec(); parts.builds += q - t; t = q
		v.people.update(dt, sim, v.rig._focus, 90.0); q = Time.get_ticks_usec(); parts.people += q - t; t = q
		v.ships.update(dt, sim, v.rig._focus, 90.0); q = Time.get_ticks_usec(); parts.ships += q - t; t = q
		v.army.update(dt, sim, 90.0); q = Time.get_ticks_usec(); parts.army += q - t; t = q
		v.fx.update(cam, dt, v.atm._t); q = Time.get_ticks_usec(); parts.fx += q - t; t = q
		v.ter.flush(dt); v.ter.update_view(cam); q = Time.get_ticks_usec(); parts.ter += q - t; t = q
		v.veg.update_view(cam, v.rig._focus, 90.0); q = Time.get_ticks_usec(); parts.veg += q - t; t = q
		peak = maxf(peak, q - a)
	var sum := 0.0
	for k in parts:
		sum += parts[k]
		print("%-8s %7.1f us" % [k, parts[k] / n])
	print("Summe %.1f us je Bild, Spitze %.1f ms, Personen %d" % [sum / n, peak / 1000.0, v.people.count()])
	get_tree().quit()
