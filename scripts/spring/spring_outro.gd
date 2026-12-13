class_name SpringOutro
extends Control

const SCENE_PATH := "res://scenes/spring/spring_outro.tscn"
const TITLE_PATH := "res://scenes/menu/main_menu.tscn"
const VIEW := Vector2(1280, 720)
const EXIT_BUTTON := Rect2(480, 620, 320, 52)
const DURATION := 3.2
## 区域结束提示按 finish_reason 区分：春季版本结束提示夏之境，夏季版本结束提示秋之境。
const NOTICE := "夏之境尚未开放，后续内容敬请期待。"
const NOTICE_BY_REASON := {
	"winter_cleared": "未集齐四时花露，本次旅程止步于冬末（结局一）。",
	"autumn_cleared": "冬之境暂未开放，本局未尽之春结束。",
	"summer_cleared": "秋之境暂未开放，本局未尽之春结束。",
	"cleared": "夏之境尚未开放，后续内容敬请期待。",
	"finale": "四时流转已归于完满，达成结局二（终焉真结局）。",
}
const EXIT_NOTICE := "本次旅程到此结束，请先返回标题。"
const WITNESS_RECTS: Array[Rect2] = [
	Rect2(276, 398, 232, 36),
	Rect2(524, 398, 232, 36),
	Rect2(772, 398, 232, 36),
]

var run_path := SpringRun.SAVE_PATH
var run: SpringRun
var elapsed := 0.0
var status_message := ""
var leaving := false


static func is_complete(candidate: SpringRun) -> bool:
	return candidate != null and candidate.finished and candidate.finish_reason in ["cleared", "summer_cleared", "autumn_cleared", "winter_cleared", "finale"]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	run = SpringRun.load_from_file(run_path)
	if not is_complete(run) or not run.pending_battle_settlement.is_empty():
		status_message = "暂时无法读取已确认的区域通关记录。\n原存档已保留，请返回标题后重试结算。"
		elapsed = DURATION
	queue_redraw()


func ready_to_exit() -> bool:
	return elapsed >= DURATION


func _process(delta: float) -> void:
	if leaving: return
	elapsed += maxf(0, delta)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if SceneTravel.intercept(self, event) or leaving: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		if not ready_to_exit(): elapsed = DURATION
		else: _return_to_title()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if leaving: return
	var pressed := false
	var point := Vector2.ZERO
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION: return
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		point = event.position
	elif event is InputEventScreenTouch:
		pressed = event.pressed
		point = event.position
	if not pressed: return
	var mapped_point := GameplayHudLayout.map_fit(size).affine_inverse() * point
	if not ready_to_exit():
		elapsed = DURATION
	elif run != null and run.finish_reason == "finale" and _try_pick_witness(mapped_point):
		pass
	elif EXIT_BUTTON.has_point(mapped_point):
		_return_to_title()
	queue_redraw()
	accept_event()


func _try_pick_witness(mapped_point: Vector2) -> bool:
	var opts := SpringEnding.FINALE_WITNESS_OPTIONS
	for i in range(mini(WITNESS_RECTS.size(), opts.size())):
		if WITNESS_RECTS[i].has_point(mapped_point):
			var cid := str(opts[i]["id"])
			run.collectible_state["finale_witness_choice"] = cid
			run.save_to_file(run_path)
			if run_path == SpringRun.SAVE_PATH:
				JourneyArchive.record_witness_choice(cid)
			return true
	return false


func _return_to_title() -> void:
	if leaving: return
	var error := _change_scene(TITLE_PATH)
	if error != OK:
		status_message = "暂时无法返回标题，通关结果仍已保留。\n请再次点击返回，或稍后重试。"
		queue_redraw()
		return
	leaving = true
	SpringBattleBridge.clear_pending()
	SpringBattleBridge.last_result = {}
	SpringBattleBridge.requested_mode = ""
	SpringBattleBridge.tutorial_loadout_requested = false
	SpringBattleBridge.starting_loadout.clear()
	SpringBattleBridge.last_transition_message = ""
	SpringBattleBridge.restore_map = false
	SpringBattleBridge.suspended_map = {}
	SpringRegionProgression.clear_pending_transition()
	if is_complete(run) and run.pending_battle_settlement.is_empty(): SessionSave.clear()


func _change_scene(path: String) -> Error:
	return get_tree().change_scene_to_file(path)


