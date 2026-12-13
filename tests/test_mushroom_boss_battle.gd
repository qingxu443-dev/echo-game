extends "res://tests/framework/test_case.gd"

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const RuntimeScript = preload("res://scripts/battle/mushroom_boss_runtime.gd")
const IntentScript = preload("res://scripts/battle/battle_intent.gd")
const GeometryScript = preload("res://scripts/battle/combat_geometry.gd")
const KnockbackScript = preload("res://scripts/battle/knockback_service.gd")
const SessionCodecScript = preload("res://scripts/persistence/session_codec.gd")
const BattleSessionScript = preload("res://scripts/persistence/battle_session.gd")
const RunStateScript = preload("res://scripts/battle/run_state.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const BattleBridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")


func _run() -> void:
	_test_large_footprint_and_spawn()
	_test_initial_spore_defeat_does_not_count_as_summon()
	_test_boss_death_cancels_initial_spore()
	_test_five_spores_and_final_stage()
	_test_surviving_spore_erosion_and_heal()
	_test_early_boss_death_cancels_spores()
	_test_all_final_stat_combinations()
	_test_mushroom_event_choices_and_bridge()
	_test_rage_mushroom_action_cost()
	_test_mushroom_war_spirit_reward_and_stacks()


func _new_battle():
	var battle = ControllerScript.new()
	root.add_child(battle)
	var enemy_types: Array[String] = ["mushroom_boss", "mushroom_spore"]
	var enemy_cells: Array[Vector2i] = [Vector2i(3, 3), Vector2i(1, 1)]
	var ok: bool = battle.start_encounter(Vector2i(3, 6), enemy_cells, [], enemy_types)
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
	for intent in battle.intents:
		if intent.action_id == "mushroom_spore_erosion":
			var description := EnemyIntentText.describe(battle, intent)
			_check(description.contains("不加防") and description.contains("160"), "initial spore offers a free defense trade")
	_check(battle.end_player_turn(), "first enemy phase resolves")
	var initial_spore = battle.get_actor("mushroom_spore_01")
	_check(initial_spore != null and initial_spore.is_defeated(), "the initial spore performs its one erosion action and resolves")
	_check(boss.defense == 1200, "the initial spore does not grant the boss summon-defense reward")
	_check(int(battle.mushroom_boss_state.get("resolved", 0)) == 0, "the initial spore does not count toward the five summoned spores")
	var spore = battle.get_actor("mushroom_summoned_spore_01")
	_check(spore != null and spore.is_alive(), "first summoned spore appears as a real enemy actor")
	var angle := UiPalette.camera_quadrant
	var rear_views := 0
	for step in 4:
		UiPalette.rotate_camera(1)
		var center := UiPalette.cell_center(boss.cell)
		if BoardObjectsView.mushroom_covers_actor(battle, center, {}):
			rear_views += 1
		_check(not BoardObjectsView.mushroom_covers_actor(battle, center, {spore.actor_id: center + Vector2(0, 60), "sevrin": center + Vector2(0, 80)}), "front actors do not fade the cap in view %d" % step)
	UiPalette.camera_quadrant = angle
	_check(rear_views > 0 and rear_views < 4, "only views with units behind the cap reveal them")
	_check(spore.health == 650 and spore.attack == 0 and spore.defense == 80 and spore.magic_resistance == 50, "spore uses the finalized low-stat profile")
	_check(spore.cell != boss.cell and battle.get_occupied_cells().has(spore.cell), "spore occupies a legal reserved tile")
	battle.queue_free()


