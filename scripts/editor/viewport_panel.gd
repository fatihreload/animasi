extends Control
## Panel viewport 3D. Merender dunia 3D ke SubViewport (resolusi mengikuti kualitas
## grafis) dan menerjemahkan gesture sentuh menjadi kontrol kamera dan seleksi.
##
## Gesture:
##   1 jari geser  -> orbit
##   2 jari        -> cubit = zoom, geser bersama = pan
##   ketuk         -> pilih objek (ketuk area kosong = batal pilih)
## Desktop (pengujian): scroll = zoom, klik kanan geser = orbit, klik tengah geser = pan.

const StageScene = preload("res://scripts/editor/stage_scene.gd")
const OrbitCamera = preload("res://scripts/editor/orbit_camera.gd")
const AppTheme = preload("res://scripts/ui/app_theme.gd")

const TAP_MAX_MOVE := 14.0  # satuan UI
const TAP_MAX_MS := 350
const RENDER_SCALE: Array[float] = [0.6, 0.85, 1.0]
const MSAA_BY_QUALITY: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]

var stage: Node3D
var cam: Camera3D
## false = ketukan tidak memilih objek (dipakai panel pratinjau karakter).
var selection_enabled := true
## false = sumbu kecil dan label tampilan di pojok tidak digambar.
var overlay_enabled := true:
	set(v):
		overlay_enabled = v
		if _overlay != null:
			_overlay.queue_redraw()

## Alat interaktif opsional (mis. gizmo pose). Antarmuka: try_grab(pos)->bool, drag_to(pos), release(),
## draw_overlay(canvas), dan sinyal redraw_requested. Bila try_grab mengembalikan true, geseran jari
## dikirim ke alat (bukan memutar kamera).
var tool: Object = null:
	set(v):
		if tool != null and is_instance_valid(tool) and tool.has_signal("redraw_requested") and tool.redraw_requested.is_connected(_on_tool_redraw):
			tool.redraw_requested.disconnect(_on_tool_redraw)
		_cancel_tool_drag()
		tool = v
		if tool != null and tool.has_signal("redraw_requested"):
			tool.redraw_requested.connect(_on_tool_redraw)
		if _overlay != null:
			_overlay.queue_redraw()

var _vp: SubViewport
var _tex: TextureRect
var _overlay: Control

var _touches := {}  # index jari -> posisi lokal (satuan UI)
var _tap_start := Vector2.ZERO
var _tap_time := 0
var _tap_valid := false
var _pinch_dist := 0.0
var _pinch_mid := Vector2.ZERO
var _tool_dragging := false
var _tool_touch := -1


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.name = "Viewport3D"
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	_vp.gui_disable_input = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	stage = StageScene.new()
	stage.name = "Stage"
	_vp.add_child(stage)

	cam = OrbitCamera.new()
	cam.name = "OrbitCamera"
	_vp.add_child(cam)

	_tex = TextureRect.new()
	_tex.name = "ViewportTexture"
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.texture = _vp.get_texture()
	add_child(_tex)

	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	resized.connect(_update_viewport_size)
	cam.view_changed.connect(_overlay.queue_redraw)
	Settings.changed.connect(_on_settings_changed)
	_update_viewport_size()


# ------------------------------------------------------------ API

func set_view(preset: String) -> void:
	cam.set_view(preset)


func set_orthographic(enabled: bool) -> void:
	cam.set_orthographic(enabled)


func focus_selected() -> void:
	if stage.selected != null:
		# Pusat kotak batas (bukan titik pijakan) agar karakter tinggi terpusat di layar.
		var bb: AABB = stage.selected.get_aabb()
		cam.focus_on(stage.selected.global_transform * bb.get_center())
	else:
		cam.focus_on(Vector3(0, 0.6, 0))


## Titik di lantai tepat di bawah target kamera; dipakai untuk menaruh objek baru.
func spawn_point() -> Vector3:
	return Vector3(cam.target.x, 0.0, cam.target.z)


func viewport_pixel_size() -> Vector2i:
	return _vp.size


## Ray dunia dari posisi lokal panel (satuan UI).
func ray_from_local(pos: Vector2) -> Dictionary:
	var p := pos
	if size.x > 0.0 and size.y > 0.0:
		p = Vector2(pos.x * float(_vp.size.x) / size.x, pos.y * float(_vp.size.y) / size.y)
	return {"origin": cam.project_ray_origin(p), "dir": cam.project_ray_normal(p)}


## Posisi dunia -> koordinat lokal panel (satuan UI). Mengembalikan Vector2(INF, INF) bila di belakang kamera.
func world_to_local(p: Vector3) -> Vector2:
	if cam.is_position_behind(p):
		return Vector2(INF, INF)
	var px := cam.unproject_position(p)
	if _vp.size.x <= 0 or _vp.size.y <= 0:
		return px
	return Vector2(px.x * size.x / float(_vp.size.x), px.y * size.y / float(_vp.size.y))


