extends "res://scripts/ui/pages/page_base.gd"
## Detail karakter: pratinjau 3D yang bisa diputar, tombol animasi, tampilan skeleton, dan (untuk karakter
## prosedural) kustomisasi lengkap yang bisa disimpan ke "Milik saya".
##
## args: {entry: Dictionary} | {id: String} | {new: true}
## Landscape: pratinjau di kiri, kontrol di kanan. Portrait: pratinjau di atas, kontrol di bawah.

const ViewportPanel = preload("res://scripts/editor/viewport_panel.gd")
const Library = preload("res://scripts/characters/character_library.gd")
const Spec = preload("res://scripts/characters/character_spec.gd")
const AppTheme = preload("res://scripts/ui/app_theme.gd")

const REBUILD_DELAY := 0.15
const STYLE_LABELS := {"realistic": "Realistis", "cartoon": "Kartun", "film3d": "Gaya film 3D", "robot": "Robot", "fantasy": "Fantasi"}
const GENDER_LABELS := {"male": "Pria", "female": "Wanita", "neutral": "Netral"}
const AGE_LABELS := {"adult": "Dewasa", "child": "Anak"}
const RIG_LABELS := {"humanoid": "Manusia / humanoid", "quadruped": "Hewan berkaki empat"}
const SPECIES_LABELS := {"cat": "Kucing", "dog": "Anjing", "horse": "Kuda"}
const SPECIES_HEIGHT := {"cat": 0.27, "dog": 0.55, "horse": 1.5}
const EXTRA_LABELS := {
	"ears_elf": "Telinga elf", "horns": "Tanduk", "tusks": "Taring", "tail": "Ekor", "antenna": "Antena", "glow_eyes": "Mata menyala",
}

var entry: Dictionary = {}
var spec: Dictionary = {}
var is_new := false
var editable := false          # karakter prosedural: spec bisa diubah
var preview_object              # CharacterObject di panel pratinjau

var _orig_spec: Dictionary = {}
var _saved_fp := ""
var _missing := false
var _vp: Control
var _body: BoxContainer
var _scroll: ScrollContainer
var _controls: VBoxContainer
var _title: Label
var _status: Label
var _dirty_label: Label
var _name_edit: LineEdit
var _anim_flow: HFlowContainer
var _anim_group := ButtonGroup.new()
var _pause_check: CheckButton
var _skel_check: CheckButton
var _info_label: Label
var _timer: Timer
var _pending_reframe := false
var _frame_pending := true
var _current_anim := ""
var _paused := false
var _skel_on := false
var _shell: MarginContainer
var _confirm_delete: ConfirmationDialog
var _confirm_discard: ConfirmationDialog


func _ready() -> void:
	_resolve_args()
	_build_shell()
	if _missing:
		return
	_build_preview()
	_build_controls()
	_rebuild_preview(true)


# ------------------------------------------------------------------ data

func _resolve_args() -> void:
	if bool(args.get("new", false)):
		is_new = true
		editable = true
		spec = Spec.defaults("humanoid")
		spec["name"] = "Karakter Baru"
		entry = {"id": "new_character", "name": spec["name"], "category": "mine", "source": "custom", "spec": spec}
	else:
		var e: Dictionary = args.get("entry", {}) if args.get("entry") is Dictionary else {}
		if e.is_empty() and args.has("id"):
			e = Library.find(str(args["id"]))
		entry = e
		if entry.is_empty():
			_missing = true
			return
		if entry.get("spec") is Dictionary:
			spec = Spec.normalize(entry["spec"])
			editable = true
	if editable:
		_orig_spec = spec.duplicate(true)
		_saved_fp = Spec.fingerprint(spec)


## Entri untuk objek pratinjau/editor: spec saat ini (bisa belum disimpan) atau entri impor apa adanya.
func current_entry() -> Dictionary:
	if not editable:
		return entry
	var sp := spec.duplicate(true)
	return {"id": str(entry.get("id", "preview")), "name": str(sp["name"]), "category": "mine", "source": "custom", "spec": sp}


func is_dirty() -> bool:
	return editable and Spec.fingerprint(spec) != _saved_fp


func is_user_owned() -> bool:
	var id := str(entry.get("id", ""))
	return id.begins_with("custom_") or (id.begins_with("glb_") and str(entry.get("source", "")) == "imported")


