extends Control

## Chapter hub for 春之境 · 未尽之春.
## The chapter screen is deliberately separate from the exploration map:
## browsing the compendia never creates or mutates a run.

const LOBBY_SCENE_PATH := "res://scenes/lobby/lobby.tscn"
const MAP_SCENE_PATH := "res://scenes/spring/spring_map.tscn"
const PORTRAIT_PATH := "res://assets/actors/portraits/sakura.png"

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RarityScript = preload("res://scripts/spring/spring_rarity_style.gd")
const EntriesScript = preload("res://scripts/spring/spring_theme_entries.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")

const PAGE_HOME := "home"
const PAGE_COLLECTIBLES := "collectibles"
const PAGE_ENEMIES := "enemies"
const PAGE_STORY := "story"
## How many list rows one page shows. Drawing, clicking and keyboard scrolling
## all have to agree on this or the list starts answering for rows it never drew.
const ROWS_VISIBLE: int = 8

var page: String = PAGE_HOME
## 筛选维度跟着稀有度走：遗物并入藏品之后，"藏品/遗物"这个切法已经没有意义
## （全部都是藏品），而稀有度是玩家真正会用来找东西的维度。
const FILTER_ALL: String = "全部"
const ENEMY_TABS: Array[String] = ["普通", "精英", "首领", "夏之境", "秋之境", "冬之境", "终焉之境"]
var collectible_filter: String = FILTER_ALL
var enemy_filter: String = "普通"
var selected_index: int = 0
var _touch_mouse_suppressed: bool = false
var _touch_start_position: Vector2 = Vector2.ZERO
var list_scroll: int = 0
var selected_mode: String = "normal"
var confirm_open: bool = false
var active_run: bool = false
var active_run_hard: bool = false
## -1 before the first step; the layer index otherwise.
var active_run_layer: int = -1
var status_notice: String = ""
var elapsed: float = 0.0
var portrait: Texture2D
var petals: Array[Dictionary] = []
var scene_change: Callable = Callable()
var archive: Dictionary = {}
var _collectibles_cache: Dictionary = {}
var _enemies_cache: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	portrait = TextureCache.get_texture(PORTRAIT_PATH)
	_init_petals()
	refresh_expedition_state()
	queue_redraw()

func _init_petals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261128
	for i in range(30):
		petals.append({
			"x": rng.randf_range(0.0, 1280.0),
			"y": rng.randf_range(0.0, 720.0),
			"speed": rng.randf_range(9.0, 23.0),
			"sway": rng.randf_range(0.7, 1.8),
			"phase": rng.randf_range(0.0, TAU),
			"radius": rng.randf_range(1.5, 3.4),
		})

func _process(delta: float) -> void:
	elapsed += delta
	for petal in petals:
		petal.x = fposmod(float(petal.x) + sin(elapsed * float(petal.sway) + float(petal.phase)) * 7.0 * delta, maxf(size.x, 1.0))
		petal.y = float(petal.y) + float(petal.speed) * delta
		if float(petal.y) > size.y + 8.0:
			petal.y = -8.0
	queue_redraw()

func _sx() -> float:
	return maxf(1.0, size.x) / 1280.0

func _sy() -> float:
	return maxf(1.0, size.y) / 720.0


func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x * _sx(), y * _sy(), w * _sx(), h * _sy())


func back_rect() -> Rect2: return _r(28, 24, 124, 42)
func nav_collectibles_rect() -> Rect2: return _r(270, 26, 150, 42)
func nav_enemies_rect() -> Rect2: return _r(430, 26, 150, 42)
func nav_story_rect() -> Rect2: return _r(590, 26, 150, 42)
func start_rect() -> Rect2: return _r(900, 548, 340, 132)
func feature_collectibles_rect() -> Rect2: return _r(48, 548, 252, 132)
func feature_enemies_rect() -> Rect2: return _r(318, 548, 252, 132)
func feature_story_rect() -> Rect2: return _r(588, 548, 252, 132)
func modal_rect() -> Rect2: return _r(350, 180, 580, 360)
func modal_normal_rect() -> Rect2: return _r(390, 330, 235, 52)
func modal_hard_rect() -> Rect2: return _r(655, 330, 235, 52)
func modal_confirm_rect() -> Rect2: return _r(620, 438, 190, 48)
func modal_cancel_rect() -> Rect2: return _r(420, 438, 160, 48)


