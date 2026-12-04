class_name SpringMapHud
extends RefCounted

## 春之境地图的顶栏与底栏。从 `spring_map_view.gd` 拆出来的：那边只该管
## "地图怎么画、点击怎么解释"，两条状态栏是独立的一块。

const P = preload("res://scripts/ui/theme_palette.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")

const REST_PANEL := Rect2(380.0, 280.0, 520.0, 220.0)
## 三个选项等宽：恢复 / 补给 / 取露。原来只有前两个，各 230 宽；
## 加入"取本区域的露"之后必须缩窄，否则第三个按钮没有位置。
const REST_HEAL_BTN := Rect2(400.0, 410.0, 150.0, 46.0)
const REST_SUPPLY_BTN := Rect2(570.0, 410.0, 150.0, 46.0)
const REST_DEW_BTN := Rect2(740.0, 410.0, 150.0, 46.0)


static func draw_top_bar(view) -> void:
	var run = view.run
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2.ZERO, Vector2(view.VIEW.x, view.TOP_BAR_H)), Color(0.07, 0.09, 0.10, 0.92), true)
	view.draw_line(Vector2(0.0, view.TOP_BAR_H), Vector2(view.VIEW.x, view.TOP_BAR_H), P.GOLD * Color(1, 1, 1, 0.45), 1.0)
	view.draw_string(font, Vector2(36.0, 30.0), run.region_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(36.0, 56.0), run.progress_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.TEXT_MUTED)
	view.draw_string(font, Vector2(300.0, 32.0), "路线", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(300.0, 58.0), "%d 条" % run.map.path_count(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.CYAN)
	view.draw_string(font, Vector2(420.0, 32.0), "花钿", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(420.0, 58.0), str(run.coins), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.GOLD_LIGHT)
	view.draw_string(font, Vector2(520.0, 32.0), "补给", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(520.0, 58.0), str(run.supplies), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.TEXT_STRONG)
	view.draw_string(font, Vector2(620.0, 32.0), "四时花露", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(620.0, 58.0), "%d / %d" % [run.dew_total(), run.effective_dew_cap()], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.TEXT_BODY)
	view.draw_string(font, Vector2(760.0, 32.0), "记忆残页", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(760.0, 58.0), "%d / %d" % [run.memory_pages, run.effective_page_cap()], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.TEXT_BODY)
	view.draw_string(font, Vector2(880.0, 32.0), "藏品", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.TEXT_MUTED)
	view.draw_string(font, Vector2(880.0, 58.0), str(run.collectibles.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.TEXT_BODY)
	view.draw_rect(view.ITEMS_BTN, P.BUTTON_BG, true)
	view.draw_rect(view.ITEMS_BTN, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.ITEMS_BTN.position + Vector2(10.0, 25.0), "道具 %d" % run.items.size(), HORIZONTAL_ALIGNMENT_LEFT, view.ITEMS_BTN.size.x - 14.0, 12, P.BUTTON_TEXT)
	view.draw_rect(view.COLLECTIBLES_BTN, P.BUTTON_BG, true)
	view.draw_rect(view.COLLECTIBLES_BTN, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.COLLECTIBLES_BTN.position + Vector2(22.0, 25.0), "藏品", HORIZONTAL_ALIGNMENT_LEFT, view.COLLECTIBLES_BTN.size.x - 28.0, 14, P.BUTTON_TEXT)


static func draw_bottom_bar(view) -> void:
	var run = view.run
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2(0.0, view.BOTTOM_BAR_Y), Vector2(view.VIEW.x, view.VIEW.y - view.BOTTOM_BAR_Y)), Color(0.07, 0.09, 0.10, 0.94), true)
	view.draw_line(Vector2(0.0, view.BOTTOM_BAR_Y), Vector2(view.VIEW.x, view.BOTTOM_BAR_Y), P.GOLD * Color(1, 1, 1, 0.35), 1.0)
	_draw_summary_line(view, font, "当前位置  %s" % view._node_label(run.node_here()), 664.0, 510.0, 14, P.TEXT_BODY)
	_draw_summary_line(view, font, view.status_message, 690.0, 510.0, 12, P.TEXT_MUTED)
	if not view.route_preview_message.is_empty():
		_draw_summary_line(view, font, view.route_preview_message, 711.0, 850.0, 12, P.GOLD_PALE)
	else:
		var guide := JourneyGuide.map_message(run, view.selected_node)
		if not guide.is_empty():
			_draw_summary_line(view, font, guide, 711.0, 510.0, 12, P.TEXT_BODY)
	if RouteOverlayScript.draw_bottom_controls(view, run):
		return
	if not run.finished:
		var chosen: SpringPlace = run.map.node(view.selected_node) if view.selected_node != &"" else null
		view._draw_button(view.GO_BTN, "前往所选", chosen != null and run.can_enter(view.selected_node))
		view._draw_button(view.END_BTN, "结束探索", true)
	if view._can_interact_here():
		view._draw_button(view.ENTER_BTN, "进入 · %s" % run.title_of(run.node_here()), true)


