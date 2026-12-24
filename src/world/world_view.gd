class_name WorldView
extends Node3D
## Verbindet eine laufende Simulation mit allen Darstellungsteilen.

var w: GameWorld
var me := 0
var ter: TerrainView
var water: WaterView
var atm: Atmosphere
var veg: VegetationView
var rig: CameraRig
var fx: FxView
var deposits: DepositView
var sound := WorldSound.new()
var audible := true             ## Kulisse im Hauptmenue bleibt ohne Weltgeraeusche
var modules: ModuleView
var builds: BuildingView
var people: PeopleView
var ships: ShipView
var army: ArmyView
var time := 0.0                 ## Echtzeit
var sim := 0.0                  ## geglaettete Spielzeit
var fixed_day := -1.0           ## >= 0: Tageszeit festhalten (Menue, Bilder)
var fixed_season := -1.0

## step(Anteil) wird zwischen den Abschnitten aufgerufen und darf warten, damit das Ladebild lebt.
func setup(world: GameWorld, player: int, preset: Dictionary, step := Callable()) -> void:
	w = world
	me = player
	var q: int = preset.get("detail", 2)
	ter = TerrainView.new()
	add_child(ter)
	ter.setup(w.map)
	if step.is_valid():
		await step.call(0.2)
	atm = Atmosphere.new()
	add_child(atm)
	atm.setup()
	water = WaterView.new()
	add_child(water)
	water.setup(w.map, ter.depth_tex)
	fx = FxView.new()
	add_child(fx)
	modules = ModuleView.new()
	add_child(modules)
	modules.setup(w, ter)
	if step.is_valid():
		await step.call(0.4)
	builds = BuildingView.new()
	add_child(builds)
	builds.setup(w, ter, fx)
	for b: Building in w.buildings.values():
		modules.paint_rect(b.rect().grow(1))
	if step.is_valid():
		await step.call(0.6)
	veg = VegetationView.new()
	add_child(veg)
	veg.density = [0.45, 0.7, 1.0, 1.0][q]
	veg.near_dist = [90.0, 150.0, 240.0, 380.0][q]
	veg.shadows_far = q >= 2
	veg.setup(w.map, w.has_vegetation, ter.ground_tex)
	veg.build_all()
	if step.is_valid():
		await step.call(0.85)
	w.cleared.connect(func(r: Rect2i) -> void: veg.invalidate(r))
	deposits = DepositView.new()
	add_child(deposits)
	deposits.setup(w)
	people = PeopleView.new()
	add_child(people)
	people.setup(w)
	ships = ShipView.new()
	add_child(ships)
	ships.setup(w, fx)
	army = ArmyView.new()
	add_child(army)
	army.setup(w, fx)
	rig = CameraRig.new()
	add_child(rig)
	rig.map = w.map
	sound.setup(w)
	w.fx.connect(_on_fx)
	atm.snap(w.weather)
	apply(preset)
	ter.flush(0.0, true)

## Darstellungsqualitaet: detail 0..3, mirror, grass, rain ...
func apply(p: Dictionary) -> void:
	var q: int = clampi(p.get("detail", 2), 0, 3)
	var mobile := OS.has_feature("mobile")
	ter.set_detail(q)
	atm.set_quality(q, mobile)
	if p.has("shadows"):
		atm.sun.shadow_enabled = p.shadows
	water.set_mirror(p.get("mirror", false), atm.sky, 0.34 if mobile else 0.5)
	builds.set_rough([45.0, 80.0, 160.0 if mobile else 0.0, 0.0][q])
	veg.set_grass(int([0, 2200, 5200, 10000][q] * p.get("grass", 1.0)), [30.0, 42.0, 60.0, 84.0][q])
	people.limit = int([110, 220, 420, 800][q] * p.get("people", 1.0))
	people.show_h = [260.0, 340.0, 430.0, 560.0][q]
	fx.set_capacity([260, 520, 900, 1400][q])

func height(x: float, z: float) -> float:
	return w.map.height(x, z)

## Boden- bzw. Wasserhoehe fuer Effekte.
func surf(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(w.map.height(p.x, p.z), 0.0), p.z)

func update(dt: float, sim_time: float, keys := true) -> void:
	time += dt
	sim = sim_time
	RenderingServer.global_shader_parameter_set("pax_sim", sim)
	rig.update_view(dt, keys)
	var cam := rig.cam.global_position
	RenderingServer.global_shader_parameter_set("pax_cam", cam)
	var h := rig.height_above()
	var day := w.day() if fixed_day < 0.0 else fixed_day
	var season := w.season() if fixed_season < 0.0 else fixed_season
	atm.apply(day, season, w.weather, dt)
	atm.fit_shadows(h)
	water.set_sun(atm.sun_dir, atm.haze, atm.storm_level())
	water.update_view(rig.cam, atm.env)
	modules.flush(2)
	builds.update(dt, atm._t, cam)
	deposits.update(dt)
	people.update(dt, sim, rig._focus, h)
	ships.update(dt, sim, rig._focus, h)
	army.update(dt, sim, h)
	fx.update(cam, dt, atm._t)
	if audible:
		sound.update(dt, rig._focus, h)
	ter.flush(dt)
	ter.update_view(cam)
	veg.update_view(cam, rig._focus, h)

func pick_building(screen: Vector2) -> Building:
	var r := rig.ray(screen)
	return builds.pick(r[0], r[1], w.map.raycast(r[0], r[1]))

func _on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	if kind != "fest":
		sound.event(kind, a if a.y > 2.5 else surf(a), b)
	match kind:
		"fest":
			var n := 0
			for o in w.own(int(a.x)):
				if n < 8 and o.def.has("service"):
					n += 1
					fx.burst(FxView.CONFETTI, o.pos3() + Vector3(0, 9, 0), 5.0, 34, 14.0)
					sound.event(kind, o.pos3(), b)
		"place":
			fx.burst(FxView.DUST, a, 2.4, 10 + int(b.x * b.z * 0.3), minf(b.x, b.z) * 1.6)
		"upgrade":
			fx.burst(FxView.HALO, a, maxf(b.x, b.z) * 5.0, 2)
			fx.burst(FxView.DUST, a, 2.0, 8, minf(b.x, b.z) * 1.6)
		"collapse":
			fx.burst(FxView.DUST, a, 4.5, 26, minf(b.x, b.z) * 0.4)
			fx.burst(FxView.SPARK, a + Vector3(0, 2, 0), 1.0, 12, 2.0)
		"embark":
			fx.burst(FxView.SPRAY, surf(a), 2.2, 14, 3.0)
		"arrows":
			var p := surf(a) + Vector3(0, maxf(a.y, 1.6), 0) if a.y < 5.0 else a
			fx.volley(p, surf(b) + Vector3(0, 1.0, 0), 9, sim)
		"bolt":
			var p := surf(a) + Vector3(0, 2.0, 0) if a.y < 5.0 else a
			fx.volley(p, surf(b) + Vector3(0, 1.2, 0), 1, sim, true)
		"hit":
			fx.burst(FxView.DUST, surf(a) + Vector3(0, 1.5, 0), 1.6, 5, 1.5)
		"clash":
			fx.burst(FxView.DUST, surf(a), 1.5, 3, 5.0)
		"death":
			fx.burst(FxView.SPRAY if b.x > 0.5 else FxView.DUST, surf(a), 2.5, 12, 4.0)
