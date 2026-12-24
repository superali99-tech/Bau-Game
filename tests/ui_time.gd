extends Node
## Misst, wie lange das Oeffnen der Fenster rechnet (ohne Bild).

func _ready() -> void:
	var main: Main = load("res://src/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var x := WorldSetup.showcase(4)
	x.cfg.mode = "endless"
	SaveGame.write("test_ui", x, "Testlauf", null)
	await main.load_slot("test_ui")
	SaveGame.erase("test_ui")
	while main.hud == null or main._busy:
		await get_tree().process_frame
	for i in 5:
		await get_tree().process_frame
	for round_ in 2:
		for id in ["people", "trade", "research", "diplomacy", "army", "goals", "stats", "settings", "help", "saves", "pause"]:
			var t := Time.get_ticks_usec()
			if id == "pause":
				main.hud.pause_menu()
			else:
				main.hud.open(id)
			var t1 := Time.get_ticks_usec()
			await get_tree().process_frame
			await get_tree().process_frame
			var t2 := Time.get_ticks_usec()
			if id == "stats":
				var s: WinStats = main.hud.win
				var t3 := Time.get_ticks_usec()
				s.tab = 1
				s._open()
				print("   finanzen %.1f ms" % ((Time.get_ticks_usec() - t3) / 1000.0))
			print("%d %-10s Aufbau %6.1f ms, zwei Bilder %6.1f ms" % [round_, id, (t1 - t) / 1000.0, (t2 - t1) / 1000.0])
			main.hud.win.close()
			await get_tree().process_frame
	for c in ["infra", "housing", "food", "materials", "crafts", "public", "military"]:
		var t := Time.get_ticks_usec()
		main.hud.build.show_cat(c)
		print("Rubrik %-10s %6.1f ms" % [c, (Time.get_ticks_usec() - t) / 1000.0])
		await get_tree().process_frame
	var t := Time.get_ticks_usec()
	for i in 60:
		main.hud._process(0.016)
	print("HUD je Bild %.2f ms" % ((Time.get_ticks_usec() - t) / 60000.0))
	t = Time.get_ticks_usec()
	for i in 20:
		main.hud._refresh()
	print("HUD-Auffrischung %.2f ms" % ((Time.get_ticks_usec() - t) / 20000.0))
	get_tree().quit()