func refresh_expedition_state() -> void:
	archive = JourneyArchive.read()
	active_run = false
	active_run_hard = false
	active_run_layer = -1
	status_notice = ""
	if SpringSaveTransaction.is_pending(AtelierStash.SAVE_PATH):
		if not SpringSaveTransaction.recover(SpringRun.SAVE_PATH, AtelierStash.SAVE_PATH):
			status_notice = "出征存档尚未恢复，请返回工坊检查后重试。"
			return
	var restored := SpringRun.load_from_file(SpringRun.SAVE_PATH)
	if restored != null and restored.pending_battle_settlement.is_empty():
		archive = JourneyArchive.project(restored, archive)
	if restored != null and not restored.finished:
		active_run = true
		active_run_hard = restored.route_plan != null and restored.route_plan.hard_mode
		active_run_layer = restored.layer_here()


## 条目构建在 spring_theme_entries.gd；这里只保留入口，绘制与测试都还用这两个名字。
func collectible_entries() -> Array[Dictionary]:
	if not _collectibles_cache.has("__all__"): _collectibles_cache["__all__"] = EntriesScript.collectible_entries()
	return _collectibles_cache["__all__"]


func enemy_entries() -> Array[Dictionary]:
	if not _enemies_cache.has("__all__"): _enemies_cache["__all__"] = EntriesScript.enemy_entries()
	return _enemies_cache["__all__"]


func filtered_collectibles() -> Array[Dictionary]:
	if _collectibles_cache.has(collectible_filter): return _collectibles_cache[collectible_filter]
	var result: Array[Dictionary] = []
	for entry in collectible_entries():
		if collectible_filter == FILTER_ALL or str(entry.rarity) == collectible_filter:
			result.append(entry)
	_collectibles_cache[collectible_filter] = result
	return result


func filtered_enemies() -> Array[Dictionary]:
	if _enemies_cache.has(enemy_filter): return _enemies_cache[enemy_filter]
	var result: Array[Dictionary] = []
	for entry in enemy_entries():
		var realm_id := str(entry.get("realm", "spring"))
		if enemy_filter == "夏之境":
			if realm_id == "summer":
				result.append(entry)
		elif enemy_filter == "秋之境":
			if realm_id == "autumn":
				result.append(entry)
		elif enemy_filter == "冬之境":
			if realm_id == "winter":
				result.append(entry)
		elif enemy_filter == "终焉之境":
			if realm_id == "finale":
				result.append(entry)
		elif realm_id == "spring" and str(entry.group) == enemy_filter:
			result.append(entry)
	_enemies_cache[enemy_filter] = result
	return result


func _selected_collectible() -> Dictionary:
	var entries := filtered_collectibles()
	if entries.is_empty():
		return {}
	return entries[clampi(selected_index, 0, entries.size() - 1)]


func _selected_enemy() -> Dictionary:
	var entries := filtered_enemies()
	if entries.is_empty():
		return {}
	return entries[clampi(selected_index, 0, entries.size() - 1)]


func open_page(next_page: String) -> void:
	page = next_page
	selected_index = 0
	list_scroll = 0
	confirm_open = false
	queue_redraw()


func return_to_lobby() -> bool:
	var error := SceneTravel.change(get_tree(), LOBBY_SCENE_PATH, "返回黄昏工坊")
	if error != OK:
		status_notice = "暂时无法返回工坊大厅。"
		queue_redraw()
		return false
	return true


func begin_expedition() -> bool:
	refresh_expedition_state()
	if not status_notice.is_empty():
		queue_redraw()
		return false
	var requested := "" if active_run else selected_mode
	return transition_to_map(requested)


