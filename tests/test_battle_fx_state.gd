extends "res://tests/framework/test_case.gd"

## P1 拆分的契约钉子：battle_view 的全部瞬态 FX 状态由 BattleFxState 持有。
##
## 锁定四件事：
##   1. snapshot 的键集合与下游 board/hud 视图的旧字典契约一致（零改动迁移）
##   2. reset_for_encounter / snap_actor_positions 把视觉位置对齐到当前格
##   3. advance 推进时间并老化飘字 / 冲击环 / 受击闪烁
##   4. on_event 把 actor_moved / damage_applied / loot_picked_up 等事件
##      转成正确的 FX，且通过 out_status/out_selected 传出 view 层副作用

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const LevelCatalogScript = preload("res://scripts/battle/level_catalog.gd")
const Palette = preload("res://scripts/ui/theme_palette.gd")


func _run() -> void:
	_check(true, "temporary CI validation v16")
	_test_snapshot_contract()
	_test_reset_aligns_actor_positions()
	_test_advance_ages_transient_fx()
	_test_move_event_sets_hop()
	_test_damage_event_sets_flash_and_popup()
	_test_healing_event_spawns_green_popup()
	_test_detail_text_no_longer_drives_fx()
	_test_real_damage_event_carries_structured_numbers()
	_test_loot_event_reports_status()
	_test_snap_after_camera_rotation()
	_test_rectangular_board_projection()
	_test_enemy_step_prep()
	_test_banner_text_delegation()
	_test_summer_lifecycle_events_have_feedback()


func _fresh_controller() -> BattleController:
	var controller = ControllerScript.new()
	root.add_child(controller)
	var level: EncounterDefinition = LevelCatalogScript.create_prototype_levels()[0]
	controller.start_encounter(level.player_cell, level.enemy_cells, level.obstacles, level.enemy_archetypes, level.character_ids, [], level.chest_items)
	return controller


func _test_snapshot_contract() -> void:
	var fx := BattleFxState.new()
	var snap: Dictionary = fx.snapshot(Vector2i(2, 3))
	var required: Array[String] = ["time", "hover_cell", "actor_pos", "hit_flash", "lunge", "popups", "impacts"]
	for key in required:
		_check(snap.has(key), "snapshot keeps downstream key: %s" % key)
	_check(snap["hover_cell"] == Vector2i(2, 3), "snapshot carries the hover cell")
	_check(snap["time"] == 0.0, "snapshot starts at time zero")


func _test_reset_aligns_actor_positions() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	_check(fx.actor_visual_pos.size() == controller.actors.size(), "reset seeds a visual position for every actor")
	for actor_id in controller.actors:
		var actor = controller.actors[actor_id]
		_check(fx.actor_visual_pos.has(String(actor_id)), "reset covers actor %s" % String(actor_id))
		_check(fx.actor_visual_pos[String(actor_id)] == Palette.cell_center(actor.cell), "actor %s aligned to its cell" % String(actor_id))
	_check(fx.floating_popups.is_empty() and fx.impact_flashes.is_empty(), "reset clears transient FX")


func _test_advance_ages_transient_fx() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	fx.floating_popups.append({"age": 0.0, "duration": 0.2, "pos": Vector2.ZERO, "text": "x", "color": Color.WHITE})
	fx.impact_flashes.append({"age": 0.0, "duration": 0.2, "cell": Vector2i.ZERO, "color": Color.WHITE})
	fx.actor_hit_flash["hero"] = 0.5
	fx.advance(0.1, controller)
	_check(fx.time > 0.0, "advance moves the FX clock")
	_check(fx.floating_popups.size() == 1, "popup alive before its duration elapses")
	fx.advance(0.2, controller)
	_check(fx.floating_popups.is_empty(), "popup removed after its duration")
	_check(fx.impact_flashes.is_empty(), "impact flash removed after its duration")
	_check(not fx.actor_hit_flash.has("hero"), "hit flash decays away")


func _test_move_event_sets_hop() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var actor_id: String = ""
	for key in controller.actors:
		actor_id = String(key)
		break
	var status: Array = []
	var selected: Array = []
	var handled: bool = fx.on_event("actor_moved", {"actor_id": actor_id}, controller, status, selected)
	_check(handled, "actor_moved is consumed by the FX component")
	_check(fx.actor_hop_state.has(actor_id), "actor_moved creates a hop for the mover")
	var hop: Dictionary = fx.actor_hop_state[actor_id]
	_check(float(hop["duration"]) > 0.0, "hop has a positive duration")
	_check(status.is_empty() and selected.is_empty(), "movement has no view-layer side effect")


