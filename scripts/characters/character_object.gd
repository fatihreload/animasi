extends Node3D
## Karakter di adegan: model berkulit + skeleton + AnimationPlayer.
## Berasal dari spec prosedural (bawaan/kustom) atau dari model GLB/GLTF yang diimpor.
## Antarmuka (object_type, display_name, get_aabb, ray_hit_distance) kompatibel dengan SceneObject
## sehingga StageScene memperlakukannya seperti objek lain.

const Spec = preload("res://scripts/characters/character_spec.gd")
const Factory = preload("res://scripts/characters/character_factory.gd")
const BasicAnimations = preload("res://scripts/characters/basic_animations.gd")
const SkeletonOverlay = preload("res://scripts/characters/skeleton_overlay.gd")
const GlbImporter = preload("res://scripts/characters/glb_importer.gd")
const PoseStore = preload("res://scripts/animation/pose_store.gd")
const CustomClip = preload("res://scripts/animation/custom_clip.gd")
const ClipMixer = preload("res://scripts/animation/clip_mixer.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")

signal animation_changed(anim_name: String)

var object_type: String = "character"
var display_name: String = "Karakter"
## Entri pustaka asal objek ini ({id, source, spec?, ...}); dipakai untuk menduplikasi.
var entry: Dictionary = {}
var spec: Dictionary = {}              # hanya karakter prosedural
var layout: Dictionary = {}            # hasil builder (joints, tinggi, ...)
var stats: Dictionary = {}             # {triangles, vertices, bones, surfaces}
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var model_root: Node3D                 # hanya model impor
var current_animation: String = ""
## Durasi crossfade (detik) saat berpindah antar-klip; 0 = langsung ganti.
var blend_time := 0.25
## Id klip kustom -> nama tampilan (klip dari Animation Library / editor pose).
var clip_labels: Dictionary = {}

var _overlay: MeshInstance3D
var _aabb_cache := AABB()
var _aabb_valid := false


# ------------------------------------------------------------------ pembuatan

## Bangun karakter prosedural dari spec.
func setup_procedural(sp: Dictionary, quality: int = 1) -> bool:
	spec = Spec.normalize(sp)
	var r := Factory.build(spec, quality)
	skeleton = r["skeleton"]
	layout = r["layout"]
	stats = r["stats"]
	add_child(skeleton)
	display_name = spec["name"]
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.add_animation_library("", BasicAnimations.create_library(skeleton, layout))
	_aabb_valid = false
	return true


## Pasang model hasil impor. `scene` = akar scene dari GLTFDocument; `norm` = {scale, offset} normalisasi tinggi/lantai.
func setup_imported(scene: Node3D, norm: Dictionary, name_in: String) -> bool:
	model_root = Node3D.new()
	model_root.name = "Model"
	add_child(model_root)
	model_root.add_child(scene)
	var sc: float = norm.get("scale", 1.0)
	model_root.scale = Vector3.ONE * sc
	model_root.position = norm.get("offset", Vector3.ZERO)
	display_name = name_in
	skeleton = _find_first(scene, "Skeleton3D") as Skeleton3D
	anim_player = _find_first(scene, "AnimationPlayer") as AnimationPlayer
	var tris := 0
	var verts := 0
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null:
			continue
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts += v.size()
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx as PackedInt32Array).size() / 3 if idx != null else v.size() / 3
	stats = {"triangles": tris, "vertices": verts, "bones": skeleton.get_bone_count() if skeleton else 0, "surfaces": 0}
	_aabb_valid = false
	return true


static func _find_first(root: Node, type_name: String) -> Node:
	var found := root.find_children("*", type_name, true, false)
	return found[0] if not found.is_empty() else null


# ------------------------------------------------------------------ animasi

## Nama animasi yang bisa dipilih pengguna (tanpa "RESET" dan klip internal berawalan "_").
func animation_names() -> Array[String]:
	var out: Array[String] = []
	if anim_player == null:
		return out
	for n in anim_player.get_animation_list():
		var sn := String(n)
		if sn != "RESET" and not sn.begins_with("_"):
			out.append(sn)
	return out


func animation_label(anim_name: String) -> String:
	if BasicAnimations.LABELS.has(anim_name):
		return BasicAnimations.LABELS[anim_name]
	if clip_labels.has(anim_name):
		return str(clip_labels[anim_name])
	var base := anim_name.get_file()
	return base.capitalize() if base.to_lower() == base else base


## Klip milik pustaka Fati-X (bawaan atau kustom) -- aturan loop-nya mengikuti data klip, bukan dipaksa berulang.
func is_library_clip(anim_name: String) -> bool:
	return BasicAnimations.is_builtin(anim_name) or clip_labels.has(anim_name) or anim_name == "_preview"


## Putar klip. `blend` < 0 memakai blend_time. Klip bawaan/kustom mengikuti flag loop-nya; klip model impor
## selalu diulang agar pratinjau terus terlihat.
func play_animation(anim_name: String, blend: float = -1.0) -> bool:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return false
	var a := anim_player.get_animation(anim_name)
	if a != null and a.loop_mode == Animation.LOOP_NONE and not is_library_clip(anim_name):
		a.loop_mode = Animation.LOOP_LINEAR  # pratinjau berulang agar terlihat terus
	# Crossfade hanya bila ada klip yang sedang berjalan; dari keadaan berhenti/jeda pose langsung berganti.
	var fade := (blend_time if blend < 0.0 else blend) if anim_player.is_playing() else 0.0
	anim_player.play(anim_name, fade)
	current_animation = anim_name
	animation_changed.emit(anim_name)
	return true


