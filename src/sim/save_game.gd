class_name SaveGame
extends RefCounted
## Spielstaende: Kopf (JSON) mit Vorschaubild und komprimierter Weltzustand.

const DIR := "user://saves"
const MAGIC := "PAXS"
const VERSION := 1

static func pack(w: GameWorld) -> Dictionary:
	var idx := PackedInt32Array(w.map.height_delta.keys())
	var val := PackedFloat32Array(w.map.height_delta.values())
	var bl := []
	for b in w.blist:
		bl.append(b.save())
	for b in w.dlist:
		bl.append(b.save())
	var walls := []
	for b: Building in w.buildings.values():
		if b.def.kind == "wall":
			walls.append(b.save())
	var fs := []
	for f in w.factions:
		fs.append(f.save())
	return {"v": VERSION, "cfg": w.cfg, "n": w.n, "time": w.time, "next": w.next_id, "seed": w.rng.seed, "rng": w.rng.state, "hi": idx, "hv": val,
		"road": w.road, "aqua": w.aqua, "bare": w.bare, "owner": w.owner, "factions": fs, "buildings": bl, "walls": walls,
		"weather": [w.weather_kind, w.weather, w.weather_t], "market": w.market.save(), "dip": w.dip.save(), "ev": w.ev.save(),
		"squads": w.mil.save(), "story": w.story.save()}

static func unpack(o: Dictionary) -> GameWorld:
	var w := GameWorld.new()
	w.cfg = o.cfg
	w.map = MapData.load_map(o.cfg.get("map", "hesperia"))
	var d := {}
	for i in o.hi.size():
		d[o.hi[i]] = o.hv[i]
	w.map.apply_delta(d)
	w.n = o.n
	w.time = o.time
	w.next_id = o.next
	w.rng.seed = o.seed
	w.rng.state = o.rng
	w.road = o.road
	w.aqua = o.aqua
	w.bare = o.bare
	w.owner = o.owner
	for x in o.factions:
		var f := Faction.new()
		f.restore(x)
		w.factions.append(f)
	for part in [o.buildings, o.walls]:
		for a in part:
			var b := Building.from_save(a)
			w.buildings[b.id] = b
			w.enlist(b)
			for z in range(b.cz, b.cz + b.d):
				for q in range(b.cx, b.cx + b.w):
					w.occ[z * GameWorld.N + q] = b.id
			if b.done and b.def.get("hub", false):
				if not w.hubs.has(b.fid):
					w.hubs[b.fid] = []
				w.hubs[b.fid].append(b)
			if b.done:
				w.mil.watch(b, true)
	w.weather_kind = o.weather[0]
	w.weather = o.weather[1]
	w.weather_t = o.weather[2]
	w.market.restore(o.market)
	w.dip.restore(o.dip)
	w.mil.restore(o.squads)
	w.mil.setup()
	w.ev.restore(o.ev)
	w.story.restore(o.story)
	w.eco.recount()
	for f in w.factions:
		w.net.rebuild(f.id)
	w.ppl.water_dirty = true
	return w

## Abgleichwert fuer Mehrspielerpartien.
static func checksum(w: GameWorld) -> int:
	var h := hash(w.n)
	for f in w.factions:
		h = hash([h, roundi(f.money * 10.0), f.pop, f.islands.size(), roundi(f.fame * 10.0)])
		for g in f.stock:
			h = hash([h, roundi(f.stock[g] * 100.0)])
	h = hash([h, w.buildings.size(), w.next_id, w.rng.state])
	for s in w.mil.list:
		h = hash([h, s.id, roundi(s.x * 10.0), roundi(s.z * 10.0), roundi(s.hp)])
	return h

static func to_bytes(w: GameWorld) -> PackedByteArray:
	return _squeeze(freeze(w))

## Unkomprimierter Abzug des Weltzustands; danach darf die Welt weiterlaufen.
static func freeze(w: GameWorld) -> PackedByteArray:
	return var_to_bytes(pack(w))

static func _squeeze(raw: PackedByteArray) -> PackedByteArray:
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(z)
	return out

static func from_bytes(b: PackedByteArray) -> GameWorld:
	if b.size() < 8:
		return null
	var raw := b.slice(4).decompress(b.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
	if raw.is_empty():
		return null
	var o: Variant = bytes_to_var(raw)
	if not (o is Dictionary) or int(o.get("v", 0)) > VERSION:
		return null
	return unpack(o)

static func path(slot: String) -> String:
	return "%s/%s.pax" % [DIR, slot]

static func head(w: GameWorld, me: int, title: String) -> Dictionary:
	var f := w.factions[me]
	return {"title": title, "mode": w.cfg.get("mode", "endless"), "map": w.map.id, "year": w.year(), "month": w.month(), "pop": f.total_pop(), "money": int(f.money), "me": me,
		"stamp": int(Time.get_unix_time_from_system()), "play": int(w.time), "chapter": w.story.chapter, "version": ProjectSettings.get_setting("application/config/version", "")}

static func write(slot: String, w: GameWorld, title: String, thumb: Image) -> bool:
	return store(slot, freeze(w), head(w, 0, title), thumb)

## Schreibt einen Abzug; darf in einem Nebenfaden laufen.
static func store(slot: String, raw: PackedByteArray, meta: Dictionary, thumb: Image) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var png := PackedByteArray()
	if thumb:
		png = thumb.save_jpg_to_buffer(0.8)
	var head_ := JSON.stringify(meta).to_utf8_buffer()
	var body := _squeeze(raw)
	# erst vollstaendig schreiben, dann umbenennen: ein Absturz zerstoert keinen alten Stand
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(head_.size())
	f.store_32(png.size())
	f.store_32(body.size())
	f.store_buffer(head_)
	f.store_buffer(png)
	f.store_buffer(body)
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	if FileAccess.file_exists(path(slot)):
		DirAccess.remove_absolute(path(slot))
	return DirAccess.rename_absolute(tmp, path(slot)) == OK

static func read_head(slot: String) -> Dictionary:
	var f := FileAccess.open(path(slot), FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != MAGIC:
		return {}
	var a := f.get_32()
	var b := f.get_32()
	f.get_32()
	var m: Variant = JSON.parse_string(f.get_buffer(a).get_string_from_utf8())
	if not (m is Dictionary):
		return {}
	m.slot = slot
	if b > 0:
		var img := Image.new()
		if img.load_jpg_from_buffer(f.get_buffer(b)) == OK:
			m.thumb = img
	return m

static func load_world(slot: String) -> GameWorld:
	var f := FileAccess.open(path(slot), FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != MAGIC:
		return null
	var a := f.get_32()
	var b := f.get_32()
	var c := f.get_32()
	f.seek(16 + a + b)
	return from_bytes(f.get_buffer(c))

## Alle Spielstaende, neueste zuerst.
static func list() -> Array:
	var r := []
	if DirAccess.dir_exists_absolute(DIR):
		for n in DirAccess.get_files_at(DIR):
			if n.ends_with(".pax"):
				var m := read_head(n.get_basename())
				if not m.is_empty():
					r.append(m)
	r.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.stamp > y.stamp)
	return r

static func erase(slot: String) -> void:
	if FileAccess.file_exists(path(slot)):
		DirAccess.remove_absolute(path(slot))
