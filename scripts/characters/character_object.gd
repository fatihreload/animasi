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

## Nama animasi yang bisa dipilih pengguna (tanpa "RESET").
func animation_names() -> Array[String]:
	var out: Array[String] = []
	if anim_player == null:
		return out
	for n in anim_player.get_animation_list():
		if String(n) != "RESET":
			out.append(String(n))
	return out


func animation_label(anim_name: String) -> String:
	if BasicAnimations.LABELS.has(anim_name):
		return BasicAnimations.LABELS[anim_name]
	var base := anim_name.get_file()
	return base.capitalize() if base.to_lower() == base else base


func play_animation(anim_name: String) -> bool:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return false
	var a := anim_player.get_animation(anim_name)
	if a != null and a.loop_mode == Animation.LOOP_NONE and not BasicAnimations.LABELS.has(anim_name):
		a.loop_mode = Animation.LOOP_LINEAR  # pratinjau berulang agar terlihat terus
	anim_player.play(anim_name)
	current_animation = anim_name
	animation_changed.emit(anim_name)
	return true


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
