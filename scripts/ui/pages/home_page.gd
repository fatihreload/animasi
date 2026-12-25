extends "res://scripts/ui/pages/page_base.gd"
## Halaman utama: kartu navigasi ke semua halaman aplikasi.

const AppTheme = preload("res://scripts/ui/app_theme.gd")

# [page_id, judul, deskripsi, tersedia sekarang?]
const ENTRIES: Array = [
	["new_project", "Proyek Baru", "Mulai proyek animasi dan buka editor 3D.", true],
	["my_projects", "Proyek Saya", "Buka, gandakan, atau hapus proyek.", true],
	["characters", "Character Library", "Karakter realistis dan kartun.", true],
	["animations", "Animation Library", "Gerakan siap pakai, blend, dan campuran.", true],
	["backgrounds", "Background Library", "Lingkungan dan latar 3D.", true],
	["downloads", "Downloads", "Aset online yang sudah diunduh.", true],
	["settings", "Settings", "Kualitas grafis dan tampilan.", true],
]

var _grid: GridContainer


func _ready() -> void:
	var content := build_frame("Fati-X 3D Animator", false)

	var hero := add_card(content)
	var title := make_label("Studio animasi 3D di ponsel Anda", "HeadingLabel")
	hero.add_child(title)
	hero.add_child(make_label(
		"Mode Offline aktif. Tidak perlu login atau internet untuk membuat dan menyunting.", "SubtleLabel"))
	var badge := Label.new()
	badge.text = "● OFFLINE  ·  v%s  ·  Stage 3" % Settings.APP_VERSION
	badge.add_theme_color_override("font_color", AppTheme.OK)
	hero.add_child(badge)

	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_grid)
	for e in ENTRIES:
		_grid.add_child(_make_tile(e[0], e[1], e[2], e[0] == "new_project"))

	resized.connect(_update_columns)
	_update_columns()


func on_back_requested() -> bool:
	return false  # Di Home, tombol kembali Android menutup aplikasi.


func _update_columns() -> void:
	if _grid:
		_grid.columns = 2 if size.x < 700.0 else 3


## Kartu navigasi. Kartu (PanelContainer) menentukan tingginya dari isi teks yang membungkus,
## lalu tombol transparan di atasnya menangkap ketukan. Dengan begitu judul panjang
## tidak terpotong di layar sempit.
func _make_tile(page_id: String, title: String, desc: String, primary: bool) -> Control:
	var card := PanelContainer.new()
	card.name = "Tile_" + page_id
	card.custom_minimum_size = Vector2(0, 96)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", AppTheme.box(
		AppTheme.ACCENT if primary else AppTheme.PANEL_2, 14, AppTheme.BORDER, 0 if primary else 1, 16, 14))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 20)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if primary:
		t.add_theme_color_override("font_color", Color.WHITE)
	box.add_child(t)

	var d := Label.new()
	d.text = desc
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.theme_type_variation = "SubtleLabel"
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if primary:
		d.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	box.add_child(d)

	var hit := Button.new()
	hit.name = "Hit"
	hit.theme_type_variation = "TileButton"
	hit.focus_mode = Control.FOCUS_ALL
	hit.pressed.connect(func(): navigate.emit(page_id, {}))
	card.add_child(hit)  # Terakhir = paling atas, menerima ketukan.
	return card
