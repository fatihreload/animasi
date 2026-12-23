extends MeshInstance3D
## Tampilan kerangka (skeleton) di atas model: garis antar sendi + tanda di tiap sendi.
## Dipasang sebagai anak Skeleton3D sehingga ikut transformasinya; diperbarui tiap frame mengikuti pose animasi.

const LINE_COLOR := Color("7aa2ff")
const JOINT_COLOR := Color("ffd166")

var _skeleton: Skeleton3D
var _imm := ImmediateMesh.new()
var _marker := 0.02


func _init() -> void:
	name = "SkeletonOverlay"
	mesh = _imm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mat.render_priority = 10
	material_override = mat
	# Tanpa AABB kustom, pemotongan frustum memakai mesh kosong; beri batas lebar.
	extra_cull_margin = 16384.0


## Pasang ke skeleton. `marker` = ukuran tanda sendi (m); dipilih dari tinggi model.
func bind(skeleton: Skeleton3D, marker: float = 0.02) -> void:
	_skeleton = skeleton
	_marker = marker
	if get_parent() != skeleton:
		if get_parent() != null:
			get_parent().remove_child(self)
		skeleton.add_child(self)
	_rebuild()


func _process(_delta: float) -> void:
	if visible and _skeleton != null and is_instance_valid(_skeleton):
		_rebuild()


func _rebuild() -> void:
	_imm.clear_surfaces()
	if _skeleton == null:
		return
	var n := _skeleton.get_bone_count()
	if n == 0:
		return
	var origins: Array[Vector3] = []
	origins.resize(n)
	for i in n:
		origins[i] = _skeleton.get_bone_global_pose(i).origin
	_imm.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in n:
		var p := _skeleton.get_bone_parent(i)
		if p >= 0:
			_imm.surface_set_color(LINE_COLOR)
			_imm.surface_add_vertex(origins[p])
			_imm.surface_set_color(LINE_COLOR)
			_imm.surface_add_vertex(origins[i])
		var o := origins[i]
		var m := _marker
		for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_imm.surface_set_color(JOINT_COLOR)
			_imm.surface_add_vertex(o - axis * m)
			_imm.surface_set_color(JOINT_COLOR)
			_imm.surface_add_vertex(o + axis * m)
	_imm.surface_end()
