extends Node
## Berechnet die Stadt fuer das Hauptmenue einmal vor und legt sie als Spielstand ab.

func _ready() -> void:
	var t := Time.get_ticks_msec()
	var w := WorldSetup.showcase(4)
	var b := SaveGame.to_bytes(w)
	var f := FileAccess.open("res://assets/maps/menu.pax", FileAccess.WRITE)
	f.store_buffer(b)
	f.close()
	var t2 := Time.get_ticks_msec()
	var x := SaveGame.from_bytes(b)
	print("Menuestadt: %d Gebaeude, %d kB, Aufbau %d ms, Laden %d ms, geladen %d" % [w.buildings.size(), b.size() / 1024, t2 - t, Time.get_ticks_msec() - t2, x.buildings.size()])
	w.dispose()
	x.dispose()
	get_tree().quit()