func _draw() -> void:
	var fit := GameplayHudLayout.map_fit(size)
	draw_set_transform(fit.origin, 0, fit.get_scale())
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#121c20"))
	var title_alpha := clampf(elapsed / 0.8, 0, 1)
	var story_alpha := clampf((elapsed - 0.8) / 0.8, 0, 1)
	var notice_alpha := clampf((elapsed - 1.8) / 0.8, 0, 1)
	for index in range(22):
		var point := Vector2(fposmod(61 + index * 83 + sin(elapsed + index) * 12, VIEW.x), fposmod(index * 47 + elapsed * 14, VIEW.y))
		draw_circle(point, 1.5 + index % 3, Color(0.85, 0.65, 0.65, 0.15 * title_alpha))
	var panel := Rect2(230, 114, 820, 468)
	draw_rect(panel, Color(0.10, 0.14, 0.15, title_alpha))
	draw_rect(panel, Color(UiPalette.GOLD, 0.6 * title_alpha), false, 1.5)
	var font := ThemeDB.fallback_font
	# 「未尽之春」是一整季的名字，四季都走它；标题不再写死春之境。
	draw_string(font, Vector2(280, 154), "E C H O  /  未尽之春 · 章节收尾", HORIZONTAL_ALIGNMENT_LEFT, 720, 14, Color(UiPalette.GOLD, title_alpha))
	# 按本局真正的原因取文案：写死 "cleared" 会让走到终章的一局显示"春之境到此为止"。
	var reason: String = str(run.finish_reason) if run != null and not str(run.finish_reason).is_empty() else "cleared"
	var ending := SpringEnding.ending_for(reason, run.event_log if run != null else {})
	var heading := str(ending.title) if is_complete(run) else "春之境 · 收尾记录待恢复"
	draw_string(font, Vector2(280, 206), heading, HORIZONTAL_ALIGNMENT_LEFT, 720, 30, Color(UiPalette.GOLD_PALE, title_alpha))
	if status_message.is_empty():
		var lines: Array = ending.lines
		for index in range(lines.size()):
			draw_string(font, Vector2(280, 246 + index * 27), str(lines[index]), HORIZONTAL_ALIGNMENT_LEFT, 720, 15, Color(UiPalette.TEXT_BODY, story_alpha))
		if reason == "finale" and ready_to_exit():
			var picked := str(run.collectible_state.get("finale_witness_choice", "")) if run != null else ""
			var opts := SpringEnding.FINALE_WITNESS_OPTIONS
			for i in range(mini(WITNESS_RECTS.size(), opts.size())):
				var w_rect := WITNESS_RECTS[i]
				var is_sel := picked == str(opts[i]["id"])
				draw_rect(w_rect, Color("#3e3145") if is_sel else Color("#202930"))
				draw_rect(w_rect, UiPalette.GOLD if is_sel else UiPalette.PANEL_BORDER, false, 1.4 if is_sel else 1.0)
				draw_string(font, w_rect.position + Vector2(14, 24), str(opts[i]["label"]), HORIZONTAL_ALIGNMENT_LEFT, w_rect.size.x - 24, 13, UiPalette.GOLD_PALE if is_sel else UiPalette.TEXT_BODY)
			var w_line := SpringEnding.witness_line(picked)
			if not w_line.is_empty():
				draw_string(font, Vector2(280, 456), w_line, HORIZONTAL_ALIGNMENT_LEFT, 720, 13, UiPalette.CYAN)
		var notice := str(NOTICE_BY_REASON.get(reason, "本次旅程到此结束。"))
		draw_string(font, Vector2(280, 486), notice, HORIZONTAL_ALIGNMENT_LEFT, 720, 20, Color(UiPalette.GOLD_LIGHT, notice_alpha))
		draw_string(font, Vector2(280, 524), EXIT_NOTICE, HORIZONTAL_ALIGNMENT_LEFT, 720, 16, Color(UiPalette.TEXT, notice_alpha))
	else:
		draw_multiline_string(font, Vector2(280, 285), status_message, HORIZONTAL_ALIGNMENT_LEFT, 720, 18, 3, UiPalette.WARN)
	draw_rect(EXIT_BUTTON, UiPalette.BUTTON_BG if ready_to_exit() else UiPalette.PANEL)
	draw_rect(EXIT_BUTTON, UiPalette.GOLD if ready_to_exit() else UiPalette.PANEL_BORDER, false, 1)
	var label := "返回标题  [Enter]" if ready_to_exit() else "点击 / 空格 跳过过场"
	draw_string(font, EXIT_BUTTON.position + Vector2(40, 34), label, HORIZONTAL_ALIGNMENT_LEFT, 260, 18, UiPalette.BUTTON_TEXT)
