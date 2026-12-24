extends Node
## Laufende Partie (Autoload "Game"): Takt, Befehle, Speichern.

signal refused(err: String, cmd: Dictionary)
signal done(cmd: Dictionary)
signal saved(slot: String, ok: bool)
signal pace_changed

const SPEEDS := [1, 2, 3, 5]

var w: GameWorld
var me := 0
var running := false
var speed := 1
var paused := false
var hold := 0                 ## offene Fenster, die im Einzelspiel anhalten
var acc := 0.0
var slot := ""                ## zuletzt von Hand benutzter Speicherplatz
var title := ""
var thumb: Image
var _auto := 0.0
var _auto_i := 0
var _jobs: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.pace_changed.connect(func() -> void:
		speed = Net.speed
		paused = Net.paused
		pace_changed.emit())

func f() -> Faction:
	return w.factions[me] if w and me < w.factions.size() else null

func attach(world: GameWorld, player: int) -> void:
	detach()
	w = world
	me = player
	acc = 0.0
	hold = 0
	speed = 1
	paused = false
	_auto = 0.0

func detach() -> void:
	running = false
	if w:
		w.dispose()
	w = null

func send(c: Dictionary) -> String:
	if w == null:
		return "err.unknown"
	if Net.active:
		Net.submit(c)
		return ""
	var e := w.execute(me, c)
	if e != "":
		refused.emit(e, c)
	else:
		done.emit(c)
	return e

func sim_time() -> float:
	return w.time + acc if w else 0.0

func set_pace(s: int, p: bool) -> void:
	if Net.active:
		Net.set_pace(s, p)
		return
	speed = s
	paused = p
	pace_changed.emit()

func can_pace() -> bool:
	return not Net.active or Net.hosting

func cycle_speed() -> void:
	set_pace(SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()], false)

func stopped() -> bool:
	return paused or (hold > 0 and not Net.active)

func _process(dt: float) -> void:
	if w == null or not running:
		return
	dt = minf(dt, 0.25)
	if Net.active:
		acc = Net.pump(w, dt)
	elif not stopped():
		acc += dt * speed
		var t0 := Time.get_ticks_usec()
		while acc >= GameWorld.DT:
			acc -= GameWorld.DT
			w.tick()
			if Time.get_ticks_usec() - t0 > 16000:
				acc = minf(acc, GameWorld.DT)
				break
	if not stopped() and (not Net.active or Net.hosting):
		_auto += dt
		if Cfg.v.autosave > 0 and _auto > Cfg.v.autosave * 60.0:
			autosave()
	for i in range(_jobs.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_jobs[i][0]):
			WorkerThreadPool.wait_for_task_completion(_jobs[i][0])
			var s: String = _jobs[i][1]
			_jobs.remove_at(i)
			saved.emit(s, FileAccess.file_exists(SaveGame.path(s)))

# ---------------------------------------------------------------- Speichern

func autosave() -> void:
	_auto = 0.0
	_auto_i = _auto_i % 3 + 1
	save_to("auto%d" % _auto_i, "")

## Weltzustand sofort einfrieren, Packen und Schreiben im Hintergrund.
func save_to(s: String, name_: String, now := false) -> void:
	if w == null or not running:
		return
	var raw := SaveGame.freeze(w)
	var head := SaveGame.head(w, me, name_)
	if now:
		saved.emit(s, SaveGame.store(s, raw, head, thumb))
		return
	var id := WorkerThreadPool.add_task(SaveGame.store.bind(s, raw, head, thumb))
	_jobs.append([id, s])

func _notification(what: int) -> void:
	# Android beendet Apps im Hintergrund ohne Vorwarnung
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if w and running and (not Net.active or Net.hosting) and w.time > 20.0:
			save_to("exit", "", true)
