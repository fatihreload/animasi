extends PanelContainer
## Panel properti: nama, transformasi (posisi/rotasi/skala), dan material dasar objek terpilih.

signal close_requested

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
	hint.text = "Ketuk objek di viewport untuk memilihnya, atau tambahkan lewat menu + Objek."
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

	_object_box.add_child(_section("Material"))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	_object_box.add_child(crow)
	var cl := Label.new()
	cl.text = "Warna"
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(cl)
	_color_btn = ColorPickerButton.new()
	_color_btn.custom_minimum_size = Vector2(120, 44)
	_color_btn.edit_alpha = false
	_color_btn.color_changed.connect(func(c: Color): if _obj: _obj.set_color(c))
	crow.add_child(_color_btn)

	_rough = _make_slider("Kekasaran", func(v: float): if _obj: _obj.set_roughness(v))
	_metal = _make_slider("Metalik", func(v: float): if _obj: _obj.set_metallic(v))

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


func _make_slider(label_text: String, on_change: Callable) -> HSlider:
	var l := Label.new()
	l.text = label_text
	l.theme_type_variation = "SubtleLabel"
	_object_box.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.custom_minimum_size = Vector2(0, 34)
	s.value_changed.connect(on_change)
	_object_box.add_child(s)
	return s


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


func _load_from_object() -> void:
	_type_label.text = "Tipe: %s" % _obj.object_type
	_name_edit.text = _obj.display_name
	for i in 3:
		_pos[i].set_value_silent(_obj.position[i])
		_rot[i].set_value_silent(_obj.rotation_degrees[i])
		_scl[i].set_value_silent(_obj.scale[i])
	_color_btn.color = _obj.get_color()
	# Atur nilai slider tanpa memicu callback ke objek.
	_rough.set_value_no_signal(_obj.get_roughness())
	_metal.set_value_no_signal(_obj.get_metallic())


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
