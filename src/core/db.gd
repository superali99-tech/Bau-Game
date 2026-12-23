extends Node
## Spieldaten aus data/*.json (Autoload "DB"). Alles Inhaltliche steht dort, nicht im Code.

var goods := {}
var good_ids: Array[String] = []
var buildings := {}
var build_ids: Array[String] = []
var tiers: Array = []
var tax_steps: Array = []
var tax_mood: Array = []
var units := {}
var research := {}
var cities := {}
var campaign := {}

const TIERS := 5
const CATS := ["infra", "housing", "food", "materials", "crafts", "public", "military"]
const COLORS := [Color(0.72, 0.10, 0.10), Color(0.13, 0.32, 0.68), Color(0.12, 0.50, 0.24), Color(0.52, 0.18, 0.56),
	Color(0.86, 0.52, 0.10), Color(0.10, 0.55, 0.58), Color(0.42, 0.28, 0.16), Color(0.82, 0.72, 0.20), Color(0.15, 0.15, 0.17)]

func _enter_tree() -> void:
	reload()

static func _json(p: String) -> Dictionary:
	var t := FileAccess.get_file_as_string(p)
	var v: Variant = JSON.parse_string(t)
	if v == null:
		push_error("Daten fehlerhaft: " + p)
		return {}
	return v

func reload() -> void:
	goods = _json("res://data/goods.json")
	good_ids.assign(goods.keys())
	var p := _json("res://data/population.json")
	tiers = p.tiers
	tax_steps = p.tax_steps
	tax_mood = p.tax_mood
	for i in tiers.size():
		tiers[i].house = int(tiers[i].house)
		for g in ["basic", "comfort"]:
			for s in tiers[i][g].services:
				tiers[i][g].services[s] = int(tiers[i][g].services[s])
	buildings = _json("res://data/buildings.json")
	build_ids.assign(buildings.keys())
	for id in buildings:
		var d: Dictionary = buildings[id]
		d.id = id
		d.w = int(d.size[0])
		d.d = int(d.size[1])
		d.kind = d.get("kind", "std")
		d.time = float(d.get("time", 0))
		d.up = float(d.get("up", 0))
		d.build = float(d.get("build", 0))
		d.hp = float(d.get("hp", 120 + d.w * d.d * 22))
		d.wt = int(d.work[0]) if d.has("work") else 0
		d.wn = int(d.work[1]) if d.has("work") else 0
		d.passive = d.cat == "housing" and d.kind != "house" and float(d.get("up", 0)) <= 0.0 and not d.has("fame") and not d.has("happy")
		d.ut = int(d.unlock[0])
		d.un = int(d.unlock[1])
		d.place = d.get("place", "land")
		if d.has("service"):
			d.service = [d.service[0], int(d.service[1]), float(d.service[2])]
		for k in ["cost", "in", "out"]:
			if not d.has(k):
				d[k] = {}
	units = _json("res://data/units.json")
	for id in units:
		var u: Dictionary = units[id]
		u.id = id
		u.men = int(u.men)
		u.cols = int(u.cols)
		u.ship = u.get("ship", false)
		u.civil = u.get("civil", false)
		u.ranged = u.get("ranged", false)
		if u.has("pop"):
			u.pop = [int(u.pop[0]), int(u.pop[1])]
	research = _json("res://data/research.json")
	for id in research:
		research[id].id = id
		research[id].b = int(research[id].b)
		research[id].t = int(research[id].t)
	cities = _json("res://data/cities.json")
	if FileAccess.file_exists("res://data/campaign.json"):
		campaign = _json("res://data/campaign.json")

func in_category(cat: String) -> Array[String]:
	var r: Array[String] = []
	for id in build_ids:
		if buildings[id].cat == cat:
			r.append(id)
	return r

func price(g: String) -> float:
	return goods[g].price

## Modellname eines Gebaeudes (Haeuser je Stufe und Variante).
func model_of(type: String, tier: int, variant: int) -> String:
	if type == "house":
		var m: Array = tiers[clampi(tier, 1, TIERS) - 1].model
		return m[variant % m.size()]
	return type
