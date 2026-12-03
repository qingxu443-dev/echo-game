extends Control

## 春之境 map screen (分层图重设计 2026-11-29 §1.4 / §2.8).
##
## The whole graph is on screen at once - that is the point of the redesign: the
## player is supposed to plan a route before the first step, so nothing may be
## hidden behind a scroll or a fog. Only the hidden node waits for a reveal.
##
## Drawing is immediate-mode. Node positions come from the layer/slot the
## generator assigned, so the same seed always lays out identically and a
## screenshot is a valid bug report.
const P = preload("res://scripts/ui/theme_palette.gd")
const EventViewScript = preload("res://scripts/spring/spring_event_view.gd")
const ShopViewScript = preload("res://scripts/spring/spring_shop_view.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const CollectibleOverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const EndingScript = preload("res://scripts/spring/spring_ending.gd")
const RouteOverlayScript = preload("res://scripts/spring/spring_route_overlay.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const HudScript = preload("res://scripts/spring/spring_map_hud.gd")
const CanvasScript = preload("res://scripts/spring/spring_map_canvas.gd")
const CollectibleExplorationScript = preload("res://scripts/spring/spring_collectible_exploration.gd")

const MENU_SCENE_PATH := "res://scenes/lobby/lobby.tscn"
const VIEW: Vector2 = Vector2(1280.0, 720.0)

const TOP_BAR_H: float = 76.0
const BOTTOM_BAR_Y: float = 636.0

const END_BTN := Rect2(1040.0, 648.0, 196.0, 44.0)
const GO_BTN := Rect2(824.0, 648.0, 196.0, 44.0)
const ENTER_BTN := Rect2(612.0, 648.0, 196.0, 44.0)
const CONFIRM_YES := Rect2(520.0, 408.0, 116.0, 40.0)
const CONFIRM_NO := Rect2(648.0, 408.0, 116.0, 40.0)
const RETURN_BTN := Rect2(566.0, 540.0, 148.0, 44.0)
const COLLECTIBLES_BTN := GameplayHudLayout.MAP_COLLECTIBLES
const ITEMS_BTN := GameplayHudLayout.MAP_ITEMS
const ITEM_PANEL := Rect2(360.0, 150.0, 560.0, 380.0)
const ITEMS_CLOSE := Rect2(824.0, 166.0, 72.0, 32.0)
const COLLECTIBLES_CLOSE := Rect2(884.0, 126.0, 76.0, 34.0)
const COLLECTIBLE_PANEL := Rect2(300.0, 100.0, 680.0, 520.0)
const REVIVE_YES := Rect2(520.0, 392.0, 180.0, 46.0)
const REVIVE_NO := Rect2(724.0, 392.0, 180.0, 46.0)

var flow: SpringMapFlow = SpringMapFlow.new()
var run: SpringRun
var selected_node: StringName = &""
var status_message: String = ""
var route_preview_message: String = ""
var confirm_end: bool = false
var elapsed: float = 0.0
var petals: Array[Dictionary] = []
var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO

var event_open: bool = false
var event_place: SpringPlace
var event_result: Dictionary = {}
var shop_open: bool = false
var shop_tab: int = 0
var shop_sell_page: int = 0
var shop_message: String = ""
var collectible_open: bool = false
var collectible_page: int = 0
var _touch_active: bool = false
var _touch_mouse_suppressed: bool = false
var _touch_start_position: Vector2 = Vector2.ZERO
## 道具栏面板。和藏品分开：两者是两套规则（被动永久 vs 一次性带三件）。
var items_open: bool = false
## The rest node is a choice (§1.3), so it needs a panel rather than resolving
## on arrival. Transient: quitting mid-choice leaves the node unfinished, and
## the player is offered the same choice when they come back.
var rest_open: bool = false
var save_path := SpringRun.SAVE_PATH
var atelier_save_path := AtelierStash.SAVE_PATH

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	flow.initialize(self)
	if run != null:
		if run.pending_battle_settlement.is_empty(): PlaytestLog.checkpoint(run, "map_opened")
		_init_petals()
		queue_redraw()

func start_new_run(seed_value: int, hard_mode: bool = false) -> void:
	flow.start_new_run(self, seed_value, hard_mode)

func _init_petals() -> void:
	petals.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261126
	for index in range(26):
		petals.append({
			"pos": Vector2(rng.randf_range(0.0, VIEW.x), rng.randf_range(0.0, VIEW.y)),
			"speed": rng.randf_range(8.0, 22.0),
			"sway": rng.randf_range(0.6, 1.8),
			"size": rng.randf_range(2.0, 4.0),
			"alpha": rng.randf_range(0.10, 0.26),
		})

func _process(delta: float) -> void:
	elapsed += delta
	for petal in petals:
		var pos: Vector2 = petal["pos"]
		pos.y += float(petal["speed"]) * delta
		pos.x += sin(elapsed * float(petal["sway"])) * 6.0 * delta
		if pos.y > VIEW.y + 8.0:
			pos.y = -8.0
		petal["pos"] = pos
	RouteOverlayScript.tick_auto_march(self, run, delta)
	queue_redraw()

# --- geometry ----------------------------------------------------------------

## Layout lives in spring_map_canvas.gd; the screen keeps one-line forwards so
## input and drawing still read as if the geometry were local.
func node_center(place: SpringPlace) -> Vector2:
	return CanvasScript.node_center(run, place)

func node_rect(place: SpringPlace) -> Rect2:
	return CanvasScript.node_rect(run, place)

func node_at(point: Vector2) -> SpringPlace:
	return CanvasScript.node_at(run, point)

func _to_view(point: Vector2) -> Vector2:
	_compute_fit()
	return (point - _offset) / _scale

func _compute_fit() -> void:
	var fit := GameplayHudLayout.map_fit(size)
	_scale = fit.x.x
	_offset = fit.origin

func get_pause_button_rect() -> Rect2:
	return get_global_transform() * (GameplayHudLayout.map_fit(size) * GameplayHudLayout.MAP_PAUSE)

# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	_compute_fit()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	_draw_background()
	if run == null:
		draw_string(ThemeDB.fallback_font, Vector2(435, 420), status_message, HORIZONTAL_ALIGNMENT_LEFT, 600, 20)
		_draw_button(RETURN_BTN, "返回大厅", true)
		return
	_draw_petals()
	_draw_top_bar()
	RouteOverlayScript.draw_mode_badge(self, run)
	_draw_edges()
	_draw_nodes()
	RouteOverlayScript.draw_route(self, run, elapsed)
	_draw_bottom_bar()
	if confirm_end:
		_draw_confirm()
	if run.finished:
		_draw_finished()
	if event_open:
		EventViewScript.draw(self, run, _event_id_for(event_place), event_result)
	elif shop_open:
		ShopViewScript.draw(self, run.shop, run, shop_tab, shop_sell_page, shop_message)
	elif not run.reward_choices.is_empty():
		CollectibleOverlayViewScript.draw_reward_choices(self)
	elif run != null and run.pending_item_pickup != &"":
		CollectibleOverlayViewScript.draw_item_pickup(self)
	elif items_open:
		CollectibleOverlayViewScript.draw_items(self)
	elif rest_open:
		HudScript.draw_rest(self)
	elif collectible_open:
		CollectibleOverlayViewScript.draw_collectibles(self)
	elif run.revive_prompt:
		CollectibleOverlayViewScript.draw_revive_prompt(self)

func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#12171a"), true)
	# Soft spring light in the upper third; keeps the flat graph from reading cold.
	for index in range(6):
		var alpha: float = 0.020 - float(index) * 0.003
		var inset := float(index) * 46.0
		draw_rect(Rect2(Vector2(inset, inset * 0.4), VIEW - Vector2(inset * 2.0, inset * 0.8)), Color(0.85, 0.78, 0.62, maxf(alpha, 0.0)), true)

func _draw_petals() -> void:
	for petal in petals:
		var pos: Vector2 = petal["pos"]
		var radius: float = float(petal["size"])
		draw_circle(pos, radius, Color(0.95, 0.86, 0.90, float(petal["alpha"])))

func _draw_top_bar() -> void:
	HudScript.draw_top_bar(self)

func _draw_edges() -> void:
	CanvasScript.draw_edges(self, run)

func _draw_nodes() -> void:
	CanvasScript.draw_nodes(self, run)

func _draw_bottom_bar() -> void:
	HudScript.draw_bottom_bar(self)

## A one-shot node may be entered once; a shop may be entered again (§1.3).
func _can_interact_here() -> bool:
	if run == null or run.finished:
		return false
	var place: SpringPlace = run.node_here()
	if place == null:
		return false
	if place.one_shot and run.completed.has(place.id):
		return false
	return true

func _draw_button(rect: Rect2, label: String, enabled: bool) -> void:
	var bg: Color = P.BUTTON_BG if enabled else P.PANEL_DISABLED
	var border: Color = P.BUTTON_BORDER if enabled else P.PANEL_BORDER_DISABLED
	var text: Color = P.BUTTON_TEXT if enabled else P.TEXT_DISABLED
	draw_rect(rect, bg, true)
	draw_rect(rect, border, false, 1.4)
	var font := ThemeDB.fallback_font
	draw_string(font, rect.position + Vector2(20.0, 28.0), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 30.0, 15, text)

func _draw_confirm() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), P.OVERLAY_SCRIM, true)
	var panel := Rect2(440.0, 300.0, 400.0, 180.0)
	draw_rect(panel, P.OVERLAY_BG, true)
	draw_rect(panel, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, panel.position + Vector2(28.0, 46.0), "结束%s探索？" % run.region_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, P.GOLD_PALE)
	draw_string(font, panel.position + Vector2(28.0, 82.0), "本局的进度将作废，不转移至下一区域。", HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 56.0, 13, P.TEXT_BODY)
	_draw_button(CONFIRM_YES, "确认结束", true)
	_draw_button(CONFIRM_NO, "取消", true)

