class_name SpringMapHud
extends RefCounted

## 春之境地图的顶栏与底栏。从 `spring_map_view.gd` 拆出来的：那边只该管
## "地图怎么画、点击怎么解释"，两条状态栏是独立的一块。

const P = preload("res://scripts/ui/theme_palette.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")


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
	view.draw_string(font, Vector2(760.0, 58.0), str(run.memory_pages), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.TEXT_BODY)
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
	view.draw_string(font, Vector2(36.0, 664.0), "当前位置  %s" % view._node_label(run.node_here()), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_BODY)
	view.draw_string(font, Vector2(36.0, 690.0), view.status_message, HORIZONTAL_ALIGNMENT_LEFT, 510.0, 12, P.TEXT_MUTED)
	if RouteOverlayScript.draw_bottom_controls(view, run):
		return
	if not run.finished:
		var chosen: SpringPlace = run.map.node(view.selected_node) if view.selected_node != &"" else null
		view._draw_button(view.GO_BTN, "前往所选", chosen != null and run.can_enter(view.selected_node))
		view._draw_button(view.END_BTN, "结束探索", true)
	if view._can_interact_here():
		view._draw_button(view.ENTER_BTN, "进入 · %s" % run.title_of(run.node_here()), true)
