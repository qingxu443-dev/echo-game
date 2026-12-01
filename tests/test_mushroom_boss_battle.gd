extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RuntimeScript = preload("res://scripts/battle/mushroom_boss_runtime.gd")
const IntentScript = preload("res://scripts/battle/battle_intent.gd")
const GeometryScript = preload("res://scripts/battle/combat_geometry.gd")
const KnockbackScript = preload("res://scripts/battle/knockback_service.gd")
const SessionCodecScript = preload("res://scripts/persistence/session_codec.gd")
const BattleSessionScript = preload("res://scripts/persistence/battle_session.gd")


func _run() -> void:
	_test_large_footprint_and_spawn()
	_test_five_spores_and_final_stage()
	_test_surviving_spore_erosion_and_heal()
	_test_early_boss_death_cancels_spores()
	_test_all_final_stat_combinations()


func _new_battle():
	var battle = ControllerScript.new()
	root.add_child(battle)
	var enemy_types: Array[String] = ["mushroom_boss"]
	var ok: bool = battle.start_encounter(Vector2i(3, 6), [Vector2i(3, 3)], [], enemy_types)
	_check(ok, "special mushroom encounter starts with the 3x3 boss")
	return battle


func _has_action(battle, action_id: String) -> bool:
	for intent in battle.intents:
		if intent.state == IntentScript.IntentState.ACTIVE and intent.action_id == action_id:
			return true
	return false


func _test_large_footprint_and_spawn() -> void:
	var battle = _new_battle()
	var boss = battle.get_actor("mushroom_boss_00")
	_check(boss != null and boss.footprint_size == Vector2i(3, 3), "boss actor carries a 3x3 footprint")
	_check(boss.health == 5200 and boss.attack == 0 and boss.defense == 1200 and boss.magic_resistance == 500, "boss starts with the finalized baseline stats")
	var actor_snapshot: Dictionary = SessionCodecScript.fields(boss)
	var controller_snapshot: Dictionary = SessionCodecScript.fields(battle, BattleSessionScript.CONTROLLER_CONTAINERS)
	_check(actor_snapshot.get("footprint_size") == Vector2i(3, 3), "pause snapshots preserve the boss footprint")
	_check(controller_snapshot.get("mushroom_boss_state", {}).get("boss_id", "") == boss.actor_id, "pause snapshots preserve encounter phase and counters")
	_check(GeometryScript.closest_footprint_cell(Vector2i(3, 5), boss) == Vector2i(3, 4), "target range resolves from the nearest boss footprint cell")
	var edge_aoe: Dictionary = {Vector2i(2, 2): true}
	var edge_targets: Array = GeometryScript.actors_in_cells(battle, edge_aoe)
	_check(edge_targets.size() == 1 and edge_targets[0] == boss, "an area hitting any occupied boss tile hits the boss exactly once")
	var boss_cell: Vector2i = boss.cell
	_check(KnockbackScript.apply(battle, battle.get_actor("sevrin"), boss, Vector2i.RIGHT, 500) == 0, "boss is immune to displacement")
	_check(boss.cell == boss_cell, "boss remains fixed after a knockback attempt")
	var occupied := battle.get_occupied_cells()
	_check(occupied.size() >= 11, "the boss reserves all nine cells alongside player and relic objects")
	for y in range(2, 5):
		for x in range(2, 5):
			_check(occupied.has(Vector2i(x, y)), "boss footprint reserves cell %s" % str(Vector2i(x, y)))
	var approach_path: Array[Vector2i] = [Vector2i(3, 5)]
	_check(battle.request_player_move(approach_path), "player can approach the boss footprint")
	_check(not battle.request_player_move([Vector2i(3, 4)]), "player cannot enter a cell inside the boss footprint")
	_check(_has_action(battle, "mushroom_summon"), "boss telegraphs its first spore summon")
	_check(battle.end_player_turn(), "first enemy phase resolves")
	var spore = battle.get_actor("mushroom_spore_01")
	_check(spore != null and spore.is_alive(), "first spore appears as a real enemy actor")
	_check(spore.health == 650 and spore.attack == 0 and spore.defense == 80 and spore.magic_resistance == 50, "spore uses the finalized low-stat profile")
	_check(spore.cell != boss.cell and battle.get_occupied_cells().has(spore.cell), "spore occupies a legal reserved tile")
	battle.queue_free()


