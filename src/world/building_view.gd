class_name BuildingView
extends Node3D
## Stellt Gebaeude dar: Bauphase mit Geruest, Ausbau, Brand, Ruinen, Beleuchtung.

## Rauchquelle: [Art, Groesse, Teilchen]
const SMOKE := {"bakery": [0, 1.0, 8], "charcoal_kiln": [0, 1.7, 12], "brickworks": [0, 1.5, 11], "iron_smelter": [1, 1.4, 11], "pottery": [0, 0.9, 8], "glassworks": [0, 0.9, 8],
	"bronze_foundry": [1, 1.2, 10], "weaponsmith": [0, 0.9, 8], "armorer": [0, 0.9, 8], "toolmaker": [0, 0.9, 8], "concrete_works": [0, 1.3, 10], "bath_small": [7, 1.4, 8],
	"thermae": [7, 2.2, 12], "gold_smelter": [0, 1.3, 10], "mint": [0, 0.8, 7], "butcher": [0, 0.7, 6], "tavern": [0, 0.7, 6], "resin_camp": [0, 0.8, 7], "ceramics": [0, 0.9, 8],
	"lampmaker": [0, 0.7, 6], "dyer": [7, 0.9, 6], "lighthouse": [1, 0.9, 8]}
const GROUND := ["wall"]

class Item:
	extends RefCounted
	var b: Building
	var rid := RID()
	var shade := RID()           ## grober Koerper, der in der Ferne statt des Gebaeudes den Schatten wirft
	var rough := false
	var mesh: Mesh
	var model := ""
	var top := 1.0
	var extra: Array = []
	var stage := -1
	var state := Vector4(-1, 0, 0, 0)
	var born := -1.0
	var smoke := false
	var fire := false

var w: GameWorld
var ter: TerrainView
var fx: FxView
var items := {}                 ## Gebaeude-Id -> Item
var _keys: Array = []
var _round := 0
var _busy := {}                 ## im Bau oder in Bewegung
var _vent := {}                 ## Modell -> Rauchaustritt (lokal)
var _tops := {}
var _scen: RID
var _gl: GlState                ## nur bei OpenGL
var rough_from := 0.0           ## ab dieser Entfernung grobe Schatten, 0 = nie
var _cam := Vector3.ZERO
var _time := 0.0
var _tint := [Color(1, 1, 1), Color(1.0, 0.94, 0.84), Color(0.98, 0.88, 0.74), Color(0.96, 0.82, 0.70), Color(1.0, 0.97, 0.90), Color(0.92, 0.84, 0.78), Color(0.97, 0.90, 0.66), Color(0.90, 0.72, 0.60)]

func setup(world: GameWorld, terrain: TerrainView, effects: FxView) -> void:
	w = world
	ter = terrain
	fx = effects
	_scen = get_world_3d().scenario
	if Inst.gl:
		_gl = GlState.new()
	for b: Building in w.buildings.values():
		_add(b)
	w.building_added.connect(_on_added)
	w.building_removed.connect(_on_removed)
	w.building_changed.connect(_on_changed)

func _on_added(b: Building) -> void:
	_add(b)
	var it: Item = items.get(b.id)
	if it:
		it.born = _time
		_busy[b.id] = true

func _on_removed(b: Building) -> void:
	var it: Item = items.get(b.id)
	if it == null:
		return
	_drop(it)
	items.erase(b.id)
	_keys.erase(b.id)
	_busy.erase(b.id)

func _on_changed(b: Building) -> void:
	var it: Item = items.get(b.id)
	if it:
		_refresh(it)

func _exit_tree() -> void:
	for id in items:
		_drop(items[id])
	items.clear()

func _drop(it: Item) -> void:
	if it.rid.is_valid():
		RenderingServer.free_rid(it.rid)
		it.rid = RID()
	if it.shade.is_valid():
		RenderingServer.free_rid(it.shade)
		it.shade = RID()
	Inst.free_all(it.extra)
	if _gl:
		_gl.drop(it.b.id)
	fx.stop(it.b.id)
	fx.stop(-it.b.id)

func _add(b: Building) -> void:
	if b.type in GROUND:
		return
	var it := Item.new()
	it.b = b
	items[b.id] = it
	_keys.append(b.id)
	_refresh(it)

static func model_height(m: Mesh) -> float:
	return maxf(m.get_aabb().end.y, 0.5)