func _test_initial_spore_defeat_does_not_count_as_summon() -> void:
	var battle = _new_battle()
	var boss = battle.get_actor("mushroom_boss_00")
	var initial_spore = battle.get_actor("mushroom_spore_01")
	_check(initial_spore != null and initial_spore.mushroom_spore_index == 0,
		"the initial spore has a separate zero summon index")
	_check(initial_spore != null and initial_spore.skill_charge_max == 0,
		"the initial spore does not accumulate unused generic skill charge")
	battle._apply_damage("mushroom_spore_01", 10000, "sevrin", "test_initial_spore_kill", "physical")
	_check(initial_spore != null and initial_spore.is_defeated(), "the initial spore can be defeated before it acts")
	_check(boss.defense == 1200, "defeating the initial spore grants no summon-defense growth")
	_check(int(battle.mushroom_boss_state.get("spawned", 0)) == 0 and int(battle.mushroom_boss_state.get("resolved", 0)) == 0,
		"defeating the initial spore does not advance either five-summon counter")
	_check(battle.end_player_turn(), "the boss can still begin its own five-spore sequence")
	_check(battle.get_actor("mushroom_summoned_spore_01") != null,
		"the first summoned spore keeps its own distinct actor id")
	battle.queue_free()


func _test_boss_death_cancels_initial_spore() -> void:
	var battle = _new_battle()
	var initial_spore = battle.get_actor("mushroom_spore_01")
	battle._apply_damage("mushroom_boss_00", 100000, "sevrin", "test_boss_kill_before_summon", "physical")
	_check(battle.get_actor("mushroom_boss_00").is_defeated(), "boss can be defeated before its first summon")
	_check(initial_spore != null and initial_spore.is_defeated(), "boss death immediately cancels the initial spore")
	_check(battle.get_actor("mushroom_summoned_spore_01") == null,
		"no summoned spore appears after the boss is defeated")
	battle.queue_free()


func _test_five_spores_and_final_stage() -> void:
	var battle = _new_battle()
	for index in range(1, 6):
		_check(_has_action(battle, "mushroom_summon"), "summon %d is telegraphed" % index)
		_check(battle.end_player_turn(), "enemy phase %d resolves" % index)
		var spore_id: String = "mushroom_summoned_spore_%02d" % index
		var spore = battle.get_actor(spore_id)
		_check(spore != null and spore.is_alive(), "spore %d is spawned" % index)
		if spore == null:
			continue
		battle._apply_damage(spore_id, 10000, "sevrin", "test_spore_kill", "physical")
		_check(spore.is_defeated(), "spore %d can be defeated" % index)
		var boss = battle.get_actor("mushroom_boss_00")
		if index < 5:
			_check(boss.defense == 1200 + 120 * index, "spore %d death adds exactly 120 defense" % index)
			var rows := EnemyIntentText.mushroom_phase(battle)
			_check(rows.size() == 3 and rows[1].contains("击破 %d" % index) and rows[2].contains("攻 %d" % (360 + 36 * index)), "spore kills update projected final attack")
			for row in rows:
				_check(ThemeDB.fallback_font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= GameplayHudLayout.MUSHROOM_PHASE.size.x - 28, "phase panel fits " + row)
		else:
			_check(boss.attack == 540 and boss.defense == 1260, "fifth spore settlement converts the grown defense exactly once")
			var summary := EnemyIntentText.mushroom_phase(battle)
			_check(summary[2].contains("最终阶段") and summary[2].contains("540") and summary[0].contains("1260"), "final HUD uses actual attack and defense without converting twice")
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
	_check(hero.max_health == 3040, "the initial spore has already reduced maximum health by five percent")
	_check(_has_action(battle, "mushroom_spore_erosion"), "living spore telegraphs its single-target erosion")
	var preview := ""
	for intent in battle.intents:
		if intent.action_id == "mushroom_spore_erosion":
			preview = EnemyIntentText.describe(battle, intent)
	_check(preview.contains("-160") and preview.contains("+100") and preview.contains("+120"), "preview shows original-max erosion, missing-HP heal and kill cost", preview)
	_check(WrappedText.split(ThemeDB.fallback_font, preview, 256, 13, 99).size() <= 3, "both spore options fit in the enemy inspector")
	_check(boss.health == 4200 and hero.max_health == 3040 and boss.defense == 1200, "inspecting the trade has no gameplay effect")
	_check(battle.end_player_turn(), "living spore attacks and resolves")
	_check(hero.max_health == 2880, "the initial spore and first summoned spore each reduce maximum health by five percent")
	_check(boss.health == 4300, "surviving spore heals ten percent of the boss's missing health")
	var spore = battle.get_actor("mushroom_summoned_spore_01")
	_check(spore != null and spore.is_defeated() and spore.mushroom_resolved, "surviving spore resolves once and leaves the field")
	var resolved_before: int = int(battle.mushroom_boss_state.get("resolved", 0))
	_check(spore != null and not RuntimeScript.resolve_spore_attack(battle, spore, "sevrin"), "a resolved spore cannot attack twice")
	_check(int(battle.mushroom_boss_state.get("resolved", 0)) == resolved_before, "duplicate resolution does not increment the counter")
	var next_cell: Vector2i = RuntimeScript.find_spawn_cell(battle, boss)
	_check(RuntimeScript.spawn_next_spore(battle, boss.actor_id, next_cell), "second spore can be spawned for cumulative erosion test")
	var second_spore = battle.get_actor("mushroom_summoned_spore_02")
	_check(second_spore != null and RuntimeScript.resolve_spore_attack(battle, second_spore, "sevrin"), "second surviving spore resolves")
	_check(hero.max_health == 2720, "three spore hits each remove five percent of the original maximum, not a compounded percentage")
	battle._finish_battle("victory")
	_check(hero.max_health == 3200, "temporary maximum-health erosion is removed at battle end")
	battle.queue_free()