func _draw_finished() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW), P.OVERLAY_SCRIM, true)
	# 留白式结局：文案来自 SpringEnding（可测试），这里只负责绘制。平定一局有多行
	# 收束文字，其余结束较短；面板按行数伸缩，按钮用常量定位、始终贴在面板下方。
	var ending: Dictionary = EndingScript.ending_for(run.finish_reason, run.event_log)
	var lines: Array = ending.get("lines", [])
	var panel_h: float = 148.0 + 24.0 * float(lines.size())
	var panel := Rect2(390.0, 250.0, 500.0, panel_h)
	draw_rect(panel, P.OVERLAY_BG, true)
	draw_rect(panel, P.GOLD, false, 2.0)
	var font := ThemeDB.fallback_font
	var color: Color = P.WARN if run.finish_reason == "defeat" else P.GOLD_PALE
	draw_string(font, panel.position + Vector2(28.0, 40.0), str(ending.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)
	for index in range(lines.size()):
		draw_string(font, panel.position + Vector2(28.0, 76.0 + 24.0 * float(index)), str(lines[index]), HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 56.0, 13, P.TEXT_BODY)
	var footer: String = BridgeScript.last_transition_message if not BridgeScript.last_transition_message.is_empty() else str(ending.get("footer", ""))
	draw_string(font, panel.position + Vector2(28.0, panel_h - 30.0), footer, HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 56.0, 12, P.TEXT_MUTED)
	_draw_button(RETURN_BTN, "返回大厅", true)

func _node_label(place: SpringPlace) -> String:
	if place == null:
		return "尚未出发"
	return run.title_of(place)

# --- input -------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	# Native touch is handled here instead of relying on Android's emulated
	# mouse events. The collectible catalogue defers the tap until release so
	# vertical swipes can scroll without accidentally activating a row.
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_active = true
			_touch_mouse_suppressed = true
			_touch_start_position = event.position
			# The hard-mode route planner currently consumes mouse events. Feed
			# it the equivalent single touch press before normal map handling.
			var touch_mouse := InputEventMouseButton.new()
			touch_mouse.button_index = MOUSE_BUTTON_LEFT
			touch_mouse.pressed = true
			touch_mouse.position = event.position
			if RouteOverlayScript.handle_gui_event(self, run, touch_mouse):
				queue_redraw()
				accept_event()
				return
			if not collectible_open:
				_handle_pointer_press(event.position)
		else:
			if _touch_active and collectible_open:
				var drag_y: float = event.position.y - _touch_start_position.y
				if absf(drag_y) >= 44.0:
					# Finger moving up advances to the next page; moving down returns.
					_scroll_collectible_page(1 if drag_y < 0.0 else -1)
				else:
					_handle_pointer_press(event.position)
			_touch_active = false
			_touch_mouse_suppressed = false
		accept_event()
		return

	if event is InputEventMouseButton and _touch_mouse_suppressed:
		accept_event()
		return
	if RouteOverlayScript.handle_gui_event(self, run, event):
		queue_redraw()
		accept_event()
		return
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	_handle_pointer_press(mouse.position)


func _scroll_collectible_page(direction: int) -> void:
	if not collectible_open or direction == 0:
		return
	var last_page: int = CollectibleOverlayViewScript.page_count() - 1
	var next_page: int = clampi(collectible_page + signi(direction), 0, last_page)
	if next_page == collectible_page:
		return
	collectible_page = next_page
	queue_redraw()


func _handle_pointer_press(position: Vector2) -> void:
	var point := _to_view(position)
	if run == null:
		if RETURN_BTN.has_point(point):
			SceneTravel.change(get_tree(), MENU_SCENE_PATH)
		return
	if run != null and run.pending_item_pickup != &"":
		CollectibleOverlayViewScript.handle_item_pickup_tap(self, point)
		queue_redraw()
		accept_event()
		return
	if items_open:
		CollectibleOverlayViewScript.handle_item_tap(self, point)
		queue_redraw()
		accept_event()
		return
	if collectible_open:
		CollectibleOverlayViewScript.handle_collectible_tap(self, point)
		queue_redraw()
		accept_event()
		return
	if event_open:
		_handle_event_tap(point)
		queue_redraw()
		accept_event()
		return
	if shop_open:
		_handle_shop_tap(point)
		queue_redraw()
		accept_event()
		return
	if not run.reward_choices.is_empty():
		_handle_reward_tap(point)
		queue_redraw()
		accept_event()
		return
	if run.revive_prompt:
		_handle_revive_tap(point)
		queue_redraw()
		accept_event()
		return
	if rest_open:
		HudScript.handle_rest_tap(self, point)
		queue_redraw()
		accept_event()
		return
	if confirm_end:
		if CONFIRM_YES.has_point(point):
			confirm_end = false
			run.finish_run("ended_by_player")
			status_message = "已结束探索。"
			_save()
		elif CONFIRM_NO.has_point(point):
			confirm_end = false
		queue_redraw()
		accept_event()
		return
	if run.finished:
		if RETURN_BTN.has_point(point):
			# The run is over, so the save has nothing left to resume (§5.3).
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
			var error := SceneTravel.change(get_tree(), MENU_SCENE_PATH)
			if error != OK:
				push_error("Unable to return to the main menu. Error: %s" % error)
		queue_redraw()
		accept_event()
		return

	if ITEMS_BTN.has_point(point):
		items_open = true
		queue_redraw()
		accept_event()
		return
	if COLLECTIBLES_BTN.has_point(point):
		collectible_open = true
		queue_redraw()
		accept_event()
		return
	if END_BTN.has_point(point):
		confirm_end = true
		queue_redraw()
		accept_event()
		return
	if _can_interact_here() and ENTER_BTN.has_point(point):
		_enter_here()
		queue_redraw()
		accept_event()
		return
	if GO_BTN.has_point(point):
		_try_move()
		queue_redraw()
		accept_event()
		return

	var node := node_at(point)
	if node != null:
		selected_node = node.id
		if node.id == run.current_node:
			route_preview_message = ""
			status_message = "%s · %s" % [run.title_of(node), run.progress_label()]
			if _can_interact_here():
				_enter_here()
		elif run.can_enter(node.id):
			status_message = "选中 %s · 前往后进入第 %d 层" % [run.title_of(node), node.layer + 1]
			route_preview_message = CollectibleExplorationScript.route_preview_for(run, node)
		else:
			route_preview_message = ""
			status_message = "%s · 这一层还没走到。" % run.title_of(node)
	queue_redraw()
	accept_event()

func _try_move() -> void:
	if selected_node == &"":
		status_message = "先在地图上选择一个节点。"
		return
	if not run.can_enter(selected_node):
		status_message = "这个节点现在到不了。"
		return
	var target: SpringPlace = run.map.node(selected_node)
	var route_intel: Array[String] = []
	var scout_info: String = CollectibleExplorationScript.scout_pin_preview(run, target)
	var grave_info: String = CollectibleExplorationScript.grave_compass_preview(run, target)
	if not scout_info.is_empty(): route_intel.append(scout_info)
	if not grave_info.is_empty(): route_intel.append(grave_info)
	if not run.enter_node(selected_node):
		status_message = "无法前进。"
		return
	CollectibleExplorationScript.commit_scout_pin(run, target)
	CollectibleExplorationScript.commit_grave_compass(run, target, grave_info)
	route_preview_message = ""
	status_message = "抵达 %s · %s" % [run.title_of(target), run.progress_label()]
	var unwritten_info: String = CollectibleExplorationScript.unwritten_route_info(run, target)
	if not unwritten_info.is_empty(): route_intel.append(unwritten_info)
	for intel_line in route_intel:
		status_message += " · " + intel_line
	var intel: String = CollectibleExplorationScript.reverse_compass_info(run, target)
	if not intel.is_empty():
		status_message += " · " + intel
	_save()

func _save() -> bool:
	return flow.save(self)

func _enter_here() -> void:
	var place := run.node_here()
	if place == null:
		return
	if place.one_shot and run.completed.has(place.id):
		status_message = "该节点已完成。"
		return
	match place.kind:
		SpringPlace.Kind.BATTLE:
			_start_battle(place, BridgeScript.KIND_BATTLE)
		SpringPlace.Kind.ELITE:
			_start_battle(place, BridgeScript.KIND_ELITE)
		SpringPlace.Kind.BOSS:
			_start_battle(place, BridgeScript.KIND_BOSS)
		SpringPlace.Kind.EVENT:
			_open_event(place)
		SpringPlace.Kind.SHOP:
			_open_shop()
		SpringPlace.Kind.HIDDEN:
			_open_event(place)
		SpringPlace.Kind.REST:
			_open_rest()

## §1.3: a rest node is a two-way choice - half the party's health back, or three
## supplies. Resolving it automatically would take the decision away from the
## player, and the two options are worth very different amounts depending on how
## the run is going.
func _open_rest() -> void:
	rest_open = true
	status_message = "在此休整：恢复全队生命，或换取补给。"

func _finish_rest() -> void:
	rest_open = false
	run.complete_node(run.current_node)
	_save()

func _start_battle(place: SpringPlace, kind: String) -> void:
	flow.start_battle(self, place, kind)

func _open_event(place: SpringPlace) -> void:
	var event_id := _event_id_for(place)
	if event_id == &"" or not EventCatalogScript.has_event(event_id):
		status_message = "「%s」的内容还没有接入。" % run.title_of(place)
		return
	event_place = place
	event_result = {}
	event_open = true

func _event_id_for(place: SpringPlace) -> StringName:
	if place == null:
		return &""
	# 隐藏节点用**它自己的 payload**：生成器按区域写好，这里再写死一次等于有了
	# 两个真相来源（夏/秋/冬将来换自己的揭示事件时，改一处会漏另一处）。
	# 只有老档或空值才退回春之境的藏所（§1.7 那个只经揭示存在的事件）。
	if place.kind == SpringPlace.Kind.HIDDEN:
		return place.payload if not place.payload.is_empty() else &"hidden_hoard"
	return place.payload

func _open_shop() -> void:
	flow.open_shop(self)

func _apply_returned_battle() -> bool:
	return flow.apply_returned_battle(self)

func _reveal_hidden_place() -> void:
	if run.reveal_hidden():
		status_message += " 地图上多出一处「隐秘之地」。"
		return
	status_message += " 地图上已经没有能藏东西的地方了。"

func reward_card_rect(index: int) -> Rect2:
	return CollectibleOverlayViewScript.reward_card_rect(index)


func _handle_event_tap(point: Vector2) -> void:
	var event_id := _event_id_for(event_place)
	var hit: Dictionary = EventViewScript.hit(point, EventCatalogScript.option_count(event_id), not event_result.is_empty())
	match str(hit["action"]):
		EventViewScript.ACTION_OPTION:
			_choose_event_option(event_id, int(hit["index"]))
		EventViewScript.ACTION_CLOSE:
			_close_event()
		_:
			pass

func _choose_event_option(event_id: StringName, index: int) -> void:
	flow.choose_event_option(self, event_id, index)

func _close_event() -> void:
	flow.close_event(self)

func _handle_shop_tap(point: Vector2) -> void:
	var hit: Dictionary = ShopViewScript.hit(point, run.shop, run, shop_tab, shop_sell_page)
	match str(hit["action"]):
		ShopViewScript.ACTION_CLOSE:
			_close_shop()
		ShopViewScript.ACTION_TAB:
			shop_tab = int(hit["index"])
			shop_message = ""
		ShopViewScript.ACTION_BUY:
			var bought: Dictionary = run.shop.buy(int(hit["index"]), run)
			shop_message = str(bought.get("message", ""))
			_save()
		ShopViewScript.ACTION_SELL:
			var sold: Dictionary = run.shop.sell(run, int(hit["index"]))
			shop_message = str(sold.get("message", ""))
			_save()
		ShopViewScript.ACTION_REFRESH:
			var refreshed: Dictionary = run.shop.refresh(run)
			shop_message = str(refreshed.get("message", ""))
			_save()
		ShopViewScript.ACTION_SERVICE:
			var served: Dictionary = run.shop.use_service(SpringShop.SERVICE_REST, run)
			shop_message = str(served.get("message", ""))
			_save()
		ShopViewScript.ACTION_PAGE_PREV:
			shop_sell_page = maxi(0, shop_sell_page - 1)
		ShopViewScript.ACTION_PAGE_NEXT:
			shop_sell_page += 1
		_:
			pass

## §7.2: the shop keeps its stock between visits, so leaving only drops the
## pending price effect and the overlay.
func _close_shop() -> void:
	run.leave_shop()
	# A shop stop is finished when the player walks out. Marking it here is what
	# lets the hard-mode march resume without waiting for a node that will never
	# resolve on its own (§1.3 keeps shops re-enterable either way).
	run.complete_node(run.current_node)
	shop_open = false
	status_message = "离开了春日行商。"
	_save()

func _handle_reward_tap(point: Vector2) -> void:
	flow.handle_reward_tap(self, point)

func _handle_revive_tap(point: Vector2) -> void:
	flow.handle_revive_tap(self, point)

func _unhandled_key_input(event: InputEvent) -> void:
	if run == null or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if JourneyGuide.toggle_from(key):
		queue_redraw()
		accept_event()
		return
	if key.is_action_pressed("echo_cancel"):
		if event_open and not event_result.is_empty():
			_close_event()
			queue_redraw()
			accept_event()
			return
		if shop_open:
			_close_shop()
			queue_redraw()
			accept_event()
			return
		if run != null and run.pending_item_pickup != &"":
			run.pending_item_pickup = &""
			status_message = "没有丢掉任何东西，新道具留在原地。"
			_save()
			queue_redraw()
			accept_event()
			return
		if items_open:
			items_open = false
			queue_redraw()
			accept_event()
			return
		if rest_open:
			rest_open = false
			queue_redraw()
			accept_event()
			return
		if collectible_open:
			collectible_open = false
			queue_redraw()
			accept_event()
			return
		if confirm_end:
			confirm_end = false
		elif not run.finished:
			confirm_end = true
		queue_redraw()
		accept_event()
