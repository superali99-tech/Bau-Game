extends Node
## Laesst den Testspieler eine Partie spielen. -- min=60 map= diff=1 every=10

func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

func _ready() -> void:
	var w := WorldSetup.create({"mode": "endless", "map": _arg("map", "hesperia"), "ai": int(_arg("ai", "0")), "seed": int(_arg("seed", "3")), "difficulty": int(_arg("diff", "1")), "pirates": false, "events": _arg("ev", "1") == "1",
		"players": [{"name": "Bot", "color": 0}]})
	var bot := TestBot.new(w)
	var f := w.factions[0]
	var mins := float(_arg("min", "60"))
	var every := float(_arg("every", "10")) * 60.0
	var next := 0.0
	var bonus := float(_arg("bonus", "0"))
	var t0 := Time.get_ticks_msec()
	while w.time < mins * 60.0 and Time.get_ticks_msec() - t0 < 50000:
		w.tick()
		if w.n % 10 == 0:
			f.money += bonus / 30.0
			bot.step()
		if w.time >= next:
			next += every
			var a := w.eco.agg(0)
			print("%5.1f min Geld %7.0f %+6.0f/min Haendel %+5.0f | Einw %s Haeuser %s Bedarf %s | Zufr %s | Ruhm %.0f Tech %d" % [w.time / 60.0, f.money, f.income - f.expense, f.trade_flow, f.pop, f.houses, f.need,
				f.happy.map(func(x: float) -> int: return int(x)), f.fame, f.techs.size()])
			for t in 5:
				if f.pop[t] > 0:
					var s := {}
					for g in f.sat[t]:
						if f.sat[t][g] < 0.9:
							s[g] = snappedf(f.sat[t][g], 0.01)
					print("      T%d basis %.2f komfort %.2f  knapp %s" % [t + 1, a.basic[t] / maxf(1, a.pop[t]), a.comfort[t] / maxf(1, a.pop[t]), s])
	print("Stufen erreicht (min): ", bot.tiers_at, " spart auf ", bot.goal, " ", bot.goal_money)
	var c := {}
	var why := {}
	for b in w.blist:
		c[b.type] = c.get(b.type, 0) + 1
		if b.why != "" and b.done:
			why[b.type + ":" + b.why] = why.get(b.type + ":" + b.why, 0) + 1
	print("Gebaeude ", c)
	print("Stillstand ", why)
	var st := {}
	for g in f.stock:
		if f.stock[g] >= 1.0:
			st[g] = int(f.stock[g])
	print("Lager(%d) %s" % [f.capacity, st])
	for l in bot.log_lines.slice(-12):
		print("  ", l)
	w.dispose()
	get_tree().quit()
