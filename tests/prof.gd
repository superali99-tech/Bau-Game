extends Node
## Zeitverteilung der Simulation nach laengerem Lauf. -- min=40 ai=4

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var w := WorldSetup.create({"mode": "endless", "map": _arg("map", "hesperia"), "ai": int(_arg("ai", "4")), "seed": 5, "players": [{"name": "Test", "color": 0}]})
	var end := float(_arg("min", "40")) * 60.0
	while w.time < end:
		w.tick()
	var parts := {
		"bauten": func() -> void:
			for i in range(w.n % 5, w.blist.size(), 5):
				var b := w.blist[i]
				if not b.done:
					w._construct(b, 1.0)
				elif b.def.kind == "house":
					w.ppl.house_step(b, 1.0)
				elif not b.ruin:
					w.eco.step(b, 1.0),
		"net": w.net.update,
		"recount(1/5)": w.eco.recount,
		"fraktion": func() -> void:
			for f in w.factions:
				if f.alive and (w.n + f.id) % 5 == 0 and not f.npc:
					w.eco.faction_step(f, 1.0)
					w.ppl.faction_step(f, 1.0)
					w.sci.step(f, 1.0)
					w.market.faction_step(f, 1.0),
		"dienste": w.ppl.update_services,
		"militaer": w.mil.tick.bind(0.2),
		"markt(1/5)": w.market.step.bind(1.0),
		"ereignis(1/5)": w.ev.step.bind(1.0),
		"diplomatie(1/5)": w.dip.step.bind(1.0),
		"ki": w.ai.tick}
	print("Gebaeude %d, Schmuck %d, gesamt %d, Trupps %d" % [w.blist.size(), w.dlist.size(), w.buildings.size(), w.mil.list.size()])
	for k in parts:
		var c: Callable = parts[k]
		var sum := 0
		var worst := 0
		for i in 400:
			w.n += 1
			var a := Time.get_ticks_usec()
			c.call()
			var d := Time.get_ticks_usec() - a
			sum += d
			worst = maxi(worst, d)
		print("  %-16s %6.0f us  Spitze %6.1f ms" % [k, sum / 400.0, worst / 1000.0])
	w.dispose()
	get_tree().quit()
