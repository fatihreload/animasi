extends "res://scripts/ui/pages/page_base.gd"
## Halaman editor 3D: toolbar atas, viewport di tengah, panel properti yang bisa dibuka/tutup.
## Landscape: panel properti di kanan. Portrait: panel properti sebagai lembar di bawah.

const ViewportPanel = preload("res://scripts/editor/viewport_panel.gd")
const PropertiesPanel = preload("res://scripts/ui/properties_panel.gd")
const SceneObject = preload("res://scripts/editor/scene_object.gd")
const CharacterPicker = preload("res://scripts/ui/character_picker.gd")
const PosePanel = preload("res://scripts/ui/pose_panel.gd")
const PoseSession = preload("res://scripts/pose/pose_session.gd")
const PoseGizmo = preload("res://scripts/pose/pose_gizmo.gd")

const VIEWS: Array[String] = ["Persp", "Front", "Side", "Top"]
const VIEW_LABELS := {"Persp": "Perspektif", "Front": "Depan", "Side": "Samping", "Top": "Atas"}
const ID_ORTHO := 10
const ID_GRID := 11
const ID_FOCUS := 12
const ID_ADD_CHARACTER := 100
const NARROW_WIDTH := 560.0  # di bawah ini nama proyek disembunyikan agar toolbar muat

var _project_name := ""
var _root_margin: MarginContainer
var _body: Control
var _vp: Control
var _props: Control
var _hint: Label
var _props_open := false
var _toolbar: Control
var _name_label: Label
var _view_popup: PopupMenu
var _props_btn: Button
var _exit_dialog: ConfirmationDialog
var _picker: PanelContainer
var _error_dialog: AcceptDialog
var _pose_panel: PanelContainer
var _pose_session
var _pose_gizmo
var _pose_char: Node3D


func _ready() -> void:
	_project_name = str(args.get("project_name", "Proyek Tanpa Judul"))
	var vs := get_viewport_rect().size
	_props_open = vs.x >= vs.y  # Landscape: panel properti terbuka secara bawaan.

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root_margin)
	var ins := Settings.safe_insets()
	_root_margin.add_theme_constant_override("margin_left", int(ins["left"]))
	_root_margin.add_theme_constant_override("margin_right", int(ins["right"]))
	_root_margin.add_theme_constant_override("margin_top", int(ins["top"]))
	_root_margin.add_theme_constant_override("margin_bottom", int(ins["bottom"]))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_root_margin.add_child(root)

	_body = Control.new()
	_body.name = "Body"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	root.add_child(_build_toolbar())
	root.add_child(_body)

	_vp = ViewportPanel.new()
	_vp.name = "ViewportPanel"
	_body.add_child(_vp)

	_hint = Label.new()
	_hint.text = "Scene kosong\nTambahkan karakter atau objek lewat menu  + Objek"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.theme_type_variation = "SubtleLabel"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_hint)

	_props = PropertiesPanel.new()
	_props.name = "PropertiesPanel"
	_body.add_child(_props)
	_props.setup(_vp.stage)
	_props.close_requested.connect(func(): _set_props_open(false))
	_props.pose_mode_requested.connect(enter_pose_mode)

	_picker = CharacterPicker.new()
	_picker.visible = false
	_body.add_child(_picker)
	_picker.entry_chosen.connect(_on_character_chosen)
	_picker.closed.connect(_layout)

	_error_dialog = AcceptDialog.new()
	_error_dialog.title = "Tidak bisa menambahkan"
	_error_dialog.ok_button_text = "Mengerti"
	add_child(_error_dialog)

	_exit_dialog = ConfirmationDialog.new()
	_exit_dialog.title = "Keluar dari editor?"
	_exit_dialog.dialog_text = (
		"Penyimpanan proyek baru hadir di Stage 5, jadi objek yang sudah Anda buat akan hilang jika keluar sekarang."
	)
	_exit_dialog.ok_button_text = "Keluar"
	_exit_dialog.cancel_button_text = "Tetap di editor"
	_exit_dialog.confirmed.connect(func(): navigate.emit("home", {}))
	add_child(_exit_dialog)

	_vp.stage.objects_changed.connect(_update_hint)
	_vp.stage.objects_changed.connect(_check_pose_character)
	_vp.cam.view_changed.connect(_sync_view_menu)
	_body.resized.connect(_layout)
	_update_hint()
	_sync_view_menu()
	_set_props_open(_props_open)
	_layout()

	# Datang dari halaman detail karakter: langsung taruh karakter di adegan.
	if args.get("character_entry") is Dictionary:
		if add_character_entry(args["character_entry"]) and str(args.get("play_clip", "")) != "" and _vp.stage.selected != null:
			_vp.stage.selected.play_animation(str(args["play_clip"]))
		_vp.focus_selected()


func on_back_requested() -> bool:
	if _picker != null and _picker.visible:
		_picker.close_picker()
		return true
	if is_pose_mode():
		exit_pose_mode()
		return true
	_request_exit()
	return true


# ------------------------------------------------------------ mode pose

