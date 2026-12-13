extends "res://tests/framework/test_case.gd"

class MapProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		run = SpringRun.begin(3)
		set_process(false)

var shell: Node


func _run() -> void:
	shell = root.get_node("GameShell")
	shell.animations_enabled = false
	await _test_map_actions()
	await _test_battle_overlays()
	_test_sidebar_regions()
	await _test_custom_toolbar()
	await _test_input_guards_and_hitboxes()
	shell.audio.speak_lesson(&"")
	for voice in shell.audio.voices: voice.stop()
	await create_timer(0.25, true).timeout


func _test_map_actions() -> void:
	var map := MapProbe.new()
	root.add_child(map)
	current_scene = map
	for extent in [Vector2(1280, 720), Vector2(1600, 720), Vector2(960, 720), Vector2(1280, 800)]:
		map.size = extent
		map._compute_fit()
		shell._scene_changed()
		await process_frame
		var collectibles := Rect2(map._offset + map.COLLECTIBLES_BTN.position * map._scale, map.COLLECTIBLES_BTN.size * map._scale)
		_check(not shell.pause_button.get_global_rect().intersects(collectibles), "real pause control never covers map collection at " + str(extent))
		_check(Rect2(Vector2.ZERO, extent).encloses(shell.pause_button.get_global_rect()), "pause stays inside the fitted map canvas: " + str(extent))
		_check(shell.pause_button.get_global_rect().is_equal_approx(map.get_pause_button_rect()), "font/padding minimums do not enlarge the reserved pause area: " + str(extent))
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = collectibles.get_center()
		map._gui_input(click)
		_check(map.collectible_open, "collection hit region stays aligned after resize: " + str(extent))
		map.collectible_open = false
	# Resize and click before _draw has a chance to refresh its fit cache.
	map.size = Vector2(1100, 850)
	var fit := GameplayHudLayout.map_fit(map.size)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = fit * map.COLLECTIBLES_BTN.get_center()
	map._gui_input(tap)
	_check(map.collectible_open, "first click after resize uses the new drawing transform")
	map.collectible_open = false
	shell._refresh_pause_button()
	for kind in ["mouse", "touch"]:
		var event: InputEvent
		if kind == "mouse":
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		else: event = InputEventScreenTouch.new()
		event.pressed = true
		event.position = shell.pause_button.get_global_rect().get_center()
		_check(shell.intercept(event) and paused, "pause consumes " + kind + " before battle or map actions")
		shell.resume()
	map.queue_free()
	await process_frame


func _test_battle_overlays() -> void:
	SpringBattleBridge.clear_pending()
	var battle = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(battle)
	current_scene = battle
	shell._scene_changed()
	await process_frame
	_check(shell.pause_button.visible, "ordinary battlefield exposes pause")
	battle.inventory_open = true
	await process_frame
	_check(not shell.pause_button.visible, "global pause does not float above the equipment panel")
	battle.inventory_open = false
	await process_frame
	_check(shell.pause_button.visible, "closing equipment restores pause")
	battle.queue_free()
	await process_frame


func _test_sidebar_regions() -> void:
	for id in BossDialogueCatalog.DIALOGUES:
		var text := BossDialogueCatalog.intro_line(id)
		var rows := BoardThreatView.banner_rows(ThemeDB.fallback_font, text, 13, GameplayHudLayout.PHASE_BANNER.size.x - 20)
		_check("".join(rows) == text and rows.back().length() > 2, "%s dialogue fits without dropping the ending or orphaning punctuation" % id)
	var slots := [GameplayHudLayout.REALM_LAW, GameplayHudLayout.MODS, UiPalette.BAG_BTN,
		BattleOverlayInput.TOGGLE_RECT, GameplayHudLayout.PHASE_BANNER, GameplayHudLayout.BATTLE_PAUSE,
		UiPalette.GUIDE_BANNER_RECT, UiPalette.SPEED_BTN, UiPalette.ORDER_CARD_RECT,
		GameplayHudLayout.MUSHROOM_PHASE, BattleActionFeedback.AREA, UiPalette.ENEMY_INFO_RECT, UiPalette.END_TURN_RECT]
	for i in range(slots.size()):
		for j in range(i):
			_check(not slots[i].intersects(slots[j]), "battle controls and realm/boss information do not overlap (%s, %s)" % [slots[i], slots[j]])
	var mods := GameplayHudLayout.MODS
	_check(not mods.intersects(BattleOverlayInput.TOGGLE_RECT) and not mods.intersects(UiPalette.BAG_BTN), "mod names have a separate region below both actionable buttons")
	var state := RunState.new()
	for item in RunState.REWARD_POOL:
		if not item.repeatable: state.mods.append(item.id)
	_check(state.active_mod_names().size() <= 6, "all current catalogue modifiers fit the compact name grid")
	for count in [1, 2, 3, 6, 12, 64]:
		for caution in ["", "条件攻击警戒"]:
			var entries: Array = []
			for index in range(count): entries.append({"text": "攻击 %d" % index, "color": Color.RED})
			var before := JSON.stringify(entries)
			var lines := GameplayHudLayout.threat_lines(entries, caution)
			var rect := GameplayHudLayout.threat_rect(lines.size(), true)
			_check(lines.size() <= 3 and rect.position.y >= mods.end.y + 6, "long intent list cannot grow into controls or mod names: %d/%s" % [count, caution])
			_check(not rect.intersects(PartyPortraitView.AREA) and rect.end.y < PartyPortraitView.AREA.position.y - 16, "threat details reserve the party label and portrait hitboxes")
			_check(JSON.stringify(entries) == before, "condensing details never changes the full damage entries")
			if not caution.is_empty(): _check(lines.back().text == caution, "conditional warnings remain visible with many attacks")


