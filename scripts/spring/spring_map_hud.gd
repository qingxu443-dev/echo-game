class_name SpringMapHud
extends RefCounted

## 春之境地图的顶栏与底栏。从 `spring_map_view.gd` 拆出来的：那边只该管
## "地图怎么画、点击怎么解释"，两条状态栏是独立的一块。

const P = preload("res://scripts/ui/theme_palette.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")

const REST_PANEL := Rect2(380.0, 252.0, 520.0, 276.0)
## 三个选项等宽：恢复 / 补给 / 取露。原来只有前两个，各 230 宽；
## 加入"取本区域的露"之后必须缩窄，否则第三个按钮没有位置。
const REST_HEAL_BTN := Rect2(400.0, 410.0, 150.0, 46.0)
const REST_SUPPLY_BTN := Rect2(570.0, 410.0, 150.0, 46.0)
const REST_DEW_BTN := Rect2(740.0, 410.0, 150.0, 46.0)
const REST_RESONANCE_BTN := Rect2(400.0, 472.0, 490.0, 44.0)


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
		var hover_hint: String = resource_hint_at(run, view._to_view(view.get_local_mouse_position()))
		var intel: String = hover_hint if not hover_hint.is_empty() else node_intel_preview(run, view.selected_node)
		var guide := intel if not intel.is_empty() else JourneyGuide.map_message(run, view.selected_node)
		if not guide.is_empty():
			_draw_summary_line(view, font, guide, 711.0, 510.0, 12, P.GOLD_PALE if not intel.is_empty() else P.TEXT_BODY)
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
	var dew_blessing: String = DewRulesScript.blessing_summary(run)
	if not dew_blessing.is_empty():
		view.draw_string(font, REST_PANEL.position + Vector2(28.0, 144.0), "当前祈福：" + dew_blessing, HORIZONTAL_ALIGNMENT_LEFT, REST_PANEL.size.x - 56.0, 11, P.CYAN)
	view._draw_button(REST_HEAL_BTN, "恢复全队 50% 生命", true)
	view._draw_button(REST_SUPPLY_BTN, "获得 3 份补给", true)
	var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
	var dew_btn_label: String = "四时花露已集齐" if dew_kind.is_empty() else "取一滴%s" % RealmContent.dew_name_of(dew_kind)
	view._draw_button(REST_DEW_BTN, dew_btn_label, rest_dew_available(run))
	var res_label: String = ""
	if dew_kind.is_empty():
		var done_finale_res: bool = bool(run.collectible_state.get("dew_resonance_finale", false))
		res_label = "终焉四露共鸣已完成" if done_finale_res else ("四露终章共鸣（生命上限 +80 / 花钿 +30）" if rest_resonance_available(run) else "需集齐四时花露方可终章共鸣")
	else:
		res_label = "花露共鸣（%s已持有 · 生命上限 +60 / 花钿 +20）" % RealmContent.dew_name_of(dew_kind)
		if not rest_resonance_available(run):
			var done_res: bool = bool(run.collectible_state.get("dew_resonance_%s" % String(run.region_id), false))
			res_label = "本区域花露共鸣已完成" if done_res else "需先持有%s方可共鸣" % RealmContent.dew_name_of(dew_kind)
	view._draw_button(REST_RESONANCE_BTN, res_label, rest_resonance_available(run))


static func resource_purpose_hint(resource_key: String) -> String:
	match resource_key:
		"coins": return "行商购置藏品、装备、疗养与重铸"
		"supplies": return "战败续行（3份）、事件抉择与行军"
		"pages": return "刷新行商货架与特殊事件兑换"
		"dew": return "集齐四味进终章，每滴附带战斗祈福"
		_: return ""


static func resource_hint_at(run, point: Vector2) -> String:
	if point.y < 0.0 or point.y > 76.0:
		return ""
	if point.x >= 412.0 and point.x < 512.0:
		return "花钿：" + resource_purpose_hint("coins")
	if point.x >= 512.0 and point.x < 612.0:
		return "补给：" + resource_purpose_hint("supplies")
	if point.x >= 612.0 and point.x < 752.0:
		var base := "四时花露：" + resource_purpose_hint("dew")
		var blessing := DewRulesScript.blessing_summary(run)
		return base if blessing.is_empty() else base + " · " + blessing
	if point.x >= 752.0 and point.x < 872.0:
		return "记忆残页：" + resource_purpose_hint("pages")
	return ""


static func node_intel_preview(run, place_id: StringName) -> String:
	if run == null or run.map == null or place_id == &"":
		return ""
	var place: SpringPlace = run.map.node(place_id)
	if place == null:
		return ""
	match place.kind:
		SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.BOSS:
			var roster := SpringEncounterCatalog.roster_of(place.payload)
			var title := SpringEncounterCatalog.title_of(place.payload)
			var kind_tag := "首领战" if place.kind == SpringPlace.Kind.BOSS else ("精英战" if place.kind == SpringPlace.Kind.ELITE else "战斗")
			var reward_tag := "首领三选一 + 专属残晶" if place.kind == SpringPlace.Kind.BOSS else ("高概率藏品 + 55 残晶" if place.kind == SpringPlace.Kind.ELITE else "宝箱花钿 + 概率藏品")
			return "情报 · %s「%s」（%d 敌）· 预期收益：%s" % [kind_tag, title, roster.size(), reward_tag]
		SpringPlace.Kind.SHOP:
			var pct := roundi(run.shop_price_multiplier * 100.0)
			return "情报 · 行商驿站（当前行情 %d%%）：购买、出售、疗养与重铸藏品" % pct
		SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN:
			var risk := SpringEventCatalog.risk_of(place.payload)
			return "情报 · 事件「%s」· 风险：%s" % [SpringEventCatalog.title_of(place.payload), risk]
		SpringPlace.Kind.REST:
			return "情报 · 休整节点：50%% 疗伤 / +3 补给 / 取露 / 花露共鸣四选一"
	return ""


static func rest_resonance_available(run) -> bool:
	if run == null:
		return false
	var key := "dew_resonance_%s" % String(run.region_id)
	if bool(run.collectible_state.get(key, false)):
		return false
	var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
	if dew_kind.is_empty():
		return run.region_id == &"finale" and run.has_all_four_dew()
	return int(run.dew.get(dew_kind, 0)) > 0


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
	elif REST_RESONANCE_BTN.has_point(point):
		var dew_kind: String = RealmContent.dew_kind_of(run.region_id)
		if rest_resonance_available(run):
			run.collectible_state["dew_resonance_%s" % String(run.region_id)] = true
			if dew_kind.is_empty():
				run.add_bonus_max_health(80)
				run.add_coins(30)
				view.status_message = "四时花露在终焉共鸣：最大生命 +80，拾得 30 花钿。"
			else:
				run.add_bonus_max_health(60)
				run.add_coins(20)
				view.status_message = "与%s产生共鸣：最大生命 +60，拾得 20 花钿。" % RealmContent.dew_name_of(dew_kind)
			view._finish_rest()
		else:
			view.status_message = "需先持有本区域花露，且每区域只能共鸣一次。"