func _refresh(it: Item) -> void:
	var b := it.b
	var model := "rubble_pile" if b.ruin else DB.model_of(b.type, b.tier, b.variant + b.id * 7)
	if model != it.model:
		if it.rid.is_valid():
			RenderingServer.free_rid(it.rid)
		it.model = model
		it.mesh = Mats.mesh(model)
		it.top = model_height(it.mesh)
		it.state = Vector4(-1, 0, 0, 0)
		var xf := b.transform()
		if b.ruin:
			xf = Transform3D(Basis(Vector3.UP, (b.id % 4) * PI * 0.5).scaled(Vector3(b.w / 3.0, clampf((b.w + b.d) / 7.0, 0.8, 2.2), b.d / 3.0)), b.pos3())
		it.rid = Inst.make(it.mesh, xf, _scen)
		if it.shade.is_valid():
			RenderingServer.free_rid(it.shade)
			it.shade = RID()
		it.rough = false
		var tint: Color = _tint[(b.id * 5 + b.cx) % _tint.size()]
		if _gl:
			_gl.put(b.id, b.pos3(), tint, w.factions[b.fid].color)
		else:
			Inst.param(it.rid, "inst_team", w.factions[b.fid].color)
			Inst.param(it.rid, "inst_tint", tint)
		if b.w * b.d <= 4 and b.def.passive:
			Inst.far(it.rid, 1100.0)
	_stage(it)
	_state(it)
	_shade(it)