func on_back_requested() -> bool:
	if is_dirty():
		_confirm_discard.popup_centered()
	else:
		navigate.emit("characters", {})
	return true


# ------------------------------------------------------------------ kerangka

func _build_shell() -> void:
	_shell = MarginContainer.new()
	_shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shell)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_shell.add_child(root)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "‹ Kembali"
	back.theme_type_variation = "FlatButton"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func(): on_back_requested())
	bar.add_child(back)
	_title = Label.new()
	_title.name = "TitleLabel"
	_title.theme_type_variation = "HeadingLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.text = "Karakter tidak ditemukan" if _missing else _display_title()
	bar.add_child(_title)

	if _missing:
		var l := make_label("Karakter ini tidak ditemukan di pustaka. Mungkin sudah dihapus.", "SubtleLabel")
		root.add_child(l)
	else:
		_body = BoxContainer.new()
		_body.name = "Body"
		_body.add_theme_constant_override("separation", 12)
		_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root.add_child(_body)

	_confirm_delete = ConfirmationDialog.new()
	_confirm_delete.ok_button_text = "Hapus"
	_confirm_delete.cancel_button_text = "Batal"
	_confirm_delete.confirmed.connect(_do_delete)
	add_child(_confirm_delete)
	_confirm_discard = ConfirmationDialog.new()
	_confirm_discard.title = "Buang perubahan?"
	_confirm_discard.dialog_text = "Ada perubahan yang belum disimpan. Jika keluar sekarang, perubahan itu hilang."
	_confirm_discard.ok_button_text = "Buang dan keluar"
	_confirm_discard.cancel_button_text = "Tetap di sini"
	_confirm_discard.confirmed.connect(func(): navigate.emit("characters", {}))
	add_child(_confirm_discard)

	resized.connect(_relayout)
	_relayout()


func _display_title() -> String:
	return str(spec["name"]) if editable else str(entry.get("name", "Karakter"))


func _relayout() -> void:
	if _shell == null:
		return
	var ins := Settings.safe_insets()
	_shell.add_theme_constant_override("margin_left", int(12 + ins["left"]))
	_shell.add_theme_constant_override("margin_right", int(12 + ins["right"]))
	_shell.add_theme_constant_override("margin_top", int(10 + ins["top"]))
	_shell.add_theme_constant_override("margin_bottom", int(10 + ins["bottom"]))
	if _body == null or _vp == null:
		return
	var landscape := size.x >= size.y
	_body.vertical = not landscape
	if landscape:
		_vp.custom_minimum_size = Vector2(0, 0)
		_vp.size_flags_stretch_ratio = 0.95
		_scroll.size_flags_stretch_ratio = 1.05
	else:
		_vp.custom_minimum_size = Vector2(0, 220)
		_vp.size_flags_stretch_ratio = 0.85
		_scroll.size_flags_stretch_ratio = 1.15


func _build_preview() -> void:
	_vp = ViewportPanel.new()
	_vp.name = "PreviewPanel"
	_vp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_vp)
	_vp.selection_enabled = false
	_vp.overlay_enabled = false
	_vp.stage.show_selection = false
	_vp.stage.set_grid_visible(false)
	_vp.resized.connect(_on_preview_resized)

	_scroll = ScrollContainer.new()
	_scroll.name = "ControlsScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)
	_controls = VBoxContainer.new()
	_controls.name = "Controls"
	_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls.add_theme_constant_override("separation", 12)
	_scroll.add_child(_controls)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer)
	add_child(_timer)
	_relayout()


# ------------------------------------------------------------------ pratinjau

func _on_preview_resized() -> void:
	if _frame_pending and _vp.size.x > 8.0 and _vp.size.y > 8.0 and preview_object != null:
		_frame_camera()


func _schedule_rebuild(reframe: bool) -> void:
	_pending_reframe = _pending_reframe or reframe
	_timer.start(REBUILD_DELAY)


func _on_timer() -> void:
	var rf := _pending_reframe
	_pending_reframe = false
	_rebuild_preview(rf)


## Paksa pembangunan ulang yang tertunda sekarang (dipakai pengujian).
func flush_rebuild() -> void:
	if _timer != null and not _timer.is_stopped():
		_timer.stop()
		_on_timer()


