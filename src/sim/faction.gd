class_name Faction
extends RefCounted
## Ein Statthalter: Mensch, KI oder Piraten.

var id := 0
var name := ""
var ai := false
var npc := false                  ## Piraten: kein Gebiet, keine Diplomatie
var alive := true
var color := Color.WHITE
var persona := ""
var home := 0                     ## Heimatinsel
var islands: Array = []

var money := 0.0
var income := 0.0                 ## je Minute
var expense := 0.0
var trade_flow := 0.0             ## gleitender Handelssaldo je Minute
var stock := {}
var capacity := 80.0
var flow := {}                    ## Ware -> gleitende Bilanz je Minute
var made := {}                    ## Ware -> Erzeugung je Minute (geglaettet)
var used := {}                    ## Ware -> Verbrauch je Minute (geglaettet)

var pop := [0, 0, 0, 0, 0]
var pop_max := [0, 0, 0, 0, 0]
var houses := [0, 0, 0, 0, 0]
var need := [0, 0, 0, 0, 0]       ## benoetigte Arbeitskraefte
var soldiers := [0, 0, 0, 0, 0]
var ratio := [1.0, 1.0, 1.0, 1.0, 1.0]
var happy := [55.0, 55.0, 55.0, 55.0, 55.0]
var mood := [{}, {}, {}, {}, {}]  ## Aufschluesselung fuer die Anzeige
var tax := [3, 3, 3, 3, 3]
var sat := [{}, {}, {}, {}, {}]   ## Ware -> 0..1
var auto_up := [false, false, false, false]
var free_build := false           ## Kreativmodus
var all_unlocked := false
var unlocked := {}
var fame := 0.0
var fame_extra := 0.0
var rank := 0

var techs := {}
var tech_now := ""
var tech_pts := 0.0
var tech_rate := 0.0
var eff := {}                     ## Summe der Forschungseffekte

var rules := {}                   ## Ware -> [Modus, Grenze]; Modus 1 verkaufen, 2 kaufen
var routes: Array = []            ## Handelsschiffe
var visit := 12.0                 ## Sekunden bis zum naechsten fremden Kaufmann
var visits: Array = []            ## laufende Besuche fuer die Darstellung

var relation := {}                ## Fraktion -> -100..100
var treaty := {}                  ## Fraktion -> {war, nap, trade, ally}
var offers: Array = []            ## eingegangene Angebote
var truce := {}

var quest := {}
var quest_wait := 260.0
var fest := 0.0
var fest_wait := 0.0
var shock := 0.0                  ## Stimmungsschock durch Ereignisse
var plague := 0.0
var emergency := 0
var war_weary := 0.0
var brain := {}                   ## Merkzettel der KI
var hist: Array = []              ## Verlauf fuer Diagramme

const SAVED := ["id", "name", "ai", "npc", "alive", "color", "persona", "home", "islands", "money", "income", "expense", "trade_flow", "stock", "capacity",
	"flow", "made", "used", "pop", "pop_max", "houses", "need", "soldiers", "ratio", "happy", "tax", "sat", "auto_up", "free_build", "all_unlocked", "unlocked",
	"fame", "fame_extra", "rank", "techs", "tech_now", "tech_pts", "tech_rate", "eff", "rules", "routes", "visit", "visits", "relation", "treaty", "offers",
	"truce", "quest", "quest_wait", "fest", "fest_wait", "shock", "plague", "emergency", "war_weary", "brain", "hist", "mood"]

func save() -> Dictionary:
	var o := {}
	for k in SAVED:
		o[k] = get(k)
	return o

func restore(o: Dictionary) -> void:
	for k in SAVED:
		if o.has(k):
			set(k, o[k])

func amount(g: String) -> float:
	return stock.get(g, 0.0)

func total_pop() -> int:
	return pop[0] + pop[1] + pop[2] + pop[3] + pop[4]

func bonus(k: String) -> float:
	return eff.get(k, 0.0)

func at_war(o: int) -> bool:
	return treaty.has(o) and treaty[o].get("war", false)

func allied(o: int) -> bool:
	return treaty.has(o) and treaty[o].get("ally", false)

func has_trade(o: int) -> bool:
	return treaty.has(o) and treaty[o].get("trade", false)

func avg_happy() -> float:
	var n := 0
	var s := 0.0
	for i in 5:
		n += pop[i]
		s += pop[i] * happy[i]
	return s / n if n > 0 else 60.0

func can_pay(c: Dictionary, mul := 1.0) -> bool:
	if free_build:
		return true
	for g in c:
		var v: float = c[g] * mul
		if g == "money":
			if money < v:
				return false
		elif stock.get(g, 0.0) + 0.001 < v:
			return false
	return true

func missing(c: Dictionary, mul := 1.0) -> Array:
	var r := []
	if free_build:
		return r
	for g in c:
		var have: float = money if g == "money" else stock.get(g, 0.0)
		if have + 0.001 < c[g] * mul:
			r.append(g)
	return r

func pay(c: Dictionary, mul := 1.0) -> void:
	if free_build:
		return
	for g in c:
		if g == "money":
			money -= c[g] * mul
		else:
			stock[g] = maxf(0.0, stock.get(g, 0.0) - c[g] * mul)

func refund(c: Dictionary, mul: float) -> void:
	if free_build:
		return
	for g in c:
		if g == "money":
			money += c[g] * mul
		else:
			stock[g] = minf(capacity, stock.get(g, 0.0) + floorf(c[g] * mul))

func add(g: String, v: float) -> float:
	var have: float = stock.get(g, 0.0)
	var take := clampf(capacity - have, 0.0, v)
	stock[g] = have + take
	return take
