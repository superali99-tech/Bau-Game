extends Node
## Musik, Geraeusche und Umgebungsklang (Autoload "Sfx").

const SND := "res://assets/audio/sfx/%s.ogg"
const MUS := "res://assets/audio/music/%s.ogg"
const AMB := "res://assets/audio/ambience/%s.ogg"

var _pool: Array[AudioStreamPlayer] = []
var _pos: Array[AudioStreamPlayer3D] = []
var _cache := {}
var _last := {}
var _mus: Array[AudioStreamPlayer] = []
var _cur := 0
var _track := ""
var _amb := {}
var _list: Array = []
var _li := 0
var _gap := 0.0
var _hush := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		_pool.append(p)
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Sfx"
		p.unit_size = 34.0
		p.max_distance = 900.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pos.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -60.0
		add_child(p)
		_mus.append(p)

func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

## Kurzer Klang; gap verhindert Maschinengewehr-Effekte.
func play(id: String, vol := 0.0, gap := 0.05, pitch := 0.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last.get(id, -9.0) < gap:
		return
	var s := _stream(SND % id)
	if s == null:
		return
	_last[id] = now
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = vol
			p.pitch_scale = 1.0 + (randf() - 0.5) * 2.0 * pitch
			p.play()
			return

func at(id: String, pos: Vector3, vol := 0.0, gap := 0.08) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last.get(id, -9.0) < gap:
		return
	var s := _stream(SND % id)
	if s == null:
		return
	_last[id] = now
	for p in _pos:
		if not p.playing:
			p.stream = s
			p.volume_db = vol
			p.position = pos
			p.pitch_scale = randf_range(0.93, 1.07)
			p.play()
			return

## Titel ueberblenden; "" = Stille.
func music(track: String, fade := 2.5) -> void:
	if track == _track:
		return
	_track = track
	var old := _mus[_cur]
	_cur = 1 - _cur
	var p := _mus[_cur]
	var t := create_tween().set_parallel()
	t.tween_property(old, "volume_db", -60.0, fade).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(old.stop)
	if track == "":
		return
	var s := _stream(MUS % track)
	if s == null:
		return
	p.stream = s
	p.volume_db = -30.0
	p.play()
	create_tween().tween_property(p, "volume_db", 0.0, fade * 0.6)

## Titelliste mit Pausen dazwischen.
func playlist(l: Array) -> void:
	if l == _list:
		return
	_list = l
	_li = 0
	_gap = 0.0
	if not l.is_empty():
		music(l[0])

func stinger(id: String) -> void:
	_hush = 4.0
	play(id, 1.0, 1.0)

## Umgebungsschleifen: Name -> Lautstaerke 0..1.
func ambience(levels: Dictionary, dt: float) -> void:
	for id: String in levels:
		if not _amb.has(id):
			if levels[id] <= 0.01:
				continue
			var s := _stream(AMB % id)
			if s == null:
				_amb[id] = null
				continue
			if s is AudioStreamOggVorbis:
				s.loop = true
			var p := AudioStreamPlayer.new()
			p.bus = "Ambience"
			p.stream = s
			p.volume_db = -60.0
			add_child(p)
			_amb[id] = p
		var a: AudioStreamPlayer = _amb[id]
		if a == null:
			continue
		var cur := db_to_linear(a.volume_db)
		var nv := move_toward(cur, levels[id], dt * 0.7)
		a.volume_db = linear_to_db(maxf(nv, 0.0001))
		if nv > 0.01 and not a.playing:
			a.play(randf() * maxf(a.stream.get_length() - 1.0, 0.0))
		elif nv <= 0.01 and a.playing and levels[id] <= 0.01:
			a.stop()

func silence() -> void:
	for id in _amb:
		if _amb[id]:
			_amb[id].stop()
			_amb[id].volume_db = -60.0

func _process(dt: float) -> void:
	var p := _mus[_cur]
	if _hush > 0.0:
		_hush -= dt
		var i := AudioServer.get_bus_index("Music")
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(Cfg.v.music * (0.35 if _hush > 0.8 else 1.0), 0.0001)))
	if _track != "" and not p.playing and _list.size() > 0:
		_gap += dt
		if _gap > 9.0:
			_gap = 0.0
			_li = (_li + 1) % _list.size()
			_track = ""
			music(_list[_li], 1.0)
