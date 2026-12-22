extends "res://scripts/ui/pages/page_base.gd"
## Halaman pengaturan: kualitas grafis, skala UI, grid, dan info perangkat.

var _scale_value: Label


func _ready() -> void:
	var content := build_frame("Settings")

	# --- Grafis ---
	var gfx := add_card(content)
	gfx.add_child(_heading("Kualitas grafis"))
	gfx.add_child(make_label(
		"Low: resolusi render 60%, tanpa bayangan. Medium: 85%, bayangan, MSAA 2x. High: 100%, bayangan detail, MSAA 4x.",
		"SubtleLabel"))
	var quality := OptionButton.new()
	for q in Settings.QUALITY_NAMES:
		quality.add_item(q)
	quality.selected = Settings.graphics_quality
	quality.item_selected.connect(func(i: int): Settings.set_graphics_quality(i))
	gfx.add_child(quality)

	var grid := CheckButton.new()
	grid.text = "Tampilkan grid dan sumbu di editor"
	grid.button_pressed = Settings.show_grid
	grid.toggled.connect(func(on: bool): Settings.set_show_grid(on))
	gfx.add_child(grid)

	# --- Tampilan ---
	var ui := add_card(content)
	ui.add_child(_heading("Ukuran antarmuka"))
	_scale_value = Label.new()
	_scale_value.text = _scale_text(Settings.ui_scale)
	ui.add_child(_scale_value)
	var slider := HSlider.new()
	slider.min_value = Settings.UI_SCALE_MIN
	slider.max_value = Settings.UI_SCALE_MAX
	slider.step = 0.05
	slider.value = Settings.ui_scale
	slider.custom_minimum_size = Vector2(0, 36)
	slider.value_changed.connect(func(v: float): _scale_value.text = _scale_text(v))
	# Terapkan setelah jari dilepas supaya slider tidak bergeser saat ditarik.
	slider.drag_ended.connect(func(changed: bool):
		if changed:
			Settings.set_ui_scale(slider.value))
	ui.add_child(slider)

	# --- Info ---
	var about := add_card(content)
	about.add_child(_heading("Tentang"))
	var lines: Array[String] = [
		"Fati-X 3D Animator v%s" % Settings.APP_VERSION,
		"Engine: Godot %s" % Engine.get_version_info()["string"],
		"Platform: %s" % OS.get_name(),
		"Renderer: %s" % str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"Skala UI efektif: %.2fx (DPI %d)" % [Settings.effective_scale(), DisplayServer.screen_get_dpi()],
		"Data pengguna: %s" % ProjectSettings.globalize_path("user://"),
	]
	for t in lines:
		about.add_child(make_label(t, "SubtleLabel"))


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	return l


func _scale_text(v: float) -> String:
	return "Skala: %d%%" % int(round(v * 100.0))
