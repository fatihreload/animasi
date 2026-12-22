extends MeshInstance3D
## Grid lantai dan sumbu XYZ. X = merah, Y = hijau, Z = biru.

const HALF := 20
const MAJOR_EVERY := 5
const Y_AXIS_LENGTH := 4.0

const MINOR_COLOR := Color(1, 1, 1, 0.07)
const MAJOR_COLOR := Color(1, 1, 1, 0.16)
const X_POS := Color("ff5566")
const X_NEG := Color(1.0, 0.33, 0.4, 0.28)
const Z_POS := Color("4d8dff")
const Z_NEG := Color(0.3, 0.55, 1.0, 0.28)
const Y_POS := Color("5be37d")


func _ready() -> void:
	mesh = _build_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_receive_shadows = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()

	for i in range(-HALF, HALF + 1):
		if i == 0:
			continue
		var c := MAJOR_COLOR if i % MAJOR_EVERY == 0 else MINOR_COLOR
		_line(verts, cols, Vector3(-HALF, 0, i), Vector3(HALF, 0, i), c)
		_line(verts, cols, Vector3(i, 0, -HALF), Vector3(i, 0, HALF), c)

	# Sumbu: separuh positif terang, separuh negatif redup.
	_line(verts, cols, Vector3.ZERO, Vector3(HALF, 0, 0), X_POS)
	_line(verts, cols, Vector3(-HALF, 0, 0), Vector3.ZERO, X_NEG)
	_line(verts, cols, Vector3.ZERO, Vector3(0, 0, HALF), Z_POS)
	_line(verts, cols, Vector3(0, 0, -HALF), Vector3.ZERO, Z_NEG)
	_line(verts, cols, Vector3.ZERO, Vector3(0, Y_AXIS_LENGTH, 0), Y_POS)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return m


func _line(verts: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3, c: Color) -> void:
	verts.append(a)
	verts.append(b)
	cols.append(c)
	cols.append(c)