func transition_to_map(requested: String) -> bool:
	var error: Error
	if scene_change.is_valid():
		error = scene_change.call(get_tree(), MAP_SCENE_PATH, "踏入春之境")
	else:
		error = SceneTravel.change(get_tree(), MAP_SCENE_PATH, "踏入春之境")
	if error != OK:
		BridgeScript.requested_mode = ""
		status_notice = "春之境暂时无法载入，请稍后重试。"
		queue_redraw()
		return false
	BridgeScript.requested_mode = requested
	return true


func _list_row_rect(index: int) -> Rect2:
	return _r(66, 198 + float(index - list_scroll) * 44.0, 410, 38)


func _visible_rows(entries: Array) -> int:
	return mini(ROWS_VISIBLE, maxi(0, entries.size() - list_scroll))


## 全部 + 四个稀有度。数量与 `_category_rect` 的布局上限一致。
func filter_tabs() -> Array[String]:
	var tabs: Array[String] = [FILTER_ALL]
	for rarity in RarityScript.ORDER:
		tabs.append(rarity)
	return tabs


## 藏品按稀有度分五栏（全部 + 四档），敌人为七栏（春三档 + 夏/秋/冬/终焉之境）。
func _category_rect(index: int, enemy: bool = false) -> Rect2:
	if enemy:
		return _r(616 + float(index) * 88.0, 142, 82, 34)
	return _r(838 + float(index) * 84.0, 142, 80, 34)


func _list_count() -> int:
	match page:
		PAGE_COLLECTIBLES: return filtered_collectibles().size()
		PAGE_ENEMIES: return filtered_enemies().size()
		PAGE_STORY: return SpringJourneyArchiveView.row_count(archive)
	return 0


