extends "res://scripts/ui/pages/page_base.gd"
## Animation Library (Stage 3): pratinjau semua gerakan bawaan dan kustom pada karakter Fati-X,
## kontrol putar (jeda, ulangi, kecepatan, geser waktu), transisi halus (blend), dan campuran gerakan per bagian tubuh.
## Catatan jujur: gerakan pustaka dibuat prosedural untuk rig Fati-X (humanoid/hewan). Model GLB impor memakai
## animasi bawaan file-nya dan tidak bisa memakai klip pustaka (retargeting belum ada).
##
## args: {id: String} id karakter pratinjau (bawaan: real_man)
## Landscape: pratinjau di kiri, kontrol di kanan. Portrait: pratinjau di atas, kontrol di bawah.

const ViewportPanel = preload("res://scripts/editor/viewport_panel.gd")
const Library = preload("res://scripts/characters/character_library.gd")
const BasicAnimations = preload("res://scripts/characters/basic_animations.gd")
const PoseStore = preload("res://scripts/animation/pose_store.gd")
const CustomClip = preload("res://scripts/animation/custom_clip.gd")
const ClipMixer = preload("res://scripts/animation/clip_mixer.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")

const MIX_PREVIEW := "_mix_preview"
const CATEGORIES: Array[String] = ["Dasar", "Gerak", "Postur", "Ekspresi"]

var entry: Dictionary = {}
var preview_object
var _entries: Array = []

var _shell: MarginContainer
var _body: BoxContainer
var _vp: Control
var _scroll: ScrollContainer
var _controls: VBoxContainer
var _char_opt: OptionButton
var _clip_box: VBoxContainer
var _custom_box: VBoxContainer
var _clip_group := ButtonGroup.new()
var _current_clip := ""
var _pause_check: CheckButton
var _loop_check: CheckButton
var _speed: HSlider
var _speed_label: Label
var _scrub: HSlider
var _time_label: Label
var _blend: HSlider
var _blend_label: Label
var _mix_a: OptionButton
var _mix_b: OptionButton
var _mix_mask: OptionButton
var _mix_name: LineEdit
var _mix_status: Label
var _status: Label
var _rig_note: Label
var _confirm_delete: ConfirmationDialog
var _pending_delete := ""
var _mix_ids_a: Array[String] = []
var _mix_ids_b: Array[String] = []
var _mix_mask_ids: Array[String] = []
var _frame_pending := true
var _syncing := false


func _ready() -> void:
	_entries = []
	for e in Library.all_entries():
		if str(e.get("source", "")) == "builtin" or str(e.get("source", "")) == "custom":
			_entries.append(e)
	var want := str(args.get("id", "real_man"))
	for e in _entries:
		if e["id"] == want:
			entry = e
	if entry.is_empty() and not _entries.is_empty():
		entry = _entries[0]
	_build_shell()
	_build_controls()
	_rebuild_preview(true)
	set_process(true)


func on_back_requested() -> bool:
	if preview_object != null and is_instance_valid(preview_object):
		preview_object.anim_player.stop()
	navigate.emit("home", {})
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
	var title := Label.new()
	title.name = "TitleLabel"
	title.text = "Animation Library"
	title.theme_type_variation = "HeadingLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(title)

	_body = BoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 12)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_body)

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

	_confirm_delete = ConfirmationDialog.new()
	_confirm_delete.title = "Hapus gerakan kustom?"
	_confirm_delete.ok_button_text = "Hapus"
	_confirm_delete.cancel_button_text = "Batal"
	_confirm_delete.confirmed.connect(_do_delete_clip)
	add_child(_confirm_delete)

	resized.connect(_relayout)
	_relayout()


func _relayout() -> void:
	if _shell == null:
		return
	var ins := Settings.safe_insets()
	_shell.add_theme_constant_override("margin_left", int(12 + ins["left"]))
	_shell.add_theme_constant_override("margin_right", int(12 + ins["right"]))
	_shell.add_theme_constant_override("margin_top", int(10 + ins["top"]))
	_shell.add_theme_constant_override("margin_bottom", int(10 + ins["bottom"]))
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


