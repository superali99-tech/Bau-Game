class_name WinPause
extends Win
## Spielmenue: haelt das Einzelspiel an.

func _init() -> void:
	super(Loc.t("ui.menu"), Vector2(470, 640), "menu")

func build() -> void:
	Game.hold += 1
	var v := Ui.vbox(9)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(v)
	v.add_child(Ui.btn(Loc.t("ui.resume_game"), close, {"min": Vector2(0, 62), "fs": 25, "style": "green", "pad": [16, 8, 16, 8], "icon": "play", "icol": Color("f4ffd8")}))
	var can := not Net.active or Net.hosting
	if can:
		v.add_child(_b("ui.save", "save", func() -> void: hud.open("saves", "save")))
	if not Net.active:
		v.add_child(_b("ui.load", "load", func() -> void: hud.open("saves", "load")))
	if Net.active:
		v.add_child(_b("net.chat", "chat", func() -> void:
			close()
			hud.chat_input()))
	v.add_child(_b("ui.settings", "gear", func() -> void: hud.open("settings")))
	v.add_child(_b("ui.help", "help", func() -> void: hud.open("help")))
	v.add_child(_b("ui.to_menu", "exit", func() -> void:
		hud.confirm(Loc.t("ui.leave_ask" if can else "net.leave_ask"), func() -> void: hud.main.to_menu())))
	if not Cfg.mobile:
		v.add_child(_b("ui.quit", "close", func() -> void:
			hud.confirm(Loc.t("ui.quit_ask"), func() -> void: hud.main.quit())))

func _b(key: String, sym: String, cb: Callable) -> Button:
	return Ui.btn(Loc.t(key), cb, {"min": Vector2(0, 56), "fs": 23, "icon": sym})

func _exit_tree() -> void:
	Game.hold = maxi(Game.hold - 1, 0)
