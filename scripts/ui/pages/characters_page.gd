extends "res://scripts/ui/pages/page_base.gd"
## Character Library: karakter bawaan (realistis/kartun) dan milik pengguna (kustom + model GLB/GLTF impor).
## Mengetuk kartu membuka halaman detail. Impor model memakai FileDialog atau jalur yang diketik.

const CharacterGrid = preload("res://scripts/ui/character_grid.gd")
const Importer = preload("res://scripts/characters/glb_importer.gd")
const Spec = preload("res://scripts/characters/character_spec.gd")
const AppTheme = preload("res://scripts/ui/app_theme.gd")

var grid: VBoxContainer
var _status: Label
var _dialog: FileDialog
var _path_edit: LineEdit
var _import_btn: Button
var _busy := false


func _ready() -> void:
	var content := build_frame("Character Library")

	var info := add_card(content)
	info.add_child(make_label(
		"Ketuk karakter untuk melihat animasi dan skeleton-nya, menyesuaikan tampilannya, atau memakainya di editor.",
		""))
	info.add_child(make_label(
		"Catatan jujur: karakter \"Realistis\" bawaan berproporsi tubuh manusia yang realistis, tetapi bergaya low-poly "
		+ "buatan kode (bukan foto-realistis). Untuk model yang lebih detail, impor berkas GLB/GLTF Anda sendiri.",
		"SubtleLabel"))

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	info.add_child(row)
	_import_btn = Button.new()
	_import_btn.name = "ImportButton"
	_import_btn.text = "Impor model (GLB/GLTF)"
	_import_btn.theme_type_variation = "AccentButton"
	_import_btn.pressed.connect(_on_import_pressed)
	row.add_child(_import_btn)
	var create := Button.new()
	create.name = "NewCharacterButton"
	create.text = "Buat karakter baru"
	create.pressed.connect(_on_new_character)
	row.add_child(create)
	var toggle := Button.new()
	toggle.name = "PathToggle"
	toggle.text = "Impor dari jalur ▾"
	toggle.toggle_mode = true
	toggle.theme_type_variation = "ToolButton"
	toggle.focus_mode = Control.FOCUS_NONE
	row.add_child(toggle)

	_status = make_label("")
	_status.name = "StatusLabel"
	_status.visible = false
	info.add_child(_status)

	var adv := VBoxContainer.new()
	adv.name = "PathImportBox"
	adv.add_theme_constant_override("separation", 8)
	adv.visible = false
	info.add_child(adv)
	toggle.toggled.connect(func(on: bool):
		adv.visible = on
		toggle.text = "Impor dari jalur ▴" if on else "Impor dari jalur ▾")
	adv.add_child(make_label(
		"Berkas dicek dulu (format, ukuran maks 64 MB, 600 ribu segitiga) lalu disalin ke penyimpanan aplikasi; "
		+ "berkas asli Anda tidak diubah. Pakai hanya model milik sendiri atau berlisensi yang mengizinkan. "
		+ "Ketik jalur lengkap berkas .glb atau .gltf:",
		"SubtleLabel"))
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	adv.add_child(prow)
	_path_edit = LineEdit.new()
	_path_edit.name = "PathEdit"
	_path_edit.placeholder_text = _default_dir().path_join("model.glb")
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_edit.clear_button_enabled = true
	_path_edit.text_submitted.connect(func(_t): _on_path_import())
	prow.add_child(_path_edit)
	var go := Button.new()
	go.name = "PathImportButton"
	go.text = "Impor"
	go.pressed.connect(_on_path_import)
	prow.add_child(go)

	grid = CharacterGrid.new()
	grid.name = "CharacterGrid"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.entry_chosen.connect(_on_entry_chosen)
	content.add_child(grid)

	_dialog = FileDialog.new()
	_dialog.name = "ImportDialog"
	_dialog.title = "Pilih model GLB/GLTF"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.glb, *.gltf ; Model 3D (GLB/GLTF)"])
	_dialog.ok_button_text = "Impor"
	_dialog.cancel_button_text = "Batal"
	_dialog.min_size = Vector2i(600, 600)
	_dialog.file_selected.connect(func(p: String): import_file(p))
	add_child(_dialog)


# ------------------------------------------------------------------ aksi

func _on_entry_chosen(entry: Dictionary) -> void:
	navigate.emit("character_detail", {"entry": entry})


func _on_new_character() -> void:
	navigate.emit("character_detail", {"new": true})


func _default_dir() -> String:
	if OS.get_name() == "Android":
		return "/storage/emulated/0/Download"
	var d := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	return d if d != "" else OS.get_user_data_dir()


func _on_import_pressed() -> void:
	if OS.get_name() == "Android":
		# Menjelajah berkas di luar folder aplikasi butuh izin akses penyimpanan.
		var granted := OS.get_granted_permissions()
		var has_all := false
		for g in granted:
			if str(g).ends_with("MANAGE_EXTERNAL_STORAGE") or str(g).ends_with("READ_EXTERNAL_STORAGE"):
				has_all = true
		if not has_all:
			OS.request_permissions()
			_set_status("Izinkan akses penyimpanan di pengaturan Android, lalu ketuk \"Impor model\" lagi. "
				+ "Jika dialog tidak menampilkan berkas, ketuk \"Impor dari jalur\" lalu ketik jalur berkasnya.", false)
	_dialog.current_dir = _default_dir()
	_dialog.popup_centered_ratio(0.9)


func _on_path_import() -> void:
	var p := _path_edit.text.strip_edges()
	if p.is_empty():
		_set_status("Ketik jalur berkas .glb atau .gltf lebih dulu.", true)
		return
	import_file(p)


## Impor satu berkas. Coroutine: beri satu-dua frame agar pesan "Mengimpor…" tampil sebelum proses berat.
## Hasil: {ok, entry?, already?, error?}.
func import_file(path: String) -> Dictionary:
	if _busy:
		return {"ok": false, "error": "Impor lain sedang berjalan."}
	_busy = true
	_import_btn.disabled = true
	_set_status("Mengimpor %s …" % path.get_file(), false)
	await get_tree().process_frame
	await get_tree().process_frame
	var r := Importer.import_from_path(path)
	_busy = false
	if is_instance_valid(_import_btn):
		_import_btn.disabled = false
	if not r["ok"]:
		_set_status("Gagal mengimpor: %s" % r["error"], true)
		return r
	var nm := str(r["entry"]["name"])
	if r.get("already", false):
		_set_status("\"%s\" sudah ada di pustaka (isi berkas sama), jadi tidak diimpor ulang." % nm, false)
	else:
		_set_status("Berhasil mengimpor \"%s\". Ketuk kartunya di tab Milik saya untuk melihat dan memakainya." % nm, false)
	if grid != null:
		grid.set_tab("mine")
	return r


func _set_status(text: String, is_error: bool) -> void:
	_status.visible = text != ""
	_status.text = text
	_status.add_theme_color_override("font_color", AppTheme.DANGER if is_error else AppTheme.OK)
