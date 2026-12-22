extends Node3D
## Dunia 3D editor: lantai, grid, cahaya, lingkungan, daftar objek, dan seleksi.

const SceneObject = preload("res://scripts/editor/scene_object.gd")
const GridAxes = preload("res://scripts/editor/grid_axes.gd")

signal selection_changed(obj)
signal objects_changed

const PALETTE: Array[Color] = [
	Color("8aa4ff"), Color("ff9f6b"), Color("6be3a4"), Color("e58bff"), Color("ffd166"),
]
const SELECTION_COLOR := Color("ffb020")

var objects: Array = []
var selected = null  # SceneObject atau null

var _sun: DirectionalLight3D
var _grid: MeshInstance3D
var _sel_box: MeshInstance3D
var _color_index := 0


func _ready() -> void:
	_build_environment()
	_build_light()
	_build_ground()
	_grid = GridAxes.new()
	_grid.name = "Grid"
	add_child(_grid)
	_build_selection_box()
	apply_quality()
	set_grid_visible(Settings.show_grid)
	Settings.changed.connect(_on_settings_changed)


func _process(_delta: float) -> void:
	_update_selection_box()


# ---------------------------------------------------------------- objek

func add_object(type: String, at: Vector3 = Vector3.ZERO):
	var obj := SceneObject.new()
	if not obj.setup(type, _next_color()):
		obj.free()
		return null
	obj.display_name = _unique_name(obj.display_name)
	obj.name = _node_name(obj.display_name)
	add_child(obj)
	var bb := obj.get_aabb()
	var lift := 0.01 if type == "plane" else -bb.position.y
	obj.position = Vector3(at.x, at.y + lift, at.z)
	objects.append(obj)
	objects_changed.emit()
	select(obj)
	return obj


func duplicate_selected():
	if selected == null:
		return null
	var src = selected
	var obj := SceneObject.new()
	if not obj.setup(src.object_type, src.get_color()):
		obj.free()
		return null
	obj.copy_look_from(src)
	obj.display_name = _unique_name(SceneObject.TYPES[src.object_type])
	obj.name = _node_name(obj.display_name)
	add_child(obj)
	obj.transform = src.transform
	obj.position += Vector3(0.6, 0.0, 0.6)
	objects.append(obj)
	objects_changed.emit()
	select(obj)
	return obj


func delete_selected() -> void:
	if selected == null:
		return
	var obj = selected
	objects.erase(obj)
	select(null)
	remove_child(obj)
	obj.queue_free()
	objects_changed.emit()


func rename_object(obj, new_name: String) -> void:
	var clean := new_name.strip_edges()
	if clean.is_empty() or clean == obj.display_name:
		return
	obj.display_name = _unique_name(clean, obj)
	obj.name = _node_name(obj.display_name)
	objects_changed.emit()


func select(obj) -> void:
	if obj == selected:
		return
	selected = obj
	selection_changed.emit(obj)


## Objek terdekat yang terkena ray, atau null.
func pick(origin: Vector3, dir: Vector3):
	var best = null
	var best_d := INF
	for o in objects:
		var d: float = o.ray_hit_distance(origin, dir)
		if d >= 0.0 and d < best_d:
			best_d = d
			best = o
	return best


# ------------------------------------------------------------ tampilan

func set_grid_visible(v: bool) -> void:
	if _grid:
		_grid.visible = v


func apply_quality() -> void:
	var q: int = Settings.graphics_quality
	_sun.shadow_enabled = q >= 1
	_sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_ORTHOGONAL if q <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	)
	RenderingServer.directional_shadow_atlas_set_size(2048 if q <= 1 else 4096, true)


func _on_settings_changed(key: String) -> void:
	if key == "graphics_quality":
		apply_quality()


# ------------------------------------------------------------ internal

func _next_color() -> Color:
	var c := PALETTE[_color_index % PALETTE.size()]
	_color_index += 1
	return c


func _unique_name(base: String, ignore = null) -> String:
	var taken := {}
	for o in objects:
		if o != ignore:
			taken[o.display_name] = true
	if not taken.has(base):
		return base
	var i := 1
	while taken.has("%s.%03d" % [base, i]):
		i += 1
	return "%s.%03d" % [base, i]


## Nama node Godot tidak boleh memuat '.', '@', ':', '/' atau '%'.
func _node_name(display: String) -> String:
	var n := display
	for ch in [".", "@", ":", "/", "%", "\""]:
		n = n.replace(ch, "_")
	return n


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1a1d24")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a93a8")
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _build_light() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	_sun.light_energy = 0.8
	_sun.directional_shadow_max_distance = 30.0
	_sun.shadow_bias = 0.05
	add_child(_sun)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("20242c")
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	ground.material_override = mat
	ground.position = Vector3(0, -0.004, 0)
	add_child(ground)


func _build_selection_box() -> void:
	var v := PackedVector3Array()
	var corners: Array[Vector3] = []
	for x in [-0.5, 0.5]:
		for y in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				corners.append(Vector3(x, y, z))
	for i in corners.size():
		for j in range(i + 1, corners.size()):
			# Dua sudut membentuk sisi kotak jika hanya satu koordinat yang berbeda.
			var diff := 0
			if not is_equal_approx(corners[i].x, corners[j].x):
				diff += 1
			if not is_equal_approx(corners[i].y, corners[j].y):
				diff += 1
			if not is_equal_approx(corners[i].z, corners[j].z):
				diff += 1
			if diff == 1:
				v.append(corners[i])
				v.append(corners[j])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = SELECTION_COLOR
	mat.no_depth_test = true
	_sel_box = MeshInstance3D.new()
	_sel_box.name = "SelectionBox"
	_sel_box.mesh = m
	_sel_box.material_override = mat
	_sel_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sel_box.visible = false
	add_child(_sel_box)


func _update_selection_box() -> void:
	if selected == null or not is_instance_valid(selected):
		_sel_box.visible = false
		return
	var bb: AABB = selected.get_aabb()
	var size := bb.size.max(Vector3.ONE * 0.02)
	_sel_box.visible = true
	_sel_box.global_transform = selected.global_transform * Transform3D(Basis.from_scale(size), bb.get_center())