func _rebuild_preview(reframe: bool) -> void:
	var stage: Node3D = _vp.stage
	if preview_object != null and is_instance_valid(preview_object):
		if preview_object.current_animation != "":
			_current_anim = preview_object.current_animation
		_skel_on = preview_object.is_skeleton_visible()
		stage.select(preview_object)
		stage.delete_selected()
		preview_object = null
	var r: Dictionary = stage.add_character(current_entry(), Vector3.ZERO)
	if not r["ok"]:
		_set_status("Gagal memuat karakter: %s" % r["error"], true)
		return
	preview_object = r["object"]
	preview_object.invalidate_bounds()
	var names: Array[String] = preview_object.animation_names()
	if _current_anim != "" and names.has(_current_anim):
		preview_object.play_animation(_current_anim)
	else:
		_current_anim = preview_object.current_animation
	if _skel_on:
		preview_object.set_skeleton_visible(true)
	if _paused:
		preview_object.set_animation_paused(true)
	if _skel_check != null:
		_skel_check.disabled = not preview_object.has_skeleton()
		_skel_check.set_pressed_no_signal(_skel_on and preview_object.has_skeleton())
	_refresh_anim_buttons()
	_update_info()
	if reframe:
		_frame_pending = true
	if _frame_pending and _vp.size.x > 8.0 and _vp.size.y > 8.0:
		_frame_camera()


func _frame_camera() -> void:
	if preview_object == null:
		return
	_frame_pending = false
	preview_object.invalidate_bounds()
	var bb: AABB = preview_object.get_aabb()
	var h := maxf(bb.size.y, 0.3)
	var wide := maxf(bb.size.x, bb.size.z)
	var aspect := maxf(_vp.size.x, 1.0) / maxf(_vp.size.y, 1.0)
	var cam: Camera3D = _vp.cam
	var half_fov := tan(deg_to_rad(cam.fov * 0.5))
	var d_h := h * 1.3 / (2.0 * half_fov)
	var d_w := wide * 1.4 / (2.0 * half_fov * aspect)
	cam.set_view("Persp")
	cam.distance = maxf(d_h, d_w)
	cam.focus_on(Vector3(0.0, bb.position.y + h * 0.5, 0.0))


# ------------------------------------------------------------------ kontrol: kerangka kartu

func _build_controls() -> void:
	for c in _controls.get_children():
		_controls.remove_child(c)
		c.queue_free()
	_name_edit = null

	_build_actions_card()
	_build_animation_card()
	_build_info_card()
	if editable:
		if str(spec["rig"]) == "quadruped":
			_build_quadruped_cards()
		else:
			_build_humanoid_cards()
	elif str(entry.get("source", "")) == "bundled":
		_build_license_card()
	elif str(entry.get("source", "")) == "imported":
		_build_import_card()
	_refresh_anim_buttons()
	_update_info()
	_update_dirty_ui()


func _card(title: String) -> VBoxContainer:
	var box := add_card(_controls)
	if title != "":
		var h := Label.new()
		h.text = title
		h.add_theme_font_size_override("font_size", 18)
		box.add_child(h)
	return box


func _build_actions_card() -> void:
	var box := _card("")
	_status = make_label("")
	_status.name = "StatusLabel"
	_status.visible = false
	_dirty_label = make_label("● Ada perubahan yang belum disimpan")
	_dirty_label.name = "DirtyLabel"
	_dirty_label.add_theme_color_override("font_color", Color("ffb020"))
	_dirty_label.visible = false

	if not str(entry.get("description", "")).is_empty() and not is_new:
		box.add_child(make_label(str(entry["description"]), "SubtleLabel"))

	var use := Button.new()
	use.name = "UseInEditorButton"
	use.text = "Gunakan di editor"
	use.theme_type_variation = "AccentButton"
	use.pressed.connect(_use_in_editor)
	box.add_child(use)
	box.add_child(_dirty_label)

	if editable:
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 10)
		box.add_child(row)
		var owned := str(entry.get("id", "")).begins_with("custom_") and not is_new
		var save := Button.new()
		save.name = "SaveButton"
		save.text = "Simpan perubahan" if owned else "Simpan ke Milik saya"
		save.pressed.connect(func(): save_character(false))
		row.add_child(save)
		if owned:
			var save_new := Button.new()
			save_new.name = "SaveAsNewButton"
			save_new.text = "Simpan sebagai baru"
			save_new.pressed.connect(func(): save_character(true))
			row.add_child(save_new)
		var reset := Button.new()
		reset.name = "ResetButton"
		reset.text = "Atur ulang"
		reset.pressed.connect(reset_changes)
		row.add_child(reset)
		if owned:
			var del := Button.new()
			del.name = "DeleteButton"
			del.text = "Hapus karakter"
			del.theme_type_variation = "DangerButton"
			del.pressed.connect(ask_delete)
			row.add_child(del)
	box.add_child(_status)