# ------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				cam.zoom(0.9)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cam.zoom(1.1)
		if event.button_index == MOUSE_BUTTON_LEFT and tool != null and event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.pressed:
				_tool_touch = -2
				_tool_dragging = tool.try_grab(event.position)
			elif _tool_dragging:
				_tool_dragging = false
				tool.release()
	elif event is InputEventMouseMotion:
		if _tool_dragging and _tool_touch == -2 and event.device != InputEvent.DEVICE_ID_EMULATION and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			tool.drag_to(event.position)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			cam.orbit(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			cam.pan(event.relative, size.y)
	elif event is InputEventMagnifyGesture:
		cam.zoom(1.0 / maxf(event.factor, 0.01))


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_tap_start = e.position
			_tap_time = Time.get_ticks_msec()
			_tap_valid = true
			# Alat (gizmo pose) mendapat kesempatan pertama menangkap sentuhan satu jari.
			if tool != null and tool.try_grab(e.position):
				_tool_dragging = true
				_tool_touch = e.index
				_tap_valid = false
		else:
			_cancel_tool_drag()
			_tap_valid = false
		_pinch_dist = 0.0
	else:
		if _tool_dragging and e.index == _tool_touch:
			_touches.erase(e.index)
			_cancel_tool_drag()
			_tap_valid = false
			return
		var was_single := _touches.size() == 1
		_touches.erase(e.index)
		var quick := Time.get_ticks_msec() - _tap_time <= TAP_MAX_MS
		if was_single and _tap_valid and quick and e.position.distance_to(_tap_start) <= TAP_MAX_MOVE:
			_handle_tap(e.position)
		_tap_valid = false
		_pinch_dist = 0.0


func _on_drag(e: InputEventScreenDrag) -> void:
	_touches[e.index] = e.position
	if _tool_dragging and e.index == _tool_touch:
		tool.drag_to(e.position)
		return
	if _touches.size() == 1:
		if _tap_valid and e.position.distance_to(_tap_start) > TAP_MAX_MOVE:
			_tap_valid = false
		if not _tap_valid:
			cam.orbit(e.relative)
		return
	var keys := _touches.keys()
	var a: Vector2 = _touches[keys[0]]
	var b: Vector2 = _touches[keys[1]]
	var dist := a.distance_to(b)
	var mid := (a + b) * 0.5
	if _pinch_dist > 0.0:
		if dist > 1.0:
			cam.zoom(_pinch_dist / dist)
		cam.pan(mid - _pinch_mid, size.y)
	_pinch_dist = dist
	_pinch_mid = mid


func _cancel_tool_drag() -> void:
	if _tool_dragging and tool != null and is_instance_valid(tool):
		tool.release()
	_tool_dragging = false
	_tool_touch = -1


func _on_tool_redraw() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _handle_tap(pos: Vector2) -> void:
	if not selection_enabled:
		return
	var ray := ray_from_local(pos)
	stage.select(stage.pick(ray["origin"], ray["dir"]))


# ------------------------------------------------------------ tampilan

func _on_settings_changed(key: String) -> void:
	if key == "graphics_quality" or key == "ui_scale":
		_update_viewport_size()


func _update_viewport_size() -> void:
	if _vp == null:
		return
	var q: int = Settings.graphics_quality
	var factor := get_window().content_scale_factor * RENDER_SCALE[q]
	var px := Vector2i((size * factor).round())
	_vp.size = Vector2i(maxi(px.x, 16), maxi(px.y, 16))
	_vp.msaa_3d = MSAA_BY_QUALITY[q] as Viewport.MSAA
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	if cam == null:
		return
	if tool != null and is_instance_valid(tool):
		tool.draw_overlay(_overlay)
	if not overlay_enabled:
		return
	var font := get_theme_default_font()
	var center := Vector2(58, 64)
	var length := 32.0
	var b := cam.global_transform.basis

	var axes := [
		{"dir": Vector3.RIGHT, "color": Color("ff5566"), "label": "X"},
		{"dir": Vector3.UP, "color": Color("5be37d"), "label": "Y"},
		{"dir": Vector3.BACK, "color": Color("4d8dff"), "label": "Z"},
	]
	# Gambar sumbu yang jauh dari kamera lebih dulu.
	axes.sort_custom(func(p, q): return (p["dir"] as Vector3).dot(b.z) < (q["dir"] as Vector3).dot(b.z))
	_overlay.draw_circle(center, length + 12.0, Color(0, 0, 0, 0.28))
	for ax in axes:
		var d: Vector3 = ax["dir"]
		var tip := center + Vector2(d.dot(b.x), -d.dot(b.y)) * length
		var col: Color = ax["color"]
		_overlay.draw_line(center, tip, col, 3.0, true)
		_overlay.draw_circle(tip, 9.0, col)
		_overlay.draw_string(font, tip + Vector2(-5, 5), ax["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.08, 0.09, 0.1))

	_overlay.draw_string(font, Vector2(16, 128), view_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AppTheme.SUBTEXT)


## Teks status tampilan, misalnya "Perspektif", "Atas · Ortografis", atau "Bebas · Perspektif".
func view_label() -> String:
	var names := {"Persp": "Perspektif", "Front": "Depan", "Side": "Samping", "Top": "Atas", "User": "Bebas"}
	var text: String = names.get(cam.view_name, cam.view_name)
	if cam.is_orthographic():
		text += " · Ortografis"
	elif cam.view_name != "Persp":
		text += " · Perspektif"
	return text
