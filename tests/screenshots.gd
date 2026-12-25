extends SceneTree
## Tangkapan layar semua halaman utama untuk pemeriksaan visual.
## Jalankan di Xvfb dengan renderer OpenGL (lihat tests/run_screenshots.sh):
##   godot --rendering-driver opengl3 --resolution WxH --path . --script res://tests/screenshots.gd -- OUT_DIR SCALE
## SCALE = content_scale_factor yang ditiru (ponsel ~420 dpi => sekitar 2.7).

var _out := "user://shots"
var _main: Control


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 1:
		_out = a[0]
	var factor := 1.0
	if a.size() >= 2:
		factor = a[1].to_float()
	DirAccess.make_dir_recursive_absolute(_out)
	root.content_scale_factor = factor
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	var err := img.save_png(path)
	print("shot ", name, " ", img.get_size(), " err=", err)


func _editor() -> Control:
	return _main._current


func _run() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	# Settings autoload menimpa content_scale_factor saat _ready; tetapkan lagi sesudahnya.
	var a := OS.get_cmdline_user_args()
	if a.size() >= 2:
		root.content_scale_factor = a[1].to_float()
	if OS.get_environment("SHOTS_ONLY") == "3":
		await _stage3_shots()
		quit()
		return
	await _shot("01_home")

	_main.go_to("new_project")
	await _shot("02_new_project")
	_main.go_to("settings")
	await _shot("03_settings")
	_main.go_to("backgrounds")
	await _shot("04_placeholder")

	_main.go_to("editor", {"project_name": "Adegan Uji"})
	await _shot("05_editor_empty")

	var ed := _editor()
	var stage: Node3D = ed._vp.stage
	var cube = stage.add_object("cube", Vector3(-1.6, 0, 0))
	stage.add_object("sphere", Vector3(0.2, 0, 0.4))
	var torus = stage.add_object("torus", Vector3(2.0, 0, -0.5))
	torus.rotation_degrees = Vector3(70, 0, 0)
	stage.add_object("cone", Vector3(-0.4, 0, -2.2))
	stage.select(cube)
	await _shot("06_editor_selected")

	ed._vp.set_view("Top")
	await _shot("07_editor_top")

	ed._vp.set_view("Persp")
	ed._set_props_open(false)
	await _shot("08_editor_props_closed")

	ed._set_props_open(true)
	await _shot("09_editor_props_open")

	ed._set_props_open(false)
	ed.find_child("ViewMenu", true, false).show_popup()
	await _shot("10_editor_view_menu")
	ed._view_popup.hide()

	ed.find_child("AddObjectMenu", true, false).show_popup()
	await _shot("11_editor_add_menu")
	ed.find_child("AddObjectMenu", true, false).get_popup().hide()

	await _stage2_shots()
	await _stage3_shots()
	quit()


# ------------------------------------------------------------------ Stage 2

func _stage2_shots() -> void:
	var Library = load("res://scripts/characters/character_library.gd")

	_main.go_to("characters")
	await _shot("12_characters_realistic")
	var page := _editor()
	page.grid.set_tab("cartoon")
	await _shot("13_characters_cartoon")

	# Impor model GLB contoh (CC0) lewat jalur impor sungguhan, lalu tampilkan tab Milik saya.
	var tmp := "user://shot_sample.glb"
	var bytes := FileAccess.get_file_as_bytes("res://assets/characters/robot_expressive.glbdata")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	await page.import_file(ProjectSettings.globalize_path(tmp))
	await _shot("14_characters_mine")

	var woman: Dictionary = Library.find("real_woman")
	_main.go_to("character_detail", {"entry": woman})
	await _shot("15_detail_human")
	var detail := _editor()
	detail.play("walk")
	detail._skel_check.button_pressed = true
	await _shot("16_detail_walk_skeleton")
	detail._scroll.scroll_vertical = 900
	await _shot("17_detail_controls_scrolled")

	_main.go_to("character_detail", {"entry": Library.find("quad_horse")})
	await _shot("18_detail_horse")

	var mine: Array = Library.entries_in("mine")
	if not mine.is_empty():
		_main.go_to("character_detail", {"entry": mine[0]})
		await _shot("19_detail_glb")
		var d2 := _editor()
		d2.play("Dance")
		await _shot("20_detail_glb_dance")

	_main.go_to("character_detail", {"new": true})
	await _shot("21_detail_new")

	_main.go_to("editor", {"project_name": "Adegan Karakter"})
	var ed2 := _editor()
	ed2.add_character_entry(Library.find("real_man"))
	ed2.add_character_entry(Library.find("cart_woman"))
	ed2.add_character_entry(Library.find("quad_dog"))
	ed2.add_character_entry(Library.find("robot_blue"))
	ed2._vp.focus_selected()
	ed2._set_props_open(true)
	await _shot("22_editor_characters")
	ed2.open_character_picker()
	await _shot("23_editor_picker")
	ed2._picker.close_picker()
	ed2._vp.stage.select(ed2._vp.stage.objects[0])
	ed2._props._skel_chk.button_pressed = true
	await _shot("24_editor_skeleton_on")

	# bersihkan impor contoh
	for e in Library.user_entries():
		if e["source"] == "imported":
			Library.delete_user_entry(e["id"])
	DirAccess.remove_absolute(tmp)