func _build_animation_card() -> void:
	var box := _card("Animasi dan skeleton")
	_anim_flow = HFlowContainer.new()
	_anim_flow.name = "AnimationButtons"
	_anim_flow.add_theme_constant_override("h_separation", 8)
	_anim_flow.add_theme_constant_override("v_separation", 8)
	box.add_child(_anim_flow)

	_pause_check = CheckButton.new()
	_pause_check.name = "PauseCheck"
	_pause_check.text = "Jeda animasi"
	_pause_check.button_pressed = _paused
	_pause_check.toggled.connect(func(on: bool):
		_paused = on
		if preview_object != null:
			preview_object.set_animation_paused(on))
	box.add_child(_pause_check)

	_skel_check = CheckButton.new()
	_skel_check.name = "SkeletonCheck"
	_skel_check.text = "Tampilkan skeleton (tulang)"
	_skel_check.button_pressed = _skel_on
	_skel_check.toggled.connect(func(on: bool):
		_skel_on = on
		if preview_object != null:
			preview_object.set_skeleton_visible(on))
	box.add_child(_skel_check)
	box.add_child(make_label(
		"Skeleton adalah kerangka tulang yang menggerakkan model. Animasi dasar karakter bawaan dibuat dari kode; "
		+ "model GLB membawa animasinya sendiri. Aplikasi tidak membuat animasi tulang otomatis dengan AI.",
		"SubtleLabel"))


func _build_info_card() -> void:
	var box := _card("Informasi")
	_info_label = make_label("")
	_info_label.name = "InfoLabel"
	box.add_child(_info_label)


func _build_license_card() -> void:
	var box := _card("Lisensi")
	box.add_child(make_label(str(entry.get("license", "")), ""))
	box.add_child(make_label("Model ini disertakan di dalam aplikasi dan bisa dipakai offline. Detail lisensi ada di docs/LICENSES.md pada kode sumber.", "SubtleLabel"))


func _build_import_card() -> void:
	var box := _card("Model impor")
	var meta: Dictionary = entry.get("meta", {}) if entry.get("meta") is Dictionary else {}
	box.add_child(make_label("Berkas asal: %s\nDiimpor: %s\nUkuran: %.1f MB" % [
		str(meta.get("source_file", "-")), str(meta.get("imported_at", "-")), float(meta.get("size_bytes", 0)) / 1048576.0], ""))
	box.add_child(make_label(
		"Salinan model disimpan di penyimpanan aplikasi. Berkas asli Anda tidak diubah dan tidak dihapus.", "SubtleLabel"))
	var del := Button.new()
	del.name = "DeleteButton"
	del.text = "Hapus dari perpustakaan"
	del.theme_type_variation = "DangerButton"
	del.pressed.connect(ask_delete)
	box.add_child(del)


# ------------------------------------------------------------------ kontrol: kustomisasi

