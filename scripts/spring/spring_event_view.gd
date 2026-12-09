class_name SpringEventView
extends RefCounted

## The event overlay: title, risk label, body, options (or the outcome once one
## has been taken). Drawing and hit-testing share the same rect helpers so the
## button the player sees is the button the click finds.
##
## The panel never resolves anything itself - it only reports which option was
## clicked. Resolution lives in SpringEventCatalog, because whether a choice costs
## 20 花钿 is a rule, not a layout detail.

const P = preload("res://scripts/ui/theme_palette.gd")
const CatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")

const PANEL := Rect2(180.0, 84.0, 920.0, 572.0)
const TITLE_POS := Vector2(216.0, 140.0)
const RISK_POS := Vector2(216.0, 176.0)
const BODY_POS := Vector2(216.0, 216.0)
const OPTION_TOP: float = 268.0
const OPTION_H: float = 62.0
const OPTION_GAP: float = 10.0
const OPTION_LEFT: float = 216.0
const OPTION_WIDTH: float = 848.0
const LOG_TOP: float = 268.0
const CLOSE_BTN := Rect2(468.0, 588.0, 264.0, 44.0)

const ACTION_NONE: String = ""
const ACTION_OPTION: String = "option"
const ACTION_CLOSE: String = "close"
const ACTION_EXCHANGE_SELECT: String = "exchange_select"
const ACTION_EXCHANGE_CONFIRM: String = "exchange_confirm"
const ACTION_EXCHANGE_CANCEL: String = "exchange_cancel"
const EXCHANGE_ROW_TOP: float = 286.0
const EXCHANGE_ROW_H: float = 42.0
const EXCHANGE_PREV := Rect2(850.0, 548.0, 90.0, 30.0)
const EXCHANGE_NEXT := Rect2(960.0, 548.0, 90.0, 30.0)
const EXCHANGE_CONFIRM := Rect2(790.0, 588.0, 210.0, 44.0)
const EXCHANGE_CANCEL := Rect2(500.0, 588.0, 210.0, 44.0)


static func option_rect(index: int) -> Rect2:
	return Rect2(OPTION_LEFT, OPTION_TOP + float(index) * (OPTION_H + OPTION_GAP), OPTION_WIDTH, OPTION_H)


static func risk_color(risk: String) -> Color:
	match risk:
		CatalogScript.RISK_SAFE:
			return P.GOLD_LIGHT
		CatalogScript.RISK_UNKNOWN:
			return P.TEXT_MUTED
		CatalogScript.RISK_DANGER:
			return P.WARN
		CatalogScript.RISK_HIGH:
			return P.HP_ENEMY
	return P.TEXT_MUTED