func _test_all_final_stat_combinations() -> void:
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
	var spore = battle.get_actor("mushroom_summoned_spore_01")
	battle._apply_damage("mushroom_boss_00", 100000, "sevrin", "test_boss_kill", "physical")
	_check(battle.get_actor("mushroom_boss_00").is_defeated(), "boss can be defeated before five summons")
	_check(spore != null and spore.is_defeated(), "boss death immediately cancels the unresolved spore")
	_check(bool(battle.mushroom_boss_state.get("canceled", false)) or battle.mushroom_boss_state.is_empty(), "early victory cancels the remaining spore sequence")
	battle.queue_free()


func _test_mushroom_event_choices_and_bridge() -> void:
	var ring = SpringRunScript.begin(17, false, &"summer")
	var ring_result: Dictionary = EventCatalogScript.resolve(ring, &"mushroom_secret_realm", 0)
	_check(bool(ring_result.get("ok", false)), "glowing ring exploration resolves")
	_check(ring.coins == 35, "glowing ring grants its fixed 35 coins")
	_check(ring.hero_health == ring.effective_max_health() or ring.hero_health < ring.effective_max_health(),
		"ring risk resolves without corrupting the expedition")

	var root_run = SpringRunScript.begin(18, false, &"summer")
	var root_result: Dictionary = EventCatalogScript.resolve(root_run, &"mushroom_secret_realm", 1)
	_check(bool(root_result.get("ok", false)), "hollow root exploration resolves")
	_check(root_run.memory_pages == 2, "hollow root grants two memory pages")

	var mother = SpringRunScript.begin(19, false, &"summer")
	mother.supplies = 2
	var mother_result: Dictionary = EventCatalogScript.resolve(mother, &"mushroom_secret_realm", 2)
	_check(bool(mother_result.get("ok", false)), "sleeping mother exploration resolves")
	_check(mother.supplies == 0 and mother.has_collectible(&"col_summer_mushroom_heart"),
		"sleeping mother spends two supplies and grants the source-locked Summer collectible")

	var exit_run = SpringRunScript.begin(20, false, &"summer")
	var exit_result: Dictionary = EventCatalogScript.resolve(exit_run, &"mushroom_secret_realm", 3)
	_check(bool(exit_result.get("ok", false)), "early exit resolves without consuming an exploration location")

	var party: Array[String] = ["sakura"]
	var definition = EncounterCatalogScript.build(EncounterCatalogScript.MUSHROOM_SECRET_ENCOUNTER, party)
	_check(definition != null and definition.is_valid(), "special mushroom encounter remains a valid registered encounter")
	if definition != null:
		_check(definition.enemy_archetypes == ["mushroom_boss", "mushroom_spore"], "special encounter contains the boss and one initial spore")
		_check(definition.enemy_cells.size() == 2 and definition.enemy_cells[0] == Vector2i(3, 3) and definition.enemy_cells[1] == Vector2i(1, 1),
			"3x3 mushroom boss is centered and the initial spore starts outside its footprint")
		_check(definition.obstacles.is_empty(), "special boss arena has no conflicting obstacle placements")

	var run = SpringRunScript.begin(21, false, &"summer")
	run.party_character_ids = party
	_check(run.grant_collectible(&"col_mushroom_rage"), "rage mushroom collectible can be owned by the expedition")
	_check(BattleBridgeScript.prepare(run, EncounterCatalogScript.MUSHROOM_SECRET_ENCOUNTER, &"test_mushroom_event"),
		"map-to-battle bridge accepts the special mushroom encounter")
	_check(StringName(str(BattleBridgeScript.pending.get("encounter", ""))) == EncounterCatalogScript.MUSHROOM_SECRET_ENCOUNTER,
		"bridge carries the special encounter id")
	var battle_state = RunStateScript.new()
	BattleBridgeScript.apply_payload(battle_state, BattleBridgeScript.pending)
	_check(battle_state.mushroom_rage_enabled, "bridge activates the owned rage mushroom in battle state")
	var encounter_battle = ControllerScript.new()
	root.add_child(encounter_battle)
	var started: bool = encounter_battle.start_encounter(
		definition.player_cell, definition.enemy_cells, definition.obstacles,
		definition.enemy_archetypes, definition.character_ids, definition.ally_cells,
		definition.chest_items, definition.ward_nodes, definition.deploy_cells,
		false, definition.enemy_stat_multiplier, definition.anomaly_overrides
	)
	_check(started, "the registered special encounter starts through the real battle controller")
	_check(encounter_battle.get_actor("mushroom_boss_00") != null,
		"the special encounter creates the 3x3 boss actor rather than a generic enemy")
	_check(encounter_battle.get_actor("mushroom_spore_01") != null,
		"the special encounter also creates its initial spore minion")
	encounter_battle.queue_free()
	BattleBridgeScript.clear_pending()
	BattleBridgeScript.suspended_map = {}