func _build_humanoid_cards() -> void:
	var id_box := _card("Identitas")
	_name_row(id_box)
	if is_new:
		_opt(id_box, "Jenis rangka", _items(RIG_LABELS), "humanoid", _on_rig_changed)
	_opt(id_box, "Gaya", _items(STYLE_LABELS), str(spec["style"]), func(v): _set_spec(["style"], v))
	_opt(id_box, "Jenis kelamin", _items(GENDER_LABELS), str(spec["gender"]), func(v): _set_spec(["gender"], v))
	_opt(id_box, "Usia", _items(AGE_LABELS), str(spec["age"]), func(v): _set_spec(["age"], v))

	var body := _card("Tubuh")
	_slider(body, "Tinggi (m)", Spec.HEIGHT_RANGE_HUMANOID.x, Spec.HEIGHT_RANGE_HUMANOID.y, 0.01, float(spec["height"]), "%.2f", func(v): _set_spec(["height"], v))
	_slider(body, "Bentuk tubuh (kurus → besar)", 0.0, 1.0, 0.01, float(spec["build"]), "%.2f", func(v): _set_spec(["build"], v))
	_slider(body, "Ukuran kepala", 0.7, 1.5, 0.01, float(spec["head_scale"]), "%.2f×", func(v): _set_spec(["head_scale"], v))
	_slider(body, "Panjang kaki", 0.7, 1.5, 0.01, float(spec["leg_scale"]), "%.2f×", func(v): _set_spec(["leg_scale"], v))
	_slider(body, "Panjang lengan", 0.7, 1.5, 0.01, float(spec["arm_scale"]), "%.2f×", func(v): _set_spec(["arm_scale"], v))

	var look := _card("Kulit, mata, dan rambut")
	_color_row(look, "Warna kulit", str(spec["skin"]), func(h): _set_spec(["skin"], h), Spec.SKIN_TONES)
	_color_row(look, "Warna mata", str(spec["eyes"]), func(h): _set_spec(["eyes"], h))
	_opt(look, "Gaya rambut", _items(Spec.LABELS["hair_style"]), str(spec["hair_style"]), func(v): _set_spec(["hair_style"], v))
	_color_row(look, "Warna rambut", str(spec["hair"]), func(h): _set_spec(["hair"], h), Spec.HAIR_COLORS)

	var cloth := _card("Pakaian")
	_opt(cloth, "Atasan", _items(Spec.LABELS["top"]), str(spec["top"]["style"]), func(v): _set_spec(["top", "style"], v))
	_color_row(cloth, "Warna atasan", str(spec["top"]["color"]), func(h): _set_spec(["top", "color"], h))
	_opt(cloth, "Motif atasan", _items(Spec.LABELS["pattern"]), str(spec["top"]["pattern"]), func(v): _set_spec(["top", "pattern"], v))
	_opt(cloth, "Bawahan", _items(Spec.LABELS["bottom"]), str(spec["bottom"]["style"]), func(v): _set_spec(["bottom", "style"], v))
	_color_row(cloth, "Warna bawahan", str(spec["bottom"]["color"]), func(h): _set_spec(["bottom", "color"], h))
	_opt(cloth, "Motif bawahan", _items(Spec.LABELS["pattern"]), str(spec["bottom"]["pattern"]), func(v): _set_spec(["bottom", "pattern"], v))
	_opt(cloth, "Alas kaki", _items(Spec.LABELS["shoes"]), str(spec["shoes"]["style"]), func(v): _set_spec(["shoes", "style"], v))
	_color_row(cloth, "Warna alas kaki", str(spec["shoes"]["color"]), func(h): _set_spec(["shoes", "color"], h))

	var extra := _card("Tambahan")
	for k in Spec.EXTRAS:
		var key: String = k
		var cb := CheckButton.new()
		cb.name = "Extra_" + key
		cb.text = EXTRA_LABELS[key]
		cb.button_pressed = (spec["extras"] as Array).has(key)
		cb.toggled.connect(func(on: bool): _toggle_extra(key, on))
		extra.add_child(cb)


func _build_quadruped_cards() -> void:
	var id_box := _card("Identitas")
	_name_row(id_box)
	if is_new:
		_opt(id_box, "Jenis rangka", _items(RIG_LABELS), "quadruped", _on_rig_changed)
	_opt(id_box, "Spesies", _items(SPECIES_LABELS), str(spec["species"]), _on_species_changed)
	_opt(id_box, "Gaya", _items(STYLE_LABELS), str(spec["style"]), func(v): _set_spec(["style"], v))

	var body := _card("Tubuh dan warna")
	_slider(body, "Tinggi bahu (m)", Spec.HEIGHT_RANGE_QUADRUPED.x, Spec.HEIGHT_RANGE_QUADRUPED.y, 0.01, float(spec["height"]), "%.2f", func(v): _set_spec(["height"], v))
	_color_row(body, "Warna bulu", str(spec["coat"]), func(h): _set_spec(["coat"], h))
	_color_row(body, "Warna aksen (kaki, dada, ujung)", str(spec["accent"]), func(h): _set_spec(["accent"], h))
	_color_row(body, "Warna mata", str(spec["eyes"]), func(h): _set_spec(["eyes"], h))