func _move_selection(direction: int) -> void:
	var count := _list_count()
	if count <= 0:
		return
	selected_index = clampi(selected_index + direction, 0, count - 1)
	if selected_index < list_scroll: list_scroll = selected_index
	elif selected_index >= list_scroll + ROWS_VISIBLE: list_scroll = selected_index - (ROWS_VISIBLE - 1)
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if confirm_open:
		if event.keycode == KEY_ESCAPE:
			confirm_open = false
			queue_redraw()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE:
			if page != PAGE_HOME:
				open_page(PAGE_HOME)
			else:
				return_to_lobby()
			get_viewport().set_input_as_handled()
		KEY_UP, KEY_DOWN:
			if page != PAGE_HOME:
				_move_selection(-1 if event.keycode == KEY_UP else 1)
				get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER:
			if page == PAGE_HOME:
				confirm_open = true
				refresh_expedition_state()
				queue_redraw()
				get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_mouse_suppressed = true
			_touch_start_position = event.position
		else:
			var drag_y: float = event.position.y - _touch_start_position.y
			if page != PAGE_HOME and absf(drag_y) >= 32.0:
				_scroll_list_by_touch(drag_y)
			else:
				_handle_click(event.position)
			_touch_mouse_suppressed = false
		accept_event()
		return

	if event is InputEventMouseButton and _touch_mouse_suppressed:
		accept_event()
		return
	if event is InputEventMouseButton and event.pressed and page != PAGE_HOME:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll_rows(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			accept_event()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_click(event.position)
		accept_event()


func _scroll_list_by_touch(drag_y: float) -> void:
	var rows: int = maxi(1, roundi(absf(drag_y) / 48.0))
	var direction: int = 1 if drag_y < 0.0 else -1
	_scroll_rows(direction * rows)


func _scroll_rows(rows: int) -> void:
	list_scroll = clampi(list_scroll + rows, 0, maxi(0, _list_count() - ROWS_VISIBLE))
	queue_redraw()


func _handle_click(point: Vector2) -> void:
	if confirm_open:
		if modal_cancel_rect().has_point(point):
			confirm_open = false
		elif active_run and modal_confirm_rect().has_point(point):
			begin_expedition()
			return
		elif not active_run and modal_normal_rect().has_point(point):
			selected_mode = "normal"
		elif not active_run and modal_hard_rect().has_point(point):
			selected_mode = "hard"
		elif not active_run and modal_confirm_rect().has_point(point):
			begin_expedition()
			return
		queue_redraw()
		return
	if back_rect().has_point(point):
		if page == PAGE_HOME:
			return_to_lobby()
		else:
			open_page(PAGE_HOME)
		return
	if nav_collectibles_rect().has_point(point):
		open_page(PAGE_COLLECTIBLES)
		return
	if nav_enemies_rect().has_point(point):
		open_page(PAGE_ENEMIES)
		return
	if nav_story_rect().has_point(point):
		open_page(PAGE_STORY)
		return
	if page == PAGE_HOME:
		if feature_collectibles_rect().has_point(point):
			open_page(PAGE_COLLECTIBLES)
		elif feature_enemies_rect().has_point(point):
			open_page(PAGE_ENEMIES)
		elif feature_story_rect().has_point(point):
			open_page(PAGE_STORY)
		elif start_rect().has_point(point):
			refresh_expedition_state()
			confirm_open = true
			queue_redraw()
		return
	if page == PAGE_STORY:
		var archive_row := SpringJourneyArchiveView.clicked_row(self, point)
		if archive_row >= 0:
			selected_index = archive_row
			queue_redraw()
		return
	var enemy_page := page == PAGE_ENEMIES
	var tabs: Array = ENEMY_TABS if enemy_page else filter_tabs()
	for i in range(tabs.size()):
		if _category_rect(i, enemy_page).has_point(point):
			if enemy_page: enemy_filter = tabs[i]
			else: collectible_filter = tabs[i]
			selected_index = 0
			list_scroll = 0
			queue_redraw()
			return
	for index in range(list_scroll, mini(list_scroll + ROWS_VISIBLE, _list_count())):
		if _list_row_rect(index).has_point(point):
			selected_index = index
			queue_redraw()
			return


func _draw() -> void:
	var sx := _sx()
	var sy := _sy()
	var font := ThemeDB.fallback_font
	_draw_background(sx, sy)
	_draw_header(font, sx, sy)
	match page:
		PAGE_HOME: _draw_home(font, sx, sy)
		PAGE_COLLECTIBLES: _draw_collectibles(font, sx, sy)
		PAGE_ENEMIES: _draw_enemies(font, sx, sy)
		PAGE_STORY: _draw_story(font, sx, sy)
	if confirm_open:
		_draw_confirm(font, sx, sy)
	if not status_notice.is_empty():
		_draw_text(font, status_notice, 34, 708, 11, Color("#f0b7a9"), 1100)


func _draw_background(sx: float, sy: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#160f19"), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.28, 0.10, 0.18, 0.24), true)
	for i in range(12):
		var x := float(i) * 118.0 * sx
		draw_line(Vector2(x, 0), Vector2(x + 120.0 * sx, size.y), Color(0.88, 0.56, 0.62, 0.025), 1.0)
	draw_circle(Vector2(size.x * 0.78, size.y * 0.38), 260.0 * sx, Color(0.55, 0.16, 0.28, 0.12))
	draw_circle(Vector2(size.x * 0.82, size.y * 0.35), 190.0 * sx, Color(0.86, 0.39, 0.48, 0.06))
	for petal in petals:
		var p := Vector2(float(petal.x) * sx, float(petal.y) * sy)
		var r := float(petal.radius) * sy
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.7, 0), p + Vector2(0, r), p + Vector2(-r * 0.7, 0)]), Color(0.98, 0.68, 0.72, 0.36))


func _draw_header(font: Font, sx: float, sy: float) -> void:
	_draw_button(font, back_rect(), "← 返回" if page != PAGE_HOME else "← 工坊大厅", false, sx, sy, 12)
	_draw_button(font, nav_collectibles_rect(), "藏品图鉴", page == PAGE_COLLECTIBLES, sx, sy, 13)
	_draw_button(font, nav_enemies_rect(), "敌人图鉴", page == PAGE_ENEMIES, sx, sy, 13)
	_draw_button(font, nav_story_rect(), "旅程档案", page == PAGE_STORY, sx, sy, 13)
	_draw_text(font, "ECHO  /  SPRING CHAPTER", 780, 40, 11, Color("#c99ba5"), 440, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(28 * sx, 82 * sy), Vector2(1250 * sx, 82 * sy), Color(0.87, 0.60, 0.65, 0.32), 1.0)