func _test_rage_mushroom_action_cost() -> void:
	var battle = _new_battle()
	var run_state = RunStateScript.new()
	run_state.reset(3200, 650, 360, 230)
	run_state.mushroom_rage_enabled = true
	battle.run_state = run_state
	var hero = battle.get_actor("sevrin")
	var health_before: int = hero.health
	var attack_before: int = hero.attack
	_check(battle.request_player_move([Vector2i(3, 5)]), "rage mushroom movement action succeeds")
	_check(hero.health == health_before - 160, "movement consumes five percent of the original maximum health")
	_check(hero.attack == attack_before + 160, "movement grants attack equal to the health cost")
	_check(hero.mushroom_rage_attack_bonus == 160, "temporary attack bonus is tracked on the actor")
	var attack_bonus_before: int = hero.mushroom_rage_attack_bonus
	_check(battle.request_skill(&"oathblade", "mushroom_boss_00"), "a successful basic attack resolves with the rage mushroom equipped")
	_check(hero.health == health_before - 320, "a successful basic attack pays a second five-percent health cost")
	_check(hero.attack == attack_before + 320, "a successful basic attack grants an equal second attack bonus")
	_check(hero.mushroom_rage_attack_bonus == attack_bonus_before + 160, "each paid attack action adds exactly one five-percent attack bonus")
	hero.health = 160
	var unpaid_bonus: int = hero.mushroom_rage_attack_bonus
	_check(not battle.trigger_mushroom_rage(hero.actor_id, "attack"), "rage mushroom does not down a character who cannot afford the full cost")
	_check(hero.mushroom_rage_attack_bonus == unpaid_bonus, "an unpaid trigger grants no attack")
	battle._finish_battle("victory")
	_check(run_state.base_attack == 650, "rage mushroom never changes the expedition's persistent base attack")
	battle.queue_free()


