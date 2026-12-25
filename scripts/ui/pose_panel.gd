extends PanelContainer
## Panel Mode Pose (Stage 3): FK per sendi (slider X/Y/Z), IK lengan/kaki, pose tersimpan, dan pembuat gerakan kustom.
## Bekerja lewat PoseSession (scripts/pose/pose_session.gd); gizmo di viewport memakai sesi yang sama.

signal close_requested
signal clips_changed          # klip kustom disimpan/dihapus -> daftar animasi perlu disegarkan
signal preview_state_changed(on: bool)   # pratinjau klip berjalan/berhenti (gizmo disembunyikan saat berjalan)

const PoseSession = preload("res://scripts/pose/pose_session.gd")
const PoseData = preload("res://scripts/animation/pose_data.gd")
const PoseStore = preload("res://scripts/animation/pose_store.gd")
const CustomClip = preload("res://scripts/animation/custom_clip.gd")
const JointLimits = preload("res://scripts/animation/joint_limits.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")
const NumberField = preload("res://scripts/ui/number_field.gd")

const AXIS_NAMES: Array[String] = ["X", "Y", "Z"]
const AXIS_HINTS: Array[String] = ["Ayun maju/mundur", "Putar", "Buka/tutup ke samping"]
const AXIS_COLORS: Array[Color] = [Color("ff5566"), Color("5be37d"), Color("4d8dff")]
const TAB_NAMES: Array[String] = ["Sendi", "IK", "Pose", "Gerakan"]
const PREVIEW_ANIM := "_preview"

var session
var character: Node3D

var _title: Label
var _undo_btn: Button
var _redo_btn: Button
var _tab_btns: Array[Button] = []
var _pages: Array[Control] = []

# tab Sendi
var _bone_opt: OptionButton
var _bone_info: Label
var _axis_sliders: Array[HSlider] = []
var _axis_labels: Array[Label] = []
var _limits_chk: CheckButton
var _mirror_chk: CheckButton
var _hips_sliders: Array[HSlider] = []
var _hips_box: VBoxContainer
# tab IK
var _ik_note: Label
var _ik_pin_chks := {}
var _limb_opt: OptionButton
var _swivel: HSlider
var _swivel_label: Label
# tab Pose
var _pose_name: LineEdit
var _pose_list: VBoxContainer
var _pose_status: Label
var _delete_dialog: ConfirmationDialog
var _pending_delete := ""
# tab Gerakan
var _clip_doc := {}
var _clip_id := ""
var _clip_name: LineEdit
var _clip_loop: CheckButton
var _key_time: NumberField
var _key_list: VBoxContainer
var _clip_status: Label
var _save_clip_btn: Button
var _preview_btn: Button
var _stop_btn: Button
var _restore_pose := {}
var _previewing := false
var _busy := false  # mencegah umpan balik slider <-> sesi