static func _draw_summary_line(view, font: Font, value: String, y: float, width: float, base: int, color: Color) -> void:
	var size := DesktopDisplayPreferences.line_size(font, value, width, base)
	view.draw_string(font, Vector2(36.0, y), value, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)


## 休息处：只够做一件事，所以"取露"和恢复、补给是互斥的取舍——这也是四时花露
## 在本区域内唯一稳定的来源。
static func draw_rest(view) -> void:
	var run = view.run
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	view.draw_rect(REST_PANEL, P.OVERLAY_BG, true)
	view.draw_rect(REST_PANEL, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	view.draw_string(font, REST_PANEL.position + Vector2(28.0, 44.0), "在此休整", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.GOLD_PALE)
	view.draw_string(font, REST_PANEL.position + Vector2(28.0, 78.0), "只够做一件事。", HORIZONTAL_ALIGNMENT_LEFT, REST_PANEL.size.x - 56.0, 13, P.TEXT_BODY)
	view.draw_string(font, REST_PANEL.position + Vector2(28.0, 102.0), "恢复按各自上限计算，已经完好的成员不会浪费这一份。", HORIZONTAL_ALIGNMENT_LEFT, REST_PANEL.size.x - 56.0, 12, P.TEXT_MUTED)
	view.draw_string(font, REST_PANEL.position + Vector2(28.0, 124.0), "四时花露已收 %d / %d 滴，集齐四味才能进终章。" % [run.dew_total(), run.effective_dew_cap()], HORIZONTAL_ALIGNMENT_LEFT, REST_PANEL.size.x - 56.0, 12, P.TEXT_MUTED)
	view._draw_button(REST_HEAL_BTN, "恢复全队 50% 生命", true)
	view._draw_button(REST_SUPPLY_BTN, "获得 3 份补给", true)
	var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
	view._draw_button(REST_DEW_BTN, "取一滴%s" % RealmContent.dew_name_of(dew_kind), rest_dew_available(run))


## 取露按钮能不能按：这一味还没到手，且总容量还有空。
##
## 只看总量是不够的——单味封顶之后，手里已有春露时总量可能才 1/4，按钮却是亮的，
## 点下去只会得到一句"花露已满"，而面板上方明明写着 1 / 4。
static func rest_dew_available(run) -> bool:
	var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
	if dew_kind.is_empty():
		return false
	if int(run.dew.get(dew_kind, 0)) >= DewRulesScript.PER_KIND_CAP:
		return false
	return run.dew_total() < run.effective_dew_cap()


static func handle_rest_tap(view, point: Vector2) -> void:
	var run = view.run
	if REST_HEAL_BTN.has_point(point):
		var healed: int = run.heal_fraction(0.5)
		if healed > 0:
			view.status_message = "在此休整，全队恢复了 %d 点生命。" % healed
		else:
			view.status_message = "在此休整，队伍本就完好，没耗掉什么。"
		view._finish_rest()
	elif REST_SUPPLY_BTN.has_point(point):
		run.add_supplies(3)
		view.status_message = "在此休整，补给了 3 份补给。"
		view._finish_rest()
	elif REST_DEW_BTN.has_point(point):
		var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
		if not dew_kind.is_empty() and run.add_dew(dew_kind, 1):
			view.status_message = "在此休整，取了一滴%s。" % RealmContent.dew_name_of(dew_kind)
			view._finish_rest()
		elif int(run.dew.get(dew_kind, 0)) >= DewRulesScript.PER_KIND_CAP:
			# 单味封顶：总量可能才 1/4，说"已满"是骗人的。
			view.status_message = "「%s」已经持有一滴，四时花露每种只带一滴。" % RealmContent.dew_name_of(dew_kind)
		else:
			view.status_message = "四时花露已满，这一滴带不走。"
