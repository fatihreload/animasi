extends VBoxContainer
## Grid karakter dengan tab kategori dan thumbnail. Dipakai halaman Character Library dan pemilih karakter di editor.
## Sinyal `entry_chosen(entry)` dipancarkan saat sebuah kartu diketuk.

signal entry_chosen(entry: Dictionary)

const Library = preload("res://scripts/characters/character_library.gd")
const Builtin = preload("res://scripts/characters/builtin_characters.gd")
const Thumbs = preload("res://scripts/characters/thumbnail_renderer.gd")
const AppTheme = preload("res://scripts/ui/app_theme.gd")

const MIN_CARD_WIDTH := 150.0
const GAP := 12.0

var thumbs: Node
var _tab := "realistic"
var _tab_buttons := {}
var _grid: GridContainer
var _empty: Label
var _warn: Label
var _cards: Array = []            # [{key, rect(TextureRect), entry}]
var _group := ButtonGroup.new()


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	thumbs = Thumbs.new()
	thumbs.name = "Thumbnails"
	add_child(thumbs)
	thumbs.thumbnail_ready.connect(_on_thumbnail_ready)

	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 8)
	add_child(tabs)
	for cat in Builtin.CATEGORIES:
		var b := Button.new()
		b.name = "Tab_" + cat["id"]
		b.text = cat["label"]
		b.toggle_mode = true
		b.button_group = _group
		b.theme_type_variation = "ToolButton"
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggled.connect(func(on: bool): if on: set_tab(cat["id"]))
		tabs.add_child(b)
		_tab_buttons[cat["id"]] = b
	(_tab_buttons[_tab] as Button).set_pressed_no_signal(true)

	_warn = Label.new()
	_warn.name = "ScanWarning"
	_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn.add_theme_color_override("font_color", Color("ffb020"))
	_warn.visible = false
	add_child(_warn)

	_empty = Label.new()
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.theme_type_variation = "SubtleLabel"
	_empty.visible = false
	add_child(_empty)

	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_grid)

	resized.connect(_update_layout)
	refresh()


func current_tab() -> String:
	return _tab


func set_tab(id: String) -> void:
	if not _tab_buttons.has(id):
		return
	_tab = id
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == id)
	refresh()


## Bangun ulang kartu untuk tab aktif.
func refresh() -> void:
	if _grid == null:
		return
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_cards.clear()
	var entries := Library.entries_in(_tab)
	# Berkas pengguna yang rusak tidak dihapus; hanya diberi tahu.
	_warn.visible = _tab == "mine" and not Library.scan_errors.is_empty()
	if _warn.visible:
		_warn.text = "⚠ %d berkas karakter tidak bisa dibaca dan dibiarkan apa adanya di penyimpanan aplikasi:\n%s" % [
			Library.scan_errors.size(), "\n".join(Library.scan_errors.slice(0, 3))]
	_empty.visible = entries.is_empty()
	if entries.is_empty():
		_empty.text = "Belum ada karakter milik Anda.\nImpor model GLB/GLTF, atau sesuaikan karakter bawaan lalu simpan."
	for e in entries:
		_grid.add_child(_make_card(e))
	_update_layout()


func _make_card(entry: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.name = "Card_" + str(entry["id"])
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", AppTheme.box(AppTheme.PANEL_2, 14, AppTheme.BORDER, 1, 8, 8))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var img := TextureRect.new()
	img.name = "Thumb"
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.custom_minimum_size = Vector2(0, 120)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(img)

	var name_l := Label.new()
	name_l.text = str(entry["name"])
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_l)

	var sub := Label.new()
	sub.text = _subtitle(entry)
	sub.theme_type_variation = "SubtleLabel"
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sub)

	var hit := Button.new()
	hit.name = "Hit"
	hit.theme_type_variation = "TileButton"
	hit.focus_mode = Control.FOCUS_NONE
	hit.pressed.connect(func(): entry_chosen.emit(entry))
	card.add_child(hit)

	var key := Library.thumbnail_key(entry)
	var tex: Texture2D = thumbs.request(entry)
	if tex != null:
		img.texture = tex
	_cards.append({"key": key, "rect": img, "entry": entry})
	return card


func _subtitle(entry: Dictionary) -> String:
	match str(entry.get("source", "")):
		"builtin", "custom":
			var sp: Dictionary = entry["spec"]
			if sp["rig"] == "quadruped":
				return "Hewan · berkaki empat"
			var kind := "Anak" if sp["age"] == "child" else "Dewasa"
			return "%s · %.2f m" % [kind, float(sp["height"])]
		"bundled":
			return "Model GLB · CC0"
		"imported":
			return "GLB · %d segitiga" % int((entry["meta"] as Dictionary).get("triangles", 0))
	return ""


func _on_thumbnail_ready(key: String, tex: Texture2D) -> void:
	for c in _cards:
		if c["key"] == key and is_instance_valid(c["rect"]):
			(c["rect"] as TextureRect).texture = tex


func _update_layout() -> void:
	if _grid == null:
		return
	var w := maxf(size.x, 1.0)
	var cols := maxi(2, int((w + GAP) / (MIN_CARD_WIDTH + GAP)))
	_grid.columns = cols
	var card_w := (w - GAP * float(cols - 1)) / float(cols)
	for c in _cards:
		if is_instance_valid(c["rect"]):
			(c["rect"] as TextureRect).custom_minimum_size = Vector2(0, maxf(card_w - 16.0, 80.0))