## Atur apakah klip berulang (dipakai pratinjau "ulangi" di Animation Library).
func set_clip_loop(anim_name: String, looping: bool) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE


func is_clip_looping(anim_name: String) -> bool:
	return anim_player != null and anim_player.has_animation(anim_name) and anim_player.get_animation(anim_name).loop_mode != Animation.LOOP_NONE


## Rig Fati-X karakter ini ("humanoid"/"quadruped") atau "" (model impor).
func rig_name() -> String:
	return RigInfo.rig_of(skeleton) if skeleton != null else ""


# ------------------------------------------------------------------ klip kustom

func add_custom_clip(clip_id: String, label: String, anim: Animation) -> bool:
	if anim_player == null or anim == null or not PoseStore.is_valid_id(clip_id):
		return false
	var lib := anim_player.get_animation_library("")
	if lib == null:
		return false
	if lib.has_animation(clip_id):
		lib.remove_animation(clip_id)
	lib.add_animation(clip_id, anim)
	clip_labels[clip_id] = label
	return true


func remove_custom_clip(clip_id: String) -> void:
	if anim_player == null:
		return
	var lib := anim_player.get_animation_library("")
	if lib != null and lib.has_animation(clip_id):
		if current_animation == clip_id:
			stop_animation()
		lib.remove_animation(clip_id)
	clip_labels.erase(clip_id)


## Muat semua klip kustom tersimpan yang cocok dengan rig karakter ini. Mengembalikan jumlah klip yang dimuat.
## Klip rusak dilewati (dicatat di PoseStore.scan_errors). Hanya rig Fati-X.
func load_custom_clips() -> int:
	var rig := rig_name()
	if rig == "" or anim_player == null:
		return 0
	for id in clip_labels.keys():
		remove_custom_clip(id)
	var loaded := 0
	var mixes: Array = []
	for info in PoseStore.list_clips(rig):
		var r := PoseStore.load_clip(info["id"])
		if not r["ok"]:
			continue
		var doc: Dictionary = r["clip"]
		if str(doc.get("kind", "")) == "mix":
			mixes.append([info["id"], doc])
			continue
		if add_custom_clip(info["id"], str(doc["name"]), CustomClip.bake(doc)):
			loaded += 1
	# Campuran bergantung pada klip lain (bahkan campuran lain), jadi dimuat belakangan dan diulang selama ada kemajuan.
	var progress := true
	while progress and not mixes.is_empty():
		progress = false
		for pair in mixes.duplicate():
			var d: Dictionary = pair[1]
			if anim_player.has_animation(str(d["a"])) and anim_player.has_animation(str(d["b"])):
				var m := ClipMixer.mix(rig, anim_player.get_animation(str(d["a"])), anim_player.get_animation(str(d["b"])), str(d["mask"]))
				mixes.erase(pair)
				progress = true
				if m != null and add_custom_clip(pair[0], str(d["name"]), m):
					loaded += 1
	return loaded


func is_animation_playing() -> bool:
	return anim_player != null and anim_player.is_playing()


## Jeda/lanjut animasi yang sedang aktif.
func set_animation_paused(paused: bool) -> void:
	if anim_player == null:
		return
	if paused:
		anim_player.pause()
	elif current_animation != "" and not anim_player.is_playing():
		anim_player.play(current_animation)


func stop_animation() -> void:
	if anim_player != null:
		anim_player.stop()
		current_animation = ""
		if skeleton != null:
			skeleton.reset_bone_poses()


# ------------------------------------------------------------------ skeleton

func has_skeleton() -> bool:
	return skeleton != null and skeleton.get_bone_count() > 0


func bone_names() -> Array[String]:
	var out: Array[String] = []
	if skeleton != null:
		for i in skeleton.get_bone_count():
			out.append(skeleton.get_bone_name(i))
	return out


func set_skeleton_visible(v: bool) -> void:
	if not has_skeleton():
		return
	if v and _overlay == null:
		var ov := SkeletonOverlay.new()
		ov.bind(skeleton, _marker_size())
		_overlay = ov
	if _overlay != null:
		_overlay.visible = v


func is_skeleton_visible() -> bool:
	return _overlay != null and _overlay.visible


func _marker_size() -> float:
	var h := get_aabb().size.y
	return clampf(h * 0.012, 0.004, 0.05)


# ------------------------------------------------------------------ geometri

## Kotak batas lokal (ruang objek), diperlebar sedikit agar mencakup pose animasi.
func get_aabb() -> AABB:
	if not _aabb_valid:
		_aabb_cache = _compute_aabb()
		_aabb_valid = true
	return _aabb_cache


func invalidate_bounds() -> void:
	_aabb_valid = false


func _compute_aabb() -> AABB:
	var merged := AABB()
	var first := true
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m == _overlay:
			continue
		var box := GlbImporter.relative_transform(m, self) * m.get_aabb()
		if first:
			merged = box
			first = false
		else:
			merged = merged.merge(box)
	if first:
		return AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 1.8, 0.6))
	return merged.grow(maxf(merged.size.length() * (0.05 if model_root != null else 0.02), 0.005))


func ray_hit_distance(origin: Vector3, dir: Vector3) -> float:
	if not is_inside_tree() or not visible:
		return -1.0
	var inv := global_transform.affine_inverse()
	var o: Vector3 = inv * origin
	var d: Vector3 = inv.basis * dir
	if d.is_zero_approx():
		return -1.0
	var hit = get_aabb().intersects_ray(o, d)
	if hit == null:
		return -1.0
	return origin.distance_to(global_transform * (hit as Vector3))
