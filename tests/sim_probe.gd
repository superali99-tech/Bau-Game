extends Node
## Schnelllauf der Simulation ohne Grafik. -- mode=endless map=hesperia ai=3 min=10

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var w := WorldSetup.create({"mode": _arg("mode", "endless"), "map": _arg("map", "hesperia"), "ai": int(_arg("ai", "3")), "seed": 5, "difficulty": 1, "players": [{"name": "Test", "color": 0}]})
	print("Welt in %d ms, Gebaeude %d" % [Time.get_ticks_msec() - t0, w.blist.size()])
	w.note.connect(func(fid: int, kind: String, key: String, args: Dictionary, _p: Vector2) -> void:
		if fid <= 0:
			print("  [%5.1f min] %s %s %s" % [w.time / 60.0, kind, key, args]))
	var mins := float(_arg("min", "10"))
	var t := Time.get_ticks_usec()
	var worst := 0
	var ticks := int(mins * 60.0 / GameWorld.DT)
	for i in ticks:
		var a := Time.get_ticks_usec()
		w.tick()
		var d := Time.get_ticks_usec() - a
		if d > worst:
			worst = d
	var us := Time.get_ticks_usec() - t
	print("%d Takte, im Mittel %.0f us, laengster %.1f ms" % [ticks, float(us) / ticks, worst / 1000.0])
	for f in w.factions:
		print("%s: Geld %.0f (%+.0f/min) Einw. %s Zufr. %s Truppen %d Kraft %.0f Inseln %s" % [f.name, f.money, f.income - f.expense, f.pop, f.happy.map(func(x: float) -> int: return int(x)), w.mil.of(f.id).size(), w.mil.power(f.id), f.islands])
	var c := {}
	for b in w.blist:
		c[b.fid] = c.get(b.fid, 0) + 1
	print("Gebaeude je Fraktion ", c)
	var raw := SaveGame.to_bytes(w)
	var w2 := SaveGame.from_bytes(raw)
	print("Spielstand %d kB, gleich nach Laden: %s" % [raw.size() / 1024, SaveGame.checksum(w) == SaveGame.checksum(w2)])
	w.dispose()
	w2.dispose()
	get_tree().quit()