func _test_mushroom_war_spirit_reward_and_stacks() -> void:
	_check(CollectibleCatalogScript.has_collectible(&"col_mushroom_war_spirit"),
		"the mushroom boss victory collectible is registered")
	_check(CollectibleCatalogScript.desc_of(&"col_mushroom_war_spirit").contains("3%"),
		"the war spirit description states its per-stack damage bonus")

	var reward_run = SpringRunScript.new()
	reward_run.seed_value = 731
	var victory: Dictionary = BattleBridgeScript.settle_result(reward_run, {
		"result": "victory",
		"kind": BattleBridgeScript.KIND_ELITE,
		"encounter": "MUSHROOM_SECRET",
		"place": "",
		"seed": 731,
	})
	_check(reward_run.has_collectible(&"col_mushroom_war_spirit"),
		"victory over the mushroom secret guarantees the war spirit collectible")
	_check(str(victory.get("message", "")).contains("菌王战意"),
		"the victory settlement names the unique war spirit reward")

	var defeat_run = SpringRunScript.new()
	defeat_run.seed_value = 732
	BattleBridgeScript.settle_result(defeat_run, {
		"result": "defeat",
		"kind": BattleBridgeScript.KIND_ELITE,
		"encounter": "MUSHROOM_SECRET",
		"place": "",
		"seed": 732,
	})
	_check(not defeat_run.has_collectible(&"col_mushroom_war_spirit"),
		"defeat does not grant the mushroom boss victory reward")

	var battle = _new_battle()
	var state = RunStateScript.new()
	state.reset(3200, 650, 360, 230)
	state.mushroom_war_spirit_enabled = true
	battle.run_state = state
	var hero = battle.get_actor("sevrin")
	var boss = battle.get_actor("mushroom_boss_00")
	hero.crit_rate = 0.0
	_check(battle.request_player_move([Vector2i(3, 5)]),
		"the attacker can move into oathblade range without gaining a war spirit stack")
	_check(battle.request_skill(&"oathblade", "mushroom_boss_00"),
		"an attack action resolves with the war spirit enabled")
	_check(state.mushroom_war_spirit_stacks == 1,
		"one multi-hit-capable attack action grants exactly one stack")
	var before: int = boss.health
	battle._apply_damage(boss.actor_id, 100, hero.actor_id, "war_spirit_damage_test", "physical")
	_check(boss.health == before - 46,
		"one stack increases a 100-point raw hit to 103 before defense")
	for _i in range(12):
		battle.trigger_mushroom_war_spirit(hero.actor_id)
	_check(state.mushroom_war_spirit_stacks == 10,
		"war spirit stacks cap at ten even after further attack actions")
	battle._finish_battle("victory")
	_check(state.mushroom_war_spirit_stacks == 0,
		"war spirit stacks are cleared when the battle ends")
	battle.queue_free()

	var next_battle_state = RunStateScript.new()
	BattleBridgeScript.apply_payload(next_battle_state, {
		"hero_base_max_health": 3200,
		"hero_base_attack": 650,
		"hero_base_defense": 360,
		"hero_base_magic_resistance": 230,
		"mushroom_war_spirit": true,
	})
	_check(next_battle_state.mushroom_war_spirit_enabled and next_battle_state.mushroom_war_spirit_stacks == 0,
		"the collectible persists but stacks restart at zero in the next battle")
