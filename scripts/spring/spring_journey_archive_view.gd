class_name SpringJourneyArchiveView
extends RefCounted

const INK := Color("#f0dfe1")
const MUTED := Color("#a995a0")
const ACCENT := Color("#e4b8bf")
const END_LABELS := {"cleared": "平定", "defeat": "失守", "ended_by_player": "主动结束", "finale": "抵达终章"}

static func draw(view, font: Font, archive: Dictionary) -> void:
	view._draw_text(font, "旅程档案", 58, 160, 28, INK, 500)
	view._draw_panel(view._r(54, 188, 562, 390), Color("#211923"), Color("#875a68"))
	view._draw_panel(view._r(630, 188, 594, 390), Color("#211923"), Color("#875a68"))
	if archive.is_empty():
		view._draw_text(font, "旅程档案暂时无法读取。", 88, 236, 16, MUTED, 480)
		return
	view._draw_text(font, "归乡事件", 88, 236, 22, INK, 470)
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

	view._draw_text(font, "最近旅程", 661, 236, 22, INK, 520)
	if archive.recent.is_empty():
		view._draw_text(font, "结束一段探索后，结果会留在这里。", 661, 276, 14, MUTED, 500)
	y = 274
	for i in range(mini(archive.recent.size(), 8)):
		var entry: Dictionary = archive.recent[i]
		var region := SpringRegionProgression.display_name_for(StringName(entry.region))
		var mode := "困难" if entry.mode == "hard" else "普通"
		var reason: String = END_LABELS.get(entry.reason, "结束")
		var progress := "出发前" if int(entry.layer) < 0 else "第 %d 层" % (int(entry.layer) + 1)
		view._draw_text(font, "%s  ·  %s  ·  %s  ·  %s" % [region, mode, progress, reason], 661, y, 14, INK, 500)
		y += 35
