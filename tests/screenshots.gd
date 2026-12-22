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
	await _shot("01_home")

	_main.go_to("new_project")
	await _shot("02_new_project")
	_main.go_to("settings")
	await _shot("03_settings")
	_main.go_to("characters")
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

	quit()
