class_name Icons
extends RefCounted
## Zugriff auf die Symbolatlanten in assets/icons.

static var _sets := {}
static var _cache := {}

static func _atlas(n: String) -> Dictionary:
	if not _sets.has(n):
		var o: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons/%s.json" % n))
		o.tex = load("res://assets/icons/%s.%s" % [n, "png" if n == "symbols" else "webp"])
		var ix := {}
		for i in o.names.size():
			ix[o.names[i]] = i
		o.ix = ix
		_sets[n] = o
	return _sets[n]

static func fetch(set_: String, id: String) -> AtlasTexture:
	var key := set_ + "/" + id
	if not _cache.has(key):
		var s := _atlas(set_)
		if not s.ix.has(id):
			push_warning("Symbol fehlt: " + key)
			_cache[key] = null if id == "help" else sym("help")
			return _cache[key]
		var i: int = s.ix[id]
		var c := int(s.cols)
		var t := AtlasTexture.new()
		t.atlas = s.tex
		t.region = Rect2((i % c) * s.pitch[0] + s.off, (i / c) * s.pitch[1] + s.off, s.size[0], s.size[1])
		t.filter_clip = true
		_cache[key] = t
	return _cache[key]

static func sym(id: String) -> AtlasTexture:
	return fetch("symbols", id)

static func good(id: String) -> AtlasTexture:
	return fetch("goods", "coin" if id == "money" else id)

static func build(type: String, tier := 0) -> AtlasTexture:
	if type == "house" and tier > 0:
		return fetch("buildings", "house%d" % tier)
	if type in ["road", "road_paved", "aqueduct", "wall"]:
		return sym(type)
	return fetch("buildings", type)

static func unit(id: String) -> AtlasTexture:
	return fetch("units", DB.units[id].model)