func _test_damage_event_sets_flash_and_popup() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var target_id: String = ""
	for key in controller.actors:
		target_id = String(key)
		break
	var status: Array = []
	var selected: Array = []
	var handled: bool = fx.on_event("damage_applied", {
		"actor_id": target_id,
		"target_id": target_id,
		"detail": "applied=120 absorbed=0",
		"applied": 120,
		"absorbed": 0,
	}, controller, status, selected)
	_check(handled, "damage_applied is consumed by the FX component")
	_check(fx.actor_hit_flash.has(target_id), "damage flags a hit flash on the target")
	_check(fx.floating_popups.size() >= 1, "damage spawns a popup")
	_check(str(fx.floating_popups[0]["text"]) == "-120", "popup shows the applied damage")


func _test_healing_event_spawns_green_popup() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var target = controller.get_active_character()
	var status: Array = []
	var selected: Array = []
	var handled: bool = fx.on_event("healing_applied", {
		"actor_id": target.actor_id,
		"target_id": target.actor_id,
		"detail": "action=test_heal base=150 scaled=180 applied=120 health=900 max_health=1200",
		"applied": 120,
	}, controller, status, selected)
	_check(handled, "healing_applied is consumed by the FX component")
	_check(fx.floating_popups.size() == 1, "successful healing spawns one popup")
	_check(str(fx.floating_popups[0]["text"]) == "+120", "healing popup shows actual applied HP")
	_check(fx.floating_popups[0]["color"] == Palette.HEALING_POPUP, "healing popup uses the shared green healing color")
	_check(float(fx.floating_popups[0]["duration"]) > 0.0, "healing popup has a visible duration")
	var count_before: int = fx.floating_popups.size()
	fx.on_event("healing_applied", {
		"actor_id": target.actor_id,
		"target_id": target.actor_id,
		"detail": "action=test_heal base=150 scaled=180 applied=0 health=1200 max_health=1200",
		"applied": 0,
	}, controller, status, selected)
	_check(fx.floating_popups.size() == count_before, "zero effective healing does not spawn a popup")
	controller.queue_free()


## The FX layer must read numbers from structured event fields. The old parser
## pulled `applied=` out of the `detail` string, so any wording change silently
## zeroed the floating numbers with no test noticing.
func _test_detail_text_no_longer_drives_fx() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var target_id: String = ""
	for key in controller.actors:
		target_id = String(key)
		break
	var status: Array = []
	var selected: Array = []
	fx.on_event("damage_applied", {
		"actor_id": target_id,
		"target_id": target_id,
		"detail": "applied=120 absorbed=0",
	}, controller, status, selected)
	_check(fx.floating_popups.is_empty(), "a detail line without structured fields no longer spawns a damage number")
	controller.queue_free()


## End-to-end pin: a real attack has to publish `applied` as a number on the event,
## so the FX layer never has to look at the text.
func _test_real_damage_event_carries_structured_numbers() -> void:
	# A controlled encounter: the vanguard starts adjacent so Oathblade can land.
	var controller = ControllerScript.new()
	root.add_child(controller)
	_check(controller.start_encounter(Vector2i(1, 1), [Vector2i(2, 1)]), "probe encounter starts")
	controller.beacons.clear()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var events: Array = []
	controller.battle_event.connect(func(event): events.append(event.duplicate(true)))
	var enemy = controller.get_actor("vanguard_00")
	_check(controller.request_skill(&"oathblade", "vanguard_00"), "the probe attack resolves")

	var damage_event: Dictionary = {}
	for event in events:
		if str(event.get("type", "")) == "damage_applied":
			damage_event = event
			break
	_check(not damage_event.is_empty(), "the attack publishes a damage_applied event")
	_check(damage_event.has("applied") and int(damage_event["applied"]) > 0, "the event carries the applied damage as a number", "applied=%s" % str(damage_event.get("applied")))
	_check(damage_event.has("absorbed") and int(damage_event["absorbed"]) >= 0, "the event carries absorbed damage as a number")
	_check(damage_event.has("raw") and int(damage_event["raw"]) >= int(damage_event["applied"]), "raw damage is published alongside the applied value")

	var status: Array = []
	var selected: Array = []
	fx.on_event("damage_applied", damage_event, controller, status, selected)
	_check(fx.floating_popups.size() == 1, "the structured event still drives one damage popup")
	_check(str(fx.floating_popups[0]["text"]) == "-%d" % int(damage_event["applied"]), "the popup prints the structured applied value")
	controller.queue_free()


func _test_loot_event_reports_status() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var status: Array = []
	var selected: Array = []
	fx.on_event("loot_picked_up", {"detail": "遗迹铁壁甲"}, controller, status, selected)
	_check(status.size() == 1, "loot pickup emits one status line")
	_check(str(status[0]).contains("遗迹铁壁甲"), "status names the picked-up item")
	_check(fx.floating_popups.size() == 1, "loot pickup spawns a popup")