func is_pose_mode() -> bool:
	return _pose_session != null


## Masuk Mode Pose untuk karakter terpilih (butuh skeleton). Mengembalikan true bila berhasil.
func enter_pose_mode() -> bool:
	var ch = _vp.stage.selected
	if is_pose_mode() or ch == null or ch.object_type != "character" or not ch.has_skeleton():
		return false
	_pose_session = PoseSession.new()
	if not _pose_session.start(ch):
		_pose_session = null
		return false
	_pose_char = ch
	_pose_panel = PosePanel.new()
	_pose_panel.name = "PosePanel"
	_body.add_child(_pose_panel)
	_pose_panel.setup(_pose_session, ch)
	_pose_panel.close_requested.connect(exit_pose_mode)
	_pose_panel.clips_changed.connect(_props.refresh_character)
	_pose_panel.preview_state_changed.connect(_on_pose_preview_state)
	_pose_gizmo = PoseGizmo.new(_vp, _pose_session)
	_vp.tool = _pose_gizmo
	_vp.selection_enabled = false
	if _picker != null and _picker.visible:
		_picker.close_picker()
	_props_open = true
	_set_props_open(true)
	_frame_pose_character()
	return true


## Bingkai karakter pada area viewport yang terlihat (di luar panel pose) agar titik sendi cukup besar untuk disentuh.
func _frame_pose_character() -> void:
	var ch = _pose_char
	if ch == null or not is_instance_valid(ch):
		return
	ch.invalidate_bounds()
	var bb: AABB = ch.get_aabb()
	var h := maxf(bb.size.y, 0.3)
	var wide := maxf(bb.size.x, bb.size.z)
	var vs: Vector2 = _vp.size
	var aspect := maxf(vs.x, 1.0) / maxf(vs.y, 1.0)
	var cam: Camera3D = _vp.cam
	var half_fov := tan(deg_to_rad(cam.fov * 0.5))
	var d_h := h * 1.25 / (2.0 * half_fov)
	var d_w := wide * 1.8 / (2.0 * half_fov * aspect)
	cam.distance = maxf(d_h, d_w)
	_vp.focus_selected()


func exit_pose_mode() -> void:
	if not is_pose_mode():
		return
	if _pose_panel != null:
		_pose_panel.shutdown()
	_vp.tool = null
	_vp.selection_enabled = true
	if _pose_session != null:
		_pose_session.finish()
	_pose_session = null
	_pose_gizmo = null
	_pose_char = null
	if _pose_panel != null:
		_body.remove_child(_pose_panel)
		_pose_panel.queue_free()
		_pose_panel = null
	_set_props_open(_props_open)
	_props.refresh_character()


func _on_pose_preview_state(on: bool) -> void:
	if _pose_gizmo != null:
		_pose_gizmo.enabled = not on


## Keluar dari Mode Pose bila karakternya dihapus dari adegan.
func _check_pose_character() -> void:
	if is_pose_mode() and (_pose_char == null or not is_instance_valid(_pose_char) or not _vp.stage.objects.has(_pose_char)):
		exit_pose_mode()


# ------------------------------------------------------------ toolbar

## Toolbar ringkas supaya semua kontrol utama terlihat di layar portrait ~360 satuan UI:
## [‹] [nama proyek] [+ Objek] [Tampilan ▾] [Properti]. View, ortografis, grid, dan fokus
## ada di menu Tampilan.
func _build_toolbar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "Toolbar"
	bar.theme_type_variation = "BarPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)

	var home := Button.new()
	home.name = "HomeButton"
	home.text = "‹"
	home.tooltip_text = "Kembali ke Home"
	home.theme_type_variation = "ToolButton"
	home.focus_mode = Control.FOCUS_NONE
	home.custom_minimum_size = Vector2(44, 0)
	home.pressed.connect(_request_exit)
	row.add_child(home)

	_name_label = Label.new()
	_name_label.text = _project_name
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.custom_minimum_size = Vector2(0, 0)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_name_label)

	var add := MenuButton.new()
	add.name = "AddObjectMenu"
	add.text = "+ Objek"
	add.flat = false  # MenuButton bawaannya datar; toolbar memakai tombol berkotak
	add.focus_mode = Control.FOCUS_NONE
	add.theme_type_variation = "ToolMenu"
	var add_popup := add.get_popup()
	add_popup.add_item("Karakter…", ID_ADD_CHARACTER)
	add_popup.add_separator()
	var idx := 0
	for type in SceneObject.TYPES:
		add_popup.add_item(SceneObject.TYPES[type], idx)
		idx += 1
	add_popup.id_pressed.connect(_on_add_object)
	row.add_child(add)

	var view := MenuButton.new()
	view.name = "ViewMenu"
	view.text = "Tampilan"
	view.flat = false
	view.focus_mode = Control.FOCUS_NONE
	view.theme_type_variation = "ToolMenu"
	_view_popup = view.get_popup()
	for i in VIEWS.size():
		_view_popup.add_radio_check_item(VIEW_LABELS[VIEWS[i]], i)
	_view_popup.add_separator()
	_view_popup.add_check_item("Ortografis", ID_ORTHO)
	_view_popup.add_check_item("Grid dan sumbu", ID_GRID)
	_view_popup.set_item_checked(_view_popup.get_item_index(ID_GRID), Settings.show_grid)
	_view_popup.add_separator()
	_view_popup.add_item("Fokus ke objek", ID_FOCUS)
	_view_popup.id_pressed.connect(_on_view_menu)
	row.add_child(view)

	_props_btn = Button.new()
	_props_btn.name = "PropertiesButton"
	_props_btn.text = "Properti"
	_props_btn.toggle_mode = true
	_props_btn.focus_mode = Control.FOCUS_NONE
	_props_btn.theme_type_variation = "ToolButton"
	_props_btn.toggled.connect(func(on: bool): _set_props_open(on))
	row.add_child(_props_btn)

	_toolbar = bar
	return bar


