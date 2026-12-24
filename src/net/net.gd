extends Node
## Mehrspieler (Autoload "Net"): Gleichlaufverfahren.
## Der Gastgeber gibt den Takt vor und verschickt je Takt alle Befehle; jeder Teilnehmer
## rechnet dieselbe Welt. Pruefsummen decken Abweichungen auf, dann schickt der Gastgeber
## einen kompletten Weltstand nach. Auch Nachzuegler steigen so in laufende Partien ein.

const PORT := 24117
const LAN_PORT := 24118
const PROTO := 1
const MAX_PLAYERS := 8
const CHECK := 50

signal lobby_changed
signal found_changed
signal begin                       ## Partie startet: cfg liegt bereit
signal snapshot(world: GameWorld)  ## Welt wurde ersetzt
signal closed(reason: String)
signal chat(who: String, text: String)
signal pace_changed
signal upnp_done(ok: bool, address: String)

var active := false
var hosting := false
var playing := false
var joining := false
var players: Array = []            ## [{id, name, color, ready, fid}]
var opts := {"map": "cyclades", "difficulty": 1, "ai": 2, "coop": false, "pirates": true, "peaceful": false}
var cfg := {}
var found := {}                    ## Adresse -> Angaben eines Spiels im lokalen Netz
var speed := 1
var paused := false
var waiting := false               ## wartet auf andere Spieler bzw. auf Daten
var checks := 0                    ## verglichene Pruefsummen und Abweichungen (Gastgeber)
var misses := 0

var _queue: Array = []
var _turns := {}
var _loaded := {}
var _sums := {}
var _snap := {}
var _lan: PacketPeerUDP
var _listen: PacketPeerUDP
var _lan_t := 0.0
var _wait_t := 0.0
var _acc := 0.0
var _name := ""
var _color := 0
var _upnp_thread: Thread
var _upnp: UPNP
var _load_bytes := PackedByteArray()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(func(_id: int) -> void: pass)
	multiplayer.peer_disconnected.connect(_on_left)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, PROTO, _name, _color))
	multiplayer.connection_failed.connect(func() -> void: _shut("net.failed"))
	multiplayer.server_disconnected.connect(func() -> void: _shut("net.lost"))

# ---------------------------------------------------------------- Verbindung

func host(pname: String, color: int) -> String:
	leave()
	var p := ENetMultiplayerPeer.new()
	if p.create_server(PORT, MAX_PLAYERS - 1) != OK:
		return "net.port"
	multiplayer.multiplayer_peer = p
	active = true
	hosting = true
	players = [{"id": 1, "name": _clean(pname), "color": color, "ready": true, "fid": 0}]
	_lan = PacketPeerUDP.new()
	_lan.set_broadcast_enabled(true)
	_lan.set_dest_address("255.255.255.255", LAN_PORT)
	lobby_changed.emit()
	return ""

func join(address: String, pname: String, color: int) -> String:
	leave()
	var p := ENetMultiplayerPeer.new()
	if address.strip_edges() == "" or p.create_client(address.strip_edges(), PORT) != OK:
		return "net.failed"
	_name = _clean(pname)
	_color = color
	multiplayer.multiplayer_peer = p
	active = true
	joining = true
	_wait_t = 0.0
	return ""

func leave() -> void:
	if _upnp:
		_upnp.delete_port_mapping(PORT)
		_upnp = null
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	active = false
	hosting = false
	playing = false
	joining = false
	waiting = false
	players = []
	_queue = []
	_turns = {}
	_loaded = {}
	_sums = {}
	_snap = {}
	_load_bytes = PackedByteArray()
	paused = false
	speed = 1
	_acc = 0.0
	if _lan:
		_lan.close()
		_lan = null

func _shut(reason: String) -> void:
	if not active:
		return
	leave()
	closed.emit(reason)

static func _clean(s: String) -> String:
	s = s.strip_edges().replace("\n", " ").left(24)
	return s if s != "" else "Civis"

static func my_addresses() -> Array:
	var r := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			r.append(a)
	return r

