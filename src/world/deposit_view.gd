class_name DepositView
extends Node3D
## Sichtbare Rohstoffvorkommen (Felsen, Lehmkuhlen, Erzadern), solange nichts darauf steht.

var w: GameWorld
var _items: Array = []            ## [Knoten, Zellindex]
var _t := 0.0

func setup(world: GameWorld) -> void:
	w = world
	for d: Dictionary in w.map.deposits:
		var id: String = "deposit_" + str(d.type)
		if not Mats.has_model(id):
			continue
		var x := int(d.cell[0])
		var z := int(d.cell[1])
		var p := Vector3(x * 4.0 + 2.0, 0.0, z * 4.0 + 2.0)
		# tiefster Punkt der Umgebung, damit am Hang nichts schwebt
		var lo := INF
		for q in [Vector2(0, 0), Vector2(4, 4), Vector2(-4, 4), Vector2(4, -4), Vector2(-4, -4)]:
			lo = minf(lo, w.map.height(p.x + q.x, p.z + q.y))
		p.y = lerpf(lo, w.map.height(p.x, p.z), 0.45) - 0.15
		var m := MeshInstance3D.new()
		m.mesh = Mats.mesh(id)
		m.position = p
		m.rotation.y = float((x * 7 + z * 13) % 16) * TAU / 16.0
		m.scale = Vector3.ONE * (0.92 + 0.16 * float((x + z) % 5) / 4.0)
		m.visibility_range_end = 1500.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(m)
		_items.append([m, z * MapData.SIZE + x])

func update(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.7
	for it: Array in _items:
		it[0].visible = w.occ[it[1]] == 0
