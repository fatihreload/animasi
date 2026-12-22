extends HBoxContainer
## Input angka ramah sentuh: [label] [-] [kolom angka] [+].
## `value_changed` hanya dipancarkan untuk perubahan dari pengguna, tidak untuk set_value_silent().

signal value_changed(value: float)

var step: float = 0.1
var min_value: float = -1000.0
var max_value: float = 1000.0
var decimals: int = 2
var value: float = 0.0

var _tag: Label
var _minus: Button
var _edit: LineEdit
var _plus: Button


func _init(tag_text: String = "", tag_color: Color = Color.WHITE, step_: float = 0.1, min_: float = -1000.0, max_: float = 1000.0) -> void:
	step = step_
	min_value = min_
	max_value = max_
	add_theme_constant_override("separation", 6)

	_tag = Label.new()
	_tag.text = tag_text
	_tag.custom_minimum_size = Vector2(22, 0)
	_tag.add_theme_color_override("font_color", tag_color)
	add_child(_tag)

	_minus = Button.new()
	_minus.text = "−"
	_minus.custom_minimum_size = Vector2(46, 0)
	_minus.pressed.connect(func(): _commit(value - step))
	add_child(_minus)

	_edit = LineEdit.new()
	_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.custom_minimum_size = Vector2(70, 0)
	_edit.select_all_on_focus = true
	_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	_edit.text_submitted.connect(_on_text_entered)
	_edit.focus_exited.connect(func(): _on_text_entered(_edit.text))
	add_child(_edit)

	_plus = Button.new()
	_plus.text = "+"
	_plus.custom_minimum_size = Vector2(46, 0)
	_plus.pressed.connect(func(): _commit(value + step))
	add_child(_plus)

	_refresh_text()


func set_value_silent(v: float) -> void:
	value = clampf(v, min_value, max_value)
	_refresh_text()


func set_enabled(on: bool) -> void:
	_minus.disabled = not on
	_plus.disabled = not on
	_edit.editable = on


func _commit(v: float) -> void:
	var nv := clampf(snappedf(v, 0.0001), min_value, max_value)
	var changed := not is_equal_approx(nv, value)
	value = nv
	_refresh_text()
	if changed:
		value_changed.emit(value)


func _on_text_entered(text: String) -> void:
	var t := text.strip_edges().replace(",", ".")
	if t.is_valid_float():
		_commit(t.to_float())
	else:
		_refresh_text()  # Input tidak valid: kembalikan ke nilai terakhir.
	if _edit.has_focus():
		_edit.release_focus()


func _refresh_text() -> void:
	if _edit == null:
		return
	_edit.text = String.num(value, decimals)