## Portfreigabe am Router fuer Spiele ueber das Internet.
func open_internet() -> void:
	if _upnp_thread:
		return
	_upnp_thread = Thread.new()
	_upnp_thread.start(func() -> void:
		var u := UPNP.new()
		var ok := u.discover(2500, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null and u.get_gateway().is_valid_gateway() \
			and u.add_port_mapping(PORT, PORT, "Pax Romana", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
		_upnp_result.call_deferred(u, ok, u.query_external_address() if ok else ""))

func _upnp_result(u: UPNP, ok: bool, adr: String) -> void:
	_upnp_thread.wait_to_finish()
	_upnp_thread = null
	if ok and hosting:
		_upnp = u
	upnp_done.emit(ok, adr)

# ---------------------------------------------------------------- Suche im lokalen Netz

func search(on: bool) -> void:
	if on and _listen == null:
		_listen = PacketPeerUDP.new()
		_listen.set_broadcast_enabled(true)
		if _listen.bind(LAN_PORT) != OK:
			_listen = null
		found = {}
	elif not on and _listen:
		_listen.close()
		_listen = null

func _discovery(dt: float) -> void:
	if _lan and hosting:
		_lan_t -= dt
		if _lan_t <= 0.0:
			_lan_t = 1.5
			_lan.put_packet(JSON.stringify({"pax": PROTO, "name": players[0].name, "n": players.size(), "map": opts.map, "coop": opts.coop, "run": playing}).to_utf8_buffer())
	if _listen:
		var ch := false
		while _listen.get_available_packet_count() > 0:
			var b := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			if b.size() > 400:
				continue
			var o: Variant = JSON.parse_string(b.get_string_from_utf8())
			if o is Dictionary and int(o.get("pax", 0)) == PROTO:
				o.t = Time.get_ticks_msec()
				ch = ch or not found.has(ip) or found[ip].get("n") != o.get("n") or found[ip].get("run") != o.get("run")
				found[ip] = o
		for ip in found.keys():
			if Time.get_ticks_msec() - found[ip].t > 6000:
				found.erase(ip)
				ch = true
		if ch:
			found_changed.emit()

# ---------------------------------------------------------------- Lobby

func player(id: int) -> Dictionary:
	for p: Dictionary in players:
		if p.id == id:
			return p
	return {}

func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1

func _free_color(want: int, but: int) -> int:
	var used := {}
	for p: Dictionary in players:
		if p.id != but:
			used[p.color] = true
	var c := clampi(want, 0, DB.COLORS.size() - 1)
	while used.has(c) and used.size() < DB.COLORS.size():
		c = (c + 1) % DB.COLORS.size()
	return c

@rpc("any_peer", "call_remote", "reliable")
func _hello(proto: int, pname: String, color: int) -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	if proto != PROTO:
		_kick.rpc_id(id, "net.version")
		return
	if players.size() >= MAX_PLAYERS:
		_kick.rpc_id(id, "net.full")
		return
	var p := {"id": id, "name": _clean(pname), "color": _free_color(color, id), "ready": false, "fid": -1}
	players.append(p)
	if playing:
		_join_running(p)
	_push_lobby()

@rpc("authority", "call_remote", "reliable")
func _kick(reason: String) -> void:
	_shut(reason)

func _push_lobby() -> void:
	if hosting:
		_lobby.rpc(players, opts)
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _lobby(pl: Array, op: Dictionary) -> void:
	players = pl
	opts = op
	joining = false
	lobby_changed.emit()

func set_opts(o: Dictionary) -> void:
	if hosting and not playing:
		opts.merge(o, true)
		_push_lobby()

func update_me(pname: String, color: int, ready: bool) -> void:
	if hosting:
		_apply_me(1, pname, color, true)
	else:
		_update_me.rpc_id(1, pname, color, ready)

@rpc("any_peer", "call_remote", "reliable")
func _update_me(pname: String, color: int, ready: bool) -> void:
	if hosting and not playing:
		_apply_me(multiplayer.get_remote_sender_id(), pname, color, ready)

func _apply_me(id: int, pname: String, color: int, ready: bool) -> void:
	var p := player(id)
	if p.is_empty():
		return
	p.name = _clean(pname)
	p.color = _free_color(color, id)
	p.ready = ready
	_push_lobby()

func all_ready() -> bool:
	for p: Dictionary in players:
		if not p.ready:
			return false
	return true

func say(text: String) -> void:
	text = text.strip_edges().left(160)
	if text == "" or not active:
		return
	if hosting:
		_said.rpc(players[0].name, text)
		chat.emit(players[0].name, text)
	else:
		_say.rpc_id(1, text)

@rpc("any_peer", "call_remote", "reliable")
func _say(text: String) -> void:
	if hosting:
		var p := player(multiplayer.get_remote_sender_id())
		if not p.is_empty():
			_said.rpc(p.name, text.left(160))
			chat.emit(p.name, text.left(160))

@rpc("authority", "call_remote", "reliable")
func _said(who: String, text: String) -> void:
	chat.emit(who, text)

# ---------------------------------------------------------------- Partie

## Gastgeber: Partie beginnen, optional aus einem Spielstand.
func start(save := PackedByteArray()) -> void:
	if not hosting or playing:
		return
	var pl := []
	for i in players.size():
		players[i].fid = 0 if opts.coop else i
		if not opts.coop or i == 0:
			pl.append({"name": players[i].name, "color": players[i].color})
	if opts.coop:
		var names := []
		for p: Dictionary in players:
			names.append(p.name)
		pl[0].name = " & ".join(names).left(40)
	cfg = {"mode": "coop" if opts.coop else "multi", "map": opts.map, "difficulty": opts.difficulty, "ai": opts.ai, "seed": randi() % 1000000 + 1,
		"players": pl, "pirates": opts.pirates, "peaceful": opts.peaceful, "story": opts.coop}
	_load_bytes = save
	_start.rpc(cfg, players, save)
	_begin(cfg, players, save)

@rpc("authority", "call_remote", "reliable")
func _start(c: Dictionary, pl: Array, save: PackedByteArray) -> void:
	_begin(c, pl, save)

func _begin(c: Dictionary, pl: Array, save: PackedByteArray) -> void:
	cfg = c
	players = pl
	_load_bytes = save
	playing = true
	waiting = true
	_turns = {}
	_queue = []
	_loaded = {}
	_sums = {}
	_acc = 0.0
	_wait_t = 0.0
	begin.emit()

func build_world() -> GameWorld:
	if _load_bytes.size() > 0:
		return SaveGame.from_bytes(_load_bytes)
	return WorldSetup.create(cfg)

func my_fid() -> int:
	return maxi(int(player(my_id()).get("fid", 0)), 0)

## Eigene Welt ist geladen.
func ready_to_play() -> void:
	if hosting:
		_loaded[1] = true
		_check_loaded()
	else:
		_im_loaded.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _im_loaded() -> void:
	if hosting:
		_loaded[multiplayer.get_remote_sender_id()] = true
		_check_loaded()

func _check_loaded() -> void:
	if not waiting:
		return
	for p: Dictionary in players:
		if not _loaded.has(p.id):
			return
	waiting = false
	_go.rpc()

@rpc("authority", "call_remote", "reliable")
func _go() -> void:
	waiting = false

## Nachzuegler uebernimmt seinen alten Platz oder einen KI-Statthalter.
func _join_running(p: Dictionary) -> void:
	var w := Game.w
	var fid := -1
	for f in w.factions:
		if f.name == p.name and f.ai and f.alive and not f.npc:
			fid = f.id
	if opts.coop:
		fid = 0
	if fid < 0:
		for f in w.factions:
			if f.ai and f.alive and not f.npc:
				fid = f.id
				break
	if fid < 0:
		_kick.rpc_id(p.id, "net.full")
		players.erase(p)
		return
	p.fid = fid
	p.ready = true
	if not opts.coop:
		_queue.append([0, -1, {"do": "ai", "fid": fid, "on": false}])
	_snap[p.id] = true

func submit(c: Dictionary) -> void:
	if hosting:
		_queue.append([1, my_fid(), c])
	elif playing:
		_cmd.rpc_id(1, c)

@rpc("any_peer", "call_remote", "reliable", 1)
func _cmd(c: Dictionary) -> void:
	if not hosting or not playing:
		return
	var id := multiplayer.get_remote_sender_id()
	var p := player(id)
	if not p.is_empty() and int(p.fid) >= 0 and _queue.size() < 400:
		_queue.append([id, int(p.fid), c])

func set_pace(s: int, pause: bool) -> void:
	if hosting:
		speed = s
		paused = pause
		_pace.rpc(s, pause)
		pace_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _pace(s: int, pause: bool) -> void:
	speed = s
	paused = pause
	pace_changed.emit()

@rpc("authority", "call_remote", "reliable", 1)
func _turn(n: int, list: Array) -> void:
	_turns[n] = list

## Aus Game._process: rechnet faellige Takte und liefert den Zeitanteil bis zum naechsten.
func pump(w: GameWorld, dt: float) -> float:
	if waiting:
		_wait_t += dt
		if hosting and _wait_t > 90.0:
			for p: Dictionary in players.duplicate():
				if not _loaded.has(p.id):
					_kick.rpc_id(p.id, "net.lost")
					_on_left(p.id)
			_check_loaded()
		return _acc
	if hosting:
		if paused:
			# im Stillstand wirken Befehle trotzdem, sonst laesst sich nicht planen
			if _queue.is_empty():
				return _acc
			_acc = GameWorld.DT
		else:
			_acc += dt * speed
		var t0 := Time.get_ticks_usec()
		while _acc >= GameWorld.DT:
			_acc -= GameWorld.DT
			var list := _queue
			_queue = []
			_turn.rpc(w.n + 1, list)
			_run(w, list)
			if Time.get_ticks_usec() - t0 > 20000:
				_acc = minf(_acc, GameWorld.DT)
				break
		return _acc
	var have := _turns.size()
	_acc += dt * speed * clampf(1.0 + (have - 2) * 0.12, 0.85, 4.0)
	while _acc >= GameWorld.DT:
		if not _turns.has(w.n + 1):
			_acc = minf(_acc, GameWorld.DT * 0.999)
			break
		_acc -= GameWorld.DT
		var list: Array = _turns[w.n + 1]
		_turns.erase(w.n + 1)
		_run(w, list)
	return _acc

func _run(w: GameWorld, list: Array) -> void:
	for e: Array in list:
		if e[1] < 0:
			w.execute_system(e[2])
		else:
			var err := w.execute(e[1], e[2])
			if err != "" and e[0] == my_id():
				Game.refused.emit(err, e[2])
	w.tick()
	if w.n % CHECK == 4:
		var s := SaveGame.checksum(w)
		if hosting:
			_sums[w.n] = s
			_sums.erase(w.n - CHECK * 12)
		else:
			_sum.rpc_id(1, w.n, s)
	if hosting and not _snap.is_empty() and w.n % 5 == 4:
		var b := SaveGame.to_bytes(w)
		for id: int in _snap:
			_world.rpc_id(id, b, cfg, players, speed, paused)
		_snap = {}

@rpc("any_peer", "call_remote", "reliable")
func _sum(n: int, s: int) -> void:
	if not hosting or not _sums.has(n):
		return
	checks += 1
	if _sums[n] != s:
		misses += 1
		var id := multiplayer.get_remote_sender_id()
		print("Abweichung bei Takt ", n, ", Weltstand an ", id)
		_snap[id] = true

@rpc("authority", "call_remote", "reliable")
func _world(b: PackedByteArray, c: Dictionary, pl: Array, s: int, pause: bool) -> void:
	var w := SaveGame.from_bytes(b)
	if w == null:
		return
	cfg = c
	players = pl
	playing = true
	waiting = false
	joining = false
	speed = s
	paused = pause
	for n in _turns.keys():
		if n <= w.n:
			_turns.erase(n)
	_acc = 0.0
	snapshot.emit(w)

func _on_left(id: int) -> void:
	if not hosting:
		return
	var p := player(id)
	if p.is_empty():
		return
	players.erase(p)
	_loaded.erase(id)
	_snap.erase(id)
	if playing:
		var alone := true
		for q: Dictionary in players:
			if q.fid == p.fid:
				alone = false
		if alone and int(p.fid) >= 0:
			_queue.append([0, -1, {"do": "ai", "fid": p.fid, "on": true}])
		_said.rpc("", p.name)
		chat.emit("", p.name)
		_check_loaded()
	_push_lobby()

func _process(dt: float) -> void:
	_discovery(dt)
	if joining and not playing:
		_wait_t += dt
		if _wait_t > 12.0:
			_shut("net.failed")