func _on_preview_resized() -> void:
	if _frame_pending and _vp.size.x > 8.0 and _vp.size.y > 8.0 and preview_object != null:
		_frame_camera()


# ------------------------------------------------------------------ pratinjau

func _rebuild_preview(reframe: bool) -> void:
	var stage: Node3D = _vp.stage
	var keep_clip := _current_clip
	if preview_object != null and is_instance_valid(preview_object):
		stage.select(preview_object)
		stage.delete_selected()
		preview_object = null
	var r: Dictionary = stage.add_character(entry, Vector3.ZERO)
	if not r["ok"]:
		_set_status("Gagal memuat karakter: %s" % r["error"])
		return
	preview_object = r["object"]
	preview_object.blend_time = _blend.value if _blend != null else 0.25
	preview_object.invalidate_bounds()
	_refresh_clip_lists()
	_refresh_mix_options()
	if keep_clip != "" and preview_object.anim_player.has_animation(keep_clip):
		play(keep_clip)
	else:
		_current_clip = ""
		play("idle")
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
	var d_h := h * 1.45 / (2.0 * half_fov)
	var d_w := wide * 1.6 / (2.0 * half_fov * aspect)
	cam.set_view("Persp")
	cam.distance = maxf(d_h, d_w)
	cam.focus_on(Vector3(0.0, bb.position.y + h * 0.5, 0.0))


func _process(_delta: float) -> void:
	if preview_object == null or not is_instance_valid(preview_object) or _scrub == null:
		return
	var ap: AnimationPlayer = preview_object.anim_player
	if _current_clip != "" and ap.has_animation(_current_clip):
		var len := ap.get_animation(_current_clip).length
		var pos := clampf(ap.current_animation_position, 0.0, len)
		_syncing = true
		_scrub.max_value = len
		_scrub.set_value_no_signal(pos)
		_syncing = false
		_time_label.text = "%.2f / %.2f dtk" % [pos, len]


# ------------------------------------------------------------------ kontrol

func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "SubtleLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # label panjang membungkus, tidak melebarkan layar sempit
	return l