func _name_row(parent: Control) -> void:
	var l := Label.new()
	l.text = "Nama"
	l.theme_type_variation = "SubtleLabel"
	parent.add_child(l)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.max_length = Spec.MAX_NAME_LENGTH
	_name_edit.text = str(spec["name"])
	_name_edit.text_changed.connect(func(t: String):
		spec["name"] = t if not t.strip_edges().is_empty() else "Karakter"
		_title.text = _display_title()
		_update_dirty_ui())
	parent.add_child(_name_edit)


## [[nilai, label], ...] dari Dictionary label.
func _items(labels: Dictionary) -> Array:
	var out: Array = []
	for k in labels:
		out.append([k, labels[k]])
	return out


func _opt(parent: Control, label: String, items: Array, current: String, on_change: Callable) -> OptionButton:
	var l := Label.new()
	l.text = label
	l.theme_type_variation = "SubtleLabel"
	parent.add_child(l)
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	var sel := 0
	for i in items.size():
		ob.add_item(str(items[i][1]), i)
		if str(items[i][0]) == current:
			sel = i
	ob.selected = sel
	ob.item_selected.connect(func(i: int): on_change.call(items[i][0]))
	parent.add_child(ob)
	return ob


func _slider(parent: Control, label: String, lo: float, hi: float, step: float, value: float, fmt: String, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.theme_type_variation = "SubtleLabel"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var vl := Label.new()
	vl.text = fmt % value
	row.add_child(vl)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, 34)
	s.value_changed.connect(func(v: float):
		vl.text = fmt % v
		on_change.call(v))
	parent.add_child(s)
	return s


func _color_row(parent: Control, label: String, hex: String, on_change: Callable, presets: Array = []) -> ColorPickerButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(110, 44)
	picker.edit_alpha = false
	picker.color = Spec.color_of(hex)
	picker.color_changed.connect(func(c: Color): on_change.call(Spec.hex_of(c)))
	row.add_child(picker)
	if not presets.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		parent.add_child(flow)
		for p in presets:
			var ph: String = p
			var b := Button.new()
			b.custom_minimum_size = Vector2(40, 40)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = ph
			var sb := AppTheme.box(Spec.color_of(ph), 10, AppTheme.BORDER, 1, 0, 0)
			for st in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, sb)
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				picker.color = Spec.color_of(ph)
				on_change.call(ph))
			flow.add_child(b)
	return picker


# ------------------------------------------------------------------ perubahan spec

func _set_spec(path: Array, value, reframe: bool = false) -> void:
	var d: Dictionary = spec
	for i in range(path.size() - 1):
		d = d[path[i]]
	d[path[path.size() - 1]] = value
	_spec_changed(reframe)


func _toggle_extra(key: String, on: bool) -> void:
	var arr: Array = spec["extras"]
	if on and not arr.has(key):
		arr.append(key)
	elif not on:
		arr.erase(key)
	_spec_changed(false)


func _spec_changed(reframe: bool) -> void:
	var nm := str(spec["name"])
	spec = Spec.normalize(spec)
	spec["name"] = nm
	_update_dirty_ui()
	_schedule_rebuild(reframe)


func _on_species_changed(v) -> void:
	var sp: String = str(v)
	spec["species"] = sp
	spec["height"] = SPECIES_HEIGHT.get(sp, 0.5)
	_spec_changed(true)
	_build_controls.call_deferred()


func _on_rig_changed(v) -> void:
	var nm := str(spec["name"])
	spec = Spec.defaults(str(v))
	spec["name"] = nm
	_spec_changed(true)
	_build_controls.call_deferred()


func _update_dirty_ui() -> void:
	if _dirty_label != null:
		_dirty_label.visible = is_dirty()
	if _title != null and not _missing:
		_title.text = _display_title()


func reset_changes() -> void:
	if not editable:
		return
	spec = _orig_spec.duplicate(true)
	_set_status("", false)
	_build_controls.call_deferred()
	_schedule_rebuild(true)
	_update_dirty_ui()


# ------------------------------------------------------------------ animasi dan info