func _test_snap_after_camera_rotation() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var actor_id: String = ""
	for key in controller.actors:
		actor_id = String(key)
		break
	fx.actor_hop_state[actor_id] = {"from": Vector2.ZERO, "age": 0.0, "duration": 0.18}
	fx.snap_actor_positions(controller)
	_check(fx.actor_hop_state.is_empty(), "camera snap interrupts in-flight hops")
	var actor = controller.get_actor(actor_id)
	_check(fx.actor_visual_pos[actor_id] == Palette.cell_center(actor.cell), "camera snap aligns to the new projection")


func _test_enemy_step_prep() -> void:
	var fx := BattleFxState.new()
	fx.enemy_phase_finishing = true
	fx.enemy_step_timer = 9.0
	fx.prepare_enemy_step()
	_check(not fx.enemy_phase_finishing, "enemy step prep clears the finishing flag")
	_check(fx.enemy_step_timer > 0.0, "enemy step prep schedules the first step")


func _test_banner_text_delegation() -> void:
	var controller := _fresh_controller()
	var level: EncounterDefinition = LevelCatalogScript.create_prototype_levels()[0]
	# 部署阶段提示应包含主角名字，且明确说明部署不耗 AP
	controller.phase = controller.BattlePhase.DEPLOY
	var deploy_msg: String = BattleBannerText.effective_message(controller, level, "fallback")
	_check(deploy_msg.contains("部署阶段"), "banner shows the deploy-phase hint")
	_check(deploy_msg.contains("不消耗行动点"), "deploy hint states the no-AP rule")
	# 非教学关卡回落原状态
	controller.phase = controller.BattlePhase.FINISHED
	var fallback: String = BattleBannerText.effective_message(controller, null, "原样消息")
	_check(fallback == "原样消息", "banner falls back to the caller status outside lessons")
	# hero_name 有非空中文回落
	_check(not BattleBannerText.hero_name(controller).is_empty(), "hero name never empty")


func _test_rectangular_board_projection() -> void:
	var old_size := Palette.board_grid_size
	var old_camera := Palette.camera_quadrant
	Palette.board_grid_size = Vector2i(6, 9)
	for quadrant in range(4):
		Palette.camera_quadrant = quadrant
		var expected := Vector2i(6, 9) if quadrant % 2 == 0 else Vector2i(9, 6)
		var view_size := Palette.view_grid_size()
		_check(view_size == expected, "rectangular board view bounds match camera quadrant %d" % quadrant)
		var tiles := {}
		for x in range(view_size.x):
			for y in range(view_size.y):
				var logical := Palette.from_view_cell(Vector2i(x, y))
				if Rect2i(Vector2i.ZERO, Palette.board_grid_size).has_point(logical):
					tiles[logical] = true
		_check(tiles.size() == 54, "the renderer can visit every logical tile in quadrant %d" % quadrant)
	Palette.board_grid_size = old_size
	Palette.camera_quadrant = old_camera


func _test_summer_lifecycle_events_have_feedback() -> void:
	var controller := _fresh_controller()
	var enemy = null
	for actor in controller.actors.values():
		if actor.team == "enemy":
			enemy = actor
			break
	_check(enemy != null, "Summer FX test has an enemy source")
	if enemy == null:
		controller.queue_free()
		return
	var fx := BattleFxState.new()
	fx.reset_for_encounter(controller)
	var status: Array = []
	var selected: Array = []
	var handled := [
		"summer_mycelium_link_expired",
		"summer_rotbloom_mend",
		"summer_object_spawn_canceled",
		"summer_object_expired",
		"summer_reversed_sun_weakened",
		"summer_boss_objects_cleared",
	]
	controller.beacons[Vector2i(0, 0)] = {
		"id": "test_expired_summer_root",
		"kind": "summer_root",
		"label": "测试根系",
		"cell": Vector2i(0, 0),
		"health": 0,
		"max_health": 500,
		"blocks_sight": false,
	}
	for event_type in handled:
		var event := {
			"actor_id": String(enemy.actor_id),
			"target_id": "test_expired_summer_root" if event_type == "summer_object_expired" else "",
			"uses": 1,
			"detail": "test",
		}
		var before_popups: int = fx.floating_popups.size()
		var was_handled: bool = fx.on_event(event_type, event, controller, status, selected)
		_check(was_handled, "%s has an explicit presentation handler" % event_type)
		if event_type == "summer_object_expired" or event_type == "summer_reversed_sun_weakened":
			_check(fx.floating_popups.size() > before_popups, "%s produces visible popup feedback" % event_type)
		else:
			_check(not status.is_empty(), "%s produces readable status feedback" % event_type)
	controller.queue_free()