## Drei Viertel der Dreiecke entstehen beim Schattenwurf. In der Ferne genuegt dafuer ein grober Koerper.
func _shade(it: Item) -> void:
	var b := it.b
	var rough := rough_from > 0.0 and b.done and not b.ruin and it.born < 0.0 and it.mesh.has_meta("lite") \
		and _cam.distance_squared_to(b.pos3()) > rough_from * rough_from
	if rough == it.rough:
		return
	it.rough = rough
	RenderingServer.instance_geometry_set_cast_shadows_setting(it.rid, RenderingServer.SHADOW_CASTING_SETTING_OFF if rough else RenderingServer.SHADOW_CASTING_SETTING_ON)
	if rough and not it.shade.is_valid():
		it.shade = RenderingServer.instance_create2((it.mesh.get_meta("lite") as Mesh).get_rid(), _scen)
		RenderingServer.instance_set_transform(it.shade, b.transform())
		RenderingServer.instance_geometry_set_cast_shadows_setting(it.shade, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		RenderingServer.instance_geometry_set_material_override(it.shade, Mats.plain.get_rid())
	elif it.shade.is_valid():
		RenderingServer.instance_set_visible(it.shade, rough)

func set_rough(from: float) -> void:
	rough_from = from
	for it: Item in items.values():
		_shade(it)

## Geruest waehrend des Baus, Standarten an ausgebauten Betrieben.
func _stage(it: Item) -> void:
	var b := it.b
	var stage := 0
	if not b.done and not b.ruin:
		stage = 10 + clampi(int(ceil(minf(it.top, 14.0) * maxf(b.progress, 0.15) / 3.8)), 1, 3)
	elif b.level > 1 and not b.is_house() and not b.ruin:
		stage = b.level
	if stage == it.stage:
		return
	it.stage = stage
	Inst.free_all(it.extra)
	if stage >= 10:
		var m := Mats.mesh("scaffold")
		for lvl in stage - 10:
			var y := b.y + lvl * 3.88
			for x in b.w:
				_scaffold(it, m, Vector3((b.cx + x) * 4.0 + 2.0, y, b.cz * 4.0 + 0.4), 0)
				_scaffold(it, m, Vector3((b.cx + x) * 4.0 + 2.0, y, (b.cz + b.d) * 4.0 - 0.4), 2)
			for z in b.d:
				_scaffold(it, m, Vector3(b.cx * 4.0 + 0.4, y, (b.cz + z) * 4.0 + 2.0), 1)
				_scaffold(it, m, Vector3((b.cx + b.w) * 4.0 - 0.4, y, (b.cz + z) * 4.0 + 2.0), 3)
	elif stage > 1:
		var bs := Basis(Vector3.UP, b.rot * PI * 0.5)
		var hw: float = b.def.w * 2.0 - 0.8
		var hd: float = b.def.d * 2.0 - 0.7
		for k in stage - 1:
			var r := Inst.make(Mats.mesh("pennant"), Transform3D(bs, b.pos3() + bs * Vector3(hw if k == 0 else -hw, 0, hd)), _scen)
			if _gl:
				RenderingServer.instance_geometry_set_material_override(r, Mats.own(Mats.building, w.factions[b.fid].color).get_rid())
			else:
				Inst.param(r, "inst_team", w.factions[b.fid].color)
			Inst.far(r, 600.0)
			it.extra.append(r)

func _scaffold(it: Item, m: Mesh, p: Vector3, rot: int) -> void:
	var r := Inst.make(m, Transform3D(Basis(Vector3.UP, rot * PI * 0.5), p), _scen)
	if _gl:
		RenderingServer.instance_geometry_set_material_override(r, Mats.own(Mats.building, Color(0.55, 0.06, 0.05)).get_rid())
	Inst.far(r, 900.0)
	it.extra.append(r)

func _state(it: Item) -> void:
	var b := it.b
	var cut := 1000.0
	if not b.done and not b.ruin:
		cut = 0.35 + it.top * smoothstep(0.02, 0.98, b.progress)
	var lit := 0.55
	if b.is_house():
		lit = clampf(float(b.pop) / DB.tiers[b.tier - 1].house, 0.0, 1.0) * 0.72
	elif not b.done or b.paused:
		lit = 0.0
	elif b.def.wn > 0:
		lit = 0.2 + 0.6 * b.eff
	var hurt := 0.0 if b.ruin else clampf(1.0 - b.hp / w.max_hp(b), 0.0, 1.0)
	hurt = maxf(hurt, b.fire * 0.8)
	var st := Vector4(cut, snappedf(hurt, 0.05), snappedf(lit, 0.1), fposmod(b.id * 0.6180339, 1.0))
	if st != it.state:
		it.state = st
		if _gl:
			_gl.state(b.id, st)
		else:
			Inst.param(it.rid, "inst_state", st)
	# Rauch und Feuer
	var sm: bool = b.done and not b.ruin and b.fire <= 0.0 and not b.paused and _smokes(b)
	if sm != it.smoke:
		it.smoke = sm
		if sm:
			var s: Array = SMOKE.get(b.type, [0, 0.55, 5])
			fx.emitter(b.id, s[0], b.transform() * vent(it.model, it.mesh), s[1], s[2])
		else:
			fx.stop(b.id)
	if (b.fire > 0.0) != it.fire:
		it.fire = b.fire > 0.0
		if it.fire:
			var p := b.pos3() + Vector3(0, minf(it.top, 14.0) * 0.45, 0)
			fx.emitter(b.id, FxView.BLAZE, p + Vector3(0, 2, 0), 3.2 + b.w * 0.4, 14)
			fx.emitter(-b.id, FxView.FLAME, p, 2.6 + b.w * 0.45, 16)
		else:
			fx.stop(b.id)
			fx.stop(-b.id)
			it.smoke = false

func _smokes(b: Building) -> bool:
	if b.is_house():
		return b.id % 4 == 0 and b.pop > 0 and not w.day() < 0.2
	if not SMOKE.has(b.type):
		return false
	return b.eff > 0.15 or b.active or b.def.wn == 0

## Rauchaustritt: ueber der Feuerstelle des Modells, sonst am hoechsten Punkt.
func vent(model: String, mesh: Mesh) -> Vector3:
	if _vent.has(model):
		return _vent[model]
	var fire := Vector3.ZERO
	var nf := 0
	var top := Vector3(0, -99, 0)
	var arrs := []
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		arrs.append(a)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
		for k in v.size():
			if v[k].y > top.y:
				top = v[k]
			if k < u.size() and roundi(u[k].y) == 5:
				fire += v[k]
				nf += 1
	var p := top
	if nf > 0:
		fire /= nf
		p = Vector3(fire.x, fire.y, fire.z)
		for a in arrs:
			for q: Vector3 in a[Mesh.ARRAY_VERTEX]:
				if absf(q.x - fire.x) < 1.6 and absf(q.z - fire.z) < 1.6 and q.y > p.y:
					p.y = q.y
	p.y += 0.2
	_vent[model] = p
	return p

func update(dt: float, time: float, cam := Vector3.ZERO) -> void:
	if _gl:
		_gl.flush()
	_cam = cam
	_time = time
	for id in _busy.keys():
		var it: Item = items.get(id)
		if it == null:
			_busy.erase(id)
			continue
		var b := it.b
		if it.born >= 0.0:
			# kurzer Aufbau-Schwung beim Setzen
			var k := clampf((time - it.born) / 0.45, 0.0, 1.0)
			var s := 1.0 + sin(k * PI) * 0.05 - (1.0 - k) * (1.0 - k) * 0.5
			var xf := b.transform()
			if k < 1.0:
				xf.basis = xf.basis.scaled(Vector3(1, s, 1))
			else:
				it.born = -1.0
			RenderingServer.instance_set_transform(it.rid, xf)
		_stage(it)
		_state(it)
		if b.done and it.born < 0.0:
			_busy.erase(id)
	# reihum pruefen: jede Sekunde einmal alle
	var n := ceili(_keys.size() * dt)
	for i in mini(n, _keys.size()):
		_round = (_round + 1) % _keys.size()
		var it: Item = items[_keys[_round]]
		_state(it)
		_shade(it)

func item_top(b: Building) -> float:
	var it: Item = items.get(b.id)
	return it.top if it else 6.0

## Gebaeude unter dem Blickstrahl. Laeuft den Strahl ab und vergleicht mit den Dachhoehen.
func pick(from: Vector3, dir: Vector3, ground: Variant) -> Building:
	var end := from + dir * 3000.0
	if ground is Vector3:
		end = ground
	var len_ := from.distance_to(end)
	var start := maxf(0.0, len_ - 60.0 / maxf(absf(dir.y), 0.04))
	var t := start
	while t <= len_ + 0.5:
		var p := from + dir * t
		var x := int(p.x / 4.0)
		var z := int(p.z / 4.0)
		if x > 0 and z > 0 and x < MapData.SIZE - 1 and z < MapData.SIZE - 1:
			var o := w.occ[z * MapData.SIZE + x]
			if o != 0:
				var b: Building = w.buildings.get(o)
				if b and p.y < b.y + minf(item_top(b), 30.0) * 0.86:
					return b
		t += 1.2
	return null
