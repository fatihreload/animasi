extends Camera3D
## Kamera orbit untuk viewport editor.
## Posisi kamera dihitung dari target + yaw + pitch + jarak, sehingga tidak ada
## masalah gimbal pada tampilan atas (pitch 90 derajat).

signal view_changed

const PITCH_MIN := -90.0
const PITCH_MAX := 90.0
const DIST_MIN := 0.5
const DIST_MAX := 120.0
const ORBIT_SPEED := 0.3  # derajat per piksel

const VIEW_PRESETS := {
	"Persp": {"yaw": 35.0, "pitch": 22.0, "ortho": false},
	"Front": {"yaw": 0.0, "pitch": 0.0, "ortho": true},
	"Side": {"yaw": 90.0, "pitch": 0.0, "ortho": true},
	"Top": {"yaw": 0.0, "pitch": 90.0, "ortho": true},
}

var target := Vector3(0, 0.6, 0)
var yaw_deg := 35.0
var pitch_deg := 22.0
var distance := 8.0
var view_name := "Persp"


func _ready() -> void:
	near = 0.05
	far = 500.0
	fov = 50.0
	keep_aspect = Camera3D.KEEP_HEIGHT
	current = true
	_apply()


## Putar kamera mengelilingi target. `delta_px` = gerakan jari/mouse dalam piksel.
func orbit(delta_px: Vector2) -> void:
	yaw_deg = wrapf(yaw_deg - delta_px.x * ORBIT_SPEED, -180.0, 180.0)
	pitch_deg = clampf(pitch_deg + delta_px.y * ORBIT_SPEED, -89.9, 89.9)
	view_name = "User"
	_apply()


## Geser target di bidang layar. `view_height_px` = tinggi viewport dalam piksel.
func pan(delta_px: Vector2, view_height_px: float) -> void:
	var units_per_px := _world_units_per_pixel(view_height_px)
	target += -global_transform.basis.x * delta_px.x * units_per_px
	target += global_transform.basis.y * delta_px.y * units_per_px
	_apply()


## factor < 1 mendekat, factor > 1 menjauh.
func zoom(factor: float) -> void:
	distance = clampf(distance * factor, DIST_MIN, DIST_MAX)
	_apply()


func set_view(preset: String) -> void:
	if not VIEW_PRESETS.has(preset):
		push_warning("OrbitCamera: preset tidak dikenal: %s" % preset)
		return
	var p: Dictionary = VIEW_PRESETS[preset]
	yaw_deg = p["yaw"]
	pitch_deg = p["pitch"]
	projection = Camera3D.PROJECTION_ORTHOGONAL if p["ortho"] else Camera3D.PROJECTION_PERSPECTIVE
	view_name = preset
	_apply()


func set_orthographic(enabled: bool) -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL if enabled else Camera3D.PROJECTION_PERSPECTIVE
	_apply()


func is_orthographic() -> bool:
	return projection == Camera3D.PROJECTION_ORTHOGONAL


func focus_on(point: Vector3) -> void:
	target = point
	_apply()


func _world_units_per_pixel(view_height_px: float) -> float:
	var h := maxf(view_height_px, 1.0)
	if is_orthographic():
		return size / h
	return 2.0 * distance * tan(deg_to_rad(fov * 0.5)) / h


func _apply() -> void:
	pitch_deg = clampf(pitch_deg, PITCH_MIN, PITCH_MAX)
	distance = clampf(distance, DIST_MIN, DIST_MAX)
	var basis_ := Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch_deg))
	transform = Transform3D(basis_, target + basis_.z * distance)
	if is_orthographic():
		size = 2.0 * distance * tan(deg_to_rad(fov * 0.5))
	view_changed.emit()
