extends PanelContainer
## Panel properti: nama, transformasi (posisi/rotasi/skala), dan material dasar objek terpilih.

signal close_requested
signal pose_mode_requested

const NumberField = preload("res://scripts/ui/number_field.gd")
const AppTheme = preload("res://scripts/ui/app_theme.gd")

const AXIS_COLORS: Array[Color] = [Color("ff5566"), Color("5be37d"), Color("4d8dff")]
const AXIS_NAMES: Array[String] = ["X", "Y", "Z"]

var stage: Node3D
var _obj = null  # SceneObject yang sedang diedit

var _summary: Label
var _empty_box: VBoxContainer
var _object_box: VBoxContainer
var _name_edit: LineEdit
var _type_label: Label
var _pos: Array = []
var _rot: Array = []
var _scl: Array = []
var _color_btn: ColorPickerButton
var _rough: HSlider
var _metal: HSlider
var _confirm_delete: ConfirmationDialog
var _material_box: VBoxContainer
var _char_box: VBoxContainer
var _anim_opt: OptionButton
var _pause_chk: CheckButton
var _skel_chk: CheckButton
var _char_info: Label
var _bone_btn: Button
var _bone_label: Label
var _pose_btn: Button


func _ready() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var head := HBoxContainer.new()
	root.add_child(head)
	var title := Label.new()
	title.text = "Properti"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.theme_type_variation = "FlatButton"
	close.custom_minimum_size = Vector2(48, 0)
	close.pressed.connect(func(): close_requested.emit())
	head.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	_build_empty(body)
	_build_object(body)

	_confirm_delete = ConfirmationDialog.new()
	_confirm_delete.title = "Hapus objek?"
	_confirm_delete.ok_button_text = "Hapus"
	_confirm_delete.cancel_button_text = "Batal"
	_confirm_delete.confirmed.connect(func(): stage.delete_selected())
	add_child(_confirm_delete)


func setup(stage_: Node3D) -> void:
	stage = stage_
	stage.selection_changed.connect(_on_selection_changed)
	stage.objects_changed.connect(_refresh_summary)
	_on_selection_changed(stage.selected)


# ------------------------------------------------------------ UI

func _build_empty(parent: Control) -> void:
	_empty_box = VBoxContainer.new()
	_empty_box.add_theme_constant_override("separation", 8)
	parent.add_child(_empty_box)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_box.add_child(_summary)
	var hint := Label.new()
	hint.text = "Ketuk objek di viewport untuk memilihnya, atau tambahkan karakter dan objek lewat menu + Objek."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.theme_type_variation = "SubtleLabel"
	_empty_box.add_child(hint)


func _build_object(parent: Control) -> void:
	_object_box = VBoxContainer.new()
	_object_box.add_theme_constant_override("separation", 8)
	parent.add_child(_object_box)

	_type_label = Label.new()
	_type_label.theme_type_variation = "SubtleLabel"
	_object_box.add_child(_type_label)

	_name_edit = LineEdit.new()
	_name_edit.max_length = 40
	_name_edit.text_submitted.connect(func(t: String): _apply_name(t))
	_name_edit.focus_exited.connect(func(): _apply_name(_name_edit.text))
	_object_box.add_child(_name_edit)

	_object_box.add_child(_section("Posisi"))
	_pos = _make_fields(0.1, -100.0, 100.0, func(i: int, v: float):
		var p: Vector3 = _obj.position
		p[i] = v
		_obj.position = p)

	_object_box.add_child(_section("Rotasi (derajat)"))
	_rot = _make_fields(5.0, -360.0, 360.0, func(i: int, v: float):
		var r: Vector3 = _obj.rotation_degrees
		r[i] = v
		_obj.rotation_degrees = r)

	_object_box.add_child(_section("Skala"))
	_scl = _make_fields(0.1, 0.05, 50.0, func(i: int, v: float):
		var s: Vector3 = _obj.scale
		s[i] = v
		_obj.scale = s)

	_build_character_box(_object_box)

	_material_box = VBoxContainer.new()
	_material_box.add_theme_constant_override("separation", 8)
	_object_box.add_child(_material_box)
	_material_box.add_child(_section("Material"))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	_material_box.add_child(crow)
	var cl := Label.new()
	cl.text = "Warna"
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(cl)
	_color_btn = ColorPickerButton.new()
	_color_btn.custom_minimum_size = Vector2(120, 44)
	_color_btn.edit_alpha = false
	_color_btn.color_changed.connect(func(c: Color): if _obj: _obj.set_color(c))
	crow.add_child(_color_btn)

	_rough = _make_slider("Kekasaran", _on_roughness_changed, _material_box)
	_metal = _make_slider("Metalik", _on_metallic_changed, _material_box)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_object_box.add_child(actions)
	var dup := Button.new()
	dup.text = "Gandakan"
	dup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dup.pressed.connect(func(): stage.duplicate_selected())
	actions.add_child(dup)
	var del := Button.new()
	del.text = "Hapus"
	del.theme_type_variation = "DangerButton"
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(_ask_delete)
	actions.add_child(del)