func _draw_home(font: Font, sx: float, sy: float) -> void:
	_draw_text(font, "CHAPTER 02  ·  THE UNFINISHED SPRING", 58, 142, 13, Color("#d69aa7"), 650)
	_draw_text(font, "未尽之春", 54, 216, 48, Color("#fff0e7"), 650)
	_draw_text(font, "春之境", 58, 260, 22, Color("#e9b5bd"), 360)
	_draw_text(font, "花期没有尽头，遗失的回声仍藏在旧日花径之间。", 60, 316, 16, Color("#e0cbd0"), 600)
	_draw_text(font, "与樱一同踏上旅途，寻找散落的记忆，面对春境深处的守望者。", 60, 348, 13, Color("#bdaeb7"), 650)
	_draw_text(font, "5 × 5 探索地图   ·   普通探索   ·   困难定轨", 60, 397, 12, Color("#d8a9b0"), 650)
	if portrait != null:
		var tex_size := portrait.get_size()
		var target := Vector2(420 * sx, 450 * sy)
		var scale_f := minf(target.x / maxf(tex_size.x, 1.0), target.y / maxf(tex_size.y, 1.0))
		var drawn := tex_size * scale_f
		var pos := Vector2(770 * sx, 92 * sy) + Vector2((target.x - drawn.x) * 0.5, (target.y - drawn.y) * 0.5)
		draw_texture_rect(portrait, Rect2(pos, drawn), false)
	_draw_feature_card(font, feature_collectibles_rect(), "藏品与道具", "按稀有度查看已收录的藏品与道具", "01", false, sx, sy)
	_draw_feature_card(font, feature_enemies_rect(), "敌人图鉴", "认识春境中的普通敌人与首领", "02", false, sx, sy)
	_draw_feature_card(font, feature_story_rect(), "旅程档案", "重新拾起旅途中收集的记忆", "03", false, sx, sy)
	var start_label := "继续当前旅程" if active_run else "开始旅行"
	var start_sub := "困难·定轨  /  第 %d 层" % (active_run_layer + 1) if active_run and active_run_hard else (("普通探索  /  第 %d 层" % (active_run_layer + 1)) if active_run else "启程前确认探索方式")
	_draw_feature_card(font, start_rect(), start_label, start_sub, "→", true, sx, sy)
	if active_run:
		_draw_text(font, "已有一段未完成的旅程，启程后将继续原进度。", 602, 524, 11, Color("#d9bdc2"), 310, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_feature_card(font: Font, rect: Rect2, title: String, subtitle: String, mark: String, primary: bool, sx: float, sy: float) -> void:
	var fill := Color("#4b202f", 0.96) if primary else Color("#211923", 0.94)
	var border := Color("#e6a4ad", 0.95) if primary else Color("#91606e", 0.62)
	draw_rect(rect, fill, true)
	draw_rect(rect, border, false, 1.7 if primary else 1.0)
	_draw_text(font, mark, rect.position.x / sx + 16, rect.position.y / sy + 32, 11 if not primary else 18, Color("#f1c3c8"), 40)
	_draw_text(font, title, rect.position.x / sx + 18, rect.position.y / sy + 70, 19 if primary else 17, Color("#fff0e8"), rect.size.x / sx - 30)
	_draw_text(font, subtitle, rect.position.x / sx + 18, rect.position.y / sy + 101, 11, Color("#d5b8bf"), rect.size.x / sx - 30)


func _draw_collectibles(font: Font, sx: float, sy: float) -> void:
	_draw_text(font, "COLLECTIBLE ARCHIVE", 58, 124, 11, Color("#c58e9b"), 500)
	_draw_text(font, "藏品与道具", 58, 160, 28, Color("#fff0e7"), 500)
	_draw_text(font, "收录当前版本已定义的藏品与道具；未收录内容不会显示为虚构条目。", 58, 184, 11, Color("#bcaab2"), 700)
	var entries := filtered_collectibles()
	for i in range(filter_tabs().size()):
		var rect := _category_rect(i)
		_draw_button(font, rect, filter_tabs()[i], collectible_filter == filter_tabs()[i], sx, sy, 11)
	_draw_panel(_r(54, 188, 432, 390), Color("#211923"), Color("#875a68"))
	_draw_panel(_r(508, 188, 716, 390), Color("#211923"), Color("#875a68"))
	for i in range(_visible_rows(entries)):
		var index := list_scroll + i
		var row := _list_row_rect(index)
		var entry: Dictionary = entries[index]
		var selected := index == selected_index
		draw_rect(row, Color("#4a2735") if selected else Color("#2b202a"), true)
		draw_rect(row, Color("#d59aa6", 0.9) if selected else Color("#6b4b58", 0.45), false, 1.0)
		if not (archive.get("items", {}) as Dictionary).has(str(entry.id)):
			_draw_text(font, "◇ 未发现", row.position.x / sx + 42, row.position.y / sy + 25, 13, Color("#a995a0"), 200)
			continue
		var row_rarity: String = str(entry.rarity)
		ItemArtView.draw_async(self, str(entry.id), Rect2(row.position + Vector2(6 * sx, 6 * sy), Vector2(26 * sx, 26 * sy)))
		# 稀有度小圆点贴在图标右上角，名字右移让出图标位；每件藏品都有档位，色点恒有。
		RarityScript.draw_dot(self, row.position + Vector2(30 * sx, 10 * sy), row_rarity)
		_draw_text(font, str(entry.name), row.position.x / sx + 42, row.position.y / sy + 25, 13, Color("#fff0e7"), 200)
		_draw_text(font, row_rarity, row.position.x / sx + 300, row.position.y / sy + 24, 10, RarityScript.color_of(row_rarity), 90, HORIZONTAL_ALIGNMENT_RIGHT)
	var selected_entry := _selected_collectible()
	if selected_entry.is_empty():
		_draw_text(font, "当前分类暂无条目。", 550, 230, 16, Color("#cbb9bf"), 500)
	else:
		var discovery: Dictionary = archive.get("items", {}).get(str(selected_entry.id), {})
		if discovery.is_empty():
			_draw_text(font, "探索中获得该物品后显示详情。", 554, 238, 14, Color("#a995a0"), 600)
			return
		ItemArtView.draw_async(self, str(selected_entry.id), _r(1094, 208, 96, 96))
		_draw_text(font, str(selected_entry.name), 552, 206, 25, Color("#fff0e7"), 500)
		var detail_rarity: String = str(selected_entry.rarity)
		var detail_color: Color = RarityScript.color_of(detail_rarity) if RarityScript.is_known(detail_rarity) else Color("#d8a0ab")
		_draw_text(font, str(selected_entry.kind) + "  ·  " + detail_rarity, 554, 236, 12, detail_color, 500)
		_draw_text(font, JourneyArchive.source_label(discovery), 554, 278, 11, Color("#a995a0"), 500)
		_draw_text(font, "效果说明", 554, 326, 12, Color("#e4b8bf"), 620)
		_draw_text(font, str(selected_entry.desc), 554, 356, 16, Color("#f0dfe1"), 620)
		_draw_text(font, "获取途径", 554, 412, 12, Color("#e4b8bf"), 620)
		_draw_text(font, str(selected_entry.source), 554, 440, 13, Color("#d4c0c6"), 620)
		_draw_text(font, "持有规则：藏品获得即生效、不重复；道具进道具栏，最多三件、不堆叠。", 554, 510, 11, Color("#a995a0"), 640)
	_draw_text(font, "%d 项记录  ·  鼠标滚轮或方向键浏览" % entries.size(), 66, 604, 10, Color("#a995a0"), 400)


func _draw_enemies(font: Font, sx: float, sy: float) -> void:
	_draw_text(font, "BESTIARY  /  FOUR SEASONS & FINALE", 58, 124, 11, Color("#c58e9b"), 600)
	_draw_text(font, "敌人图鉴", 58, 160, 28, Color("#fff0e7"), 500)
	_draw_text(font, "资料读取当前敌人档案与技能目录；四季与终焉之境全部普通、精英与首领均已收录。", 58, 184, 11, Color("#bcaab2"), 560)
	var enemy_tabs := ENEMY_TABS
	for i in range(enemy_tabs.size()):
		var rect := _category_rect(i, true)
		_draw_button(font, rect, enemy_tabs[i], enemy_filter == enemy_tabs[i], sx, sy, 11)
	var entries := filtered_enemies()
	_draw_panel(_r(54, 188, 432, 390), Color("#211923"), Color("#875a68"))
	_draw_panel(_r(508, 188, 716, 390), Color("#211923"), Color("#875a68"))
	for i in range(_visible_rows(entries)):
		var index := list_scroll + i
		var row := _list_row_rect(index)
		var entry: Dictionary = entries[index]
		var definition: EnemyDefinition = entry.definition
		var selected := index == selected_index
		draw_rect(row, Color("#4a2735") if selected else Color("#2b202a"), true)
		draw_rect(row, Color("#d59aa6") if selected else Color("#6b4b58", 0.45), false, 1.0)
		if not (archive.get("enemies", {}) as Dictionary).has(str(entry.id)):
			_draw_text(font, "◇ 未发现", row.position.x / sx + 44, row.position.y / sy + 25, 13, Color("#a995a0"), 200)
			continue
		var icon := TextureCache.get_illustration("res://assets/actors/portraits/%s" % definition.archetype_id)
		if icon != null: draw_texture_rect(icon, Rect2(row.position + Vector2(8 * sx, 6 * sy), Vector2(26 * sx, 26 * sy)), false)
		_draw_text(font, definition.display_name_zh, row.position.x / sx + 44, row.position.y / sy + 25, 13, Color("#fff0e7"), 218)
		var row_realm := str(entry.get("realm", "spring"))
		var short_realm := "终·" if row_realm == "finale" else ("冬·" if row_realm == "winter" else ("秋·" if row_realm == "autumn" else ("夏·" if row_realm == "summer" else "春·")))
		_draw_text(font, short_realm + str(entry.group), row.position.x / sx + 300, row.position.y / sy + 24, 10, Color("#d7aab1"), 90, HORIZONTAL_ALIGNMENT_RIGHT)
	if entries.is_empty():
		_draw_text(font, "当前分类暂无敌人。", 550, 230, 16, Color("#cbb9bf"), 500)
	else:
		var entry := _selected_enemy()
		var discovery: Dictionary = archive.get("enemies", {}).get(str(entry.id), {})
		if discovery.is_empty():
			_draw_text(font, "结算对应遭遇后显示敌人详情。", 554, 238, 14, Color("#a995a0"), 600)
			return
		var definition: EnemyDefinition = entry.definition
		var icon := TextureCache.get_illustration("res://assets/actors/portraits/%s" % definition.archetype_id)
		if icon != null: draw_texture_rect(icon, _r(1094, 208, 96, 96), false)
		_draw_text(font, definition.display_name_zh, 552, 204, 25, Color("#fff0e7"), 500)
		var realm_key: String = str(entry.get("realm", "spring"))
		var realm_label: String = SpringRegionProgression.display_name_for(StringName(realm_key))
		_draw_text(font, realm_label + " · " + str(entry.group) + " · " + JourneyArchive.source_label(discovery), 554, 232, 11, Color("#d8a0ab"), 540)
		_draw_text(font, "生命  %d      攻击  %d      物理防御  %d      魔法抗性  %d" % [definition.health, definition.attack, definition.defense, definition.magic_resistance], 554, 276, 13, Color("#f0dfe1"), 520)
		_draw_text(font, "行动与招式", 554, 326, 12, Color("#e4b8bf"), 620)
		var actions: Array[String] = []
		for action_id in definition.actions:
			var skill = EnemySkillCatalogScript.get_skill(action_id)
			if skill != null:
				actions.append(str(skill.label_zh))
		_draw_text(font, "、".join(actions), 554, 356, 15, Color("#f0dfe1"), 640)
		_draw_text(font, "移动能力  每次最多移动 %d 格" % definition.move_steps, 554, 414, 12, Color("#d4c0c6"), 620)
		if definition.skill_damage > 0:
			_draw_text(font, "专属技能基础伤害  %d" % definition.skill_damage, 554, 444, 12, Color("#d4c0c6"), 620)
		if definition.ward_shield > 0:
			_draw_text(font, "守护护盾  %d" % definition.ward_shield, 554, 474, 12, Color("#d4c0c6"), 620)
		if definition.curse_defense_down > 0:
			_draw_text(font, "防御削减  %d" % definition.curse_defense_down, 554, 504, 12, Color("#d4c0c6"), 620)
		if definition.tier > 0 or definition.footprint_size != Vector2i.ONE:
			var tier_label: String = "精英" if definition.tier == 1 else "首领"
			_draw_text(font, "%s  ·  占地 %d×%d" % [tier_label, definition.footprint_size.x, definition.footprint_size.y], 554, 534, 11, Color("#d4c0c6"), 620)
		if not definition.lore_zh.is_empty():
			_draw_text(font, definition.lore_zh, 554, 554, 11, Color("#e7cfd3"), 640)
		if not definition.mechanics_zh.is_empty():
			_draw_text(font, definition.mechanics_zh, 554, 572, 10, Color("#cbb9bf"), 650)
	_draw_text(font, "%d 名敌人  ·  鼠标滚轮或方向键浏览" % entries.size(), 66, 604, 10, Color("#a995a0"), 400)


func _draw_story(font: Font, _sx_value: float, _sy_value: float) -> void:
	SpringJourneyArchiveView.draw(self, font, archive)


func _draw_confirm(font: Font, sx: float, sy: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.04, 0.76), true)
	var panel := modal_rect()
	draw_rect(panel, Color("#211923"), true)
	draw_rect(panel, Color("#d58d9c"), false, 1.8)
	_draw_text(font, "踏入春之境", 410, 236, 25, Color("#fff0e7"), 460, HORIZONTAL_ALIGNMENT_CENTER)
	if active_run:
		_draw_text(font, "检测到尚未结束的旅程。继续后将保留原地图、资源与探索进度。", 405, 286, 13, Color("#d4c0c6"), 470, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_text(font, "当前模式：%s   ·   当前进度：第 %d 层" % ["困难·定轨" if active_run_hard else "普通探索", active_run_layer + 1], 405, 318, 12, Color("#e4b8bf"), 470, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_draw_text(font, "选择本次旅程的探索方式，确认后正式进入春之境。", 405, 286, 13, Color("#d4c0c6"), 470, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_button(font, modal_normal_rect(), "普通探索", selected_mode == "normal", sx, sy, 13)
		_draw_button(font, modal_hard_rect(), "困难 · 定轨", selected_mode == "hard", sx, sy, 13)
	_draw_button(font, modal_cancel_rect(), "再准备一下", false, sx, sy, 12)
	_draw_button(font, modal_confirm_rect(), "继续旅程" if active_run else "正式启程", true, sx, sy, 13)


func _draw_panel(rect: Rect2, fill: Color, border: Color) -> void:
	draw_rect(rect, fill, true)
	draw_rect(rect, border, false, 1.2)


func _draw_button(font: Font, rect: Rect2, label: String, selected: bool, sx: float, sy: float, font_size: int) -> void:
	draw_rect(rect, Color("#55303d") if selected else Color("#2b202a"), true)
	draw_rect(rect, Color("#e1a0aa") if selected else Color("#815965"), false, 1.2)
	draw_string(font, rect.position + Vector2(0, rect.size.y * 0.64), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, maxi(1, roundi(float(font_size) * sy)), Color("#fff0e7") if selected else Color("#d9c4ca"))


func _draw_text(font: Font, value: String, x: float, y: float, font_size: int, color: Color, width: float = 600.0, alignment: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, Vector2(x * _sx(), y * _sy()), value, alignment, width * _sx(), maxi(1, roundi(float(font_size) * _sy())), color)