func _test_custom_toolbar() -> void:
	CustomLevelBridge.design = CustomLevelData.demo()
	var custom = load("res://scenes/custom/custom_battle.tscn").instantiate()
	root.add_child(custom)
	current_scene = custom
	shell._scene_changed()
	await process_frame
	_check(custom.toolbar.visible and shell.pause_button.visible, "custom test battle exposes toolbar and pause in separate slots")
	custom.inventory_open = true
	await process_frame
	_check(not custom.toolbar.visible and not shell.pause_button.visible, "equipment panel is not covered by either canvas-layer toolbar")
	shell.open_pause()
	var key := InputEventKey.new()
	key.keycode = KEY_F2
	key.pressed = true
	custom._input(key)
	_check(current_scene == custom and paused, "F2 does not navigate behind an active pause modal")
	shell.resume()
	custom.inventory_open = false
	await process_frame
	_check(custom.toolbar.visible and shell.pause_button.visible, "closing the overlay restores both toolbars")
	custom.queue_free()
	await process_frame


## Esc, hitboxes and modal isolation all fail the same way: an input reaches one
## layer deeper than the player aimed. Each block below pins one of those.
func _test_input_guards_and_hitboxes() -> void:
	SpringBattleBridge.clear_pending()
	var battle = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(battle)
	current_scene = battle
	shell._scene_changed()
	await process_frame

	# 1. A single-hero battle has no portrait strip, so it must not answer a
	# click where the strip would have been.
	_check(not BattleOverlayInput.handle(battle, Vector2(50.0, 490.0)), "solo battle ignores phantom party portrait strip clicks")

	# 2. The inventory blocks skill hotkeys and the touch dock, and Esc closes it
	# rather than pausing behind it.
	battle.inventory_open = true
	await process_frame
	var ap_before: int = battle.controller.ap.current
	var k3 := InputEventKey.new()
	k3.keycode = KEY_3
	k3.pressed = true
	battle._input(k3)
	_check(battle.controller.ap.current == ap_before and battle.selected_skill == -1, "skill hotkeys do not fire behind open inventory")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(400.0, 650.0)
	_check(not load("res://scripts/ui/battle_skill_touch_input.gd").handle(battle, touch), "touch skill dock yields while inventory is open")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_check(not shell.intercept(esc) and not paused, "Esc yields to open inventory instead of opening pause")
	battle._input(esc)
	_check(not battle.inventory_open, "Esc closes open inventory cleanly")

	# 3. Spring settlement draws no chest bag, so it must not answer its hitbox.
	_check(SettlementView.hit(SettlementView.CHEST_BAG_BTN.get_center(), false, false, true).is_empty(), "spring settlement does not expose unrendered bag hitbox")
	battle.queue_free()
	await process_frame

	# 4. A hard-mode collectible modal owns the screen, and the planning controls
	# below it must consume their own clicks instead of leaking to the map.
	var map := MapProbe.new()
	root.add_child(map)
	map.run = SpringRun.begin(3, true)
	current_scene = map
	map.size = Vector2(1280, 720)
	map._compute_fit()
	map.collectible_open = true
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(640, 360)
	_check(not SpringRouteOverlay.handle_gui_event(map, map.run, click), "hard-mode route overlay ignores clicks while collectible modal is open")
	map.collectible_open = false
	var hint_click := InputEventMouseButton.new()
	hint_click.button_index = MOUSE_BUTTON_LEFT
	hint_click.pressed = true
	hint_click.position = Vector2(900, 670)
	_check(SpringRouteOverlay.handle_gui_event(map, map.run, hint_click), "hard-mode planning controls consume their own clicks instead of leaking to GO_BTN")
	map.queue_free()
	await process_frame