# ------------------------------------------------------------------ Stage 3

func _stage3_shots() -> void:
	var Library = load("res://scripts/characters/character_library.gd")
	const PoseStoreS = preload("res://scripts/animation/pose_store.gd")
	const PoseDataS = preload("res://scripts/animation/pose_data.gd")
	const CustomClipS = preload("res://scripts/animation/custom_clip.gd")
	const FileUtilsS = preload("res://scripts/core/file_utils.gd")
	PoseStoreS.base_dir = "user://shot_store"
	FileUtilsS.remove_dir_recursive("user://shot_store")

	# klip kustom contoh supaya daftar 'Gerakan kustom saya' terisi
	var probe = Library.instantiate(Library.find("real_man"), 1)["object"]
	root.add_child(probe)
	await process_frame
	var sk: Skeleton3D = probe.skeleton
	var p0: Dictionary = PoseDataS.capture(sk)
	sk.set_bone_pose_rotation(sk.find_bone("RightUpperArm"), Quaternion.from_euler(Vector3(0, 0, -1.3)))
	sk.set_bone_pose_rotation(sk.find_bone("RightLowerArm"), Quaternion.from_euler(Vector3(-0.6, 0, 0)))
	var p1: Dictionary = PoseDataS.capture(sk)
	probe.queue_free()
	var kd: Dictionary = CustomClipS.new_keys_doc("humanoid", "Angkat tangan kanan")
	CustomClipS.add_key(kd, 0.0, p0)
	CustomClipS.add_key(kd, 0.8, p1)
	kd["loop"] = true
	PoseStoreS.save_clip(kd)

	# --- Animation Library
	_main.go_to("animations")
	var pg := _editor()
	for i in 12:
		await process_frame
	await _shot("30_animations_idle")
	pg.play("dance")
	for i in 20:
		await process_frame
	await _shot("31_animations_dance")
	pg._scroll.scroll_vertical = 700
	await _shot("32_animations_scrolled")
	pg._scroll.scroll_vertical = 1500
	await _shot("33_animations_mix_card")
	pg._scroll.scroll_vertical = 0
	var copt: OptionButton = pg.find_child("CharacterOption", true, false)
	for i in copt.item_count:
		if copt.get_item_text(i).contains("Anjing"):
			copt.select(i)
			copt.item_selected.emit(i)
	for i in 8:
		await process_frame
	pg.play("run")
	for i in 14:
		await process_frame
	await _shot("34_animations_dog_run")

	# --- Mode Pose di editor
	_main.go_to("editor", {"project_name": "Adegan Pose", "character_entry": Library.find("real_man")})
	for i in 6:
		await process_frame
	var ed := _editor()
	ed.enter_pose_mode()
	var sess = ed._pose_session
	var panel = ed._pose_panel
	sess.select_bone("RightUpperArm")
	sess.set_euler("RightUpperArm", Vector3(0.0, 0.0, deg_to_rad(-75.0)))
	sess.set_euler("RightLowerArm", Vector3(deg_to_rad(-50.0), 0.0, 0.0))
	await _shot("35_pose_fk")
	panel._show_tab(1)
	sess.set_pinned("LeftArm", true)
	sess.set_pinned("RightLeg", true)
	sess.drag_ik("LeftArm", sess.limb_end_position("LeftArm") + Vector3(0.15, 0.35, 0.25))
	await _shot("36_pose_ik")
	panel._show_tab(2)
	(panel.find_child("PoseNameEdit", true, false) as LineEdit).text = "Tangan terangkat"
	panel.find_child("SavePoseButton", true, false).pressed.emit()
	await _shot("37_pose_saved")
	panel._show_tab(3)
	(panel.find_child("ClipNameEdit", true, false) as LineEdit).text = "Angkat dan turun"
	panel.find_child("AddKeyButton", true, false).pressed.emit()
	sess.reset_all()
	panel._key_time.set_value_silent(1.0)
	panel.find_child("AddKeyButton", true, false).pressed.emit()
	await _shot("38_pose_clip_keys")
	ed.exit_pose_mode()
	FileUtilsS.remove_dir_recursive("user://shot_store")
