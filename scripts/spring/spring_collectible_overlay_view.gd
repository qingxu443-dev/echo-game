extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RarityScript = preload("res://scripts/spring/spring_rarity_style.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const PAGE_SIZE := 8
const PREVIOUS_PAGE := Rect2(334, 576, 96, 28)
const NEXT_PAGE := Rect2(850, 576, 96, 28)

static func owned_ids(view) -> Array[String]:
	var ids: Array[String] = []
	for id in CollectibleCatalogScript.all_ids():
		var held: bool = int(view.run.collectible_consumables.get(id, 0)) > 0 if CollectibleCatalogScript.is_consumable(StringName(id)) else view.run.collectibles.has(StringName(id))
		if held: ids.append(id)
	return ids

static func visible_ids(view) -> Array[String]:
	var ids := owned_ids(view)
	view.collectible_page = clampi(view.collectible_page, 0, maxi(0, (ids.size() - 1) / PAGE_SIZE))
	var start: int = view.collectible_page * PAGE_SIZE
	return ids.slice(start, mini(start + PAGE_SIZE, ids.size()))

static func use_rect(row: int) -> Rect2:
	return Rect2(850, 204 + row * 46, 96, 30)


static func draw_reward_choices(view) -> void:
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	var panel := Rect2(180.0, 140.0, 920.0, 420.0)
	view.draw_rect(panel, P.OVERLAY_BG, true)
	view.draw_rect(panel, P.GOLD, false, 2.0)
	view.draw_string(font, Vector2(216.0, 196.0), "精英战利品 · 三选一", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, P.GOLD_PALE)
	view.draw_string(font, Vector2(216.0, 226.0), "只出现普通与稀有品质；被动藏品不重复，主动消耗品可重复获得。", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_MUTED)
	for index in range(view.run.reward_choices.size()):
		var rect := reward_card_rect(index)
		var collectible_id: StringName = view.run.reward_choices[index]
		var rarity: String = CollectibleCatalogScript.rarity_of(collectible_id)
		view.draw_rect(rect, P.PANEL, true)
		# 稀有度以上给卡片描边：不用读字，扫一眼就知道哪张更值钱。
		var border: Variant = RarityScript.border_of(rarity)
		if border == null:
			view.draw_rect(rect, P.BUTTON_BORDER, false, 1.4)
		else:
			view.draw_rect(rect, border, false, 2.2)
		view.draw_string(font, rect.position + Vector2(18.0, 30.0), CollectibleCatalogScript.name_of(collectible_id), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 36.0, 18, P.GOLD_LIGHT)
		view.draw_string(font, rect.position + Vector2(18.0, 56.0), rarity, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RarityScript.color_of(rarity))
		ItemArtView.draw(view, String(collectible_id), Rect2(rect.position + Vector2(18, 73), Vector2(64, 64)))
		view.draw_multiline_string(font, rect.position + Vector2(94.0, 90.0), CollectibleCatalogScript.desc_of(collectible_id), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 112.0, 13, 3, P.TEXT_BODY)


static func reward_card_rect(index: int) -> Rect2:
	return Rect2(216.0 + float(index) * 300.0, 260.0, 280.0, 180.0)


static func draw_collectibles(view) -> void:
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.OVERLAY_BG, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	view.draw_string(font, Vector2(336.0, 150.0), "藏品", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(336.0, 178.0), "被动藏品自动生效；主动消耗品可在这里选择使用。", HORIZONTAL_ALIGNMENT_LEFT, 590.0, 13, P.TEXT_MUTED)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BG, true)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.COLLECTIBLES_CLOSE.position + Vector2(18.0, 23.0), "关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.BUTTON_TEXT)
	var row: int = 0
	for item_id in visible_ids(view):
		var id := StringName(item_id)
		var consumable: bool = CollectibleCatalogScript.is_consumable(id)
		var count: int = int(view.run.collectible_consumables.get(item_id, 0)) if consumable else (1 if view.run.collectibles.has(id) else 0)
		if count <= 0:
			continue
		var y: float = 212.0 + float(row) * 46.0
		var row_rarity: String = CollectibleCatalogScript.rarity_of(id)
		ItemArtView.draw(view, item_id, Rect2(328, y - 10, 34, 34))
		# 稀有度小圆点改贴在图标右上角，像装备界面的品质角标；名字右移让出图标位。
		RarityScript.draw_dot(view, Vector2(357.0, y - 5.0), row_rarity)
		view.draw_string(font, Vector2(372.0, y + 16.0), CollectibleCatalogScript.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, 160.0, 15, P.GOLD_LIGHT if consumable else P.TEXT_BODY)
		view.draw_string(font, Vector2(540.0, y + 16.0), CollectibleCatalogScript.desc_of(id), HORIZONTAL_ALIGNMENT_LEFT, 290.0, 12, P.TEXT_MUTED)
		if consumable:
			var button := use_rect(row)
			view.draw_rect(button, P.BUTTON_BG, true)
			view.draw_rect(button, P.BUTTON_BORDER, false, 1.0)
			view.draw_string(font, button.position + Vector2(30.0, 20.0), "使用 ×%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.BUTTON_TEXT)
		else:
			view.draw_string(font, Vector2(884.0, y + 14.0), "已生效", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.CYAN)
		row += 1
	if row == 0:
		view.draw_string(font, Vector2(336.0, 250.0), "尚未获得藏品。", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, P.TEXT_MUTED)
	var pages := maxi(1, ceili(owned_ids(view).size() / float(PAGE_SIZE)))
	if pages > 1:
		view.draw_string(font, Vector2(604, 596), "%d / %d" % [view.collectible_page + 1, pages], HORIZONTAL_ALIGNMENT_LEFT, 100, 12, P.TEXT_MUTED)
		if view.collectible_page > 0: _draw_page_button(view, font, PREVIOUS_PAGE, "上一页")
		if view.collectible_page + 1 < pages: _draw_page_button(view, font, NEXT_PAGE, "下一页")

static func _draw_page_button(view, font: Font, rect: Rect2, label: String) -> void:
	view.draw_rect(rect, P.BUTTON_BG, true)
	view.draw_rect(rect, P.BUTTON_BORDER, false, 1.0)
	view.draw_string(font, rect.position + Vector2(22, 20), label, HORIZONTAL_ALIGNMENT_LEFT, 70, 12, P.BUTTON_TEXT)


static func handle_collectible_tap(view, point: Vector2) -> void:
	if view.COLLECTIBLES_CLOSE.has_point(point):
		view.collectible_open = false
		return
	var ids := visible_ids(view)
	if PREVIOUS_PAGE.has_point(point) and view.collectible_page > 0:
		view.collectible_page -= 1
		return
	if NEXT_PAGE.has_point(point) and (view.collectible_page + 1) * PAGE_SIZE < owned_ids(view).size():
		view.collectible_page += 1
		return
	var row: int = 0
	for item_id in ids:
		var id := StringName(item_id)
		var consumable: bool = CollectibleCatalogScript.is_consumable(id)
		var count: int = int(view.run.collectible_consumables.get(item_id, 0)) if consumable else (1 if view.run.collectibles.has(id) else 0)
		if count <= 0:
			continue
		if consumable:
			if use_rect(row).has_point(point):
				var used: Dictionary = view.run.use_collectible(id)
				view.status_message = str(used.get("message", ""))
				if bool(used.get("ok", false)):
					view._save()
				return
		row += 1


static func draw_revive_prompt(view) -> void:
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	var panel := Rect2(300.0, 240.0, 680.0, 240.0)
	view.draw_rect(panel, P.OVERLAY_BG, true)
	view.draw_rect(panel, P.WARN, false, 2.0)
	view.draw_string(font, Vector2(340.0, 296.0), "这一处失守了", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, P.WARN)
	view.draw_string(font, Vector2(340.0, 330.0), "每个区域可以续行一次：消耗 %d 份补给，回复至三成生命。" % BridgeScript.CONTINUE_SUPPLY_COST, HORIZONTAL_ALIGNMENT_LEFT, 600.0, 14, P.TEXT_BODY)
	view.draw_string(font, Vector2(340.0, 356.0), "现有补给 %d 份。" % view.run.supplies, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_MUTED)
	view._draw_button(view.REVIVE_YES, "续行", BridgeScript.can_continue(view.run))
	view._draw_button(view.REVIVE_NO, "结束本局", true)
