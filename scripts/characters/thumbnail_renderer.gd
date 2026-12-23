extends Node
## Membuat gambar kecil (thumbnail) karakter lewat SubViewport berdunia sendiri.
## Antrean malas: satu karakter per giliran, hasil di-cache di memori dan di disk
## (user://cache/thumbs/<kunci>.png; kunci memuat sidik jari tampilan sehingga otomatis berganti saat karakter diubah).

const Library = preload("res://scripts/characters/character_library.gd")
const FileUtils = preload("res://scripts/core/file_utils.gd")

signal thumbnail_ready(key: String, texture: Texture2D)

const SIZE := 256
const CACHE_DIR := "user://cache/thumbs"
const BG := Color("252a38")

var _vp: SubViewport
var _cam: Camera3D
var _mem: Dictionary = {}      # key -> Texture2D
var _failed: Dictionary = {}   # key -> true
var _queue: Array = []         # entri menunggu
var _queued: Dictionary = {}   # key -> true
var _running := false


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.92)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	sun.light_energy = 0.95
	_vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10.0, -140.0, 0.0)
	fill.light_energy = 0.25
	_vp.add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.current = true


## Kembalikan thumbnail jika sudah ada (memori/disk); jika belum, masukkan antrean dan kembalikan null.
## Sinyal `thumbnail_ready` dipancarkan saat selesai.
func request(entry: Dictionary) -> Texture2D:
	var key := Library.thumbnail_key(entry)
	if _mem.has(key):
		return _mem[key]
	var path := "%s/%s.png" % [CACHE_DIR, key]
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_mem[key] = tex
			return tex
	if _failed.has(key) or _queued.has(key):
		return null
	_queued[key] = true
	_queue.append(entry)
	if not _running:
		_run_queue()
	return null


func pending_count() -> int:
	return _queue.size() + (1 if _running else 0)


func clear_cache() -> void:
	_mem.clear()
	_failed.clear()
	var d := DirAccess.open(CACHE_DIR)
	if d != null:
		for f in d.get_files():
			if f.get_extension() == "png":
				DirAccess.remove_absolute(CACHE_DIR.path_join(f))


func _run_queue() -> void:
	_running = true
	while not _queue.is_empty():
		if not is_inside_tree():
			break
		var entry: Dictionary = _queue.pop_front()
		var key := Library.thumbnail_key(entry)
		var tex: Texture2D = await _render(entry, key)
		_queued.erase(key)
		if tex != null:
			_mem[key] = tex
			thumbnail_ready.emit(key, tex)
		else:
			_failed[key] = true
	_running = false


func _render(entry: Dictionary, key: String) -> Texture2D:
	var r := Library.instantiate(entry, 1)
	if not r["ok"]:
		return null
	var obj = r["object"]
	_vp.add_child(obj)
	# Pose: animasi idle (atau animasi pertama) pada waktu singkat; model tanpa animasi memakai pose istirahat.
	var names: Array[String] = obj.animation_names()
	var pick := ""
	for cand in ["idle", "Idle", "Standing"]:
		if names.has(cand):
			pick = cand
			break
	if pick.is_empty() and not names.is_empty() and entry.get("source") == "bundled":
		pick = names[0]
	if pick != "" and obj.play_animation(pick):
		obj.anim_player.seek(0.4, true)
		obj.anim_player.pause()
	obj.invalidate_bounds()
	var box: AABB = obj.get_aabb()
	var c := box.get_center()
	var half := maxf(box.size.y * 0.5, maxf(box.size.x, box.size.z) * 0.5) * 1.12
	var dist := half / tan(deg_to_rad(_cam.fov * 0.5)) + box.size.z * 0.5
	var yaw := deg_to_rad(24.0)
	_cam.position = c + Vector3(sin(yaw) * dist, box.size.y * 0.04, cos(yaw) * dist)
	_cam.look_at(c)
	for i in 3:
		await get_tree().process_frame
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	obj.queue_free()
	if img == null or img.is_empty():
		return null
	FileUtils.ensure_dir(CACHE_DIR)
	img.save_png("%s/%s.png" % [CACHE_DIR, key])
	return ImageTexture.create_from_image(img)
