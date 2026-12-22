extends RefCounted
## Tema gelap Fati-X: dark charcoal dengan aksen biru-ungu.
## Dipakai lewat AppTheme.build() lalu di-assign ke root Control.

const BG := Color("14161a")
const PANEL := Color("1e2128")
const PANEL_2 := Color("262a33")
const BORDER := Color("353a47")
const TEXT := Color("e6e8ee")
const SUBTEXT := Color("9aa1b2")
const ACCENT := Color("6c7bff")
const ACCENT_2 := Color("8b5cf6")
const DANGER := Color("ef5b6b")
const OK := Color("4ade80")

const FONT_SIZE := 18
const RADIUS := 10


static func box(bg: Color, radius: int = RADIUS, border: Color = Color(0, 0, 0, 0), border_w: int = 0, mx: int = 16, my: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE

	# Label
	t.set_color("font_color", "Label", TEXT)
	t.set_type_variation("HeadingLabel", "Label")
	t.set_font_size("font_size", "HeadingLabel", 28)
	t.set_color("font_color", "HeadingLabel", TEXT)
	t.set_type_variation("SubtleLabel", "Label")
	t.set_color("font_color", "SubtleLabel", SUBTEXT)
	t.set_font_size("font_size", "SubtleLabel", 15)

	# Button
	t.set_stylebox("normal", "Button", box(PANEL_2, RADIUS, BORDER, 1))
	t.set_stylebox("hover", "Button", box(PANEL_2.lightened(0.08), RADIUS, ACCENT, 1))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(0.35), RADIUS, ACCENT, 1))
	t.set_stylebox("disabled", "Button", box(PANEL, RADIUS, BORDER, 1))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), RADIUS, ACCENT, 2))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", SUBTEXT.darkened(0.3))

	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", box(ACCENT, RADIUS))
	t.set_stylebox("hover", "AccentButton", box(ACCENT.lightened(0.12), RADIUS))
	t.set_stylebox("pressed", "AccentButton", box(ACCENT_2, RADIUS))
	t.set_stylebox("disabled", "AccentButton", box(ACCENT.darkened(0.5), RADIUS))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "AccentButton", Color.WHITE)

	t.set_type_variation("DangerButton", "Button")
	t.set_stylebox("normal", "DangerButton", box(DANGER.darkened(0.45), RADIUS, DANGER, 1))
	t.set_stylebox("hover", "DangerButton", box(DANGER.darkened(0.3), RADIUS, DANGER, 1))
	t.set_stylebox("pressed", "DangerButton", box(DANGER, RADIUS, DANGER, 1))

	t.set_type_variation("FlatButton", "Button")
	t.set_stylebox("normal", "FlatButton", box(Color(0, 0, 0, 0), RADIUS))
	t.set_stylebox("hover", "FlatButton", box(PANEL_2, RADIUS))
	t.set_stylebox("pressed", "FlatButton", box(ACCENT.darkened(0.4), RADIUS))
	t.set_stylebox("focus", "FlatButton", box(Color(0, 0, 0, 0), RADIUS, ACCENT, 2))

	# Tombol toolbar editor: padding horizontal lebih kecil agar muat di layar portrait sempit.
	t.set_type_variation("ToolButton", "Button")
	t.set_stylebox("normal", "ToolButton", box(PANEL_2, RADIUS, BORDER, 1, 10, 10))
	t.set_stylebox("hover", "ToolButton", box(PANEL_2.lightened(0.08), RADIUS, ACCENT, 1, 10, 10))
	t.set_stylebox("pressed", "ToolButton", box(ACCENT.darkened(0.35), RADIUS, ACCENT, 1, 10, 10))
	t.set_stylebox("focus", "ToolButton", box(Color(0, 0, 0, 0), RADIUS, ACCENT, 2, 10, 10))
	t.set_type_variation("ToolMenu", "MenuButton")
	t.set_stylebox("normal", "ToolMenu", box(PANEL_2, RADIUS, BORDER, 1, 10, 10))
	t.set_stylebox("hover", "ToolMenu", box(PANEL_2.lightened(0.08), RADIUS, ACCENT, 1, 10, 10))
	t.set_stylebox("pressed", "ToolMenu", box(ACCENT.darkened(0.35), RADIUS, ACCENT, 1, 10, 10))
	t.set_stylebox("focus", "ToolMenu", box(Color(0, 0, 0, 0), RADIUS, ACCENT, 2, 10, 10))

	# Tombol transparan yang menutupi seluruh kartu (kartu menentukan ukurannya sendiri).
	t.set_type_variation("TileButton", "Button")
	t.set_stylebox("normal", "TileButton", box(Color(0, 0, 0, 0), 14))
	t.set_stylebox("hover", "TileButton", box(Color(1, 1, 1, 0.06), 14))
	t.set_stylebox("pressed", "TileButton", box(Color(1, 1, 1, 0.14), 14))
	t.set_stylebox("focus", "TileButton", box(Color(0, 0, 0, 0), 14, ACCENT, 2))

	# Toggle buttons (CheckButton / CheckBox)
	for ty in ["CheckButton", "CheckBox"]:
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, TEXT)
		t.set_color("font_pressed_color", ty, TEXT)
		t.set_stylebox("normal", ty, box(Color(0, 0, 0, 0), RADIUS, Color(0, 0, 0, 0), 0, 6, 10))
		t.set_stylebox("pressed", ty, box(Color(0, 0, 0, 0), RADIUS, Color(0, 0, 0, 0), 0, 6, 10))
		t.set_stylebox("hover", ty, box(Color(0, 0, 0, 0), RADIUS, Color(0, 0, 0, 0), 0, 6, 10))
		t.set_stylebox("focus", ty, box(Color(0, 0, 0, 0), RADIUS, ACCENT, 2, 6, 10))

	# Containers / panels
	t.set_stylebox("panel", "PanelContainer", box(PANEL, RADIUS, BORDER, 1, 14, 14))
	t.set_stylebox("panel", "Panel", box(PANEL, RADIUS, BORDER, 1))
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", box(PANEL, 14, BORDER, 1, 18, 18))
	t.set_type_variation("BarPanel", "PanelContainer")
	t.set_stylebox("panel", "BarPanel", box(PANEL, 0, BORDER, 0, 8, 6))

	# LineEdit
	t.set_stylebox("normal", "LineEdit", box(BG, RADIUS, BORDER, 1))
	t.set_stylebox("focus", "LineEdit", box(BG, RADIUS, ACCENT, 2))
	t.set_stylebox("read_only", "LineEdit", box(PANEL, RADIUS, BORDER, 1))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", SUBTEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", ACCENT.darkened(0.3))

	# OptionButton / MenuButton
	for ty in ["OptionButton", "MenuButton"]:
		t.set_stylebox("normal", ty, box(PANEL_2, RADIUS, BORDER, 1))
		t.set_stylebox("hover", ty, box(PANEL_2.lightened(0.08), RADIUS, ACCENT, 1))
		t.set_stylebox("pressed", ty, box(ACCENT.darkened(0.35), RADIUS, ACCENT, 1))
		t.set_stylebox("disabled", ty, box(PANEL, RADIUS, BORDER, 1))
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, TEXT)
		t.set_color("font_pressed_color", ty, TEXT)
		t.set_color("font_focus_color", ty, TEXT)

	# Popup menu (dropdown)
	t.set_stylebox("panel", "PopupMenu", box(PANEL, RADIUS, BORDER, 1, 6, 6))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT.darkened(0.35), 8, Color(0, 0, 0, 0), 0, 10, 10))
	t.set_stylebox("separator", "PopupMenu", box(BORDER, 0, Color(0, 0, 0, 0), 0, 0, 0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 14)
	t.set_constant("item_start_padding", "PopupMenu", 12)
	t.set_constant("item_end_padding", "PopupMenu", 12)
	t.set_stylebox("panel", "PopupPanel", box(PANEL, RADIUS, BORDER, 1, 8, 8))

	# Dialog / embedded window
	t.set_stylebox("embedded_border", "Window", box(PANEL, 14, BORDER, 1, 18, 18))
	t.set_stylebox("embedded_unfocused_border", "Window", box(PANEL, 14, BORDER, 1, 18, 18))
	t.set_color("title_color", "Window", TEXT)
	t.set_font_size("title_font_size", "Window", 20)
	t.set_constant("title_height", "Window", 44)

	# Slider
	t.set_stylebox("slider", "HSlider", box(BORDER, 4, Color(0, 0, 0, 0), 0, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 4, Color(0, 0, 0, 0), 0, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT.lightened(0.15), 4, Color(0, 0, 0, 0), 0, 0, 3))

	# Scrollbars (tipis, tidak menutup konten)
	for ty in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", ty, box(Color(0, 0, 0, 0), 4, Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber", ty, box(BORDER, 4, Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber_highlight", ty, box(ACCENT.darkened(0.2), 4, Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber_pressed", ty, box(ACCENT, 4, Color(0, 0, 0, 0), 0, 3, 3))

	# ColorPickerButton
	t.set_stylebox("normal", "ColorPickerButton", box(PANEL_2, RADIUS, BORDER, 1))
	t.set_stylebox("hover", "ColorPickerButton", box(PANEL_2.lightened(0.08), RADIUS, ACCENT, 1))
	t.set_stylebox("pressed", "ColorPickerButton", box(PANEL_2, RADIUS, ACCENT, 2))

	return t