func _note(text: String) -> Label:
	var l := _section(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_controls() -> void:
	# kartu 1: karakter pratinjau + daftar gerakan
	var c1 := add_card(_controls)
	c1.add_child(_section("Karakter pratinjau"))
	_char_opt = OptionButton.new()
	_char_opt.name = "CharacterOption"
	_char_opt.focus_mode = Control.FOCUS_NONE
	_char_opt.fit_to_longest_item = false
	_char_opt.clip_text = true
	var sel := 0
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var rig_tag := "hewan" if str((e.get("spec", {}) as Dictionary).get("rig", "humanoid")) == "quadruped" else "manusia"
		_char_opt.add_item("%s (%s)" % [str(e["name"]), rig_tag], i)
		if e["id"] == entry.get("id"):
			sel = i
	_char_opt.selected = sel
	_char_opt.item_selected.connect(_on_character_picked)
	c1.add_child(_char_opt)
	_rig_note = _note("")
	_rig_note.name = "RigNote"
	c1.add_child(_rig_note)
	_clip_box = VBoxContainer.new()
	_clip_box.name = "BuiltinClips"
	_clip_box.add_theme_constant_override("separation", 6)
	c1.add_child(_clip_box)
	_custom_box = VBoxContainer.new()
	_custom_box.name = "CustomClips"
	_custom_box.add_theme_constant_override("separation", 6)
	c1.add_child(_custom_box)
	var use := Button.new()
	use.name = "UseInEditorButton"
	use.text = "Gunakan di editor 3D"
	use.theme_type_variation = "AccentButton"
	use.pressed.connect(_on_use_in_editor)
	c1.add_child(use)
	_status = _note("")
	_status.name = "StatusLabel"
	c1.add_child(_status)

	# kartu 2: pemutaran
	var c2 := add_card(_controls)
	c2.add_child(_section("Pemutaran"))
	_pause_check = CheckButton.new()
	_pause_check.name = "PauseCheck"
	_pause_check.text = "Jeda"
	_pause_check.toggled.connect(_on_pause_toggled)
	c2.add_child(_pause_check)
	_loop_check = CheckButton.new()
	_loop_check.name = "LoopCheck"
	_loop_check.text = "Ulangi (loop)"
	_loop_check.toggled.connect(_on_loop_toggled)
	c2.add_child(_loop_check)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	c2.add_child(srow)
	var sl := Label.new()
	sl.text = "Kecepatan"
	srow.add_child(sl)
	_speed = HSlider.new()
	_speed.name = "SpeedSlider"
	_speed.min_value = 0.25
	_speed.max_value = 2.0
	_speed.step = 0.05
	_speed.value = 1.0
	_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed.custom_minimum_size = Vector2(0, 36)
	_speed.value_changed.connect(_on_speed_changed)
	srow.add_child(_speed)
	_speed_label = Label.new()
	_speed_label.text = "1.00×"
	_speed_label.custom_minimum_size = Vector2(52, 0)
	srow.add_child(_speed_label)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	c2.add_child(trow)
	var tl := Label.new()
	tl.text = "Waktu"
	trow.add_child(tl)
	_scrub = HSlider.new()
	_scrub.name = "ScrubSlider"
	_scrub.min_value = 0.0
	_scrub.max_value = 1.0
	_scrub.step = 0.01
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.custom_minimum_size = Vector2(0, 36)
	_scrub.value_changed.connect(_on_scrub)
	trow.add_child(_scrub)
	_time_label = Label.new()
	_time_label.custom_minimum_size = Vector2(104, 0)
	_time_label.theme_type_variation = "SubtleLabel"
	trow.add_child(_time_label)
	c2.add_child(_section("Transisi halus (blend) saat berpindah gerakan"))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	c2.add_child(brow)
	_blend = HSlider.new()
	_blend.name = "BlendSlider"
	_blend.min_value = 0.0
	_blend.max_value = 1.0
	_blend.step = 0.05
	_blend.value = 0.25
	_blend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blend.custom_minimum_size = Vector2(0, 36)
	_blend.value_changed.connect(_on_blend_changed)
	brow.add_child(_blend)
	_blend_label = Label.new()
	_blend_label.text = "0.25 dtk"
	_blend_label.custom_minimum_size = Vector2(62, 0)
	brow.add_child(_blend_label)
	c2.add_child(_note("Pilih gerakan lain saat satu gerakan sedang berjalan: kedua gerakan bercampur selama durasi ini. 0 = langsung ganti."))

	# kartu 3: campur gerakan
	var c3 := add_card(_controls)
	c3.add_child(_section("Campur dua gerakan per bagian tubuh"))
	c3.add_child(_note("Contoh: Berjalan + Melambai pada lengan kanan = berjalan sambil melambai."))
	c3.add_child(_section("Gerakan dasar (seluruh tubuh)"))
	_mix_a = OptionButton.new()
	_mix_a.name = "MixBase"
	_mix_a.focus_mode = Control.FOCUS_NONE
	_mix_a.fit_to_longest_item = false
	_mix_a.clip_text = true
	c3.add_child(_mix_a)
	c3.add_child(_section("Gerakan untuk bagian tubuh"))
	_mix_b = OptionButton.new()
	_mix_b.name = "MixOverlay"
	_mix_b.focus_mode = Control.FOCUS_NONE
	_mix_b.fit_to_longest_item = false
	_mix_b.clip_text = true
	c3.add_child(_mix_b)
	c3.add_child(_section("Bagian tubuh yang diambil dari gerakan kedua"))
	_mix_mask = OptionButton.new()
	_mix_mask.name = "MixMask"
	_mix_mask.focus_mode = Control.FOCUS_NONE
	_mix_mask.fit_to_longest_item = false
	_mix_mask.clip_text = true
	c3.add_child(_mix_mask)
	_mix_name = LineEdit.new()
	_mix_name.name = "MixNameEdit"
	_mix_name.placeholder_text = "Nama campuran"
	_mix_name.max_length = 60
	c3.add_child(_mix_name)
	var mrow := HFlowContainer.new()
	mrow.add_theme_constant_override("h_separation", 8)
	mrow.add_theme_constant_override("v_separation", 8)
	c3.add_child(mrow)
	var pv := Button.new()
	pv.name = "MixPreviewButton"
	pv.text = "Pratinjau campuran"
	pv.custom_minimum_size = Vector2(0, 44)
	pv.pressed.connect(_on_mix_preview)
	mrow.add_child(pv)
	var sv := Button.new()
	sv.name = "MixSaveButton"
	sv.text = "Simpan campuran"
	sv.theme_type_variation = "AccentButton"
	sv.custom_minimum_size = Vector2(0, 44)
	sv.pressed.connect(_on_mix_save)
	mrow.add_child(sv)
	_mix_status = _note("")
	_mix_status.name = "MixStatus"
	c3.add_child(_mix_status)


func _set_status(t: String) -> void:
	if _status != null:
		_status.text = t


func _rig() -> String:
	return preview_object.rig_name() if preview_object != null else ""


func _on_character_picked(index: int) -> void:
	entry = _entries[_char_opt.get_item_id(index)]
	_frame_pending = true
	_rebuild_preview(true)


# ------------------------------------------------------------------ daftar gerakan

func _refresh_clip_lists() -> void:
	for c in _clip_box.get_children():
		_clip_box.remove_child(c)
		c.queue_free()
	for c in _custom_box.get_children():
		_custom_box.remove_child(c)
		c.queue_free()
	var rig := _rig()
	_rig_note.text = "Gerakan di bawah dibuat prosedural untuk rig %s Fati-X. Model GLB impor memakai animasi bawaan filenya (lihat Character Library)." % ("hewan berkaki empat" if rig == "quadruped" else "humanoid")
	var ids := BasicAnimations.clip_ids_for(rig)
	for cat in CATEGORIES:
		var inside: Array[String] = []
		for id in ids:
			if BasicAnimations.META[id]["cat"] == cat:
				inside.append(id)
		if inside.is_empty():
			continue
		_clip_box.add_child(_section(cat))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		_clip_box.add_child(flow)
		for id in inside:
			flow.add_child(_clip_button(id, str(BasicAnimations.LABELS[id])))
	var customs: Array[String] = []
	for n in preview_object.animation_names():
		if preview_object.clip_labels.has(n):
			customs.append(n)
	_custom_box.add_child(_section("Gerakan kustom saya (%d)" % customs.size()))
	if customs.is_empty():
		_custom_box.add_child(_note("Belum ada. Buat lewat Mode Pose di editor (tab Gerakan) atau campur dua gerakan di bawah."))
	for id in customs:
		var row := HBoxContainer.new()
		row.name = "CustomRow_%s" % id
		row.add_theme_constant_override("separation", 6)
		var b := _clip_button(id, str(preview_object.animation_label(id)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		var del := Button.new()
		del.name = "DeleteClip"
		del.text = "Hapus"
		del.theme_type_variation = "DangerButton"
		del.pressed.connect(_ask_delete_clip.bind(id))
		row.add_child(del)
		_custom_box.add_child(row)


func _clip_button(id: String, label: String) -> Button:
	var b := Button.new()
	b.name = "Clip_%s" % id
	b.text = label
	b.toggle_mode = true
	b.button_group = _clip_group
	b.theme_type_variation = "ToolButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 44)
	b.set_pressed_no_signal(id == _current_clip)
	b.pressed.connect(play.bind(id))
	return b


func _sync_clip_buttons() -> void:
	for b in find_children("Clip_*", "Button", true, false):
		(b as Button).set_pressed_no_signal(b.name == "Clip_%s" % _current_clip)


## Putar klip pada karakter pratinjau (dengan crossfade bila ada gerakan lain yang sedang berjalan).
func play(id: String) -> bool:
	if preview_object == null or not preview_object.anim_player.has_animation(id):
		return false
	var ap: AnimationPlayer = preview_object.anim_player
	var restart := id == _current_clip
	preview_object.play_animation(id)
	if restart:
		ap.seek(0.0, true)
		if not ap.is_playing():
			ap.play(id)
	_current_clip = id
	_pause_check.set_pressed_no_signal(false)
	_loop_check.set_pressed_no_signal(preview_object.is_clip_looping(id))
	ap.speed_scale = _speed.value
	_sync_clip_buttons()
	_set_status("Memutar: %s" % preview_object.animation_label(id))
	return true


func _on_pause_toggled(on: bool) -> void:
	if preview_object == null:
		return
	if on:
		preview_object.anim_player.pause()
	elif _current_clip != "":
		preview_object.anim_player.play(_current_clip)
		preview_object.anim_player.speed_scale = _speed.value


func _on_loop_toggled(on: bool) -> void:
	if preview_object == null or _current_clip == "":
		return
	preview_object.set_clip_loop(_current_clip, on)
	if on and not preview_object.anim_player.is_playing() and not _pause_check.button_pressed:
		play(_current_clip)


func _on_speed_changed(v: float) -> void:
	_speed_label.text = "%.2f×" % v
	if preview_object != null:
		preview_object.anim_player.speed_scale = v


func _on_scrub(v: float) -> void:
	if _syncing or preview_object == null or _current_clip == "":
		return
	var ap: AnimationPlayer = preview_object.anim_player
	if ap.current_animation != _current_clip:
		ap.play(_current_clip)
	ap.pause()
	ap.seek(v, true)
	_pause_check.set_pressed_no_signal(true)


func _on_blend_changed(v: float) -> void:
	_blend_label.text = "%.2f dtk" % v
	if preview_object != null:
		preview_object.blend_time = v


# ------------------------------------------------------------------ hapus gerakan kustom

func _ask_delete_clip(id: String) -> void:
	_pending_delete = id
	_confirm_delete.dialog_text = "Hapus gerakan \"%s\" secara permanen? Gerakan campuran yang memakainya tidak akan bisa dimuat lagi. Tindakan ini tidak bisa dibatalkan." % preview_object.animation_label(id)
	_confirm_delete.popup_centered()


func _do_delete_clip() -> void:
	var id := _pending_delete
	_pending_delete = ""
	if id == "" or not PoseStore.delete_clip(id):
		_set_status("Gerakan tidak bisa dihapus.")
		return
	if _current_clip == id:
		_current_clip = ""
	preview_object.load_custom_clips()
	_refresh_clip_lists()
	_refresh_mix_options()
	_set_status("Gerakan dihapus.")
	if _current_clip == "":
		play("idle")


# ------------------------------------------------------------------ campuran

func _all_mixable() -> Array[String]:
	var out: Array[String] = []
	for n in preview_object.animation_names():
		out.append(n)
	return out


func _refresh_mix_options() -> void:
	if _mix_a == null or preview_object == null:
		return
	var rig := _rig()
	var keep_a := _mix_ids_a[_mix_a.selected] if _mix_a.selected >= 0 and _mix_a.selected < _mix_ids_a.size() else "walk"
	var keep_b := _mix_ids_b[_mix_b.selected] if _mix_b.selected >= 0 and _mix_b.selected < _mix_ids_b.size() else "wave"
	_mix_a.clear()
	_mix_b.clear()
	_mix_ids_a.clear()
	_mix_ids_b.clear()
	for id in _all_mixable():
		_mix_a.add_item(preview_object.animation_label(id))
		_mix_b.add_item(preview_object.animation_label(id))
		_mix_ids_a.append(id)
		_mix_ids_b.append(id)
	var ia := _mix_ids_a.find(keep_a)
	var ib := _mix_ids_b.find(keep_b)
	_mix_a.selected = ia if ia >= 0 else maxi(_mix_ids_a.find("walk"), 0)
	_mix_b.selected = ib if ib >= 0 else maxi(_mix_ids_b.find("wave"), 0)
	_mix_mask.clear()
	_mix_mask_ids.clear()
	var masks: Dictionary = RigInfo.masks(rig)
	for mid in masks:
		_mix_mask.add_item(str(masks[mid]["label"]))
		_mix_mask_ids.append(str(mid))
	if not _mix_mask_ids.is_empty():
		_mix_mask.selected = 0
	var usable := rig != "" and not _mix_mask_ids.is_empty()
	_mix_a.disabled = not usable
	_mix_b.disabled = not usable
	_mix_mask.disabled = not usable


func _selected_mix() -> Dictionary:
	if _mix_a.selected < 0 or _mix_b.selected < 0 or _mix_mask.selected < 0:
		return {}
	return {"a": _mix_ids_a[_mix_a.selected], "b": _mix_ids_b[_mix_b.selected], "mask": _mix_mask_ids[_mix_mask.selected]}


func _build_mix() -> Animation:
	var m := _selected_mix()
	if m.is_empty():
		return null
	if m["a"] == m["b"]:
		_mix_status.text = "Pilih dua gerakan yang berbeda."
		return null
	var ap: AnimationPlayer = preview_object.anim_player
	var anim: Animation = ClipMixer.mix(_rig(), ap.get_animation(m["a"]), ap.get_animation(m["b"]), m["mask"])
	if anim == null:
		_mix_status.text = "Campuran tidak bisa dibuat untuk pilihan ini."
	return anim


func _on_mix_preview() -> void:
	var anim := _build_mix()
	if anim == null:
		return
	var lib: AnimationLibrary = preview_object.anim_player.get_animation_library("")
	if lib.has_animation(MIX_PREVIEW):
		lib.remove_animation(MIX_PREVIEW)
	lib.add_animation(MIX_PREVIEW, anim)
	preview_object.play_animation(MIX_PREVIEW)
	_current_clip = ""
	_sync_clip_buttons()
	_loop_check.set_pressed_no_signal(anim.loop_mode != Animation.LOOP_NONE)
	_pause_check.set_pressed_no_signal(false)
	_mix_status.text = "Pratinjau campuran (%.1f dtk). Simpan bila sudah sesuai." % anim.length
	_current_clip = MIX_PREVIEW


func _on_mix_save() -> void:
	var anim := _build_mix()
	if anim == null:
		return
	var m := _selected_mix()
	var nm := _mix_name.text.strip_edges()
	if nm == "":
		nm = "%s + %s" % [preview_object.animation_label(m["a"]), preview_object.animation_label(m["b"])]
	var doc := CustomClip.new_mix_doc(_rig(), nm, m["a"], m["b"], m["mask"])
	var r: Dictionary = PoseStore.save_clip(doc)
	if not r["ok"]:
		_mix_status.text = "Gagal menyimpan: %s" % r["error"]
		return
	preview_object.load_custom_clips()
	_current_clip = ""
	_refresh_clip_lists()
	_refresh_mix_options()
	_mix_name.text = ""
	_mix_status.text = "Campuran \"%s\" disimpan dan tersedia di daftar animasi karakter." % r["name"]
	play(r["id"])


# ------------------------------------------------------------------ editor

func _on_use_in_editor() -> void:
	if preview_object != null:
		preview_object.anim_player.stop()
	var clip := _current_clip if _current_clip != MIX_PREVIEW else ""
	navigate.emit("editor", {"project_name": "Proyek Tanpa Judul", "character_entry": entry, "play_clip": clip})