func _on_roughness_changed(v: float) -> void:
	if _obj != null and not _is_character():
		_obj.set_roughness(v)


func _on_metallic_changed(v: float) -> void:
	if _obj != null and not _is_character():
		_obj.set_metallic(v)


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "SubtleLabel"
	return l


func _make_fields(step: float, lo: float, hi: float, setter: Callable) -> Array:
	var out: Array = []
	for i in 3:
		var f := NumberField.new(AXIS_NAMES[i], AXIS_COLORS[i], step, lo, hi)
		f.value_changed.connect(func(v: float): if _obj: setter.call(i, v))
		_object_box.add_child(f)
		out.append(f)
	return out


func _make_slider(label_text: String, on_change: Callable, parent: Control) -> HSlider:
	var l := Label.new()
	l.text = label_text
	l.theme_type_variation = "SubtleLabel"
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.custom_minimum_size = Vector2(0, 34)
	s.value_changed.connect(on_change)
	parent.add_child(s)
	return s


## Bagian khusus karakter: pilih animasi, jeda, skeleton, info, dan daftar tulang.
func _build_character_box(parent: Control) -> void:
	_char_box = VBoxContainer.new()
	_char_box.name = "CharacterSection"
	_char_box.add_theme_constant_override("separation", 8)
	_char_box.visible = false
	parent.add_child(_char_box)

	_char_box.add_child(_section("Animasi"))
	_anim_opt = OptionButton.new()
	_anim_opt.name = "AnimationOption"
	_anim_opt.focus_mode = Control.FOCUS_NONE
	_anim_opt.item_selected.connect(_on_anim_selected)
	_char_box.add_child(_anim_opt)

	_pause_chk = CheckButton.new()
	_pause_chk.name = "PauseCheck"
	_pause_chk.text = "Jeda animasi"
	_pause_chk.toggled.connect(func(on: bool): if _is_character(): _obj.set_animation_paused(on))
	_char_box.add_child(_pause_chk)

	_skel_chk = CheckButton.new()
	_skel_chk.name = "SkeletonCheck"
	_skel_chk.text = "Tampilkan skeleton"
	_skel_chk.toggled.connect(func(on: bool): if _is_character(): _obj.set_skeleton_visible(on))
	_char_box.add_child(_skel_chk)

	_pose_btn = Button.new()
	_pose_btn.name = "PoseModeButton"
	_pose_btn.text = "Mode Pose (edit sendi dan IK)"
	_pose_btn.theme_type_variation = "AccentButton"
	_pose_btn.focus_mode = Control.FOCUS_NONE
	_pose_btn.pressed.connect(func(): pose_mode_requested.emit())
	_char_box.add_child(_pose_btn)

	_char_info = Label.new()
	_char_info.name = "CharacterInfo"
	_char_info.theme_type_variation = "SubtleLabel"
	_char_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_box.add_child(_char_info)

	_bone_btn = Button.new()
	_bone_btn.name = "BoneListButton"
	_bone_btn.toggle_mode = true
	_bone_btn.theme_type_variation = "ToolButton"
	_bone_btn.focus_mode = Control.FOCUS_NONE
	_bone_btn.toggled.connect(func(on: bool): _show_bones(on))
	_char_box.add_child(_bone_btn)
	_bone_label = Label.new()
	_bone_label.name = "BoneList"
	_bone_label.theme_type_variation = "SubtleLabel"
	_bone_label.visible = false
	_char_box.add_child(_bone_label)


