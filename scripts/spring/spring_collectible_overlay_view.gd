extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RarityScript = preload("res://scripts/spring/spring_rarity_style.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const RewardRules = preload("res://scripts/spring/spring_run_collectible_rules.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")
const BuildOverviewScript = preload("res://scripts/spring/run_build_overview.gd")
const PAGE_SIZE := 8
const OWNED_PAGE_SIZE := 4
const PREVIOUS_PAGE := Rect2(334, 576, 96, 28)
const NEXT_PAGE := Rect2(850, 576, 96, 28)
const SKIP_REWARD_BTN := Rect2(470.0, 564.0, 340.0, 34.0)
const OVERVIEW_TAB_BTN := Rect2(736.0, 126.0, 136.0, 34.0)

## 面板能画出来的东西：`run.collectibles` 里的被动藏品。一次性道具在 v8 已经搬进
## 道具栏（`collectible_consumables` 由迁移清空），这里不再数它们——否则分页会把
## 画不出来的条目算进去，最后多出一页空白。
static func owned_ids(view) -> Array[String]:
	var ids: Array[String] = []
	for id in CollectibleCatalogScript.all_ids():
		if view.run.collectibles.has(StringName(id)):
			ids.append(id)
	return ids

static func owned_page_count(view) -> int:
	return maxi(1, ceili(owned_ids(view).size() / float(OWNED_PAGE_SIZE)))


static func visible_owned_ids(view) -> Array[String]:
	var ids := owned_ids(view)
	var last_page: int = maxi(0, ceili(ids.size() / float(OWNED_PAGE_SIZE)) - 1)
	view.collectible_page = clampi(view.collectible_page, 0, last_page)
	var start: int = view.collectible_page * OWNED_PAGE_SIZE
	return ids.slice(start, mini(start + OWNED_PAGE_SIZE, ids.size()))


static func _visible_catalog_ids() -> Array[String]:
	var ids: Array[String] = []
	for raw_id in CollectibleCatalogScript.all_ids():
		var entry: Dictionary = CollectibleCatalogScript.COLLECTIBLES.get(raw_id, {})
		if str(entry.get("pool", "any")) == "special":
			continue
		ids.append(raw_id)
	return ids


static func page_count() -> int:
	return maxi(1, ceili(_visible_catalog_ids().size() / float(PAGE_SIZE)))


static func visible_ids(view) -> Array[String]:
	var ids := _visible_catalog_ids()
	view.collectible_page = clampi(view.collectible_page, 0, maxi(0, (ids.size() - 1) / PAGE_SIZE))
	var start: int = view.collectible_page * PAGE_SIZE
	return ids.slice(start, mini(start + PAGE_SIZE, ids.size()))

static func reward_heading(run) -> String:
	var count: int = run.reward_choices.size()
	var suffix := "领取" if count == 1 else ("二选一" if count == 2 else "三选一")
	var title := "首领战利品"
	if count > 0 and CollectibleCatalogScript.is_choice(run.reward_choices[0]):
		title = "灰烬车票"
	elif run.collectible_state.has(SpringChestGuard.PENDING):
		title = "驻守成功 · 稀有藏品" if run.collectible_state[SpringChestGuard.PENDING] == "rare" else "护宝成功 · 普通藏品"
	elif run.collectible_state.has("false_star_pending_place"):
		title = "隐藏回响"
	return title + " · " + suffix


static func draw_reward_choices(view, pointer := Vector2(-1, -1)) -> void:
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	var panel := Rect2(180.0, 140.0, 920.0, 468.0)
	view.draw_rect(panel, P.OVERLAY_BG, true)
	view.draw_rect(panel, P.GOLD, false, 2.0)
	# 「选择项」不是藏品，标题与描述都从目录取，和结算逻辑共用一份数据。
	var is_ashen_ticket: bool = false
	for choice_id in view.run.reward_choices:
		if CollectibleCatalogScript.is_choice(choice_id):
			is_ashen_ticket = true
			break
	var is_hidden_choice: bool = view.run.collectible_state.has("false_star_pending_place")
	var guard: bool = view.run.collectible_state.has(SpringChestGuard.PENDING)
	var subheading := "点击一件藏品带走，本局已持有的藏品不会再次出现。"
	if is_ashen_ticket:
		subheading = "选择 50 花钿或 1 份补给，本区域下一场战斗敌人生命 +8%。"
	elif guard:
		subheading = "本区域首次护宝成功。点击一件加入本局构筑，宝箱里的战利品照常保留。"
	elif is_hidden_choice:
		subheading = "从隐藏地点带走一件藏品。"
	view.draw_string(font, Vector2(216.0, 196.0), reward_heading(view.run), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, P.GOLD_PALE)
	view.draw_string(font, Vector2(216.0, 226.0), subheading, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_MUTED)
	for index in range(view.run.reward_choices.size()):
		var rect := reward_card_rect(index, view.run.reward_choices.size())
		var collectible_id: StringName = view.run.reward_choices[index]
		var hovered := rect.has_point(pointer)
		view.draw_rect(rect, Color("#303c43") if hovered else P.PANEL, true)
		if hovered: view.draw_rect(rect.grow(5), P.GOLD_PALE, false, 2.0)
		if CollectibleCatalogScript.is_choice(collectible_id):
			var choice: Dictionary = CollectibleCatalogScript.choice_of(collectible_id)
			view.draw_rect(rect, P.GOLD, false, 2.2)
			view.draw_string(font, rect.position + Vector2(18.0, 38.0), str(choice.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 36.0, 22, P.GOLD_LIGHT)
			WrappedText.draw(view, font, str(choice.get("desc", "")), rect.position + Vector2(18.0, 82.0), rect.size.x - 36.0, 15, P.TEXT_BODY, 6)
			continue
		var rarity: String = CollectibleCatalogScript.rarity_of(collectible_id)
		# 稀有度以上给卡片描边：不用读字，扫一眼就知道哪张更值钱。
		var border: Variant = RarityScript.border_of(rarity)
		if border == null:
			view.draw_rect(rect, P.BUTTON_BORDER, false, 1.4)
		else:
			view.draw_rect(rect, border, false, 2.2)
		ItemArtView.draw(view, String(collectible_id), Rect2(rect.position + Vector2(16, 14), Vector2(64, 64)))
		view.draw_string(font, rect.position + Vector2(92, 39), CollectibleCatalogScript.name_of(collectible_id), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 102, 18, P.GOLD_LIGHT)
		var tag := rarity + ("  ·  " + SpringChestGuard.category(collectible_id) if guard else "")
		view.draw_string(font, rect.position + Vector2(92, 66), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RarityScript.color_of(rarity))
		view.draw_line(rect.position + Vector2(18, 94), rect.position + Vector2(262, 94), P.PANEL_BORDER)
		var preview := SynergyCatalogScript.reward_preview(view.run.collectibles, collectible_id)
		var width := rect.size.x - 36.0
		var body := reward_body(font, collectible_id, width, not preview.bonus.is_empty())
		for row in body.lines.size():
			var at := rect.position + Vector2(18, 116 + row * (body.size_px + 5))
			view.draw_string(font, at, body.lines[row], HORIZONTAL_ALIGNMENT_LEFT, width, body.size_px, P.TEXT_BODY)
		if preview.active:
			view.draw_rect(Rect2(rect.position + Vector2(4, 244), Vector2(rect.size.x - 8, 56)), Color("#1e3839"), true)
			view.draw_string(font, rect.position + Vector2(18, 266), preview.tag, HORIZONTAL_ALIGNMENT_LEFT, width, 14, P.CYAN)
			view.draw_string(font, rect.position + Vector2(18, 288), preview.bonus, HORIZONTAL_ALIGNMENT_LEFT, width, 12, P.TEXT_STRONG)
		elif not preview.bonus.is_empty():
			view.draw_line(rect.position + Vector2(18, 244), rect.position + Vector2(262, 244), P.PANEL_BORDER)
			view.draw_string(font, rect.position + Vector2(18, 266), preview.tag, HORIZONTAL_ALIGNMENT_LEFT, width, 14, P.TEXT_BODY)
			view.draw_string(font, rect.position + Vector2(18, 288), preview.bonus, HORIZONTAL_ALIGNMENT_LEFT, width, 12, P.TEXT_MUTED)
		elif not preview.tag.is_empty():
			view.draw_string(font, rect.position + Vector2(18, 288), preview.tag, HORIZONTAL_ALIGNMENT_LEFT, width, 13, P.TEXT_MUTED)
	if not is_ashen_ticket:
		var skip_hovered := SKIP_REWARD_BTN.has_point(pointer)
		view.draw_rect(SKIP_REWARD_BTN, Color("#3a464e") if skip_hovered else P.BUTTON_BG, true)
		view.draw_rect(SKIP_REWARD_BTN, P.GOLD_PALE if skip_hovered else P.BUTTON_BORDER, false, 1.4)
		view.draw_string(font, SKIP_REWARD_BTN.position + Vector2(0.0, 23.0), RewardRules.skip_label(view.run), HORIZONTAL_ALIGNMENT_CENTER, SKIP_REWARD_BTN.size.x, 14, P.BUTTON_TEXT)


static func reward_body(font: Font, id: StringName, width: float, two_rows: bool) -> Dictionary:
	var text := CollectibleCatalogScript.desc_of(id)
	var last_baseline := 236 if two_rows else 262
	for size_px in [15, 14, 13, 12, 11]:
		var room := 1 + floori(float(last_baseline - 116) / float(size_px + 5))
		var lines := WrappedText.value_lines(font, text, width, size_px)
		if lines.size() <= room:
			return {"size_px": size_px, "lines": lines}
	return {"size_px": 11, "lines": WrappedText.split(font, text, width, 11, 8)}


static func reward_card_rect(index: int, count: int = 3) -> Rect2:
	var left := 640.0 - (300.0 * count - 20.0) * 0.5
	return Rect2(left + float(index) * 300.0, 250.0, 280.0, 304.0)


## 地图右上角入口：只列出本局已获得的被动藏品，不展示未发现条目。
## 图鉴目录保留给局外收藏入口，不能从地图按钮误入。
static func draw_run_collectibles(view) -> void:
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.OVERLAY_BG, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	var ids := owned_ids(view)
	var overview_mode: bool = bool(view.get_meta("build_overview_mode", false))
	view.draw_string(font, Vector2(336.0, 150.0), "本局构筑总览" if overview_mode else "本局已获得藏品", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(336.0, 178.0), "汇总队伍、连携、花露、装备与局外残片" if overview_mode else "仅显示本局持有的被动藏品 · %d 件" % ids.size(), HORIZONTAL_ALIGNMENT_LEFT, 590.0, 13, P.TEXT_MUTED)
	view.draw_rect(OVERVIEW_TAB_BTN, P.BUTTON_BG, true)
	view.draw_rect(OVERVIEW_TAB_BTN, P.GOLD if overview_mode else P.BUTTON_BORDER, false, 1.4)
	view.draw_string(font, OVERVIEW_TAB_BTN.position + Vector2(0.0, 23.0), "返回藏品列表" if overview_mode else "本局构筑总览", HORIZONTAL_ALIGNMENT_CENTER, OVERVIEW_TAB_BTN.size.x, 13, P.GOLD_PALE if overview_mode else P.BUTTON_TEXT)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BG, true)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.COLLECTIBLES_CLOSE.position + Vector2(18.0, 23.0), "关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.BUTTON_TEXT)
	if overview_mode:
		var sections := BuildOverviewScript.summary_sections(view.run)
		for idx in range(sections.size()):
			var sec: Dictionary = sections[idx]
			var box := Rect2(328.0, 206.0 + float(idx) * 74.0, 624.0, 64.0)
			view.draw_rect(box, P.PANEL, true)
			view.draw_rect(box, P.PANEL_BORDER, false, 1.2)
			view.draw_string(font, box.position + Vector2(16.0, 24.0), str(sec.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 32.0, 14, P.GOLD_LIGHT)
			view.draw_string(font, box.position + Vector2(16.0, 48.0), str(sec.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 32.0, 12, P.TEXT_BODY)
		return
	var status_parts: Array[String] = SynergyCatalogScript.active_summary_lines(view.run.collectibles, 2)
	var dew_info: String = DewRulesScript.blessing_summary(view.run)
	if not dew_info.is_empty():
		status_parts.append("花露祈福：" + dew_info)
	if not status_parts.is_empty():
		view.draw_string(font, Vector2(336.0, 200.0), "  |  ".join(PackedStringArray(status_parts)), HORIZONTAL_ALIGNMENT_LEFT, 616.0, 11, P.CYAN)
	var row := 0
	for item_id in visible_owned_ids(view):
		var id := StringName(item_id)
		var column: int = row % 2
		var line: int = floori(float(row) / 2.0)
		var origin := Vector2(328.0 + float(column) * 326.0, 218.0 + float(line) * 172.0)
		var card := Rect2(origin, Vector2(316.0, 162.0))
		view.draw_rect(card, P.PANEL, true)
		view.draw_rect(card, P.BUTTON_BORDER, false, 1.0)
		ItemArtView.draw_async(view, item_id, Rect2(origin + Vector2(10.0, 18.0), Vector2(62.0, 62.0)))
		var rarity: String = CollectibleCatalogScript.rarity_of(id)
		view.draw_string(font, origin + Vector2(82.0, 30.0), CollectibleCatalogScript.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, 214.0, 15, RarityScript.color_of(rarity))
		view.draw_string(font, origin + Vector2(82.0, 50.0), rarity, HORIZONTAL_ALIGNMENT_LEFT, 214.0, 11, RarityScript.color_of(rarity))
		view.draw_multiline_string(font, origin + Vector2(82.0, 76.0), CollectibleCatalogScript.desc_of(id), HORIZONTAL_ALIGNMENT_LEFT, 224.0, 10, 8, P.TEXT_BODY)
		row += 1
	if row == 0:
		view.draw_string(font, Vector2(336.0, 286.0), "本局还没有获得藏品。", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, P.TEXT_MUTED)
	var pages := owned_page_count(view)
	if pages > 1:
		view.draw_string(font, Vector2(604.0, 596.0), "%d / %d" % [view.collectible_page + 1, pages], HORIZONTAL_ALIGNMENT_LEFT, 100.0, 12, P.TEXT_MUTED)
		if view.collectible_page > 0:
			_draw_page_button(view, font, PREVIOUS_PAGE, "上一页")
		if view.collectible_page + 1 < pages:
			_draw_page_button(view, font, NEXT_PAGE, "下一页")


static func handle_run_collectibles_tap(view, point: Vector2) -> void:
	if view.COLLECTIBLES_CLOSE.has_point(point):
		view.set_meta("build_overview_mode", false)
		view.collectible_open = false
		return
	if OVERVIEW_TAB_BTN.has_point(point):
		view.set_meta("build_overview_mode", not bool(view.get_meta("build_overview_mode", false)))
		return
	if bool(view.get_meta("build_overview_mode", false)):
		return
	var pages := owned_page_count(view)
	if PREVIOUS_PAGE.has_point(point) and view.collectible_page > 0:
		view.collectible_page -= 1
	elif NEXT_PAGE.has_point(point) and view.collectible_page + 1 < pages:
		view.collectible_page += 1


static func draw_collectibles(view) -> void:
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.OVERLAY_BG, true)
	view.draw_rect(view.COLLECTIBLE_PANEL, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	view.draw_string(font, Vector2(336.0, 150.0), "藏品图鉴", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(336.0, 178.0), "收录未尽之春100件正式藏品；显示名称、效果、稀有度与图像位置。上下滑动翻页。", HORIZONTAL_ALIGNMENT_LEFT, 590.0, 13, P.TEXT_MUTED)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BG, true)
	view.draw_rect(view.COLLECTIBLES_CLOSE, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.COLLECTIBLES_CLOSE.position + Vector2(18.0, 23.0), "关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.BUTTON_TEXT)
	var row: int = 0
	for item_id in visible_ids(view):
		var id := StringName(item_id)
		var is_owned: bool = view.run.collectibles.has(id)
		var y: float = 212.0 + float(row) * 46.0
		var row_rarity: String = CollectibleCatalogScript.rarity_of(id)
		ItemArtView.draw_async(view, item_id, Rect2(328, y - 10, 34, 34))
		# 稀有度小圆点改贴在图标右上角，像装备界面的品质角标；名字右移让出图标位。
		RarityScript.draw_dot(view, Vector2(357.0, y - 5.0), row_rarity)
		view.draw_string(font, Vector2(372.0, y + 16.0), CollectibleCatalogScript.name_of(id), HORIZONTAL_ALIGNMENT_LEFT, 160.0, 15, P.TEXT_BODY if is_owned else P.TEXT_MUTED)
		view.draw_string(font, Vector2(540.0, y + 16.0), CollectibleCatalogScript.desc_of(id), HORIZONTAL_ALIGNMENT_LEFT, 290.0, 12, P.TEXT_MUTED)
		view.draw_string(font, Vector2(884.0, y + 14.0), "已拥有" if is_owned else "未发现", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, P.CYAN if is_owned else P.TEXT_DISABLED)
		row += 1
	if row == 0:
		view.draw_string(font, Vector2(336.0, 250.0), "图鉴加载完成。", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, P.TEXT_MUTED)
	var pages := page_count()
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
	# 翻页按钮画了就得点得动：以前只处理关闭，第 9 件之后的藏品永远翻不到。
	var pages := page_count()
	if PREVIOUS_PAGE.has_point(point) and view.collectible_page > 0:
		view.collectible_page -= 1
	elif NEXT_PAGE.has_point(point) and view.collectible_page + 1 < pages:
		view.collectible_page += 1


# --- 道具栏 ------------------------------------------------------------------

static func item_row_rect(index: int) -> Rect2:
	return Rect2(392.0, 222.0 + float(index) * 84.0, 496.0, 68.0)


static func item_use_rect(index: int) -> Rect2:
	var row := item_row_rect(index)
	return Rect2(row.position.x + 300.0, row.position.y + 20.0, 88.0, 30.0)


static func item_drop_rect(index: int) -> Rect2:
	var row := item_row_rect(index)
	return Rect2(row.position.x + 400.0, row.position.y + 20.0, 72.0, 30.0)


static func draw_items(view) -> void:
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	view.draw_rect(view.ITEM_PANEL, P.OVERLAY_BG, true)
	view.draw_rect(view.ITEM_PANEL, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	view.draw_string(font, Vector2(392.0, 190.0), "道具栏", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(392.0, 212.0), "最多携带 %d 件，不堆叠。满了再捡要先丢一件。" % ItemCatalogScript.MAX_CARRIED,
		HORIZONTAL_ALIGNMENT_LEFT, 480.0, 12, P.TEXT_MUTED)
	view.draw_rect(view.ITEMS_CLOSE, P.BUTTON_BG, true)
	view.draw_rect(view.ITEMS_CLOSE, P.BUTTON_BORDER, false, 1.2)
	view.draw_string(font, view.ITEMS_CLOSE.position + Vector2(18.0, 23.0), "关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, P.BUTTON_TEXT)
	for index in range(ItemCatalogScript.MAX_CARRIED):
		var row := item_row_rect(index)
		view.draw_rect(row, P.PANEL, true)
		view.draw_rect(row, P.BUTTON_BORDER, false, 1.0)
		if index >= view.run.items.size():
			view.draw_string(font, row.position + Vector2(16.0, 40.0), "空", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, P.TEXT_DISABLED)
			continue
		var item_id: StringName = view.run.items[index]
		var rarity: String = ItemCatalogScript.rarity_of(item_id)
		ItemArtView.draw(view, String(item_id), Rect2(row.position + Vector2(10.0, 12.0), Vector2(44.0, 44.0)))
		RarityScript.draw_dot(view, row.position + Vector2(52.0, 14.0), rarity)
		view.draw_string(font, row.position + Vector2(62.0, 28.0), ItemCatalogScript.name_of(item_id), HORIZONTAL_ALIGNMENT_LEFT, 230.0, 16, RarityScript.color_of(rarity))
		view.draw_string(font, row.position + Vector2(62.0, 50.0), ItemCatalogScript.desc_of(item_id), HORIZONTAL_ALIGNMENT_LEFT, 230.0, 12, P.TEXT_MUTED)
		view._draw_button(item_use_rect(index), "使用", true)
		view._draw_button(item_drop_rect(index), "丢弃", true)


static func handle_item_tap(view, point: Vector2) -> void:
	if view.ITEMS_CLOSE.has_point(point):
		view.items_open = false
		return
	for index in range(view.run.items.size()):
		var item_id: StringName = view.run.items[index]
		if item_use_rect(index).has_point(point):
			var used: Dictionary = view.run.use_item(item_id)
			view.status_message = str(used.get("message", ""))
			if bool(used.get("ok", false)):
				view._save()
			return
		if item_drop_rect(index).has_point(point):
			var dropped_name: String = ItemCatalogScript.name_of(item_id)
			if view.run.drop_item(item_id):
				view.status_message = "丢掉了「%s」。" % dropped_name
				view._save()
			return


# --- 满栏拾取 ----------------------------------------------------------------

static func pickup_slot_rect(index: int) -> Rect2:
	return Rect2(330.0 + float(index) * 210.0, 356.0, 190.0, 40.0)


static func pickup_cancel_rect() -> Rect2:
	return Rect2(580.0, 412.0, 120.0, 36.0)


static func draw_item_pickup(view) -> void:
	var font := ThemeDB.fallback_font
	view.draw_rect(Rect2(Vector2.ZERO, view.VIEW), P.OVERLAY_SCRIM, true)
	var panel := Rect2(300.0, 250.0, 680.0, 210.0)
	view.draw_rect(panel, P.OVERLAY_BG, true)
	view.draw_rect(panel, P.GOLD, false, 2.0)
	view.draw_string(font, Vector2(340.0, 300.0), "道具栏已满", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, P.GOLD_PALE)
	view.draw_string(font, Vector2(340.0, 330.0), "要丢掉哪一件，换成「%s」？不丢的话，这件道具就带不走。" % ItemCatalogScript.name_of(view.run.pending_item_pickup),
		HORIZONTAL_ALIGNMENT_LEFT, 600.0, 13, P.TEXT_BODY)
	for index in range(view.run.items.size()):
		view._draw_button(pickup_slot_rect(index), ItemCatalogScript.name_of(view.run.items[index]), true)
	view._draw_button(pickup_cancel_rect(), "不捡了", true)


static func handle_item_pickup_tap(view, point: Vector2) -> void:
	if pickup_cancel_rect().has_point(point):
		view.run.pending_item_pickup = &""
		view.status_message = "没有丢掉任何东西，新道具留在原地。"
		# 取消也要落盘，否则重进游戏时这条"待决"又冒出来问一遍。
		view._save()
		return
	for index in range(view.run.items.size()):
		if not pickup_slot_rect(index).has_point(point):
			continue
		var dropped: StringName = view.run.items[index]
		var dropped_name: String = ItemCatalogScript.name_of(dropped)
		var gained_name: String = ItemCatalogScript.name_of(view.run.pending_item_pickup)
		if view.run.replace_item(dropped, view.run.pending_item_pickup):
			view.run.pending_item_pickup = &""
			view.status_message = "丢掉「%s」，换上「%s」。" % [dropped_name, gained_name]
			view._save()
		return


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
