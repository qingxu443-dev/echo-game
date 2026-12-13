class_name SpringJourneyArchiveView
extends RefCounted

const INK := Color("#f0dfe1")
const MUTED := Color("#a995a0")
const ACCENT := Color("#e4b8bf")
const END_LABELS := {
	"cleared": "平定",
	"summer_cleared": "夏境暂歇",
	"autumn_cleared": "秋境暂歇",
	"winter_cleared": "结局一·冬末止步",
	"defeat": "失守",
	"ended_by_player": "主动结束",
	"finale": "结局二·四时归流",
}


static func row_count(archive: Dictionary) -> int:
	return 0 if archive.is_empty() else 1 + archive.recent.size()


static func clicked_row(view, point: Vector2) -> int:
	for index in _visible_rows(view):
		if _row_rect(view, index).has_point(point): return index
	return -1


static func _visible_rows(view) -> Array[int]:
	var result: Array[int] = []
	for index in range(view.list_scroll, mini(view.list_scroll + view.ROWS_VISIBLE, row_count(view.archive))):
		result.append(index)
	return result


static func _row_rect(view, index: int) -> Rect2:
	return view._r(655, 252 + (index - view.list_scroll) * 36, 544, 32)


static func draw(view, font: Font, archive: Dictionary) -> void:
	view._draw_text(font, "旅程档案", 58, 160, 28, INK, 500)
	view._draw_panel(view._r(54, 188, 562, 390), Color("#211923"), Color("#875a68"))
	view._draw_panel(view._r(630, 188, 594, 390), Color("#211923"), Color("#875a68"))
	if archive.is_empty():
		view._draw_text(font, "旅程档案暂时无法读取。", 88, 236, 16, MUTED, 480)
		return
	var selected: int = view.selected_index
	if selected <= 0 or selected > archive.recent.size():
		_draw_discoveries(view, font, archive)
	else:
		_draw_memory(view, font, archive.recent[selected - 1])
	_draw_history(view, font, archive.recent)


static func _draw_discoveries(view, font: Font, archive: Dictionary) -> void:
	view._draw_text(font, "历次归乡发现", 88, 236, 22, INK, 470)
	var events: Dictionary = archive.events
	var y := 274
	for event_id in SpringMemoryThread.THREAD:
		var entry: Dictionary = events.get(event_id, {})
		var event_name := SpringEventCatalog.title_of(StringName(event_id))
		var mark := "◇  " if entry.is_empty() else "✓  "
		view._draw_text(font, mark + event_name, 88, y, 14, MUTED if entry.is_empty() else INK, 470)
		if not entry.is_empty(): view._draw_text(font, String(entry.source), 110, y + 20, 12, ACCENT, 460)
		y += 56
	view._draw_text(font, "已记录 %d 个事件 · %d 件藏品与道具" % [events.size(), archive.items.size()], 88, 491, 13, ACCENT, 490)


static func _draw_memory(view, font: Font, journey: Dictionary) -> void:
	view._draw_text(font, "本段归乡记忆", 88, 236, 22, INK, 470)
	if not journey.has("memory_choices"):
		var note := "这段旧档仅保存了旅程结局。" if journey.region == String(RealmContent.SPRING) else "归乡记忆属于春之境旅程。"
		view._draw_text(font, note, 88, 274, 15, MUTED, 490)
		return
	var choices: Dictionary = journey.memory_choices
	var y := 274
	for id in SpringMemoryThread.THREAD:
		var title := SpringEventCatalog.title_of(StringName(id))
		var choice: Dictionary = choices.get(id, {})
		var index := int(choice.get("option", -1))
		var label := SpringEventCatalog.option_label(StringName(id), index)
		view._draw_text(font, title, 88, y, 15, INK, 490)
		var detail := "本段未记录此事件" if choice.is_empty() else label
		if detail.is_empty(): detail = "这项旧选择的文本已更新"
		view._draw_text(font, detail, 104, y + 21, 13, MUTED if choice.is_empty() else ACCENT, 470)
		if SpringMemoryThread.is_memory_choice(StringName(id), index):
			view._draw_text(font, "记忆 · " + String(SpringMemoryThread.THREAD[id].fragment), 104, y + 41, 13, INK, 470)
		y += 70
	if journey.reason == "cleared":
		var reflection := SpringMemoryThread.reflection_for(choices)
		if not reflection.is_empty():
			var pos: Rect2 = view._r(88, 509, 492, 42)
			WrappedText.draw(view, font, reflection, pos.position, pos.size.x, maxi(1, roundi(13 * view._sy())), ACCENT, 2)


static func _draw_history(view, font: Font, recent: Array) -> void:
	view._draw_text(font, "最近旅程", 661, 236, 22, INK, 520)
	for index in _visible_rows(view):
		var row := _row_rect(view, index)
		var label := "查看历次发现" if index == 0 else _summary(recent[index - 1])
		var active: bool = view.selected_index == index
		view._draw_button(font, row, label, active, view._sx(), view._sy(), 13)
	if recent.is_empty():
		view._draw_text(font, "结束一段探索后，可在这里回看。", 661, 317, 14, MUTED, 500)
	else:
		view._draw_text(font, "%d 段旅程  ·  鼠标或方向键选择" % recent.size(), 661, 557, 12, MUTED, 500)


static func _summary(entry: Dictionary) -> String:
	var region := SpringRegionProgression.display_name_for(StringName(entry.region))
	var mode := "困难" if entry.mode == "hard" else "普通"
	var reason: String = END_LABELS.get(entry.reason, "结束")
	var progress := "出发前" if int(entry.layer) < 0 else "第 %d 层" % (int(entry.layer) + 1)
	return "%s  ·  %s  ·  %s  ·  %s" % [region, mode, progress, reason]
