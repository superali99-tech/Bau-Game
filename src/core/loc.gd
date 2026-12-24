extends Node
## Texte in Deutsch und Englisch (Autoload "Loc"). Dateien: data/locale/*.json, je Schluessel [de, en].

const LANGS := ["de", "en"]
var lang := 0
var _t := {}
signal changed

func _enter_tree() -> void:
	for f in ["content", "ui", "story"]:
		var p := "res://data/locale/%s.json" % f
		if FileAccess.file_exists(p):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				_t.merge(d, true)
			else:
				push_error("Textdatei fehlerhaft: " + p)
	lang = 0 if OS.get_locale_language() == "de" else 1

func set_lang(i: int) -> void:
	if i != lang:
		lang = i
		changed.emit()

func has(key: String) -> bool:
	return _t.has(key)

func t(key: String, args: Variant = null) -> String:
	var v: Variant = _t.get(key)
	if v == null:
		return key
	var s: String = v[lang] if lang < v.size() else v[0]
	if args == null:
		return s
	if args is Dictionary:
		return s.format(args)
	return s.format(args if args is Array else [args])

## Eintrag eines [de, en]-Paares in der aktuellen Sprache.
func lang_pick(a: Array) -> String:
	return a[lang] if lang < a.size() else str(a[0])

func good(g: String) -> String:
	return t("g." + g)

func building(b: String) -> String:
	return t("b." + b)

## Ganzzahl mit Tausenderpunkt/-komma.
func num(v: float) -> String:
	var n := int(roundf(v))
	var s := str(absi(n))
	var o := ""
	while s.length() > 3:
		o = ("." if lang == 0 else ",") + s.right(3) + o
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + o

func short(v: float) -> String:
	if absf(v) >= 1000000.0:
		return dec(v / 1000000.0, 1) + "M"
	if absf(v) >= 100000.0:
		return str(int(v / 1000.0)) + "k"
	return num(v)

func dec(v: float, d := 1) -> String:
	var s := ("%." + str(d) + "f") % v
	return s.replace(".", ",") if lang == 0 else s

func roman(n: int) -> String:
	var o := ""
	for p in [[1000, "M"], [900, "CM"], [500, "D"], [400, "CD"], [100, "C"], [90, "XC"], [50, "L"], [40, "XL"], [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= p[0]:
			o += p[1]
			n -= p[0]
	return o