func _ready() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	_title = Label.new()
	_title.name = "PoseTitle"
	_title.text = "Mode Pose"
	_title.add_theme_font_size_override("font_size", 20)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(_title)

	# Baris aksi: hanya teks (font tema tidak punya glyph panah undo/redo di semua perangkat).
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	root.add_child(head)
	_undo_btn = _action_button("Urungkan", "UndoButton", "Urungkan perubahan terakhir")
	_undo_btn.pressed.connect(func(): if session: session.undo())
	head.add_child(_undo_btn)
	_redo_btn = _action_button("Ulangi", "RedoButton", "Ulangi perubahan yang diurungkan")
	_redo_btn.pressed.connect(func(): if session: session.redo())
	head.add_child(_redo_btn)
	var done := Button.new()
	done.name = "PoseDoneButton"
	done.text = "Selesai"
	done.theme_type_variation = "AccentButton"
	done.focus_mode = Control.FOCUS_NONE
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tight(done)
	done.pressed.connect(func(): close_requested.emit())
	head.add_child(done)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	root.add_child(tabs)
	var group := ButtonGroup.new()
	for i in TAB_NAMES.size():
		var b := Button.new()
		b.name = "Tab_%s" % TAB_NAMES[i]
		b.text = TAB_NAMES[i]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "ToolButton"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tight(b)
		b.pressed.connect(_show_tab.bind(i))
		tabs.add_child(b)
		_tab_btns.append(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_pages = [_build_joint_tab(), _build_ik_tab(), _build_pose_tab(), _build_clip_tab()]
	for p in _pages:
		body.add_child(p)

	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "Hapus pose tersimpan?"
	_delete_dialog.ok_button_text = "Hapus"
	_delete_dialog.cancel_button_text = "Batal"
	_delete_dialog.confirmed.connect(_do_delete_pose)
	add_child(_delete_dialog)

	_show_tab(0)


func _action_button(text: String, node_name: String, tip: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = "ToolButton"
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 44)
	_tight(b)
	return b


func _wrap_check(c: CheckButton) -> void:
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.clip_text = true


func _compact_option(o: OptionButton) -> void:
	o.fit_to_longest_item = false
	o.clip_text = true


func _button_row() -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", 8)
	r.add_theme_constant_override("v_separation", 8)
	return r


## Kurangi bantalan kiri-kanan tombol agar empat tab dan tiga tombol aksi muat di panel 320 satuan.
## Gaya tema baru bisa dibaca setelah tombol masuk pohon (sebelum itu yang terbaca tema bawaan Godot),
## jadi penyesuaian ditunda sampai tombol terpasang.
func _tight(b: Button) -> void:
	if b.is_inside_tree():
		_apply_tight(b)
	else:
		b.tree_entered.connect(_apply_tight.bind(b), CONNECT_ONE_SHOT)


func _apply_tight(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		if b.has_theme_stylebox(st):
			var sb: StyleBox = b.get_theme_stylebox(st).duplicate()
			sb.content_margin_left = 8.0
			sb.content_margin_right = 8.0
			b.add_theme_stylebox_override(st, sb)


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "SubtleLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # label panjang membungkus, tidak melebarkan panel di layar sempit
	return l


func _note(text: String) -> Label:
	var l := _section(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _show_tab(i: int) -> void:
	for k in _pages.size():
		_pages[k].visible = k == i
		_tab_btns[k].set_pressed_no_signal(k == i)
	if i == 2:
		_refresh_pose_list()


# ------------------------------------------------------------------ penyiapan

func setup(session_, character_: Node3D) -> void:
	session = session_
	character = character_
	_title.text = "Mode Pose · %s" % str(character.display_name)
	session.changed.connect(_refresh_all)
	session.selection_changed.connect(func(_b): _refresh_all())
	session.pins_changed.connect(_refresh_ik)
	session.history_changed.connect(_refresh_history)
	_populate_bones()
	_limits_chk.disabled = not session.supports_ik()
	_limits_chk.set_pressed_no_signal(session.limits_enabled)
	_mirror_chk.set_pressed_no_signal(session.mirror)
	_hips_box.visible = session.has_hips()
	var ik_ok: bool = session.supports_ik()
	_ik_note.text = "Seret belah ketupat oranye di viewport, atau atur di sini. Kunci anggota gerak agar tetap menempel saat badan digeser." if ik_ok \
		else "IK hanya tersedia untuk karakter Fati-X (humanoid/hewan). Model GLB impor mendukung FK saja."
	for id in _ik_pin_chks:
		(_ik_pin_chks[id] as CheckButton).disabled = not ik_ok
	_limb_opt.clear()
	if ik_ok:
		for l in session.limbs():
			_limb_opt.add_item(str(l["label"]))
	_limb_opt.disabled = not ik_ok
	_swivel.editable = ik_ok
	_new_clip_doc()
	_refresh_all()
	_refresh_history()
	_refresh_ik()


func _populate_bones() -> void:
	_bone_opt.clear()
	var sk: Skeleton3D = session.skeleton
	for i in sk.get_bone_count():
		var depth := 0
		var p := sk.get_bone_parent(i)
		while p >= 0 and depth < 12:
			depth += 1
			p = sk.get_bone_parent(p)
		_bone_opt.add_item("· ".repeat(mini(depth, 6)) + sk.get_bone_name(i), i)


# ------------------------------------------------------------------ tab Sendi

func _build_joint_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "JointPage"
	box.add_theme_constant_override("separation", 6)
	box.add_child(_section("Sendi terpilih (ketuk titik di viewport atau pilih di sini)"))
	_bone_opt = OptionButton.new()
	_bone_opt.name = "BoneOption"
	_bone_opt.focus_mode = Control.FOCUS_NONE
	_compact_option(_bone_opt)
	_bone_opt.item_selected.connect(_on_bone_picked)
	box.add_child(_bone_opt)
	_bone_info = _note("")
	_bone_info.name = "BoneInfo"
	box.add_child(_bone_info)
	for i in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)
		var tag := Label.new()
		tag.text = AXIS_NAMES[i]
		tag.custom_minimum_size = Vector2(22, 0)
		tag.add_theme_color_override("font_color", AXIS_COLORS[i])
		tag.tooltip_text = AXIS_HINTS[i]
		row.add_child(tag)
		var s := HSlider.new()
		s.name = "Axis%s" % AXIS_NAMES[i]
		s.min_value = -180.0
		s.max_value = 180.0
		s.step = 1.0
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size = Vector2(0, 38)
		s.value_changed.connect(_on_axis_changed.bind(i))
		row.add_child(s)
		var v := Label.new()
		v.custom_minimum_size = Vector2(52, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		_axis_sliders.append(s)
		_axis_labels.append(v)
	_limits_chk = CheckButton.new()
	_limits_chk.name = "LimitsCheck"
	_limits_chk.text = "Batasi gerak sendi (anatomi)"
	_limits_chk.button_pressed = true
	_wrap_check(_limits_chk)
	_limits_chk.toggled.connect(_on_limits_toggled)
	box.add_child(_limits_chk)
	_mirror_chk = CheckButton.new()
	_mirror_chk.name = "MirrorCheck"
	_mirror_chk.text = "Cermin kiri-kanan saat mengedit"
	_mirror_chk.toggled.connect(func(on: bool): if session: session.mirror = on)
	_wrap_check(_mirror_chk)
	box.add_child(_mirror_chk)
	var row2 := _button_row()
	box.add_child(row2)
	var rb := Button.new()
	rb.name = "ResetBoneButton"
	rb.text = "Reset sendi ini"
	rb.custom_minimum_size = Vector2(0, 44)
	rb.pressed.connect(func(): if session: session.reset_bone(session.selected))
	row2.add_child(rb)
	var ra := Button.new()
	ra.name = "ResetAllButton"
	ra.text = "Reset semua"
	ra.custom_minimum_size = Vector2(0, 44)
	ra.pressed.connect(func(): if session: session.reset_all())
	row2.add_child(ra)

	_hips_box = VBoxContainer.new()
	_hips_box.name = "HipsBox"
	_hips_box.add_theme_constant_override("separation", 4)
	box.add_child(_hips_box)
	_hips_box.add_child(_section("Geser badan / pinggul (meter)"))
	for i in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_hips_box.add_child(row)
		var tag := Label.new()
		tag.text = AXIS_NAMES[i]
		tag.custom_minimum_size = Vector2(22, 0)
		tag.add_theme_color_override("font_color", AXIS_COLORS[i])
		row.add_child(tag)
		var s := HSlider.new()
		s.name = "Hips%s" % AXIS_NAMES[i]
		s.min_value = -1.0
		s.max_value = 1.0
		s.step = 0.01
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size = Vector2(0, 38)
		s.value_changed.connect(_on_hips_changed.bind(i))
		row.add_child(s)
		_hips_sliders.append(s)
	return box


func _on_bone_picked(index: int) -> void:
	if session != null and not _busy:
		session.select_bone(session.skeleton.get_bone_name(_bone_opt.get_item_id(index)))


func _on_axis_changed(value_deg: float, axis: int) -> void:
	if session == null or _busy or session.selected == "":
		return
	var e: Vector3 = session.get_euler(session.selected)
	e[axis] = deg_to_rad(value_deg)
	session.set_euler(session.selected, e)


func _on_hips_changed(value: float, axis: int) -> void:
	if session == null or _busy:
		return
	var v: Vector3 = session.hips_offset()
	v[axis] = value
	session.set_hips_offset(v)


func _on_limits_toggled(on: bool) -> void:
	if session == null:
		return
	session.limits_enabled = on
	_update_ranges()
	_refresh_sliders()


func _update_ranges() -> void:
	var l: Dictionary = JointLimits.limits(session.rig, session.selected) if session.limits_enabled else {}
	for i in 3:
		var lo := -180.0
		var hi := 180.0
		if not l.is_empty():
			lo = floorf(rad_to_deg((l["min"] as Vector3)[i]))
			hi = ceilf(rad_to_deg((l["max"] as Vector3)[i]))
		_axis_sliders[i].min_value = lo
		_axis_sliders[i].max_value = hi
		_axis_sliders[i].editable = hi > lo


func _refresh_all() -> void:
	if session == null or not session.is_active():
		return
	_busy = true
	_update_ranges()
	_refresh_sliders()
	var bi: int = session.skeleton.find_bone(session.selected)
	for i in _bone_opt.item_count:
		if _bone_opt.get_item_id(i) == bi:
			_bone_opt.select(i)
	var l: Dictionary = JointLimits.limits(session.rig, session.selected)
	if session.limits_enabled and not l.is_empty():
		var lo: Vector3 = l["min"]
		var hi: Vector3 = l["max"]
		_bone_info.text = "%s · batas X %d..%d°, Y %d..%d°, Z %d..%d°" % [session.selected, rad_to_deg(lo.x), rad_to_deg(hi.x), rad_to_deg(lo.y), rad_to_deg(hi.y), rad_to_deg(lo.z), rad_to_deg(hi.z)]
	else:
		_bone_info.text = "%s · tanpa batas gerak" % session.selected
	if session.has_hips():
		var h: Vector3 = session.hips_offset()
		for i in 3:
			_hips_sliders[i].set_value_no_signal(h[i])
	_busy = false
	_refresh_ik()


func _refresh_sliders() -> void:
	var was := _busy
	_busy = true
	var e: Vector3 = session.get_euler(session.selected)
	for i in 3:
		var deg := rad_to_deg(e[i])
		_axis_sliders[i].set_value_no_signal(deg)
		_axis_labels[i].text = "%d°" % roundi(deg)
	_busy = was


func _refresh_history() -> void:
	if session == null:
		return
	_undo_btn.disabled = not session.can_undo()
	_redo_btn.disabled = not session.can_redo()


# ------------------------------------------------------------------ tab IK

func _build_ik_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "IkPage"
	box.add_theme_constant_override("separation", 6)
	_ik_note = _note("")
	_ik_note.name = "IkNote"
	box.add_child(_ik_note)
	box.add_child(_section("Kunci anggota gerak (IK)"))
	for id in ["LeftArm", "RightArm", "LeftLeg", "RightLeg", "FrontLeft", "FrontRight", "BackLeft", "BackRight"]:
		var c := CheckButton.new()
		c.name = "Pin_%s" % id
		c.text = "Kunci %s" % _limb_label(id)
		c.toggled.connect(_on_pin_toggled.bind(id))
		c.visible = false
		box.add_child(c)
		_ik_pin_chks[id] = c
	box.add_child(_section("Putar sendi siku/lutut (swivel)"))
	_limb_opt = OptionButton.new()
	_limb_opt.name = "LimbOption"
	_limb_opt.focus_mode = Control.FOCUS_NONE
	_compact_option(_limb_opt)
	_limb_opt.item_selected.connect(func(_i: int): _refresh_ik())
	box.add_child(_limb_opt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_swivel = HSlider.new()
	_swivel.name = "SwivelSlider"
	_swivel.min_value = -180.0
	_swivel.max_value = 180.0
	_swivel.step = 1.0
	_swivel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_swivel.custom_minimum_size = Vector2(0, 38)
	_swivel.value_changed.connect(_on_swivel_changed)
	row.add_child(_swivel)
	_swivel_label = Label.new()
	_swivel_label.custom_minimum_size = Vector2(52, 0)
	_swivel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_swivel_label)
	box.add_child(_note("Swivel hanya berpengaruh pada anggota gerak yang dikunci. IK mengabaikan batas sendi; arah tekukan lutut/siku mengikuti arah wajar."))
	return box


func _limb_label(id: String) -> String:
	var map := {"LeftArm": "tangan kiri", "RightArm": "tangan kanan", "LeftLeg": "kaki kiri", "RightLeg": "kaki kanan",
		"FrontLeft": "kaki depan kiri", "FrontRight": "kaki depan kanan", "BackLeft": "kaki belakang kiri", "BackRight": "kaki belakang kanan"}
	return map.get(id, id)


func _on_pin_toggled(on: bool, id: String) -> void:
	if session != null and not _busy:
		session.set_pinned(id, on)


func _current_limb() -> String:
	if session == null or not session.supports_ik() or _limb_opt.selected < 0:
		return ""
	var ls: Array = session.limbs()
	return str(ls[_limb_opt.selected]["id"]) if _limb_opt.selected < ls.size() else ""


func _on_swivel_changed(v: float) -> void:
	if session == null or _busy:
		return
	var id := _current_limb()
	if id != "":
		session.set_swivel(id, deg_to_rad(v))
	_swivel_label.text = "%d°" % roundi(v)


func _refresh_ik() -> void:
	if session == null:
		return
	var was := _busy
	_busy = true
	var avail := {}
	if session.supports_ik():
		for l in session.limbs():
			avail[str(l["id"])] = true
	for id in _ik_pin_chks:
		var c: CheckButton = _ik_pin_chks[id]
		c.visible = avail.has(id)
		c.set_pressed_no_signal(session.is_pinned(id))
	var lid := _current_limb()
	var sv := rad_to_deg(session.get_swivel(lid)) if lid != "" else 0.0
	_swivel.set_value_no_signal(sv)
	_swivel_label.text = "%d°" % roundi(sv)
	_busy = was


# ------------------------------------------------------------------ tab Pose

func _build_pose_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "PosePage"
	box.add_theme_constant_override("separation", 6)
	box.add_child(_section("Simpan pose saat ini"))
	_pose_name = LineEdit.new()
	_pose_name.name = "PoseNameEdit"
	_pose_name.placeholder_text = "Nama pose"
	_pose_name.max_length = 60
	box.add_child(_pose_name)
	var row := _button_row()
	box.add_child(row)
	var save := Button.new()
	save.name = "SavePoseButton"
	save.text = "Simpan pose"
	save.theme_type_variation = "AccentButton"
	save.custom_minimum_size = Vector2(0, 44)
	save.pressed.connect(_on_save_pose)
	row.add_child(save)
	var mir := Button.new()
	mir.name = "MirrorPoseButton"
	mir.text = "Cermin pose"
	mir.custom_minimum_size = Vector2(0, 44)
	mir.pressed.connect(func(): if session: session.mirror_current())
	row.add_child(mir)
	_pose_status = _note("")
	_pose_status.name = "PoseStatus"
	box.add_child(_pose_status)
	box.add_child(_section("Pose tersimpan"))
	_pose_list = VBoxContainer.new()
	_pose_list.name = "PoseList"
	_pose_list.add_theme_constant_override("separation", 6)
	box.add_child(_pose_list)
	return box


func _on_save_pose() -> void:
	if session == null:
		return
	var r: Dictionary = PoseStore.save_pose(session.capture(), _pose_name.text if _pose_name.text.strip_edges() != "" else "Pose %d" % (PoseStore.list_poses(session.rig).size() + 1))
	if r["ok"]:
		_pose_status.text = "Pose \"%s\" disimpan." % r["name"]
		_pose_name.text = ""
	else:
		_pose_status.text = "Gagal menyimpan pose: %s" % r["error"]
	_refresh_pose_list()


func _refresh_pose_list() -> void:
	if session == null:
		return
	for c in _pose_list.get_children():
		c.queue_free()
		_pose_list.remove_child(c)
	var poses: Array = PoseStore.list_poses(session.rig)
	if poses.is_empty():
		_pose_list.add_child(_note("Belum ada pose tersimpan untuk jenis karakter ini."))
	for p in poses:
		var row := HBoxContainer.new()
		row.name = "PoseRow_%s" % p["id"]
		row.add_theme_constant_override("separation", 6)
		var l := Label.new()
		l.text = str(p["name"])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(l)
		var ap := Button.new()
		ap.name = "ApplyPose"
		ap.text = "Terapkan"
		_tight(ap)
		ap.pressed.connect(_apply_saved_pose.bind(p["id"]))
		row.add_child(ap)
		var del := Button.new()
		del.name = "DeletePose"
		del.text = "Hapus"
		del.theme_type_variation = "DangerButton"
		_tight(del)
		del.pressed.connect(_ask_delete_pose.bind(p["id"], p["name"]))
		row.add_child(del)
		_pose_list.add_child(row)
	if not PoseStore.scan_errors.is_empty():
		_pose_list.add_child(_note("%d berkas pose rusak dilewati (tidak dihapus)." % PoseStore.scan_errors.size()))


func _apply_saved_pose(id: String) -> void:
	var r: Dictionary = PoseStore.load_pose(id)
	if r["ok"]:
		session.apply_pose(r["pose"])
		_pose_status.text = "Pose \"%s\" diterapkan." % str(r["pose"].get("name", id))
	else:
		_pose_status.text = "Gagal memuat pose: %s" % r["error"]


func _ask_delete_pose(id: String, pose_name: String) -> void:
	_pending_delete = id
	_delete_dialog.dialog_text = "Hapus pose \"%s\" secara permanen? Tindakan ini tidak bisa dibatalkan." % pose_name
	_delete_dialog.popup_centered()


func _do_delete_pose() -> void:
	if _pending_delete != "" and PoseStore.delete_pose(_pending_delete):
		_pose_status.text = "Pose dihapus."
	_pending_delete = ""
	_refresh_pose_list()


# ------------------------------------------------------------------ tab Gerakan (klip kustom)

func _build_clip_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "ClipPage"
	box.add_theme_constant_override("separation", 6)
	box.add_child(_note("Susun gerakan dari beberapa pose kunci: atur pose, atur waktu, lalu \"Tambah kunci\". Timeline lengkap hadir di Stage 4."))
	_clip_name = LineEdit.new()
	_clip_name.name = "ClipNameEdit"
	_clip_name.placeholder_text = "Nama gerakan"
	_clip_name.max_length = 60
	box.add_child(_clip_name)
	_clip_loop = CheckButton.new()
	_clip_loop.name = "ClipLoopCheck"
	_clip_loop.text = "Ulangi (loop)"
	_wrap_check(_clip_loop)
	_clip_loop.toggled.connect(func(on: bool): _clip_doc["loop"] = on)
	box.add_child(_clip_loop)
	_key_time = NumberField.new("t", Color.WHITE, 0.1, 0.0, CustomClip.MAX_LENGTH)
	_key_time.name = "KeyTimeField"
	_key_time.decimals = 2
	box.add_child(_key_time)
	var add := Button.new()
	add.name = "AddKeyButton"
	add.text = "Tambah kunci dari pose ini"
	add.theme_type_variation = "AccentButton"
	add.pressed.connect(_on_add_key)
	box.add_child(add)
	_key_list = VBoxContainer.new()
	_key_list.name = "KeyList"
	_key_list.add_theme_constant_override("separation", 6)
	box.add_child(_key_list)
	var row := _button_row()
	box.add_child(row)
	_preview_btn = Button.new()
	_preview_btn.name = "PreviewClipButton"
	_preview_btn.text = "Putar pratinjau"
	_preview_btn.custom_minimum_size = Vector2(0, 44)
	_preview_btn.pressed.connect(_on_preview)
	row.add_child(_preview_btn)
	_stop_btn = Button.new()
	_stop_btn.name = "StopPreviewButton"
	_stop_btn.text = "Berhenti"
	_stop_btn.custom_minimum_size = Vector2(0, 44)
	_stop_btn.pressed.connect(stop_preview)
	row.add_child(_stop_btn)
	var row2 := _button_row()
	box.add_child(row2)
	_save_clip_btn = Button.new()
	_save_clip_btn.name = "SaveClipButton"
	_save_clip_btn.text = "Simpan gerakan"
	_save_clip_btn.theme_type_variation = "AccentButton"
	_save_clip_btn.custom_minimum_size = Vector2(0, 44)
	_save_clip_btn.pressed.connect(_on_save_clip)
	row2.add_child(_save_clip_btn)
	var nw := Button.new()
	nw.name = "NewClipButton"
	nw.text = "Gerakan baru"
	nw.custom_minimum_size = Vector2(0, 44)
	nw.pressed.connect(func(): _new_clip_doc(); _refresh_keys())
	row2.add_child(nw)
	_clip_status = _note("")
	_clip_status.name = "ClipStatus"
	box.add_child(_clip_status)
	return box


func _new_clip_doc() -> void:
	_clip_doc = CustomClip.new_keys_doc(session.rig if session else "", "")
	_clip_id = ""
	if _clip_name != null:
		_clip_name.text = ""
		_clip_loop.set_pressed_no_signal(false)
		_save_clip_btn.text = "Simpan gerakan"
		_clip_status.text = "" if session != null and session.supports_ik() else "Pembuat gerakan hanya untuk karakter Fati-X (humanoid/hewan)."
		_key_time.set_value_silent(0.0)
		_refresh_keys()


func _on_add_key() -> void:
	if session == null:
		return
	if not session.supports_ik():
		_clip_status.text = "Pembuat gerakan hanya untuk karakter Fati-X."
		return
	var i: int = CustomClip.add_key(_clip_doc, _key_time.value, session.capture())
	if i < 0:
		_clip_status.text = "Maksimum %d kunci." % CustomClip.MAX_KEYS
		return
	_clip_status.text = "Kunci ditambahkan pada %.2f dtk." % _key_time.value
	_key_time.set_value_silent(_key_time.value + 0.5)
	_refresh_keys()


func _refresh_keys() -> void:
	for c in _key_list.get_children():
		c.queue_free()
		_key_list.remove_child(c)
	var keys: Array = _clip_doc.get("keys", [])
	if keys.is_empty():
		_key_list.add_child(_note("Belum ada kunci."))
	for i in keys.size():
		var row := HBoxContainer.new()
		row.name = "KeyRow_%d" % i
		row.add_theme_constant_override("separation", 6)
		var l := Label.new()
		l.text = "%d · %.2f dtk" % [i + 1, float(keys[i]["t"])]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(l)
		var see := Button.new()
		see.name = "SeeKey"
		see.text = "Lihat"
		_tight(see)
		see.pressed.connect(_on_see_key.bind(i))
		row.add_child(see)
		var upd := Button.new()
		upd.name = "UpdateKey"
		upd.text = "Ganti"
		_tight(upd)
		upd.tooltip_text = "Ganti kunci ini dengan pose saat ini"
		upd.pressed.connect(_on_update_key.bind(i))
		row.add_child(upd)
		var del := Button.new()
		del.name = "DeleteKey"
		del.text = "×"
		del.theme_type_variation = "DangerButton"
		_tight(del)
		del.pressed.connect(_on_delete_key.bind(i))
		row.add_child(del)
		_key_list.add_child(row)
	if keys.size() > 0:
		_key_list.add_child(_note("Panjang gerakan: %.2f dtk" % CustomClip.length_of(_clip_doc)))


func _on_see_key(i: int) -> void:
	stop_preview()
	var keys: Array = _clip_doc["keys"]
	if i < keys.size():
		session.apply_pose(keys[i]["pose"], "see_key")


func _on_update_key(i: int) -> void:
	var keys: Array = _clip_doc["keys"]
	if i < keys.size():
		keys[i]["pose"] = session.capture()
		_clip_status.text = "Kunci %d diperbarui dengan pose saat ini." % (i + 1)


func _on_delete_key(i: int) -> void:
	CustomClip.remove_key(_clip_doc, i)
	_refresh_keys()


func _on_preview() -> void:
	if session == null or not session.supports_ik():
		return
	var keys: Array = _clip_doc.get("keys", [])
	if keys.is_empty():
		_clip_status.text = "Tambahkan minimal satu kunci dulu."
		return
	if not _previewing:
		_restore_pose = session.capture()
	var anim: Animation = CustomClip.bake(_clip_doc)
	if anim == null:
		return
	var lib: AnimationLibrary = character.anim_player.get_animation_library("")
	if lib.has_animation(PREVIEW_ANIM):
		lib.remove_animation(PREVIEW_ANIM)
	lib.add_animation(PREVIEW_ANIM, anim)
	_previewing = true
	character.play_animation(PREVIEW_ANIM, 0.0)
	preview_state_changed.emit(true)


func stop_preview() -> void:
	if not _previewing:
		return
	_previewing = false
	if character != null and is_instance_valid(character) and character.anim_player != null:
		character.anim_player.stop(true)
		character.current_animation = ""
		var lib: AnimationLibrary = character.anim_player.get_animation_library("")
		if lib != null and lib.has_animation(PREVIEW_ANIM):
			lib.remove_animation(PREVIEW_ANIM)
	if session != null and not _restore_pose.is_empty():
		session.apply_pose(_restore_pose, "preview_end")
		character.anim_player.pause()
	preview_state_changed.emit(false)


func is_previewing() -> bool:
	return _previewing


func _on_save_clip() -> void:
	if session == null or not session.supports_ik():
		return
	stop_preview()
	_clip_doc["name"] = _clip_name.text if _clip_name.text.strip_edges() != "" else "Gerakan kustom"
	var r: Dictionary = PoseStore.save_clip(_clip_doc, _clip_id)
	if not r["ok"]:
		_clip_status.text = "Gagal menyimpan: %s" % r["error"]
		return
	_clip_id = r["id"]
	_save_clip_btn.text = "Perbarui gerakan"
	_clip_status.text = "Gerakan \"%s\" disimpan. Tersedia di daftar animasi karakter dan Animation Library." % r["name"]
	character.load_custom_clips()
	clips_changed.emit()


## Dipanggil editor saat panel ditutup: hentikan pratinjau dan kembalikan pose.
func shutdown() -> void:
	stop_preview()