func _on_view_menu(id: int) -> void:
	if id >= 0 and id < VIEWS.size():
		_vp.set_view(VIEWS[id])
	elif id == ID_ORTHO:
		_vp.set_orthographic(not _vp.cam.is_orthographic())
	elif id == ID_GRID:
		var i := _view_popup.get_item_index(ID_GRID)
		var on := not _view_popup.is_item_checked(i)
		_view_popup.set_item_checked(i, on)
		_vp.stage.set_grid_visible(on)
	elif id == ID_FOCUS:
		_vp.focus_selected()


func _on_add_object(id: int) -> void:
	if id == ID_ADD_CHARACTER:
		open_character_picker()
		return
	var types: Array = SceneObject.TYPES.keys()
	if id < 0 or id >= types.size():
		return
	_vp.stage.add_object(types[id], _vp.spawn_point())


func open_character_picker() -> void:
	_picker.open_picker()
	_layout()


func _on_character_chosen(entry: Dictionary) -> void:
	if add_character_entry(entry):
		_picker.close_picker()
		_vp.focus_selected()


## Tambahkan karakter ke adegan; bila gagal tampilkan pesan. Return true jika berhasil.
func add_character_entry(entry: Dictionary) -> bool:
	var r: Dictionary = _vp.stage.add_character(entry, _vp.spawn_point())
	if not r["ok"]:
		_error_dialog.dialog_text = "Karakter \"%s\" gagal dimuat:\n%s" % [str(entry.get("name", "?")), str(r.get("error", "kesalahan tidak diketahui"))]
		_error_dialog.popup_centered()
		return false
	return true


func _request_exit() -> void:
	if _vp.stage.objects.is_empty():
		navigate.emit("home", {})
	else:
		_exit_dialog.popup_centered()


# ------------------------------------------------------------ layout

func _active_panel() -> Control:
	return _pose_panel if is_pose_mode() else _props


func _set_props_open(open: bool) -> void:
	_props_open = open
	_props.visible = open and not is_pose_mode()
	if _pose_panel != null:
		_pose_panel.visible = open and is_pose_mode()
	if _props_btn:
		_props_btn.set_pressed_no_signal(open)
	_layout()


func _layout() -> void:
	if _body == null or _vp == null:
		return
	var w := _body.size.x
	var h := _body.size.y
	if _name_label:
		_name_label.visible = w >= NARROW_WIDTH
	if w <= 0.0 or h <= 0.0:
		return
	var rect := Rect2(0, 0, w, h)
	if _props_open:
		var panel := _active_panel()
		if w >= h:
			var pw := minf(clampf(w * 0.36, 320.0, 440.0), w * 0.5)
			rect.size.x = w - pw
			panel.position = Vector2(w - pw, 0)
			panel.size = Vector2(pw, h)
		else:
			var ph := minf(clampf(h * 0.5, 240.0, 520.0), h * 0.7)
			rect.size.y = h - ph
			panel.position = Vector2(0, h - ph)
			panel.size = Vector2(w, ph)
	_vp.position = rect.position
	_vp.size = rect.size
	_hint.position = rect.position
	_hint.size = rect.size
	# Pemilih karakter: lembar kanan di landscape, lembar bawah di portrait (menutupi panel properti).
	if _picker != null and _picker.visible:
		if w >= h:
			var cw := minf(clampf(w * 0.5, 360.0, 560.0), w * 0.7)
			_picker.position = Vector2(w - cw, 0)
			_picker.size = Vector2(cw, h)
		else:
			var ch := minf(clampf(h * 0.68, 320.0, 760.0), h * 0.9)
			_picker.position = Vector2(0, h - ch)
			_picker.size = Vector2(w, ch)


func _update_hint() -> void:
	_hint.visible = _vp.stage.objects.is_empty()


func _sync_view_menu() -> void:
	if _view_popup == null:
		return
	for i in VIEWS.size():
		_view_popup.set_item_checked(_view_popup.get_item_index(i), _vp.cam.view_name == VIEWS[i])
	_view_popup.set_item_checked(_view_popup.get_item_index(ID_ORTHO), _vp.cam.is_orthographic())
