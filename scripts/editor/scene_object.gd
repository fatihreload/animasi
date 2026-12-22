extends MeshInstance3D
## Objek 3D dasar yang bisa dipilih dan diedit di viewport.

const TYPES: Dictionary = {
	"cube": "Kubus",
	"sphere": "Bola",
	"cylinder": "Silinder",
	"cone": "Kerucut",
	"capsule": "Kapsul",
	"torus": "Torus",
	"plane": "Bidang",
}

var object_type: String = "cube"
var display_name: String = "Kubus"

## Cache segitiga per tipe mesh (posisi lokal), dipakai bersama semua objek bertipe sama.
## Dihitung di CPU dari PrimitiveMesh, jadi tidak bergantung pada data di GPU.
static var _tri_cache: Dictionary = {}

var _material: StandardMaterial3D
var _tris: PackedVector3Array  # tiga titik berurutan = satu segitiga


## Buat mesh + material sesuai tipe. Panggil sekali setelah `.new()`.
func setup(type: String, color: Color = Color("8aa4ff")) -> bool:
	if not TYPES.has(type):
		push_error("SceneObject: tipe tidak dikenal: %s" % type)
		return false
	object_type = type
	display_name = TYPES[type]
	mesh = _make_mesh(type)
	_tris = _triangles_for(type, mesh)
	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.roughness = 0.55
	_material.metallic = 0.0
	if type == "plane":
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material
	return true


func get_color() -> Color:
	return _material.albedo_color


func set_color(c: Color) -> void:
	_material.albedo_color = c
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED


func get_roughness() -> float:
	return _material.roughness


func set_roughness(v: float) -> void:
	_material.roughness = clampf(v, 0.0, 1.0)


func get_metallic() -> float:
	return _material.metallic


func set_metallic(v: float) -> void:
	_material.metallic = clampf(v, 0.0, 1.0)


## Salin tampilan (warna, kekasaran, metalik) dari objek lain.
func copy_look_from(other: Node) -> void:
	set_color(other.get_color())
	set_roughness(other.get_roughness())
	set_metallic(other.get_metallic())


## Jarak (satuan dunia) dari origin ke titik tabrak terdekat ray pada mesh, atau -1.0 jika meleset.
## Ray diuji di ruang lokal objek: AABB dulu (murah), baru segitiga satu per satu.
func ray_hit_distance(origin: Vector3, dir: Vector3) -> float:
	if _tris.is_empty() or not is_inside_tree() or not visible:
		return -1.0
	var inv := global_transform.affine_inverse()
	var o: Vector3 = inv * origin
	var d: Vector3 = inv.basis * dir
	if d.is_zero_approx():
		return -1.0
	if get_aabb().intersects_ray(o, d) == null:
		return -1.0
	var best_t := INF
	var i := 0
	var n := _tris.size()
	while i < n:
		var hit = Geometry3D.ray_intersects_triangle(o, d, _tris[i], _tris[i + 1], _tris[i + 2])
		if hit != null:
			var t := o.distance_squared_to(hit as Vector3)
			if t < best_t:
				best_t = t
		i += 3
	if best_t == INF:
		return -1.0
	# Hitung jarak dunia dari titik tabrak terdekat (bukan jarak lokal, karena skala bisa tidak seragam).
	var local_hit := o + d.normalized() * sqrt(best_t)
	return origin.distance_to(global_transform * local_hit)


static func _triangles_for(type: String, m: Mesh) -> PackedVector3Array:
	if _tri_cache.has(type):
		return _tri_cache[type]
	var out := PackedVector3Array()
	var arrays: Array = (m as PrimitiveMesh).get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() >= 3:
		var ia: PackedInt32Array = idx
		out.resize(ia.size())
		for k in ia.size():
			out[k] = verts[ia[k]]
	else:
		out = verts.duplicate()
	_tri_cache[type] = out
	return out


static func _make_mesh(type: String) -> Mesh:
	match type:
		"sphere":
			var m := SphereMesh.new()
			m.radius = 0.5
			m.height = 1.0
			m.radial_segments = 32
			m.rings = 16
			return m
		"cylinder":
			var m := CylinderMesh.new()
			m.top_radius = 0.5
			m.bottom_radius = 0.5
			m.height = 1.0
			m.radial_segments = 32
			return m
		"cone":
			var m := CylinderMesh.new()
			m.top_radius = 0.0
			m.bottom_radius = 0.5
			m.height = 1.0
			m.radial_segments = 32
			return m
		"capsule":
			var m := CapsuleMesh.new()
			m.radius = 0.3
			m.height = 1.2
			m.radial_segments = 24
			m.rings = 8
			return m
		"torus":
			var m := TorusMesh.new()
			m.inner_radius = 0.22
			m.outer_radius = 0.5
			m.rings = 32
			m.ring_segments = 16
			return m
		"plane":
			var m := PlaneMesh.new()
			m.size = Vector2(2, 2)
			return m
		_:
			var m := BoxMesh.new()
			m.size = Vector3.ONE
			return m