# ------------------------------------------------------------ state

func _on_selection_changed(obj) -> void:
	_obj = obj
	_empty_box.visible = obj == null
	_object_box.visible = obj != null
	_refresh_summary()
	if obj != null:
		_load_from_object()


func _refresh_summary() -> void:
	if _summary and stage:
		_summary.text = "Tidak ada objek terpilih.\nObjek di scene: %d" % stage.objects.size()
	if _obj != null and _name_edit.text != _obj.display_name:
		_name_edit.text = _obj.display_name


func _is_character() -> bool:
	return _obj != null and is_instance_valid(_obj) and _obj.object_type == "character"


func _load_from_object() -> void:
	var is_char := _is_character()
	_char_box.visible = is_char
	_material_box.visible = not is_char
	_type_label.text = "Tipe: Karakter" if is_char else "Tipe: %s" % _obj.object_type
	_name_edit.text = _obj.display_name
	for i in 3:
		_pos[i].set_value_silent(_obj.position[i])
		_rot[i].set_value_silent(_obj.rotation_degrees[i])
		_scl[i].set_value_silent(_obj.scale[i])
	if is_char:
		_load_character()
		return
	_color_btn.color = _obj.get_color()
	# Atur nilai slider tanpa memicu callback ke objek.
	_rough.set_value_no_signal(_obj.get_roughness())
	_metal.set_value_no_signal(_obj.get_metallic())


func _load_character() -> void:
	_anim_opt.clear()
	_anim_opt.add_item("Tanpa animasi (pose awal)", 0)
	var names: Array[String] = _obj.animation_names()
	var sel := 0
	for i in names.size():
		_anim_opt.add_item(_obj.animation_label(names[i]), i + 1)
		if names[i] == _obj.current_animation:
			sel = i + 1
	_anim_opt.selected = sel
	_anim_opt.disabled = names.is_empty()
	_pause_chk.set_pressed_no_signal(_obj.current_animation != "" and not _obj.is_animation_playing())
	_pause_chk.disabled = names.is_empty()
	_pose_btn.disabled = not _obj.has_skeleton()
	_skel_chk.disabled = not _obj.has_skeleton()
	_skel_chk.set_pressed_no_signal(_obj.is_skeleton_visible())
	var st: Dictionary = _obj.stats
	_char_info.text = "Segitiga: %d · Tulang: %d · Animasi: %d" % [int(st.get("triangles", 0)), int(st.get("bones", 0)), names.size()]
	_bone_btn.text = "Daftar tulang (%d)" % _obj.bone_names().size()
	_bone_btn.disabled = not _obj.has_skeleton()
	_bone_btn.set_pressed_no_signal(false)
	_bone_label.visible = false


## Segarkan daftar animasi/info karakter (mis. setelah klip kustom baru disimpan).
func refresh_character() -> void:
	if _is_character():
		_load_character()


func _on_anim_selected(index: int) -> void:
	if not _is_character():
		return
	if index <= 0:
		_obj.stop_animation()
	else:
		var names: Array[String] = _obj.animation_names()
		if index - 1 < names.size():
			_obj.play_animation(names[index - 1])
	_pause_chk.set_pressed_no_signal(false)


func _show_bones(on: bool) -> void:
	_bone_label.visible = on
	if not on or not _is_character() or _obj.skeleton == null:
		return
	var sk: Skeleton3D = _obj.skeleton
	var lines := PackedStringArray()
	for i in sk.get_bone_count():
		var depth := 0
		var p := sk.get_bone_parent(i)
		while p >= 0 and depth < 32:
			depth += 1
			p = sk.get_bone_parent(p)
		lines.append("  ".repeat(depth) + sk.get_bone_name(i))
	_bone_label.text = "\n".join(lines)


func _apply_name(text: String) -> void:
	if _obj == null:
		return
	stage.rename_object(_obj, text)
	_name_edit.text = _obj.display_name


func _ask_delete() -> void:
	if _obj == null:
		return
	_confirm_delete.dialog_text = "Hapus \"%s\" dari scene? Tindakan ini belum bisa dibatalkan." % _obj.display_name
	_confirm_delete.popup_centered()