## `result` is empty until an option has been taken. Once it is not, the panel
## switches to the outcome: the log lines and a way out. That mirrors §10.4 - an
## event is resolved once and never re-offered.
static func draw_exchange(canvas: CanvasItem, run, state: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_rect(Rect2(Vector2.ZERO, P.VIEW_SIZE), P.OVERLAY_SCRIM, true)
	canvas.draw_rect(PANEL, P.OVERLAY_BG, true)
	canvas.draw_rect(PANEL, P.GOLD, false, 2.0)
	canvas.draw_string(font, TITLE_POS, "盛夏易物", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, P.GOLD_PALE)
	canvas.draw_string(font, BODY_POS, "选择一件要交出的藏品。奖励按品质抽取，确认前不会扣除藏品。", HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 16, P.TEXT_BODY)
	var pending: Dictionary = state.get("summer_exchange_pending", {})
	if pending.is_empty():
		var owned: Array[StringName] = CollectibleCatalogScript.exchange_owned_candidates(run)
		var page: int = maxi(0, int(state.get("summer_exchange_page", 0)))
		var page_count: int = maxi(1, ceili(float(owned.size()) / 6.0))
		page = mini(page, page_count - 1)
		var visible_count: int = mini(6, maxi(0, owned.size() - page * 6))
		for index in range(visible_count):
			var rect := Rect2(OPTION_LEFT, EXCHANGE_ROW_TOP + float(index) * EXCHANGE_ROW_H, OPTION_WIDTH, 36.0)
			canvas.draw_rect(rect, P.BUTTON_BG, true)
			canvas.draw_rect(rect, P.BUTTON_BORDER, false, 1.0)
			var id := owned[page * 6 + index]
			var entry: Dictionary = CollectibleCatalogScript.COLLECTIBLES.get(String(id), {})
			canvas.draw_string(font, rect.position + Vector2(16, 24), "%s · %s" % [str(entry.get("name", id)), str(entry.get("rarity", ""))], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 32, 16, P.BUTTON_TEXT)
		if owned.is_empty():
			canvas.draw_string(font, Vector2(OPTION_LEFT, 330), "没有可用于交换的藏品。", HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 17, P.TEXT_MUTED)
		if page_count > 1:
			canvas.draw_string(font, Vector2(OPTION_LEFT, 570), "第 %d / %d 页 · 共 %d 件可交易藏品" % [page + 1, page_count, owned.size()], HORIZONTAL_ALIGNMENT_LEFT, 500, 13, P.TEXT_MUTED)
			_draw_exchange_button(canvas, font, EXCHANGE_PREV, "上一页")
			_draw_exchange_button(canvas, font, EXCHANGE_NEXT, "下一页")
	else:
		var offered := StringName(str(pending.get("offered", "")))
		canvas.draw_string(font, Vector2(OPTION_LEFT, 310), "交出：%s" % CollectibleCatalogScript.name_of(offered), HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 18, P.TEXT_BODY)
		canvas.draw_string(font, Vector2(OPTION_LEFT, 365), "确认后才会随机抽取同阶或更高一阶的藏品。", HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 18, P.GOLD_PALE)
		canvas.draw_string(font, Vector2(OPTION_LEFT, 420), "奖励不会提前显示；确认后立即结算。也可选择放弃本次交易。", HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 15, P.TEXT_MUTED)
	_draw_exchange_button(canvas, font, EXCHANGE_CANCEL, "返回地图" if pending.is_empty() else "暂不交换")
	if not pending.is_empty():
		_draw_exchange_button(canvas, font, EXCHANGE_CONFIRM, "确认交换")


static func _draw_exchange_button(canvas: CanvasItem, font: Font, rect: Rect2, label: String) -> void:
	canvas.draw_rect(rect, P.BUTTON_BG, true)
	canvas.draw_rect(rect, P.BUTTON_BORDER, false, 1.6)
	canvas.draw_string(font, rect.position + Vector2(52, 28), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 60, 17, P.BUTTON_TEXT)


static func hit_exchange(position: Vector2, run, state: Dictionary) -> Dictionary:
	var pending: Dictionary = state.get("summer_exchange_pending", {})
	if EXCHANGE_CANCEL.has_point(position):
		return {"action": ACTION_EXCHANGE_CANCEL, "index": -1}
	if not pending.is_empty() and EXCHANGE_CONFIRM.has_point(position):
		return {"action": ACTION_EXCHANGE_CONFIRM, "index": -1}
	if pending.is_empty():
		var owned: Array[StringName] = CollectibleCatalogScript.exchange_owned_candidates(run)
		var page: int = maxi(0, int(state.get("summer_exchange_page", 0)))
		var page_count: int = maxi(1, ceili(float(owned.size()) / 6.0))
		if page_count > 1 and EXCHANGE_PREV.has_point(position):
			return {"action": "exchange_prev", "index": -1}
		if page_count > 1 and EXCHANGE_NEXT.has_point(position):
			return {"action": "exchange_next", "index": -1}
		var first_index: int = page * 6
		for index in range(mini(6, maxi(0, owned.size() - first_index))):
			if Rect2(OPTION_LEFT, EXCHANGE_ROW_TOP + float(index) * EXCHANGE_ROW_H, OPTION_WIDTH, 36.0).has_point(position):
				return {"action": ACTION_EXCHANGE_SELECT, "index": first_index + index}
	return {"action": ACTION_NONE, "index": -1}


static func draw(canvas: CanvasItem, run, event_id: StringName, result: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_rect(Rect2(Vector2.ZERO, P.VIEW_SIZE), P.OVERLAY_SCRIM, true)
	canvas.draw_rect(PANEL, P.OVERLAY_BG, true)
	canvas.draw_rect(PANEL, P.GOLD, false, 2.0)

	canvas.draw_string(font, TITLE_POS, CatalogScript.title_of(event_id), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, P.GOLD_PALE)

	var risk: String = CatalogScript.risk_of(event_id)
	canvas.draw_string(font, RISK_POS, "风险 · %s" % risk, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, risk_color(risk))

	var body: String = CatalogScript.body_of(event_id)
	canvas.draw_string(font, BODY_POS, body, HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 16, P.TEXT_BODY)
	if event_id == &"mushroom_secret_realm":
		var exploration: Dictionary = CatalogScript.ensure_mushroom_exploration(run)
		var visited: Array = exploration.get("visited", [])
		canvas.draw_string(font, Vector2(OPTION_LEFT, 250.0), "探索行动：%d / 3 · 已调查地点：%d / 3" % [int(exploration.get("actions_left", 3)), visited.size()], HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 14, P.GOLD_PALE)
		if result.is_empty() and not exploration.get("log", []).is_empty():
			var last_log: Array = exploration.get("log", [])
			canvas.draw_string(font, Vector2(OPTION_LEFT, 565.0), "最近发现：%s" % str(last_log[last_log.size() - 1]), HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 13, P.TEXT_MUTED)

	if result.is_empty():
		_draw_options(canvas, font, run, event_id)
	else:
		_draw_outcome(canvas, font, result)


static func _draw_options(canvas: CanvasItem, font: Font, run, event_id: StringName) -> void:
	var count: int = CatalogScript.option_count(event_id)
	for index in range(count):
		var rect := option_rect(index)
		var affordable: bool = CatalogScript.can_afford(run, event_id, index)
		var fill: Color = P.BUTTON_BG if affordable else P.PANEL_DISABLED
		canvas.draw_rect(rect, fill, true)
		canvas.draw_rect(rect, P.BUTTON_BORDER if affordable else P.PANEL_BORDER, false, 1.6)
		var label_color: Color = P.BUTTON_TEXT if affordable else P.TEXT_DISABLED
		canvas.draw_string(font, rect.position + Vector2(20.0, 26.0), CatalogScript.option_label_for(run, event_id, index), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, label_color)
		var hint: String = CatalogScript.option_hint_for(run, event_id, index)
		if not affordable:
			hint = "（条件不足）" + hint
		canvas.draw_string(font, rect.position + Vector2(20.0, 48.0), hint, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 40.0, 13, P.TEXT_MUTED)


static func _draw_outcome(canvas: CanvasItem, font: Font, result: Dictionary) -> void:
	var y: float = LOG_TOP
	for line in result.get("log", []):
		canvas.draw_string(font, Vector2(OPTION_LEFT, y), "· %s" % str(line), HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 16, P.TEXT_BODY)
		y += 28.0
	if str(result.get("battle", "")) != "":
		canvas.draw_string(font, Vector2(OPTION_LEFT, y + 6.0), "有什么挡在了路上 —— 关闭这一页就会开战。", HORIZONTAL_ALIGNMENT_LEFT, OPTION_WIDTH, 15, P.WARN)

	canvas.draw_rect(CLOSE_BTN, P.BUTTON_BG, true)
	canvas.draw_rect(CLOSE_BTN, P.BUTTON_BORDER, false, 1.6)
	canvas.draw_string(font, CLOSE_BTN.position + Vector2(76.0, 28.0), "离开", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, P.BUTTON_TEXT)


static func hit(position: Vector2, option_count: int, resolved: bool) -> Dictionary:
	if resolved:
		if CLOSE_BTN.has_point(position):
			return {"action": ACTION_CLOSE, "index": -1}
		return {"action": ACTION_NONE, "index": -1}
	for index in range(option_count):
		if option_rect(index).has_point(position):
			return {"action": ACTION_OPTION, "index": index}
	return {"action": ACTION_NONE, "index": -1}
