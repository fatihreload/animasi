extends SceneTree
## Alat pengembangan: render "lembar kontak" klip animasi (beberapa waktu x beberapa sudut) ke PNG
## untuk memeriksa gerakan secara visual.  Dipakai lewat env:
##   SHEET_ENTRY=real_man  SHEET_CLIPS=run,jump  SHEET_OUT=/path/dir  SHEET_FRAMES=8
## Jalankan seperti tes (xvfb + opengl3), lihat tests/run_tests.sh.

const CELL := Vector2i(200, 280)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var Builtin = load("res://scripts/characters/builtin_characters.gd")
	var Library = load("res://scripts/characters/character_library.gd")
	var entry_id := OS.get_environment("SHEET_ENTRY")
	var clips := OS.get_environment("SHEET_CLIPS").split(",", false)
	var out_dir := OS.get_environment("SHEET_OUT")
	var frames := int(OS.get_environment("SHEET_FRAMES")) if OS.get_environment("SHEET_FRAMES") != "" else 8
	var entry := {}
	for e in Builtin.entries():
		if e["id"] == entry_id:
			entry = e
	if entry.is_empty():
		print("entry tidak ditemukan: ", entry_id)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var views := [Vector2(90.0, 0.0), Vector2(25.0, 0.0)]  # yaw derajat: samping, 3/4 depan
	for clip in clips:
		var r: Dictionary = Library.instantiate(entry, 1)
		var obj = r["object"]
		var vp := SubViewport.new()
		vp.size = CELL
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("2b3042")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.75, 0.78, 0.9)
		env.ambient_light_energy = 0.6
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 35, 0)
		vp.add_child(sun)
		var cam := Camera3D.new()
		cam.fov = 30.0
		vp.add_child(cam)
		# lantai
		var floor_mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		floor_mi.mesh = pm
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color("3d4560")
		floor_mi.material_override = fm
		vp.add_child(floor_mi)
		vp.add_child(obj)
		if not obj.play_animation(clip):
			print("klip tidak ada: ", clip)
			continue
		obj.anim_player.pause()
		var anim: Animation = obj.anim_player.get_animation(clip)
		var h: float = obj.layout.get("height", 1.7)
		var img := Image.create(CELL.x * frames, CELL.y * views.size(), false, Image.FORMAT_RGBA8)
		for vi in views.size():
			var yaw := deg_to_rad((views[vi] as Vector2).x)
			var dist := h * 3.4
			cam.position = Vector3(sin(yaw) * dist, h * 0.55, cos(yaw) * dist)
			cam.look_at(Vector3(0, h * 0.52, 0))
			for fi in frames:
				var t := anim.length * float(fi) / float(frames)
				if anim.loop_mode == Animation.LOOP_NONE:
					t = anim.length * float(fi) / float(frames - 1)
				obj.anim_player.seek(t, true)
				for i in 2:
					await process_frame
				vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				var im := vp.get_texture().get_image()
				im.convert(Image.FORMAT_RGBA8)
				img.blit_rect(im, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * fi, CELL.y * vi))
		var path := "%s/%s_%s.png" % [out_dir, entry_id, clip]
		img.save_png(path)
		print("tersimpan: ", path)
		vp.queue_free()
		await process_frame
	quit(0)
