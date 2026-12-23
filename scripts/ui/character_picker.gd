extends PanelContainer
## Lembar pemilih karakter di dalam editor: ketuk sebuah kartu untuk menaruhnya di adegan.

signal entry_chosen(entry: Dictionary)
signal closed

const CharacterGrid = preload("res://scripts/ui/character_grid.gd")

var grid: VBoxContainer


func _ready() -> void:
	name = "CharacterPicker"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var head := HBoxContainer.new()
	root.add_child(head)
	var title := Label.new()
	title.text = "Pilih karakter"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "×"
	close.theme_type_variation = "FlatButton"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(48, 0)
	close.pressed.connect(close_picker)
	head.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	grid = CharacterGrid.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	grid.entry_chosen.connect(func(e: Dictionary): entry_chosen.emit(e))


func open_picker() -> void:
	visible = true
	if grid != null and grid.is_node_ready():
		grid.refresh()  # daftar milik pengguna bisa berubah sejak terakhir dibuka


func close_picker() -> void:
	visible = false
	closed.emit()