func _test_five_spores_and_final_stage() -> void:
	var battle = _new_battle()
	for index in range(1, 6):
		_check(_has_action(battle, "mushroom_summon"), "summon %d is telegraphed" % index)
		_check(battle.end_player_turn(), "enemy phase %d resolves" % index)
		var spore_id: String = "mushroom_spore_%02d" % index
		var spore = battle.get_actor(spore_id)
		_check(spore != null and spore.is_alive(), "spore %d is spawned" % index)
		if spore == null:
			continue
		battle._apply_damage(spore_id, 10000, "sevrin", "test_spore_kill", "physical")
		_check(spore.is_defeated(), "spore %d can be defeated" % index)
		var boss = battle.get_actor("mushroom_boss_00")
		if index < 5:
			_check(boss.defense == 1200 + 120 * index, "spore %d death adds exactly 120 defense" % index)
		else:
			_check(boss.attack == 540 and boss.defense == 1260, "fifth spore settlement converts the grown defense exactly once")
	var boss = battle.get_actor("mushroom_boss_00")
	_check(int(battle.mushroom_boss_state.get("stage", 0)) == 2, "all five resolved spores trigger the final stage")
	_check(boss.attack == 540 and boss.defense == 1260, "five defeated spores produce 540 ATK and 1260 DEF")
	_check(battle.end_player_turn(), "final-stage intent queue advances")
	_check(_has_action(battle, "mushroom_cap_slam"), "final stage begins with the telegraphed cap slam")
	var hp_before: int = battle.get_actor("sevrin").health
	_check(battle.end_player_turn(), "cap slam resolves")
	_check(battle.get_actor("sevrin").health < hp_before, "cap slam deals mitigated physical damage")
	_check(boss.mushroom_skill_cycle == 1, "successful final skill advances the fixed three-skill cycle")
	var hero = battle.get_actor("sevrin")
	_check(battle.request_player_move([Vector2i(3, 5)]), "player can reposition into the mycelium warning ring")
	var burst_intent = battle.intents.filter(func(item): return item.action_id == "mushroom_spore_burst" and item.state == IntentScript.IntentState.ACTIVE)[0]
	_check(burst_intent.damage == 351 and burst_intent.affected_cells.size() == 9, "spore burst uses 65% ATK over a clipped 3x3 area")
	_check(battle.end_player_turn(), "spore burst resolves as the second final skill")
	_check(_has_action(battle, "mushroom_mycelium"), "third skill telegraphs the boss outer ring")
	var mycelium_intent = battle.intents.filter(func(item): return item.action_id == "mushroom_mycelium" and item.state == IntentScript.IntentState.ACTIVE)[0]
	_check(mycelium_intent.damage == 243 and mycelium_intent.affected_cells.size() == 16, "mycelium uses 45% ATK and telegraphs the full outer ring")
	_check(battle.end_player_turn(), "mycelium resolves")
	_check(hero.mushroom_slowed_until_turn == battle.turn_number, "mycelium slows movement for the next complete player turn")
	_check(battle.request_player_move([Vector2i(4, 5)]), "slowed player can still move one tile")
	_check(not battle.request_player_move([Vector2i(5, 5), Vector2i(6, 5)]), "slow limits movement to one tile for the affected turn")
	_check(battle.end_player_turn(), "the affected player turn expires")
	_check(hero.mushroom_slowed_until_turn < battle.turn_number, "movement slow expires after one complete player turn")
	_check(battle.request_player_move([Vector2i(5, 5), Vector2i(6, 5)]), "normal two-tile movement returns after the slow expires")
	battle._finish_battle("victory")
	_check(battle.get_actor("sevrin").max_health == 3200, "battle end restores the character's original maximum health")
	battle.queue_free()


func _test_surviving_spore_erosion_and_heal() -> void:
	var battle = _new_battle()
	_check(battle.end_player_turn(), "survivor-path setup summons spore one")
	var boss = battle.get_actor("mushroom_boss_00")
	boss.health = 4200
	var hero = battle.get_actor("sevrin")
	_check(hero.max_health == 3200, "test hero starts at the unmodified maximum")
	_check(_has_action(battle, "mushroom_spore_erosion"), "living spore telegraphs its single-target erosion")
	_check(battle.end_player_turn(), "living spore attacks and resolves")
	_check(hero.max_health == 3040, "one spore reduces maximum health by five percent of the original 3200")
	_check(boss.health == 4300, "surviving spore heals ten percent of the boss's missing health")
	var spore = battle.get_actor("mushroom_spore_01")
	_check(spore != null and spore.is_defeated() and spore.mushroom_resolved, "surviving spore resolves once and leaves the field")
	var resolved_before: int = int(battle.mushroom_boss_state.get("resolved", 0))
	_check(spore != null and not RuntimeScript.resolve_spore_attack(battle, spore, "sevrin"), "a resolved spore cannot attack twice")
	_check(int(battle.mushroom_boss_state.get("resolved", 0)) == resolved_before, "duplicate resolution does not increment the counter")
	var next_cell: Vector2i = RuntimeScript.find_spawn_cell(battle, boss)
	_check(RuntimeScript.spawn_next_spore(battle, boss.actor_id, next_cell), "second spore can be spawned for cumulative erosion test")
	var second_spore = battle.get_actor("mushroom_spore_02")
	_check(second_spore != null and RuntimeScript.resolve_spore_attack(battle, second_spore, "sevrin"), "second surviving spore resolves")
	_check(hero.max_health == 2880, "two hits each remove five percent of the original maximum, not a compounded percentage")
	battle._finish_battle("victory")
	_check(hero.max_health == 3200, "temporary maximum-health erosion is removed at battle end")
	battle.queue_free()


static func _test_all_final_stat_combinations() -> void:
	var expected_attack: Array[int] = [360, 396, 432, 468, 504, 540]
	var expected_defense: Array[int] = [840, 924, 1008, 1092, 1176, 1260]
	for defeated_count in range(6):
		var current_defense: int = 1200 + 120 * defeated_count
		var result: Dictionary = RuntimeScript.final_stats_from_defense(current_defense)
		_check(int(result.get("attack", -1)) == expected_attack[defeated_count], "%d defeated spores produce the expected attack" % defeated_count)
		_check(int(result.get("defense", -1)) == expected_defense[defeated_count], "%d defeated spores produce the expected defense" % defeated_count)


func _test_early_boss_death_cancels_spores() -> void:
	var battle = _new_battle()
	_check(battle.end_player_turn(), "early-death setup summons the first spore")
	var spore = battle.get_actor("mushroom_spore_01")
	battle._apply_damage("mushroom_boss_00", 100000, "sevrin", "test_boss_kill", "physical")
	_check(battle.get_actor("mushroom_boss_00").is_defeated(), "boss can be defeated before five summons")
	_check(spore != null and spore.is_defeated(), "boss death immediately cancels the unresolved spore")
	_check(bool(battle.mushroom_boss_state.get("canceled", false)) or battle.mushroom_boss_state.is_empty(), "early victory cancels the remaining spore sequence")
	battle.queue_free()
