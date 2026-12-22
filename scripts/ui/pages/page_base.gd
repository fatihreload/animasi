extends Control
## Dasar semua halaman non-editor: kerangka standar dengan bar atas dan isi yang bisa di-scroll.

signal navigate(page_id: String, args: Dictionary)

const MAX_CONTENT_WIDTH := 900.0

var args: Dictionary = {}

var _margin: MarginContainer


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Dipanggil saat tombol kembali (Android) ditekan. Return true jika sudah ditangani.
func on_back_requested() -> bool:
	navigate.emit("home", {})
	return true


## Bangun kerangka halaman dan kembalikan container isi.
func build_frame(title: String, show_back: bool = true) -> VBoxContainer:
	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_margin.add_child(root)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	if show_back:
		var back := Button.new()
		back.text = "‹ Kembali"
		back.theme_type_variation = "FlatButton"
		back.pressed.connect(func(): on_back_requested())
		bar.add_child(back)
	var lbl := Label.new()
	lbl.text = title
	lbl.theme_type_variation = "HeadingLabel"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)

	resized.connect(_update_margins)
	_update_margins()
	return content


func _update_margins() -> void:
	if _margin == null:
		return
	var ins := Settings.safe_insets()
	var side := maxf(16.0, (size.x - MAX_CONTENT_WIDTH) * 0.5)
	_margin.add_theme_constant_override("margin_left", int(side + ins["left"]))
	_margin.add_theme_constant_override("margin_right", int(side + ins["right"]))
	_margin.add_theme_constant_override("margin_top", int(14 + ins["top"]))
	_margin.add_theme_constant_override("margin_bottom", int(14 + ins["bottom"]))


## Label teks biasa dengan wrap, siap ditambahkan ke container.
func make_label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if variation != "":
		l.theme_type_variation = variation
	return l


## Tambahkan kartu (PanelContainer) ke `parent` dan kembalikan VBox di dalamnya.
func add_card(parent: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	return box
