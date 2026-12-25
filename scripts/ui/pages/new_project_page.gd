extends "res://scripts/ui/pages/page_base.gd"
## Halaman Proyek Baru: beri nama proyek lalu buka editor.

const MAX_NAME_LENGTH := 60

var _name_edit: LineEdit
var _error: Label


func _ready() -> void:
	var content := build_frame("Proyek Baru")

	var card := add_card(content)
	var l := Label.new()
	l.text = "Nama proyek"
	card.add_child(l)

	_name_edit = LineEdit.new()
	_name_edit.text = "Proyek Tanpa Judul"
	_name_edit.max_length = MAX_NAME_LENGTH
	_name_edit.select_all_on_focus = true
	_name_edit.clear_button_enabled = true
	_name_edit.text_submitted.connect(func(_t): _create())
	card.add_child(_name_edit)

	_error = Label.new()
	_error.add_theme_color_override("font_color", Color("ef5b6b"))
	_error.visible = false
	card.add_child(_error)

	var create := Button.new()
	create.text = "Buat dan Buka Editor"
	create.theme_type_variation = "AccentButton"
	create.pressed.connect(_create)
	card.add_child(create)

	var info := add_card(content)
	info.add_child(make_label("Catatan Stage 3", "SubtleLabel"))
	info.add_child(make_label(
		"Editor sudah bisa menambah objek 3D dan karakter (menu + Objek), memilih, dan mengubahnya. Penyimpanan proyek ke "
		+ "penyimpanan lokal baru hadir di Stage 5, jadi isi editor belum tersimpan saat Anda keluar.",
		"SubtleLabel"))


func _create() -> void:
	var project_name := _name_edit.text.strip_edges()
	if project_name.is_empty():
		_error.text = "Nama proyek tidak boleh kosong."
		_error.visible = true
		return
	_error.visible = false
	navigate.emit("editor", {"project_name": project_name})