func _refresh_anim_buttons() -> void:
	if _anim_flow == null or not is_instance_valid(_anim_flow):
		return
	for c in _anim_flow.get_children():
		_anim_flow.remove_child(c)
		c.queue_free()
	if preview_object == null:
		return
	var names: Array[String] = preview_object.animation_names()
	if names.is_empty():
		_anim_flow.add_child(make_label("Model ini tidak membawa animasi.", "SubtleLabel"))
		return
	for n in names:
		var anim_name: String = n
		var b := Button.new()
		b.name = "Anim_" + anim_name
		b.text = preview_object.animation_label(anim_name)
		b.toggle_mode = true
		b.button_group = _anim_group
		b.theme_type_variation = "ToolButton"
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(anim_name == preview_object.current_animation)
		b.pressed.connect(func(): play(anim_name))
		_anim_flow.add_child(b)


func play(anim_name: String) -> bool:
	if preview_object == null:
		return false
	var ok: bool = preview_object.play_animation(anim_name)
	if ok:
		_current_anim = anim_name
		if _paused:
			preview_object.set_animation_paused(true)
		if _anim_flow != null:
			for c in _anim_flow.get_children():
				if c is Button:
					(c as Button).set_pressed_no_signal(c.name == "Anim_" + anim_name)
	return ok


func _update_info() -> void:
	if _info_label == null or not is_instance_valid(_info_label) or preview_object == null:
		return
	var st: Dictionary = preview_object.stats
	var lines: Array[String] = []
	lines.append("Segitiga: %s" % _fmt_int(int(st.get("triangles", 0))))
	lines.append("Tulang: %d" % int(st.get("bones", 0)))
	lines.append("Animasi: %d" % preview_object.animation_names().size())
	if editable:
		lines.append("Rangka: %s" % ("hewan berkaki empat (20 tulang)" if str(spec["rig"]) == "quadruped" else "humanoid (22 tulang)"))
	else:
		lines.append("Sumber: %s" % ("model bawaan (GLB)" if str(entry.get("source", "")) == "bundled" else "model impor (GLB/GLTF)"))
	_info_label.text = "\n".join(lines)


func _fmt_int(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "."
		out += s[i]
	return out


func _set_status(text: String, is_error: bool) -> void:
	if _status == null or not is_instance_valid(_status):
		return
	_status.visible = text != ""
	_status.text = text
	_status.add_theme_color_override("font_color", AppTheme.DANGER if is_error else AppTheme.OK)


# ------------------------------------------------------------------ aksi

func _use_in_editor() -> void:
	navigate.emit("editor", {"project_name": "Proyek Tanpa Judul", "character_entry": current_entry()})


## Simpan spec ke "Milik saya". as_new=true selalu membuat karakter baru. Hasil: {ok, ...}.
func save_character(as_new: bool) -> Dictionary:
	if not editable:
		return {"ok": false, "error": "Karakter ini tidak bisa disimpan."}
	var nm := _name_edit.text.strip_edges() if _name_edit != null else str(spec["name"])
	var existing := ""
	if not as_new and not is_new and str(entry.get("id", "")).begins_with("custom_"):
		existing = str(entry["id"])
	var r := Library.save_custom(spec, nm, existing)
	if not r["ok"]:
		_set_status(r["error"], true)
		return r
	entry = r["entry"]
	is_new = false
	spec = Spec.normalize(entry["spec"])
	_orig_spec = spec.duplicate(true)
	_saved_fp = Spec.fingerprint(spec)
	_set_status("Tersimpan di Milik saya sebagai \"%s\"." % entry["name"], false)
	var msg := _status.text
	_build_controls.call_deferred()
	_after_save_status.call_deferred(msg)
	return r


func _after_save_status(msg: String) -> void:
	_set_status(msg, false)


func ask_delete() -> void:
	if not is_user_owned():
		return
	_confirm_delete.title = "Hapus dari perpustakaan?"
	_confirm_delete.dialog_text = (
		"Hapus \"%s\" dari perpustakaan?\n\nBerkas asli milik Anda tidak disentuh. Tindakan ini tidak bisa dibatalkan." % str(entry.get("name", ""))
	)
	_confirm_delete.popup_centered()


func _do_delete() -> void:
	var r := Library.delete_user_entry(str(entry.get("id", "")))
	if not r["ok"]:
		_set_status("Gagal menghapus: %s" % r["error"], true)
		return
	navigate.emit("characters", {})
