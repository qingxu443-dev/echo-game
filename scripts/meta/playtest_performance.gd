class_name PlaytestPerformance
extends RefCounted

const BATCH_SIZE := 120

var _scene_path: String = ""
var _encounter: String = ""
var _previous_tick: int = -1
var _frame_times := PackedInt64Array()
var _engine_static_bytes: int = 0
var _load_path: String = ""
var _load_start: int = -1


func begin(window: Window) -> void:
	PlaytestLog.performance_sample("performance_setup", {
		"os": OS.get_name(), "processor": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(), "backend": DisplayServer.get_name(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"window_width": window.size.x, "window_height": window.size.y,
		"vsync": DisplayServer.window_get_vsync_mode(), "fps_limit": Engine.max_fps,
	})


func scene_changed(scene_path: String, encounter: String, now: int) -> void:
	_flush()
	_scene_path = scene_path
	_encounter = encounter
	_previous_tick = -1
	if _load_start >= 0 and _load_path == scene_path:
		PlaytestLog.performance_sample("scene_load", {
			"scene": scene_path, "encounter": encounter, "elapsed_us": now - _load_start,
		})
	cancel_load()


func start_load(path: String, now: int) -> void:
	_load_path = path
	_load_start = now


func cancel_load() -> void:
	_load_path = ""
	_load_start = -1


func observe_frame(now: int, active: bool) -> void:
	if not active or _scene_path.is_empty():
		_previous_tick = -1
		return
	if _previous_tick >= 0 and now > _previous_tick:
		_frame_times.append(now - _previous_tick)
	_previous_tick = now
	if _frame_times.size() == 1 or _frame_times.size() >= BATCH_SIZE:
		_engine_static_bytes = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	if _frame_times.size() >= BATCH_SIZE: _flush()


func finish() -> void:
	_flush()


func _flush() -> void:
	if _frame_times.is_empty(): return
	PlaytestLog.performance_sample("frame_batch", {
		"scene": _scene_path, "encounter": _encounter,
		"frame_us": Array(_frame_times),
		"engine_static_bytes": _engine_static_bytes,
	})
	_frame_times.clear()
