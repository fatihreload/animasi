extends Control
## Root aplikasi: menerapkan tema dan mengelola navigasi antar halaman.

const AppTheme = preload("res://scripts/ui/app_theme.gd")
const HomePage = preload("res://scripts/ui/pages/home_page.gd")
const NewProjectPage = preload("res://scripts/ui/pages/new_project_page.gd")
const SettingsPage = preload("res://scripts/ui/pages/settings_page.gd")
const PlaceholderPage = preload("res://scripts/ui/pages/placeholder_page.gd")
const EditorPage = preload("res://scripts/ui/pages/editor_page.gd")

# Halaman yang belum punya fitur penuh: dijelaskan jujur lewat PlaceholderPage.
const PLACEHOLDERS := {
	"my_projects": {
		"title": "Proyek Saya",
		"stage": "Stage 5 (penyimpanan proyek)",
		"summary": "Daftar proyek tersimpan akan muncul di sini, lengkap dengan buka, gandakan, hapus, impor, dan ekspor.",
		"empty_note": "Belum ada proyek tersimpan. Penyimpanan proyek belum diimplementasikan.",
		"planned": ["Buka dan lanjutkan proyek", "Gandakan proyek", "Hapus dengan peringatan", "Impor dan ekspor proyek", "Autosave dan backup"],
	},
	"characters": {
		"title": "Character Library",
		"stage": "Stage 2",
		"summary": "Perpustakaan karakter 3D realistis dan kartun dengan skeleton dan rig.",
		"planned": ["Karakter realistis: pria, wanita, anak, dewasa", "Karakter kartun, robot, fantasi, hewan", "Impor model GLB/GLTF", "Pengaturan pakaian dan material"],
	},
	"animations": {
		"title": "Animation Library",
		"stage": "Stage 3",
		"summary": "Gerakan siap pakai dan editor pose.",
		"planned": ["Idle, jalan, lari, lompat, duduk, menari, melambai", "Penggabungan dan blending gerakan", "Editor pose dan IK dasar"],
	},
	"backgrounds": {
		"title": "Background Library",
		"stage": "Stage 6",
		"summary": "Lingkungan 3D siap pakai untuk latar animasi.",
		"planned": ["Studio, rumah, kota, taman, hutan, pantai, pegunungan", "Ruangan dan dunia fantasi", "Pengaturan pencahayaan per lingkungan"],
	},
	"downloads": {
		"title": "Downloads",
		"stage": "Stage 5 (Online Mode)",
		"summary": "Aset yang diunduh dari layanan online dan tetap bisa dipakai saat offline.",
		"planned": ["Unduh karakter, animasi, background, objek", "Kelola cache aset", "Validasi file sebelum dipakai"],
	},
}

var _current: Control


func _ready() -> void:
	theme = AppTheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)

	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = AppTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	go_to("home")


func go_to(page_id: String, page_args: Dictionary = {}) -> void:
	var page := _make_page(page_id, page_args)
	if page == null:
		push_error("Halaman tidak dikenal: %s" % page_id)
		return
	if _current != null:
		remove_child(_current)
		_current.queue_free()
	_current = page
	page.navigate.connect(go_to)
	add_child(page)


func current_page_id() -> String:
	return _current.get_meta("page_id", "") if _current else ""


func _make_page(page_id: String, page_args: Dictionary) -> Control:
	var page: Control = null
	match page_id:
		"home":
			page = HomePage.new()
		"new_project":
			page = NewProjectPage.new()
		"settings":
			page = SettingsPage.new()
		"editor":
			page = EditorPage.new()
		_:
			if PLACEHOLDERS.has(page_id):
				page = PlaceholderPage.new()
				page_args = PLACEHOLDERS[page_id]
	if page == null:
		return null
	page.args = page_args
	page.set_meta("page_id", page_id)
	return page


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		var handled: bool = _current != null and _current.on_back_requested()
		if not handled:
			get_tree().quit()
