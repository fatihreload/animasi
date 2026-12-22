extends Node
## Pengaturan aplikasi (autoload "Settings").
## Disimpan di user://settings.cfg dan dimuat otomatis saat aplikasi dibuka.

signal changed(key: String)

const SAVE_PATH := "user://settings.cfg"
const APP_VERSION := "0.1.0"
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]
const UI_SCALE_MIN := 0.75
const UI_SCALE_MAX := 1.5

var graphics_quality: int = 1
var ui_scale: float = 1.0
var show_grid: bool = true


func _ready() -> void:
	load_settings()
	apply_ui_scale()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return  # Pertama kali dijalankan: pakai nilai bawaan.
	graphics_quality = clampi(int(cfg.get_value("graphics", "quality", graphics_quality)), 0, 2)
	ui_scale = clampf(float(cfg.get_value("ui", "scale", ui_scale)), UI_SCALE_MIN, UI_SCALE_MAX)
	show_grid = bool(cfg.get_value("editor", "show_grid", show_grid))


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", graphics_quality)
	cfg.set_value("ui", "scale", ui_scale)
	cfg.set_value("editor", "show_grid", show_grid)
	return cfg.save(SAVE_PATH)


func set_graphics_quality(value: int) -> void:
	graphics_quality = clampi(value, 0, 2)
	save_settings()
	changed.emit("graphics_quality")


func set_ui_scale(value: float) -> void:
	ui_scale = clampf(value, UI_SCALE_MIN, UI_SCALE_MAX)
	apply_ui_scale()
	save_settings()
	changed.emit("ui_scale")


func set_show_grid(value: bool) -> void:
	show_grid = value
	save_settings()
	changed.emit("show_grid")


## Skala dasar dari kepadatan layar (1 dp = 1/160 inci), minimal 1.0 agar desktop tetap normal.
func base_scale() -> float:
	var dpi := DisplayServer.screen_get_dpi()
	if dpi <= 0:
		return 1.0
	return clampf(float(dpi) / 160.0, 1.0, 4.0)


func effective_scale() -> float:
	return base_scale() * ui_scale


## Jarak aman (notch / bilah sistem) dalam satuan UI. Hanya relevan di Android.
func safe_insets() -> Dictionary:
	var out := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.get_name() != "Android":
		return out
	var win := get_window()
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win == null or safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return out
	var win_size := Vector2(win.size)
	var sc := maxf(win.content_scale_factor, 0.01)
	out["left"] = maxf(0.0, safe.position.x) / sc
	out["top"] = maxf(0.0, safe.position.y) / sc
	out["right"] = maxf(0.0, win_size.x - safe.end.x) / sc
	out["bottom"] = maxf(0.0, win_size.y - safe.end.y) / sc
	return out


func apply_ui_scale() -> void:
	var win := get_window()
	if win == null:
		return
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = Vector2i.ZERO
	win.content_scale_factor = effective_scale()
