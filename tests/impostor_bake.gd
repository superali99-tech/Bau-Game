extends Node
## Entwicklerwerkzeug: backt Fernansichten der Baeume in einen Atlas.
## Ausgabe: PNG (Rohbild, 4-fach) und JSON mit Massen; tools/godot/pack_impostors.py verkleinert.

const KINDS := ["tree_pine", "tree_pine2", "tree_cypress", "tree_olive", "tree_oak", "tree_oak2", "tree_laurel", "tree_fig",
	"tree_palm", "bush_a", "bush_b", "rock_a", "rock_b", "rock_c", "reed", "grass_a"]
const CELL := 768

func _ready() -> void:
	RenderingServer.global_shader_parameter_set("pax_season", 0.8)
	RenderingServer.global_shader_parameter_set("pax_wind", Vector4(1, 0, 0, 0))
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	var vp := SubViewport.new()
	vp.size = Vector2i(CELL, CELL)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	vp.add_child(env)
	var mi := MeshInstance3D.new()
	vp.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.1
	cam.far = 200
	vp.add_child(cam)
	cam.current = true
	var info := []
	var atlas := Image.create(CELL * 8, CELL * 4, false, Image.FORMAT_RGBA8)
	for i in KINDS.size():
		var m := Mats.mesh(KINDS[i])
		var bb := m.get_aabb()
		var w := 2.0 * maxf(maxf(absf(bb.position.x), absf(bb.end.x)), maxf(absf(bb.position.z), absf(bb.end.z)))
		var mid := maxf(bb.end.y, 0.2) * 0.5
		var s := maxf(w, bb.end.y) * 1.06
		info.append({"name": KINDS[i], "size": snappedf(s, 0.01), "mid": snappedf(mid, 0.01)})
		mi.mesh = m
		cam.size = s
		for v in 2:
			var p := deg_to_rad([14.0, 52.0][v])
			var tgt := Vector3(0, mid, 0)
			cam.look_at_from_position(tgt + Vector3(0, sin(p), cos(p)) * 60.0, tgt)
			for k in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			atlas.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i((i % 8) * CELL, ((i / 8) * 2 + v) * CELL))
	atlas.save_png(out + "/impostors_raw.png")
	var f := FileAccess.open(out + "/impostors.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "\t"))
	f.close()
	get_tree().quit()
