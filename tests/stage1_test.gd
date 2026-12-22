extends SceneTree
## Tes otomatis Stage 1. Jalankan lewat tests/run_tests.sh (Xvfb + OpenGL software).
## Jangan pakai --headless: jendelanya tidak bisa diubah ukurannya dan renderer-nya dummy.
## Exit code 0 = semua lulus, 1 = ada yang gagal.

const SceneObject = preload("res://scripts/editor/scene_object.gd")

var _pass := 0
var _fail := 0
var _main: Control


func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
		print("  PASS  ", label)
	else:
		_fail += 1
		print("  FAIL  ", label)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	# Jendela root headless bawaannya hanya 100x100; samakan dengan ukuran layar ponsel landscape.
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	await _test_pages()
	await _test_home_tiles()
	await _test_editor_toolbar()
	await _test_scene_objects()
	await _test_camera()
	await _test_touch_gestures()
	await _test_settings()
	print("\nHASIL: %d lulus, %d gagal" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


# ------------------------------------------------------------------ halaman

func _test_pages() -> void:
	print("[Halaman & navigasi]")
	var packed: PackedScene = load("res://scenes/main.tscn")
	check(packed != null, "main.tscn bisa dimuat")
	_main = packed.instantiate()
	root.add_child(_main)
	await _frames()
	check(_main.current_page_id() == "home", "halaman awal = home")

	for id in ["new_project", "my_projects", "characters", "animations", "backgrounds", "downloads", "settings", "home"]:
		_main.go_to(id)
		await _frames(2)
		check(_main.current_page_id() == id, "navigasi ke '%s'" % id)

	_main.go_to("editor", {"project_name": "Uji"})
	await _frames(3)
	check(_main.current_page_id() == "editor", "navigasi ke 'editor'")


# ------------------------------------------------------------------ Home & toolbar

func _test_home_tiles() -> void:
	print("[Tile Home]")
	_main.go_to("home")
	await _frames(3)
	var home: Control = _main._current
	var expected := {
		"new_project": "new_project", "my_projects": "my_projects", "characters": "characters",
		"animations": "animations", "backgrounds": "backgrounds", "downloads": "downloads",
		"settings": "settings",
	}
	for id in expected:
		var tile: Node = home.find_child("Tile_" + id, true, false)
		check(tile != null, "tile '%s' ada" % id)
		if tile == null:
			continue
		var hit: Button = tile.get_node("Hit")
		hit.pressed.emit()
		await _frames(2)
		check(_main.current_page_id() == expected[id], "ketuk tile '%s' membuka halaman yang benar" % id)
		_main.go_to("home")
		await _frames(3)
		home = _main._current


func _test_editor_toolbar() -> void:
	print("[Toolbar editor]")
	_main.go_to("editor", {"project_name": "Toolbar"})
	await _frames(4)
	var ed: Control = _main._current
	var vp = ed._vp

	# Semua kontrol utama harus muat di layar portrait sempit (360 satuan UI).
	ed._name_label.visible = false
	var min_w: float = ed._toolbar.get_combined_minimum_size().x
	check(min_w <= 360.0, "toolbar muat di lebar 360 (butuh %.0f)" % min_w)
	ed._name_label.visible = true

	# Menu Tampilan mengubah view kamera.
	for i in ed.VIEWS.size():
		ed._view_popup.id_pressed.emit(i)
		check(vp.cam.view_name == ed.VIEWS[i], "menu Tampilan -> %s" % ed.VIEWS[i])
		var idx: int = ed._view_popup.get_item_index(i)
		check(ed._view_popup.is_item_checked(idx), "item menu '%s' bertanda" % ed.VIEWS[i])

	ed._view_popup.id_pressed.emit(0)
	ed._view_popup.id_pressed.emit(ed.ID_ORTHO)
	check(vp.cam.is_orthographic(), "menu Ortografis menyalakan proyeksi ortho")
	check(ed._view_popup.is_item_checked(ed._view_popup.get_item_index(ed.ID_ORTHO)), "item Ortografis bertanda")
	ed._view_popup.id_pressed.emit(ed.ID_ORTHO)
	check(not vp.cam.is_orthographic(), "menu Ortografis dimatikan -> perspektif")

	var grid_before: bool = vp.stage._grid.visible
	ed._view_popup.id_pressed.emit(ed.ID_GRID)
	check(vp.stage._grid.visible != grid_before, "menu Grid menyembunyikan/menampilkan grid")
	ed._view_popup.id_pressed.emit(ed.ID_GRID)
	check(vp.stage._grid.visible == grid_before, "menu Grid dikembalikan")

	# Fokus ke objek terpilih.
	var o = vp.stage.add_object("cube", Vector3(5, 0, 5))
	vp.stage.select(o)
	ed._view_popup.id_pressed.emit(ed.ID_FOCUS)
	check(vp.cam.target.distance_to(o.global_position) < 0.01, "Fokus memusatkan kamera ke objek terpilih")

	# Tombol Properti membuka dan menutup panel.
	ed._props_btn.button_pressed = true
	await _frames(2)
	check(ed._props.visible, "tombol Properti membuka panel")
	ed._props_btn.button_pressed = false
	await _frames(2)
	check(not ed._props.visible, "tombol Properti menutup panel")

	# Label status viewport tidak mengulang kata ("Persp  Persp").
	vp.cam.set_view("Persp")
	check(vp.view_label() == "Perspektif", "label view Persp = '%s'" % vp.view_label())
	vp.cam.set_view("Top")
	check(vp.view_label() == "Atas · Ortografis", "label view Top = '%s'" % vp.view_label())

	# Menu "+ Objek" menambah objek.
	var n: int = vp.stage.objects.size()
	var add_popup: PopupMenu = ed.find_child("AddObjectMenu", true, false).get_popup()
	add_popup.id_pressed.emit(1)
	check(vp.stage.objects.size() == n + 1, "menu + Objek menambah objek")


# ------------------------------------------------------------------ objek & seleksi

func _editor() -> Control:
	return _main._current


func _test_scene_objects() -> void:
	print("[Objek 3D & seleksi]")
	_main.go_to("editor", {"project_name": "Objek"})  # editor baru, scene kosong
	await _frames(4)
	var vp = _editor()._vp
	var stage: Node3D = vp.stage
	check(stage.objects.is_empty(), "scene awal kosong")

	for type in SceneObject.TYPES:
		var o = stage.add_object(type, Vector3.ZERO)
		check(o != null, "tambah objek '%s'" % type)
	await _frames()
	check(stage.objects.size() == SceneObject.TYPES.size(), "jumlah objek = %d" % SceneObject.TYPES.size())

	var names := {}
	for o in stage.objects:
		names[o.display_name] = true
	check(names.size() == stage.objects.size(), "nama objek unik")

	# Nama duplikat harus dibuat unik, dan nama node tidak boleh memuat karakter terlarang.
	var cube1 = stage.add_object("cube")
	var cube2 = stage.add_object("cube")
	check(cube1.display_name != cube2.display_name, "dua kubus mendapat nama berbeda (%s / %s)" % [cube1.display_name, cube2.display_name])
	check(not String(cube2.name).contains("."), "nama node tanpa titik: %s" % cube2.name)

	# Objek berdiri di lantai (dasar mesh di y = 0).
	var sphere = stage.add_object("sphere", Vector3(2, 0, 2))
	var bottom: float = sphere.global_transform.origin.y + sphere.get_aabb().position.y
	check(absf(bottom) < 0.001, "bola menapak lantai (dasar y=%.4f)" % bottom)

	# Seleksi
	stage.select(cube1)
	check(stage.selected == cube1, "select() menetapkan objek terpilih")
	stage.select(null)
	check(stage.selected == null, "select(null) membatalkan pilihan")

	# Rename
	stage.rename_object(cube1, "Pemain")
	check(cube1.display_name == "Pemain", "rename objek")
	stage.rename_object(cube2, "Pemain")
	check(cube2.display_name != "Pemain", "rename ke nama yang sudah ada tetap unik (%s)" % cube2.display_name)

	# Duplikasi
	stage.select(cube1)
	var before: int = stage.objects.size()
	var dup = stage.duplicate_selected()
	check(dup != null and stage.objects.size() == before + 1, "duplikasi menambah 1 objek")
	check(dup != null and stage.selected == dup, "hasil duplikasi otomatis terpilih")
	check(dup != null and dup.get_color().is_equal_approx(cube1.get_color()), "duplikasi menyalin warna")

	# Hapus
	var n: int = stage.objects.size()
	stage.select(dup)
	stage.delete_selected()
	await _frames()
	check(stage.objects.size() == n - 1, "hapus mengurangi 1 objek")
	check(stage.selected == null, "setelah hapus tidak ada objek terpilih")

	# Material
	cube1.set_roughness(2.0)
	check(is_equal_approx(cube1.get_roughness(), 1.0), "roughness dibatasi ke 1.0")
	cube1.set_metallic(-1.0)
	check(is_equal_approx(cube1.get_metallic(), 0.0), "metallic dibatasi ke 0.0")

	# Picking: tembak ray ke objek dan ke area kosong.
	for o in stage.objects.duplicate():
		stage.select(o)
		stage.delete_selected()
	# Dua objek di posisi berbeda: ray harus memilih yang benar, bukan sekadar "objek pertama".
	var a = stage.add_object("cube", Vector3(-3, 0, 0))
	var b = stage.add_object("sphere", Vector3(3, 0, 0))
	await _frames()
	var d_a: float = a.ray_hit_distance(Vector3(-3, 5, 0), Vector3.DOWN)
	check(absf(d_a - 4.0) < 0.01, "jarak ray ke puncak kubus = 4.0 (didapat %.3f)" % d_a)
	var d_b: float = b.ray_hit_distance(Vector3(3, 5, 0), Vector3.DOWN)
	check(absf(d_b - 4.0) < 0.05, "jarak ray ke puncak bola ~4.0 (didapat %.3f)" % d_b)
	check(a.ray_hit_distance(Vector3(3, 5, 0), Vector3.DOWN) < 0.0, "ray ke bola tidak mengenai kubus")
	check(stage.pick(Vector3(-3, 5, 0), Vector3.DOWN) == a, "pick di atas kubus -> kubus")
	check(stage.pick(Vector3(3, 5, 0), Vector3.DOWN) == b, "pick di atas bola -> bola")
	check(stage.pick(Vector3(0, 5, 0), Vector3.DOWN) == null, "pick di antara dua objek -> kosong")
	check(stage.pick(Vector3(10, 5, 10), Vector3.DOWN) == null, "pick di area kosong -> kosong")
	check(stage.pick(Vector3(-3, -5, 0), Vector3.DOWN) == null, "ray yang menjauhi objek tidak mengenai")

	# Objek terdekat menang saat dua objek bertumpuk di sepanjang ray.
	stage.select(b)
	b.position = Vector3(-3, 3, 0)
	await _frames()
	check(stage.pick(Vector3(-3, 8, 0), Vector3.DOWN) == b, "objek yang lebih dekat ke kamera dipilih")

	# Skala non-uniform memengaruhi hasil picking.
	b.position = Vector3(3, 0.5, 0)
	a.scale = Vector3(4, 1, 1)
	check(stage.pick(Vector3(-4.5, 5, 0), Vector3.DOWN) == a, "kubus yang diperlebar kena di x=-4.5")
	a.scale = Vector3.ONE
	check(stage.pick(Vector3(-4.5, 5, 0), Vector3.DOWN) == null, "kubus normal tidak kena di x=-4.5")

	# Bidang (plane) harus bisa dipilih dari atas maupun bawah.
	var pl = stage.add_object("plane", Vector3(0, 0, 6))
	await _frames()
	check(pl.ray_hit_distance(Vector3(0, 3, 6), Vector3.DOWN) > 0.0, "plane kena dari atas")
	check(pl.ray_hit_distance(Vector3(0, -3, 6), Vector3.UP) > 0.0, "plane kena dari bawah")

	# Objek disembunyikan tidak bisa dipilih.
	a.visible = false
	check(stage.pick(Vector3(-3, 5, 0), Vector3.DOWN) == null, "objek tersembunyi tidak bisa dipilih")
	a.visible = true

	for o in stage.objects.duplicate():
		stage.select(o)
		stage.delete_selected()


# ------------------------------------------------------------------ kamera

func _test_camera() -> void:
	print("[Kamera orbit]")
	var cam: Camera3D = _editor()._vp.cam
	cam.set_view("Persp")
	var y0: float = cam.yaw_deg
	var p0: float = cam.pitch_deg
	cam.orbit(Vector2(100, 0))
	check(not is_equal_approx(cam.yaw_deg, y0), "orbit horizontal mengubah yaw")
	cam.orbit(Vector2(0, 100))
	check(cam.pitch_deg > p0, "orbit vertikal mengubah pitch")
	cam.orbit(Vector2(0, 100000))
	check(cam.pitch_deg <= 89.9, "pitch dibatasi (tidak terbalik)")
	cam.orbit(Vector2(0, -100000))
	check(cam.pitch_deg >= -89.9, "pitch bawah dibatasi")

	cam.set_view("Persp")
	var d0: float = cam.distance
	cam.zoom(0.5)
	check(cam.distance < d0, "zoom mendekat")
	cam.zoom(1000.0)
	check(cam.distance <= cam.DIST_MAX, "zoom jauh dibatasi")
	cam.zoom(0.000001)
	check(cam.distance >= cam.DIST_MIN, "zoom dekat dibatasi")

	cam.set_view("Persp")
	var t0: Vector3 = cam.target
	cam.pan(Vector2(80, 40), 720.0)
	check(not cam.target.is_equal_approx(t0), "pan menggeser target")

	for v in ["Persp", "Front", "Side", "Top"]:
		cam.set_view(v)
		var pos := cam.global_position
		var finite := is_finite(pos.x) and is_finite(pos.y) and is_finite(pos.z)
		check(finite and cam.view_name == v, "preset view '%s' valid" % v)

	cam.set_view("Top")
	check(cam.is_orthographic(), "view Top = ortografis")
	check(cam.global_position.y > cam.target.y, "kamera Top berada di atas target")
	var fwd := -cam.global_transform.basis.z
	check(fwd.dot(Vector3.DOWN) > 0.99, "kamera Top menghadap ke bawah")
	cam.set_view("Front")
	check((-cam.global_transform.basis.z).dot(Vector3.FORWARD) > 0.99, "kamera Front menghadap -Z")
	cam.set_view("Side")
	check(absf((-cam.global_transform.basis.z).dot(Vector3.LEFT)) > 0.99, "kamera Side menghadap sumbu X")

	cam.set_view("Persp")
	cam.set_orthographic(true)
	check(cam.size > 0.0, "ortho: ukuran frustum positif")
	cam.set_orthographic(false)
	check(not cam.is_orthographic(), "kembali ke perspektif")
	cam.set_view("Persp")


# ------------------------------------------------------------------ gesture sentuh

func _touch(vp: Control, idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	vp._gui_input(e)


func _drag(vp: Control, idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	vp._gui_input(e)


func _test_touch_gestures() -> void:
	print("[Gesture sentuh]")
	var ed = _editor()
	var vp = ed._vp
	var stage: Node3D = vp.stage
	var cam: Camera3D = vp.cam
	await _frames(2)
	check(vp.size.x > 100 and vp.size.y > 100, "viewport punya ukuran (%s)" % str(vp.size))

	cam.set_view("Persp")
	cam.focus_on(Vector3(0, 0.5, 0))
	cam.distance = 8.0
	cam._apply()
	var obj = stage.add_object("cube", Vector3(-1.5, 0, 0))
	var obj2 = stage.add_object("sphere", Vector3(1.5, 0, 0))
	stage.select(null)
	await _frames(2)

	# 1 jari geser -> orbit
	var y0: float = cam.yaw_deg
	_touch(vp, 0, Vector2(300, 300), true)
	_drag(vp, 0, Vector2(340, 300), Vector2(40, 0))
	_drag(vp, 0, Vector2(380, 300), Vector2(40, 0))
	_touch(vp, 0, Vector2(380, 300), false)
	check(not is_equal_approx(cam.yaw_deg, y0), "1 jari geser -> orbit")
	check(stage.selected == null, "geser tidak memilih objek")

	# 2 jari cubit -> zoom
	cam.set_view("Persp")
	var d0: float = cam.distance
	_touch(vp, 0, Vector2(200, 300), true)
	_touch(vp, 1, Vector2(400, 300), true)
	_drag(vp, 0, Vector2(220, 300), Vector2(20, 0))
	_drag(vp, 1, Vector2(380, 300), Vector2(-20, 0))
	_drag(vp, 0, Vector2(260, 300), Vector2(40, 0))
	_drag(vp, 1, Vector2(340, 300), Vector2(-40, 0))
	_touch(vp, 0, Vector2(260, 300), false)
	_touch(vp, 1, Vector2(340, 300), false)
	check(cam.distance > d0, "cubit menutup -> zoom menjauh (%.2f -> %.2f)" % [d0, cam.distance])

	# 2 jari geser bersama -> pan
	cam.set_view("Persp")
	var t0: Vector3 = cam.target
	_touch(vp, 0, Vector2(200, 300), true)
	_touch(vp, 1, Vector2(400, 300), true)
	_drag(vp, 0, Vector2(230, 320), Vector2(30, 20))
	_drag(vp, 1, Vector2(430, 320), Vector2(30, 20))
	_drag(vp, 0, Vector2(260, 340), Vector2(30, 20))
	_drag(vp, 1, Vector2(460, 340), Vector2(30, 20))
	_touch(vp, 0, Vector2(260, 340), false)
	_touch(vp, 1, Vector2(460, 340), false)
	check(not cam.target.is_equal_approx(t0), "2 jari geser bersama -> pan")

	# Ketuk objek -> terpilih. Cari titik layar objek dengan memproyeksikan pusatnya.
	cam.set_view("Persp")
	cam.focus_on(Vector3(0, 0.5, 0))
	cam.distance = 8.0
	cam._apply()
	await _frames(2)
	var spx := Vector2(vp.viewport_pixel_size())
	var scale_to_ui := Vector2(vp.size.x / spx.x, vp.size.y / spx.y)
	var p1: Vector2 = cam.unproject_position(obj.global_position + Vector3(0, 0.5, 0)) * scale_to_ui
	var p2: Vector2 = cam.unproject_position(obj2.global_position + Vector3(0, 0.5, 0)) * scale_to_ui
	check(p1.distance_to(p2) > 60.0, "dua objek terpisah jelas di layar (%.0f px)" % p1.distance_to(p2))

	_touch(vp, 0, p1, true)
	_touch(vp, 0, p1, false)
	check(stage.selected == obj, "ketuk kubus -> kubus terpilih")
	_touch(vp, 0, p2, true)
	_touch(vp, 0, p2, false)
	check(stage.selected == obj2, "ketuk bola -> bola terpilih (bukan objek pertama)")

	# Gerakan kecil (di bawah ambang ketuk) tetap dihitung sebagai ketuk
	_touch(vp, 0, p1, true)
	_drag(vp, 0, p1 + Vector2(3, 2), Vector2(3, 2))
	_touch(vp, 0, p1 + Vector2(3, 2), false)
	check(stage.selected == obj, "getar jari kecil tetap dihitung ketuk")

	# Ketuk area kosong -> batal pilih
	_touch(vp, 0, Vector2(8, vp.size.y - 8), true)
	_touch(vp, 0, Vector2(8, vp.size.y - 8), false)
	check(stage.selected == null, "ketuk area kosong -> batal pilih")

	# Mouse desktop: scroll zoom
	cam.set_view("Persp")
	var d1: float = cam.distance
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	vp._gui_input(wheel)
	check(cam.distance < d1, "scroll mouse -> zoom")

	for o in stage.objects.duplicate():
		stage.select(o)
		stage.delete_selected()


# ------------------------------------------------------------------ pengaturan

func _test_settings() -> void:
	print("[Pengaturan]")
	var s = root.get_node("Settings")
	var old_q: int = s.graphics_quality
	var old_scale: float = s.ui_scale
	var old_grid: bool = s.show_grid

	s.set_graphics_quality(2)
	s.set_ui_scale(1.25)
	s.set_show_grid(false)

	s.graphics_quality = 0
	s.ui_scale = 1.0
	s.show_grid = true
	s.load_settings()
	check(s.graphics_quality == 2, "kualitas grafis tersimpan & termuat")
	check(is_equal_approx(s.ui_scale, 1.25), "skala UI tersimpan & termuat")
	check(s.show_grid == false, "opsi grid tersimpan & termuat")

	s.set_graphics_quality(99)
	check(s.graphics_quality == 2, "kualitas di luar rentang dibatasi")
	s.set_ui_scale(99.0)
	check(s.ui_scale <= s.UI_SCALE_MAX, "skala UI dibatasi maksimum")

	# Kualitas grafis benar-benar mengubah pengaturan render.
	var stage: Node3D = _editor()._vp.stage
	s.set_graphics_quality(0)
	check(stage._sun.shadow_enabled == false, "kualitas Low mematikan bayangan")
	s.set_graphics_quality(1)
	check(stage._sun.shadow_enabled == true, "kualitas Medium menyalakan bayangan")

	# Kembalikan nilai awal agar tes tidak mengubah pengaturan pengguna.
	s.set_graphics_quality(old_q)
	s.set_ui_scale(old_scale)
	s.set_show_grid(old_grid)
