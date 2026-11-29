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
	for voice in shell.audio.voices: voice.stop()
	await create_timer(0.05, true).timeout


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
