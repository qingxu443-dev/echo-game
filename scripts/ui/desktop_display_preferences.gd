class_name DesktopDisplayPreferences
extends RefCounted

const WINDOW_SCALES := [100, 125, 150]
const SECTION := "display"
const WIDE_UNIT := Vector2i(16, 9)
const DESIGN_UNITS := 80

static var large_type: bool = false
var window_scale: int = 100
var path: String


func _init(save_path: String) -> void:
	path = save_path
	large_type = false
	var config := ConfigFile.new()
	if config.load(path) != OK: return
	var saved_type: Variant = config.get_value(SECTION, "large_type", false)
	large_type = saved_type if saved_type is bool else false
	var saved_scale: Variant = config.get_value(SECTION, "window_scale", 100)
	if saved_scale is int and WINDOW_SCALES.has(saved_scale):
		window_scale = saved_scale


func save(type_enabled: bool, scale_percent: int) -> bool:
	if not WINDOW_SCALES.has(scale_percent): return false
	var config := ConfigFile.new()
	if FileAccess.file_exists(path) and config.load(path) != OK: return false
	config.set_value(SECTION, "large_type", type_enabled)
	config.set_value(SECTION, "window_scale", scale_percent)
	if not SaveFile.write_config(path, config): return false
	large_type = type_enabled
	window_scale = scale_percent
	return true


static func window_target(area: Rect2i, decorations: Vector2i, percent: int) -> Rect2i:
	var usable := area.size - decorations
	var units := mini(DESIGN_UNITS * percent / 100, mini(usable.x / WIDE_UNIT.x, usable.y / WIDE_UNIT.y))
	if units <= 0: return Rect2i()
	var client := WIDE_UNIT * units
	return Rect2i(area.position + (area.size - client - decorations) / 2, client)


func apply_window(window: Window) -> void:
	if DisplayServer.get_name() not in ["Windows", "macOS", "X11", "Wayland"]: return
	var area := DisplayServer.screen_get_usable_rect(window.current_screen)
	if area.size == Vector2i.ZERO: return
	window.mode = Window.MODE_WINDOWED
	var decorations := (window.get_size_with_decorations() - window.size).max(Vector2i.ZERO)
	var target := window_target(area, decorations, window_scale)
	if target.size == Vector2i.ZERO: return
	var client_offset := window.position - window.get_position_with_decorations()
	window.size = target.size
	window.position = target.position + client_offset


static func line_size(font: Font, value: String, width: float, base: int) -> int:
	if not large_type: return base
	var larger := base + 2
	return larger if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, larger).x <= width else base


static func block_size(font: Font, value: String, width: float, base: int, max_lines: int) -> int:
	if not large_type: return base
	var larger := base + 2
	var lines := WrappedText.split(font, value, width, larger, max_lines + 1, false)
	return larger if lines.size() <= max_lines else base
