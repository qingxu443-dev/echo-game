extends "res://tests/framework/test_case.gd"

const Scene = preload("res://scenes/main/main.tscn")
const ACTIONS := ["mushroom_summon", "mushroom_spore_erosion", "mushroom_cap_slam",
	"mushroom_spore_burst", "mushroom_mycelium", "root_consume", "reversed_molt"]


func _run() -> void:
	SessionSave.path_override = "user://boss_session_%d.json" % OS.get_process_id()
	SpringBattleBridge.clear_pending()
	var shell = root.get_node_or_null("GameShell")
	if shell != null: shell.animations_enabled = false
	for action in ACTIONS:
		await _round_trip(action)
	SessionSave.clear()
	SessionSave.path_override = ""
	if shell != null:
		shell.audio.speak_lesson(&"")
		for voice in shell.audio.voices: voice.stop()
	await create_timer(0.1, true).timeout


func _encounter(battle: BattleController, action: String) -> BattleIntent:
	var foes: Array[String] = ["mushroom_boss"]
	var positions: Array[Vector2i] = [Vector2i(4, 2)]
	if action == "root_consume": foes[0] = "boss_return_to_root"
	if action == "reversed_molt": foes[0] = "boss_reversed_sun"
	if action in ["root_consume", "mushroom_spore_erosion"]:
		foes.append("vanguard" if action == "root_consume" else "mushroom_spore")
		positions.append(Vector2i(2, 5))
	var final_stage := action in ["mushroom_cap_slam", "mushroom_spore_burst", "mushroom_mycelium"]
	var start := Vector2i(4, 4) if final_stage else Vector2i(4, 6)
	var ok := battle.start_encounter(start, positions, [], foes, ["sakura"])
	if not ok: return null
	var boss = battle.get_actor(foes[0] + "_00")
	var hero = battle.get_active_character()
	battle.beacons.clear()
	if action == "root_consume":
		var corpse = battle.get_actor("vanguard_01")
		corpse.cell = hero.cell + Vector2i.LEFT
		corpse.health = 0
		corpse._is_defeated = true
		boss.health = roundi(float(boss.max_health) * 0.5)
		SummerEnemyResolver.on_enemy_hit(battle, boss)
		boss.skill_charge = boss.skill_charge_max
		return SummerEliteSkills.root_spread(battle, boss, hero)
	if action == "reversed_molt":
		boss.health = roundi(float(boss.max_health) * 0.3)
		SummerEnemyResolver.on_enemy_hit(battle, boss)
		for count in range(3): SummerEnemyResolver.on_boss_attack_resolved(battle, boss, "reversed_sun")
		SummerEnemyResolver.reveal_pending_molt(battle)
		return SummerEliteSkills.reversed_sun(battle, boss, hero)
	if action == "mushroom_spore_erosion":
		return MushroomBossRuntime.plan_actor(battle, battle.get_actor("mushroom_spore_01"), hero)
	if final_stage:
		for turn in range(10):
			for intent in battle.intents:
				if intent.action_id == action and intent.state == BattleIntent.IntentState.ACTIVE:
					return intent
			if not battle.end_player_turn(): break
		return null
	return MushroomBossRuntime.plan_actor(battle, boss, hero)


func _round_trip(action: String) -> void:
	var view := Scene.instantiate()
	root.add_child(view)
	var battle: BattleController = view.controller
	var planned := _encounter(battle, action)
	_check(planned != null and planned.action_id == action, "%s is produced by the actual planner" % action)
	if planned == null or planned.action_id != action:
		view.queue_free()
		await process_frame
		return
	battle.intents.assign([planned])
	view._reset_fx_for_encounter()
	var snapshot := BattleSession.capture(view)
	var valid := SessionSave.valid(snapshot)
	_check(valid, "%s is a valid checkpoint" % action, SessionValidation.battle_fields_error(snapshot))
	var wrong_team := snapshot.duplicate(true)
	wrong_team.intents[0].source_actor_id = battle.active_character_id
	_check(not SessionSave.valid(wrong_team), "player cannot own %s" % action)
	var foreign := snapshot.duplicate(true)
	foreign.intents[0].action_id = "root_consume" if action != "root_consume" else "reversed_molt"
	_check(not SessionSave.valid(foreign), "wrong enemy cannot own %s's replacement action" % action)
	var unknown := snapshot.duplicate(true)
	unknown.intents[0].action_id = action + "_typo"
	_check(not SessionSave.valid(unknown), "unknown %s remains rejected" % action)
	view.queue_free()
	await process_frame
	if not valid: return
	_check(SessionSave.write(snapshot) and SessionSave.stage() == SessionSave.BATTLE_PATH, "%s stages from disk" % action)
	var restored := Scene.instantiate()
	root.add_child(restored)
	var resumed: BattleController = restored.controller
	var loaded = resumed.intents[0]
	_check(loaded.action_id == action and loaded.metadata == planned.metadata and loaded.affected_cells == planned.affected_cells, "%s restores the same plan" % action)
	_check(loaded.damage == planned.damage and loaded.damage_type == planned.damage_type and loaded.execution_priority == planned.execution_priority, "%s preserves damage and order" % action)
	_check(not FileAccess.file_exists(SessionSave.path()), "restored %s consumes only the staged checkpoint" % action)
	var hero = resumed.get_active_character()
	if action == "mushroom_cap_slam":
		_check(resumed.request_player_move([hero.cell + Vector2i.DOWN]), "move away from the original tile after reloading")
		_check(HudView.action_description(action).contains("追踪") and BoardThreatTiles.build(resumed).has(hero.cell), "cap slam explains and shows the tracked target")
	var health: int = hero.health
	var expected: int = loaded.preview_health_damage(resumed)
	var maximum: int = hero.max_health
	var played: int = restored.vfx.played_total
	_check(IntentResolver.resolve_one_active(resumed) and loaded.state == BattleIntent.IntentState.RESOLVED, "%s resolves after restoration" % action)
	_check(restored.vfx.played_total == played + 1, "%s plays one effect on the actual resolution event" % action)
	var effect_target = hero
	if action == "mushroom_summon": effect_target = resumed.get_actor("mushroom_summoned_spore_01")
	if action in ["root_consume", "reversed_molt"]: effect_target = resumed.get_actor(loaded.source_actor_id)
	_check(restored.vfx.last_sprite != null and effect_target != null and restored.vfx.last_sprite.position == UiPalette.cell_center(effect_target.cell), "%s plays on the correct unit" % action)
	match action:
		"mushroom_summon":
			_check(resumed.get_actor("mushroom_summoned_spore_01") != null, "restored summon spawns a spore")
		"mushroom_spore_erosion":
			_check(hero.max_health < maximum, "restored spore erodes max health")
		"root_consume":
			_check(resumed.get_actor("vanguard_01") == null, "restored root consumes the intended remains")
		"reversed_molt":
			_check(resumed.summer_content_state.get("molt_form") == 1, "restored molt changes form once")
		_:
			_check(health - hero.health == expected and expected > 0, "restored %s deals exactly the forecast damage" % action)
	_check(not IntentResolver.resolve_one_active(resumed), "%s cannot resolve twice" % action)
	_check(restored.vfx.played_total == played + 1, "%s cannot replay its visual" % action)
	restored.queue_free()
	await process_frame
