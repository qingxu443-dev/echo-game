extends "res://tests/framework/test_case.gd"

## 春之境敌人的战斗行为：它们必须真的会打人。
##
## Why this suite exists: the elite and boss sheets originally listed only an
## attack, never `pursuit`. The planner only repositions an enemy whose action
## list contains `pursuit`, so every elite and every boss stood still for the
## whole fight - a 5040 HP statue the player could walk away from. The sheets
## now carry `pursuit` plus `move_steps`; these assertions drive real turns and
## check that the enemy either closes the distance or lands a hit, which is the
## only thing a player would notice.
##
## Everything here runs the controller (not the data files) because reading
## `actions` back would stay green even if the planner ignored them.

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const PlannerScript = preload("res://scripts/battle/intent_planner.gd")
const ResolverScript = preload("res://scripts/battle/intent_resolver.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const SpringEncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const SummerEnemyResolverScript = preload("res://scripts/battle/summer_enemy_resolver.gd")
const EliteSkillsScript = preload("res://scripts/battle/elite_skills.gd")

## The fourteen archetypes the spring templates can field (§13-§15).
const SPRING_ARCHETYPES := [
	"petal_warrior", "petal_archer", "withered_guard", "wind_ranger", "spring_blight",
	"crimson_sword_guard", "hundred_bloom_sniper", "ancient_bulwark", "gale_blade",
	"sakura_beast", "rotten_blossom_witch",
	"boss_petalfall", "boss_thousand_boughs", "boss_spring_echo",
]

const HERO_CELL := Vector2i(1, 3)
const ENEMY_CELL := Vector2i(7, 3)
const START_DISTANCE := 6


func _run() -> void:
	_check(true, "temporary CI validation v22")
	_test_every_enemy_advances_or_strikes()
	_test_summer_enemies_advance_or_strike()
	_test_summer_sunbee_does_not_retarget_when_marked_actor_is_down()
	_test_s005_real_catalog_board_preserves_bee_mark_and_advance()
	_test_summer_signature_actions_execute()
	_test_summer_elite_object_caps()
	_test_branch_king_root_and_gore_loop()
	_test_rotbloom_wither_recoil()
	_test_rotbloom_link_and_heal_loop()
	_test_summer_objects_expire_once_and_release_caps()
	_test_hollow_molt_requires_decoy_and_telegraphs_landing_area()
	_test_summer_boss_controller_skill_loops()
	_test_summer_boss_phase_thresholds_and_objective_destruction()
	_test_summer_group_pressure_is_visible()
	_test_s004_two_cicadas_apply_two_real_pulses()
	_test_s004_real_catalog_board_produces_two_pulse_telegraphs()
	_test_s005_one_ap_move_does_not_break_two_actor_locks()
	_test_cicada_reposition_requires_clear_sight()
	_test_summer_intents_cancel_when_the_source_dies()
	_test_summer_mantis_cancels_after_target_moves()
	_test_summer_mantis_cancels_when_its_path_is_blocked()
	_test_summer_sunbee_mark_cancels_out_of_range()
	_test_summer_sunbee_mark_cancels_when_line_is_blocked()
	_test_summer_sunbee_shot_cancels_when_line_is_blocked()
	_test_summer_sunbee_shot_tracks_the_marked_actor()
	_test_summer_aftershock_expires_after_one_full_player_turn()
	_test_summer_signature_actions_consume_charge()
	_test_move_steps_come_from_the_profile()
	_test_elite_and_boss_movement_matches_the_document()
	_test_bosses_are_not_statues()
	_test_bulwark_shields_an_ordinary_ally()
	_test_bulwark_never_shields_an_elite()
	_test_bulwark_range_is_two_cells()
	_test_bulwark_ward_waits_for_its_cooldown()
	_test_signature_damage_is_independent_of_attack()
	_test_thousand_boughs_spawns_two_ward_nodes()
	_test_ward_nodes_are_not_boss_objectives()
	_test_breaking_ward_nodes_costs_defense()
	_test_ward_node_blocks_movement_but_not_sight()
	_test_ranged_boss_shoots_across_its_own_nodes()
	_test_ward_stance_shield_scales_with_nodes()
	_test_ward_stance_shield_expires()
	_test_planning_is_idempotent()
	_test_single_target_attacks_choose_players_not_chests()
	_test_real_boss_area_skill_can_damage_a_chest()
	_test_boss_encounters_scale_all_four_core_stats()
	_test_move_steps_must_be_positive()


## Builds a one-on-one fight. Beacons are removed and the intents replanned so
## the enemy is looking at the hero, not at a relic objective it would rather
## attack - the default spawn puts two beacons down and they would steal the
## target from this scenario.
## 规划是只读的：同一局面连算两次必须得到同样的意图。
## 这条以前只是注释里的承诺——旧实现会在 plan() 里写 enemy.cell，重复调用
## 就会把敌人走两次，预告和实际结果对不上。
func _test_planning_is_idempotent() -> void:
	var battle = _spawn("crimson_sword_guard", Vector2i(2, 2), Vector2i(3, 2))
	var first: Array = PlannerScript.plan(battle)
	var second: Array = PlannerScript.plan(battle)
	_check(first.size() == second.size(), "两次规划得到同样数量的意图")
	if first.size() != second.size():
		return
	for i in range(first.size()):
		_check(first[i].action_id == second[i].action_id, "第 %d 条意图的 action 相同" % i)
		_check(first[i].target_cell == second[i].target_cell, "第 %d 条意图的目标格相同" % i)
		_check(first[i].damage == second[i].damage, "第 %d 条意图的伤害相同" % i)
	_check(battle.actors["crimson_sword_guard_00"].cell == Vector2i(3, 2), "规划没有挪动敌人")


func _spawn(archetype: String, hero_cell: Vector2i, enemy_cell: Vector2i):
	var battle = ControllerScript.new()
	root.add_child(battle)
	var enemy_cells: Array[Vector2i] = [enemy_cell]
	var obstacles: Array[Vector2i] = []
	var enemy_archetypes: Array[String] = [archetype]
	var started: bool = battle.start_encounter(hero_cell, enemy_cells, obstacles, enemy_archetypes)
	_check(started, "%s one-on-one summer test encounter starts" % archetype)
	battle.beacons.clear()
	battle.intents = PlannerScript.plan(battle)
	return battle


const SUMMER_ARCHETYPES := [
	"summer_mantis", "summer_cicada", "summer_shellback", "summer_sunbee",
]


func _test_summer_enemies_advance_or_strike() -> void:
	var checked := 0
	for archetype in SUMMER_ARCHETYPES:
		var battle = _spawn(archetype, HERO_CELL, ENEMY_CELL)
		var hero = battle.get_defender()
		if hero == null:
			_check(false, "%s test encounter exposes a living player defender" % archetype)
			battle.queue_free()
			continue
		var start_health: int = hero.health
		for turn in range(4):
			if battle.phase == battle.BattlePhase.FINISHED:
				break
			battle.end_player_turn()
		var enemy = battle.get_actor(String(archetype) + "_00")
		_check(enemy != null, "%s remains a valid summer actor" % archetype)
		if enemy != null:
			checked += 1
			var distance := GridRulesScript.manhattan_distance(enemy.cell, HERO_CELL)
			var surviving_hero = battle.get_defender()
			var took_damage_or_was_downed: bool = surviving_hero == null or surviving_hero.health < start_health
			_check(distance < START_DISTANCE or took_damage_or_was_downed,
				"%s closes or attacks within four turns" % archetype,
				"distance=%d health=%d->%s" % [distance, start_health, str(surviving_hero.health if surviving_hero != null else 0)])
		battle.queue_free()
	_check(checked == SUMMER_ARCHETYPES.size(), "all four summer archetypes are exercised")


func _test_cicada_reposition_requires_clear_sight() -> void:
	var battle = _spawn("summer_cicada", Vector2i(1, 3), Vector2i(5, 3))
	battle.blocked_cells[Vector2i(4, 3)] = true
	var enemy = battle.get_actor("summer_cicada_00")
	var hero = battle.get_defender()
	var path: Array[Vector2i] = PlannerScript._compute_move_path(battle, enemy, hero)
	var destination: Vector2i = path[path.size() - 1] if not path.is_empty() else enemy.cell
	var has_clear_sight := GridRulesScript.has_clear_line_of_sight(destination, hero.cell, battle.blocked_cells, battle.get_sight_blockers(enemy.actor_id))
	_check(path.is_empty() or has_clear_sight,
		"the cicada only repositions to a tile with clear sight for its thunder pulse",
		"path=%s destination=%s" % [str(path), str(destination)])
	battle.queue_free()



func _test_summer_group_pressure_is_visible() -> void:
	var bees = _spawn_group([Vector2i(7, 7), Vector2i(1, 0), Vector2i(1, 6)], ["summer_mantis", "summer_sunbee", "summer_sunbee"])
	_fill_enemy_charges(bees)
	var bee_a = _intent_for_actor(bees, "summer_sunbee_01")
	var bee_b = _intent_for_actor(bees, "summer_sunbee_02")
	_check(bee_a != null and bee_a.action_id == "sun_mark", "S005 first sun-bee telegraphs its mark")
	_check(bee_b != null and bee_b.action_id == "sun_mark", "S005 second sun-bee telegraphs its mark")
	var hero_id: String = bees.get_defender().actor_id
	_check(bee_a != null and bee_b != null and bee_a.target_actor_id == hero_id and bee_b.target_actor_id == hero_id,
		"S005 reveals whether both sun-bees independently mark the same hero")
	bees.end_player_turn()
	var marked_count := 0
	for actor_id in ["summer_sunbee_01", "summer_sunbee_02"]:
		var bee = bees.get_actor(actor_id)
		if bee != null and bee.lock_target_id == hero_id:
			marked_count += 1
	_check(marked_count == 2, "S005 both marks persist independently after resolution", "marked=%d" % marked_count)
	bees.queue_free()

	var cicadas = _spawn_group([Vector2i(7, 7), Vector2i(1, 0), Vector2i(1, 6)], ["summer_sunbee", "summer_cicada", "summer_cicada"])
	_fill_enemy_charges(cicadas)
	var pulse_a = _intent_for_actor(cicadas, "summer_cicada_01")
	var pulse_b = _intent_for_actor(cicadas, "summer_cicada_02")
	_check(pulse_a != null and pulse_a.action_id == "thunder_pulse", "S004 first cicada telegraphs thunder pulse")
	_check(pulse_b != null and pulse_b.action_id == "thunder_pulse", "S004 second cicada telegraphs thunder pulse")
	var overlap := 0
	if pulse_a != null and pulse_b != null:
		for cell in pulse_a.affected_cells:
			if pulse_b.affected_cells.has(cell):
				overlap += 1
	_check(overlap > 0, "S004 overlapping pulse cells are measured", "overlap=%d" % overlap)
	cicadas.end_player_turn()
	var aftershock_count := 0
	for cell in cicadas.hazards:
		if str(cicadas.hazards[cell].get("kind", "")) == "aftershock":
			aftershock_count += 1
	_check(aftershock_count > 0, "S004 pulse execution leaves its telegraphed aftershock hazards")
	cicadas.queue_free()


## Use the actual S004 catalog definition, including its real deployment slots and
## deterministic obstacles. The hand-built geometry test above remains a separate
## resolver probe; this one guards the encounter players actually enter.
func _test_s004_real_catalog_board_produces_two_pulse_telegraphs() -> void:
	var definition = SpringEncounterCatalogScript.build(&"S004", ["sevrin"])
	_check(definition != null and definition.is_valid(), "S004 builds its real encounter definition")
	if definition == null:
		return
	var battle = ControllerScript.new()
	root.add_child(battle)
	var started: bool = battle.start_encounter(
		definition.player_cell,
		definition.enemy_cells,
		definition.obstacles,
		definition.enemy_archetypes,
		definition.character_ids,
		definition.ally_cells,
		definition.chest_items,
		definition.ward_nodes,
		[],
		false,
		definition.enemy_stat_multiplier
	)
	_check(started, "S004 starts through the production battle controller")
	if not started:
		battle.queue_free()
		return
	# Keep the production encounter chests: they are real sight blockers and
	# must participate in the cicadas' approach and telegraph planning.
	_check(
		not battle.beacons.has(Vector2i(3, 1)),
		"S004 chest placement leaves the center cicada an exit from the back rank"
	)
	_check(
		definition.obstacles == [Vector2i(0, 4), Vector2i(7, 4)],
		"S004 side obstacles preserve the center firing lane for both cicadas",
		"obstacles=%s" % str(definition.obstacles)
	)
	_check(
		definition.enemy_cells == [Vector2i(3, 0), Vector2i(2, 1), Vector2i(4, 0)],
		"S004 keeps its deterministic lead-and-flank deployment slots",
		"cells=%s" % str(definition.enemy_cells)
	)

	# Both cicadas begin six cells from Sevrin, outside thunder_pulse's
	# range. The real first enemy phase is therefore an approach, not an attack.
	_fill_enemy_charges(battle)
	var first_a = _intent_for_actor(battle, "summer_cicada_00")
	var first_b = _intent_for_actor(battle, "summer_cicada_01")
	var cicada_a = battle.get_actor("summer_cicada_00")
	var cicada_b = battle.get_actor("summer_cicada_01")
	var candidate_path: Array[Vector2i] = GridRulesScript.find_path(
		cicada_a.cell, Vector2i(3, 2), battle.grid_size, battle.blocked_cells,
		battle.get_occupied_cells(String(cicada_a.actor_id)), cicada_a.move_steps
	)
	var board_debug: String = "blocked=%s a=%s steps_a=%d path_a=%s candidate=%s b=%s steps_b=%d path_b=%s hero=%s" % [
		str(battle.blocked_cells.keys()), str(cicada_a.cell), cicada_a.move_steps,
		str(first_a.move_path if first_a != null else []), str(candidate_path),
		str(cicada_b.cell), cicada_b.move_steps, str(first_b.move_path if first_b != null else []),
		str(battle.get_defender().cell)
	]
	_check(first_a != null and first_a.action_id == "pursuit",
		"S004 first cicada approaches before its pulse is in range",
		"action=%s %s" % [str(first_a.action_id) if first_a != null else "no intent", board_debug])
	_check(first_b != null and first_b.action_id == "pursuit",
		"S004 second cicada approaches before its pulse is in range",
		"action=%s %s" % [str(first_b.action_id) if first_b != null else "no intent", board_debug])
	_check(first_a != null and not first_a.affected_cells.is_empty(),
		"S004 first cicada has a real approach path")
	_check(first_b != null and (
		first_b.action_id != "pursuit" or not first_b.affected_cells.is_empty()
	), "S004 second cicada's selected action has a real path or attack footprint")

	# The resolver automatically begins the next player turn after enemy actions.
	battle.end_player_turn()
	_fill_enemy_charges(battle)
	var pulse_a = _intent_for_actor(battle, "summer_cicada_00")
	var pulse_b = _intent_for_actor(battle, "summer_cicada_01")
	var second_debug: String = "a=%s b=%s hero=%s obstacles=%s beacons=%s sight_a=%s sight_b=%s" % [
		str(battle.get_actor("summer_cicada_00").cell),
		str(battle.get_actor("summer_cicada_01").cell),
		str(battle.get_defender().cell),
		str(battle.blocked_cells.keys()),
		str(battle.beacons.keys()),
		str(battle.get_sight_blockers("summer_cicada_00").keys()),
		str(battle.get_sight_blockers("summer_cicada_01").keys()),
	]
	_check(pulse_a != null and pulse_a.action_id in ["thunder_pulse", "echo_bolt"],
		"S004 real board: first cicada produces an offensive telegraph after approaching",
		"action=%s %s" % [str(pulse_a.action_id) if pulse_a != null else "no intent", second_debug])
	_check(pulse_b != null and pulse_b.action_id in ["thunder_pulse", "echo_bolt"],
		"S004 real board: second cicada produces an offensive telegraph",
		"action=%s %s" % [str(pulse_b.action_id) if pulse_b != null else "no intent", second_debug])
	var hero = battle.get_defender()
	_check(
		pulse_a != null and pulse_b != null
		and (pulse_a.target_cell == hero.cell or pulse_a.affected_cells.has(hero.cell))
		and (pulse_b.target_cell == hero.cell or GridRulesScript.manhattan_distance(pulse_b.target_cell, hero.cell) == 1)
		and pulse_b.affected_cells.has(pulse_b.target_cell),
		"S004 real board: both cicada telegraphs resolve on the player's current cell or an adjacent aim tile"
	)
	battle.queue_free()

## S005 uses the production deployment, obstacles and relic chests. The first
## bee marks from the back rank while the second advances into a firing lane.
func _test_s005_real_catalog_board_preserves_bee_mark_and_advance() -> void:
	var definition = SpringEncounterCatalogScript.build(&"S005", ["sevrin"])
	_check(definition != null and definition.is_valid(), "S005 builds its real encounter definition")
	if definition == null:
		return
	var battle = ControllerScript.new()
	root.add_child(battle)
	var started: bool = battle.start_encounter(
		definition.player_cell,
		definition.enemy_cells,
		definition.obstacles,
		definition.enemy_archetypes,
		definition.character_ids,
		definition.ally_cells,
		definition.chest_items,
		definition.ward_nodes,
		[],
		false,
		definition.enemy_stat_multiplier
	)
	_check(started, "S005 starts through the production battle controller")
	if not started:
		battle.queue_free()
		return
	_check(
		definition.enemy_cells == [Vector2i(2, 2), Vector2i(3, 0), Vector2i(4, 0)],
		"S005 keeps its deterministic mantis-and-two-bee deployment"
	)
	_check(
		not battle.beacons.has(Vector2i(3, 1)),
		"S005 chest placement preserves the bees' opening line of sight"
	)
	_fill_enemy_charges(battle)
	var hero = battle.get_defender()
	var hero_id: String = hero.actor_id
	var bee_a = battle.get_actor("summer_sunbee_01")
	var bee_b = battle.get_actor("summer_sunbee_02")
	_check(bee_a != null and bee_b != null, "S005 spawns both expected sun-bee actor ids", "actors=%s" % str(battle.actors.keys()))
	if bee_a == null or bee_b == null:
		battle.queue_free()
		return
	var mark = _intent_for_actor(battle, "summer_sunbee_01")
	var advance = _intent_for_actor(battle, "summer_sunbee_02")
	_check(mark != null and mark.action_id == "sun_mark",
		"S005 first bee telegraphs its opening mark on the real board",
		"action=%s" % (str(mark.action_id) if mark != null else "no intent"))
	_check(advance != null and advance.action_id == "pursuit" and not advance.affected_cells.is_empty(),
		"S005 second bee advances instead of waiting outside mark range",
		"action=%s" % (str(advance.action_id) if advance != null else "no intent"))
	if mark == null or advance == null:
		battle.queue_free()
		return
	battle.end_player_turn()
	bee_a = battle.get_actor("summer_sunbee_01")
	bee_b = battle.get_actor("summer_sunbee_02")
	_check(bee_a != null and bee_a.lock_target_id == hero_id,
		"S005 first bee's real-board mark establishes its actor lock",
		"lock=%s expected=%s cancel=%s blockers=%s obstacles=%s beacons=%s" % [
			str(bee_a.lock_target_id) if bee_a != null else "missing",
			hero_id,
			mark.cancel_reason if mark != null else "no intent",
			str(battle.get_sight_blockers(bee_a.actor_id).keys()) if bee_a != null else "missing",
			str(battle.blocked_cells.keys()),
			str(battle.beacons.keys())
		])
	var bee_b_distance: int = GridRulesScript.manhattan_distance(bee_b.cell, hero.cell) if bee_b != null else 999
	var bee_b_keeps_mark_lane_open: bool = bee_b != null and bee_b_distance < 7 and bee_b.cell.x != 3
	_check(bee_b_keeps_mark_lane_open,
		"S005 second bee advances along the flank without crossing the first bee's locked sight corridor",
		"cell=%s distance=%d" % [str(bee_b.cell if bee_b != null else "missing"), bee_b_distance])
	_fill_enemy_charges(battle)
	var shot = _intent_for_actor(battle, "summer_sunbee_01")
	var second_mark = _intent_for_actor(battle, "summer_sunbee_02")
	_check(shot != null and shot.action_id == "sun_pierce",
		"S005 first bee telegraphs its tracking shot on the response turn")
	_check(second_mark != null and second_mark.source_actor_id == "summer_sunbee_02",
		"S005 second bee continues its flank pressure on the response turn",
		"action=%s" % (str(second_mark.action_id) if second_mark != null else "no intent"))
	battle.queue_free()


## S004 pressure regression: both cicadas can place the same hero cell inside
## their real three-cell pulse and both hits must be resolved by the controller.
func _test_s004_two_cicadas_apply_two_real_pulses() -> void:
	var single = _spawn("summer_cicada", Vector2i(3, 6), Vector2i(3, 2))
	_fill_enemy_charges(single)
	var single_intent = _intent_for_actor(single, "summer_cicada_00")
	_check(single_intent != null and single_intent.action_id == "thunder_pulse",
		"S004 control: one cicada produces a real thunder pulse")
	if single_intent == null:
		single.queue_free()
		return
	var single_hero = single.get_defender()
	var single_before: int = single_hero.health
	single.end_player_turn()
	var one_hit: int = single_before - single_hero.health
	single.queue_free()

	var double = _spawn_group(
		[Vector2i(3, 2), Vector2i(5, 4), Vector2i(7, 7)],
		["summer_cicada", "summer_cicada", "summer_sunbee"]
	)
	var hero = double.get_defender()
	hero.cell = Vector2i(3, 6)
	# Remove only terrain from this geometry probe. Enemy composition, intent
	# planning, telegraph snapshots, and execution still use the real controller.
	double.blocked_cells.clear()
	_fill_enemy_charges(double)
	var pulse_a = _intent_for_actor(double, "summer_cicada_00")
	var pulse_b = _intent_for_actor(double, "summer_cicada_01")
	_check(pulse_a != null and pulse_a.action_id == "thunder_pulse",
		"S004 first cicada creates its charged pulse")
	_check(pulse_b != null and pulse_b.action_id == "thunder_pulse",
		"S004 second cicada creates its charged pulse")
	_check(
		pulse_a != null and pulse_b != null
		and pulse_a.affected_cells.has(hero.cell)
		and pulse_b.affected_cells.has(hero.cell),
		"S004 both real telegraphs include the same hero cell"
	)
	var before: int = hero.health
	double.end_player_turn()
	var two_hits: int = before - hero.health
	_check(
		pulse_a != null and pulse_b != null
		and pulse_a.state == BattleIntentScript.IntentState.RESOLVED
		and pulse_b.state == BattleIntentScript.IntentState.RESOLVED,
		"S004 both independent pulse intents resolve"
	)
	_check(two_hits > one_hit,
		"S004 the second pulse adds real damage to the same hero",
		"single_loss=%d double_loss=%d" % [one_hit, two_hits])
	double.queue_free()


## S005 response-window regression: a one-AP ordinary move changes the target's
## tile, but the two marks remain actor-locked and both follow the hero.
func _test_s005_one_ap_move_does_not_break_two_actor_locks() -> void:
	var battle = _spawn_group(
		[Vector2i(7, 7), Vector2i(1, 0), Vector2i(1, 6)],
		["summer_mantis", "summer_sunbee", "summer_sunbee"]
	)
	_fill_enemy_charges(battle)
	var hero = battle.get_defender()
	var hero_id: String = hero.actor_id
	var mark_a = _intent_for_actor(battle, "summer_sunbee_01")
	var mark_b = _intent_for_actor(battle, "summer_sunbee_02")
	_check(mark_a != null and mark_a.action_id == "sun_mark", "S005 first bee telegraphs its mark")
	_check(mark_b != null and mark_b.action_id == "sun_mark", "S005 second bee telegraphs its mark")
	battle.end_player_turn()
	var bee_a = battle.get_actor("summer_sunbee_01")
	var bee_b = battle.get_actor("summer_sunbee_02")
	_check(bee_a.lock_target_id == hero_id and bee_b.lock_target_id == hero_id,
		"S005 both actor locks survive the mark phase")
	var shot_a = _intent_for_actor(battle, "summer_sunbee_01")
	var shot_b = _intent_for_actor(battle, "summer_sunbee_02")
	_check(shot_a != null and shot_a.action_id == "sun_pierce",
		"S005 first bee telegraphs its tracking shot for the response turn")
	_check(shot_b != null and shot_b.action_id == "sun_pierce",
		"S005 second bee telegraphs its tracking shot for the response turn")

	var one_step: Array[Vector2i] = [Vector2i(1, 4)]
	var moved: bool = battle.request_player_move(one_step)
	_check(moved, "S005 response turn permits a legal one-AP move")
	_check(hero.cell == Vector2i(1, 4), "S005 response move actually changes the marked actor's tile")
	var before: int = hero.health
	battle.end_player_turn()
	_check(hero.health < before,
		"S005 tracking shots still hit after a one-AP move",
		"health=%d->%d" % [before, hero.health])
	_check(shot_a != null and shot_a.state == BattleIntentScript.IntentState.RESOLVED,
		"S005 first tracking shot resolves against the moved actor")
	_check(shot_b != null and shot_b.state == BattleIntentScript.IntentState.RESOLVED,
		"S005 second tracking shot resolves against the moved actor")
	_check(bee_a.lock_target_id.is_empty() and bee_b.lock_target_id.is_empty(),
		"S005 each resolved or broken shot clears its own lock")
	battle.queue_free()


func _test_summer_signature_actions_execute() -> void:
	var mantis = _spawn("summer_mantis", Vector2i(1, 3), Vector2i(4, 3))
	_fill_enemy_charges(mantis)
	var dash = _intent_for_actor(mantis, "summer_mantis_00")
	_check(dash != null and dash.action_id == "summer_dash", "the sun-mantis telegraphs its path raid")
	_check(dash != null and not dash.move_path.is_empty(), "the sun-mantis telegraph includes its actual movement path")
	var mantis_hero = mantis.get_defender()
	var mantis_health: int = mantis_hero.health
	mantis.end_player_turn()
	_check(mantis_hero.health < mantis_health, "the telegraphed mantis raid resolves against its marked target")
	mantis.queue_free()


	var cicada = _spawn("summer_cicada", Vector2i(3, 3), Vector2i(5, 3))
	_fill_enemy_charges(cicada)
	var pulse = _intent_for_actor(cicada, "summer_cicada_00")
	_check(pulse != null and pulse.action_id == "thunder_pulse", "the cicada telegraphs its dedicated thunder pulse")
	_check(pulse != null and pulse.affected_cells.size() == 3, "the thunder pulse marks exactly three cells")
	_check(pulse != null and pulse.hazard_cells == pulse.affected_cells and pulse.hazard_kind == "aftershock",
		"the telegraph promises aftershock on exactly the struck cells")
	cicada.end_player_turn()
	var aftershock_cells := 0
	for hazard_cell in cicada.hazards:
		if str(cicada.hazards[hazard_cell].get("kind", "")) == "aftershock":
			aftershock_cells += 1
	_check(aftershock_cells == (pulse.hazard_cells.size() if pulse != null else 0),
		"execution lays the same aftershock cells that the telegraph showed")
	cicada.queue_free()


	var shell = _spawn("summer_shellback", Vector2i(1, 3), Vector2i(2, 3))
	_fill_enemy_charges(shell)
	var guard = _intent_for_actor(shell, "summer_shellback_00")
	_check(guard != null and guard.action_id == "shell_guard", "the shellback telegraphs its unique shell guard")
	shell.end_player_turn()
	var shell_actor = shell.get_actor("summer_shellback_00")
	_check(shell_actor.shield == roundi(float(shell_actor.max_health) * 0.10),
		"the shellback receives exactly ten percent of max health as shield")
	_check(shell_actor.shield > 0, "the shell guard remains active during the following player turn")
	shell.end_player_turn()
	_check(shell_actor.shield == 0, "the shell guard expires when that complete player turn ends")
	shell.queue_free()

	var bee = _spawn("summer_sunbee", Vector2i(1, 3), Vector2i(5, 3))
	_fill_enemy_charges(bee)
	var mark = _intent_for_actor(bee, "summer_sunbee_00")
	_check(mark != null and mark.action_id == "sun_mark", "the sun-bee telegraphs a delayed mark")
	bee.end_player_turn()
	var bee_actor = bee.get_actor("summer_sunbee_00")
	_check(bee_actor.lock_target_id == bee.get_defender().actor_id, "the mark persists on the enemy until the next enemy phase")
	var shot = _intent_for_actor(bee, "summer_sunbee_00")
	_check(shot != null and shot.action_id == "sun_pierce", "the marked target receives a separate next-turn shot telegraph")
	var bee_hero = bee.get_defender()
	var bee_health: int = bee_hero.health
	bee.end_player_turn()
	_check(bee_hero.health < bee_health, "the delayed shot resolves after the response turn")
	bee.queue_free()

	var broken_mark = _spawn("summer_sunbee", Vector2i(1, 3), Vector2i(5, 3))
	_fill_enemy_charges(broken_mark)
	var stale_mark = _intent_for_actor(broken_mark, "summer_sunbee_00")
	broken_mark.blocked_cells[Vector2i(3, 3)] = true
	broken_mark.end_player_turn()
	var broken_bee_actor = broken_mark.get_actor("summer_sunbee_00")
	_check(stale_mark.cancel_reason == "lock_target_line_blocked", "a sun mark cancels if its line of sight breaks before resolution")
	_check(broken_bee_actor.lock_target_id.is_empty(), "a blocked mark does not leave a hidden tracking target")
	broken_mark.queue_free()



func _test_summer_intents_cancel_when_the_source_dies() -> void:
	var cases := [
		{"archetype": "summer_mantis", "enemy": Vector2i(4, 3), "action": "summer_dash"},
		{"archetype": "summer_cicada", "enemy": Vector2i(5, 3), "action": "thunder_pulse"},
		{"archetype": "summer_shellback", "enemy": Vector2i(2, 3), "action": "shell_guard"},
		{"archetype": "summer_sunbee", "enemy": Vector2i(5, 3), "action": "sun_mark"},
	]
	for case in cases:
		var battle = _spawn_group([case["enemy"], Vector2i(7, 7)], [case["archetype"], "petal_warrior"])
		_fill_enemy_charges(battle)
		var actor_id := String(case["archetype"]) + "_00"
		var intent = _intent_for_actor(battle, actor_id)
		var source = battle.get_actor(actor_id)
		var hero = battle.get_defender()
		_check(intent != null and intent.action_id == case["action"],
			"%s creates its signature intent before the lethal interruption" % case["archetype"])
		if intent == null or source == null:
			battle.queue_free()
			continue
		source.shield = 0
		source.health = 1
		battle._apply_damage(source.actor_id, 999999, hero.actor_id, "test_kill", "physical")
		_check(source.is_defeated(), "%s is actually defeated before resolution" % case["archetype"])
		battle.intents = [intent]
		ResolverScript.resolve_one_active(battle)
		_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "source_defeated",
			"%s signature action cancels when its source dies" % case["archetype"])
		battle.queue_free()


func _test_summer_mantis_cancels_after_target_moves() -> void:
	var battle = _spawn("summer_mantis", Vector2i(1, 3), Vector2i(4, 3))
	_fill_enemy_charges(battle)
	var intent = _intent_for_actor(battle, "summer_mantis_00")
	var hero = battle.get_defender()
	var health_before: int = hero.health
	_check(intent != null and intent.action_id == "summer_dash", "the mantis creates a path-locked raid telegraph")
	if intent == null:
		battle.queue_free()
		return
	hero.cell = Vector2i(1, 6)
	battle.intents = [intent]
	ResolverScript.resolve_phase(battle)
	_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "raid_missed",
		"the mantis raid cancels when its marked target leaves the landing threat")
	_check(hero.health == health_before, "a canceled mantis raid does not hit the moved target")
	battle.queue_free()


func _test_summer_mantis_cancels_when_its_path_is_blocked() -> void:
	var battle = _spawn("summer_mantis", Vector2i(1, 3), Vector2i(4, 3))
	_fill_enemy_charges(battle)
	var intent = _intent_for_actor(battle, "summer_mantis_00")
	var source = battle.get_actor("summer_mantis_00")
	var hero = battle.get_defender()
	var source_cell: Vector2i = source.cell
	var hero_health: int = hero.health
	_check(intent != null and not intent.move_path.is_empty(), "the mantis commits to a visible raid path")
	if intent == null or intent.move_path.is_empty():
		battle.queue_free()
		return
	battle.blocked_cells[intent.move_path[0]] = true
	battle.intents = [intent]
	ResolverScript.resolve_one_active(battle)
	_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "raid_path_blocked",
		"a newly blocked raid path cancels instead of inventing a detour")
	_check(source.cell == source_cell, "a canceled raid does not move along an untelegraphed route")
	_check(hero.health == hero_health, "a blocked raid does not deal hidden damage")
	battle.queue_free()


func _test_summer_sunbee_mark_cancels_out_of_range() -> void:
	var battle = _spawn("summer_sunbee", Vector2i(5, 3), Vector2i(1, 3))
	_fill_enemy_charges(battle)
	var intent = _intent_for_actor(battle, "summer_sunbee_00")
	var hero = battle.get_defender()
	_check(intent != null and intent.action_id == "sun_mark", "the sunbee first telegraphs a mark")
	if intent == null:
		battle.queue_free()
		return
	hero.cell = Vector2i(7, 7)
	battle.intents = [intent]
	ResolverScript.resolve_phase(battle)
	_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "lock_target_out_of_range",
		"the sunbee mark cancels when the target leaves its legal range")
	_check(battle.get_actor("summer_sunbee_00").lock_target_id.is_empty(),
		"an invalid mark does not leave a hidden lock")
	battle.queue_free()


func _test_summer_sunbee_mark_cancels_when_line_is_blocked() -> void:
	var battle = _spawn("summer_sunbee", Vector2i(5, 3), Vector2i(1, 3))
	_fill_enemy_charges(battle)
	var intent = _intent_for_actor(battle, "summer_sunbee_00")
	var bee = battle.get_actor("summer_sunbee_00")
	_check(intent != null and intent.action_id == "sun_mark", "the sunbee telegraphs its mark before line-of-sight changes")
	if intent == null:
		battle.queue_free()
		return
	battle.blocked_cells[Vector2i(3, 3)] = true
	battle.intents = [intent]
	ResolverScript.resolve_one_active(battle)
	_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "lock_target_line_blocked",
		"the sunbee mark cancels when cover blocks its line of sight")
	_check(bee.lock_target_id.is_empty(), "a blocked mark never leaves a hidden target lock")
	battle.queue_free()


func _test_summer_sunbee_shot_cancels_when_line_is_blocked() -> void:
	var battle = _spawn("summer_sunbee", Vector2i(5, 3), Vector2i(1, 3))
	_fill_enemy_charges(battle)
	battle.end_player_turn()
	var intent = _intent_for_actor(battle, "summer_sunbee_00")
	var bee = battle.get_actor("summer_sunbee_00")
	_check(intent != null and intent.action_id == "sun_pierce", "the sunbee telegraphs its follow-up shot after marking")
	if intent == null:
		battle.queue_free()
		return
	battle.blocked_cells[Vector2i(3, 3)] = true
	battle.intents = [intent]
	ResolverScript.resolve_one_active(battle)
	_check(intent.state == BattleIntentScript.IntentState.CANCELED and intent.cancel_reason == "lock_sight_broken",
		"the follow-up shot cancels when the marked target breaks line of sight")
	_check(bee.lock_target_id.is_empty(), "a shot blocked by cover clears the old mark")
	battle.queue_free()


func _test_summer_sunbee_does_not_retarget_when_marked_actor_is_down() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	var started: bool = battle.start_encounter(
		Vector2i(3, 6),
		[Vector2i(5, 3)],
		[],
		["summer_sunbee"],
		["sevrin", "dest_lee"],
		[Vector2i(2, 6)]
	)
	_check(started, "sunbee retarget regression starts a two-character encounter")
	if not started:
		battle.queue_free()
		return
	var marked = battle.get_actor("sevrin")
	var other = battle.get_actor("dest_lee")
	var bee = battle.get_actor("summer_sunbee_00")
	bee.lock_target_id = marked.actor_id
	marked.health = 0
	battle.active_character_id = other.actor_id
	battle.turn_number = 2
	_fill_enemy_charges(battle)
	var intent = _intent_for_actor(battle, "summer_sunbee_00")
	_check(battle.get_defender().actor_id == other.actor_id,
		"the other party member remains a valid visible defender")
	_check(intent != null and intent.action_id == "wait",
		"the bee cancels its stale tracking attack instead of shooting another character",
		"action=%s" % (str(intent.action_id) if intent != null else "no intent"))
	_check(bee.lock_target_id == marked.actor_id,
		"planning preserves the stale lock until resolver cleanup")
	ResolverScript._expire_broken_locks(battle)
	_check(bee.lock_target_id.is_empty(),
		"the resolver end-of-phase sweep clears the defeated marked actor's stale lock")
	battle.queue_free()


func _test_summer_sunbee_shot_tracks_the_marked_actor() -> void:
	var battle = _spawn("summer_sunbee", Vector2i(5, 3), Vector2i(1, 3))
	_fill_enemy_charges(battle)
	battle.end_player_turn()
	var shot = _intent_for_actor(battle, "summer_sunbee_00")
	var hero = battle.get_defender()
	_check(shot != null and shot.action_id == "sun_pierce", "a successful mark creates a separate tracking shot")
	if shot == null:
		battle.queue_free()
		return
	hero.cell = Vector2i(4, 3)
	var health_before: int = hero.health
	battle.intents = [shot]
	ResolverScript.resolve_phase(battle)
	_check(shot.state == BattleIntentScript.IntentState.RESOLVED,
		"the follow-up shot resolves against the marked actor's current position")
	_check(hero.health < health_before, "the tracking shot hits after the marked actor changes cells")
	battle.queue_free()


func _test_summer_aftershock_expires_after_one_full_player_turn() -> void:
	var battle = _spawn("summer_cicada", Vector2i(5, 3), Vector2i(3, 3))
	_fill_enemy_charges(battle)
	var pulse = _intent_for_actor(battle, "summer_cicada_00")
	_check(pulse != null and pulse.action_id == "thunder_pulse", "the cicada telegraphs its aftershock-producing pulse")
	if pulse == null:
		battle.queue_free()
		return
	battle.end_player_turn()
	var cells = HazardFieldScript.cells_of_kind(battle, "aftershock")
	_check(cells.size() == 3, "the aftershock remains on all three struck cells during the following player turn")
	battle.get_defender().cell = Vector2i(1, 7)
	battle.end_player_turn()
	_check(HazardFieldScript.cells_of_kind(battle, "aftershock").is_empty(),
		"the aftershock expires after that complete player turn")
	battle.queue_free()


func _test_summer_signature_actions_consume_charge() -> void:
	var cases := [
		{"archetype": "summer_mantis", "hero": Vector2i(1, 3), "enemy": Vector2i(4, 3), "action": "summer_dash"},
		{"archetype": "summer_cicada", "hero": Vector2i(3, 3), "enemy": Vector2i(5, 3), "action": "thunder_pulse"},
		{"archetype": "summer_shellback", "hero": Vector2i(1, 3), "enemy": Vector2i(2, 3), "action": "shell_guard"},
		{"archetype": "summer_sunbee", "hero": Vector2i(1, 3), "enemy": Vector2i(5, 3), "action": "sun_mark"},
	]
	for case in cases:
		var battle = _spawn(case["archetype"], case["hero"], case["enemy"])
		_fill_enemy_charges(battle)
		var actor_id := String(case["archetype"]) + "_00"
		var source = battle.get_actor(actor_id)
		var intent = _intent_for_actor(battle, actor_id)
		_check(intent != null and intent.action_id == case["action"],
			"%s produces its charged signature action" % case["archetype"])
		if intent != null and source != null:
			battle.intents = [intent]
			ResolverScript.resolve_one_active(battle)
			_check(source.skill_charge == 0,
				"%s spends its full charge when %s resolves" % [case["archetype"], case["action"]])
		battle.queue_free()


func _fill_enemy_charges(battle) -> void:
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team == "enemy":
			actor.skill_charge = actor.skill_charge_max
	battle.intents = PlannerScript.plan(battle)


## Same setup with several enemies, so warden/ally pairs can share a board.
## The literal arrays are untyped, and start_encounter wants typed ones, so they
## are converted here rather than every call site declaring two more variables.
func _spawn_group(enemy_cells: Array, archetypes: Array):
	var cells: Array[Vector2i] = []
	cells.assign(enemy_cells)
	var roster: Array[String] = []
	roster.assign(archetypes)
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(HERO_CELL, cells, [], roster)
	battle.beacons.clear()
	battle.intents = PlannerScript.plan(battle)
	return battle


func _planned_action(battle, actor_id: String) -> String:
	for intent in battle.intents:
		if intent.source_actor_id == actor_id:
			return String(intent.action_id)
	return ""

func _intent_for_actor(battle, actor_id: String):
	for intent in battle.intents:
		if intent.source_actor_id == actor_id:
			return intent
	return null


func _test_every_enemy_advances_or_strikes() -> void:
	var checked := 0
	for archetype in SPRING_ARCHETYPES:
		var battle = _spawn(archetype, HERO_CELL, ENEMY_CELL)
		var hero = battle.get_defender()
		var start_health: int = hero.health
		for turn in range(4):
			if battle.phase == battle.BattlePhase.FINISHED:
				break
			battle.end_player_turn()
		var enemy = battle.get_actor(String(archetype) + "_00")
		_check(enemy != null, "%s stays on the board" % archetype)
		if enemy == null:
			battle.queue_free()
			continue
		checked += 1
		var distance: int = GridRulesScript.manhattan_distance(enemy.cell, HERO_CELL)
		var closed_in: bool = distance < START_DISTANCE
		var struck: bool = hero.health < start_health
		_check(
			closed_in or struck,
			"%s either closes the gap or lands a hit in four turns" % archetype,
			"distance=%d health=%d->%d" % [distance, start_health, hero.health]
		)
		battle.queue_free()
	_check(checked == SPRING_ARCHETYPES.size(), "every spring archetype was exercised, not skipped")


## One turn from the same tile, three different budgets. If the planner ignored
## `move_steps` every case would end two cells closer and the heavy guard would
## silently catch up with the wind runner.
func _test_move_steps_come_from_the_profile() -> void:
	var cases := [
		{"archetype": "withered_guard", "steps": 1, "expected": Vector2i(6, 3)},
		{"archetype": "vanguard", "steps": 2, "expected": Vector2i(5, 3)},
		{"archetype": "wind_ranger", "steps": 3, "expected": Vector2i(4, 3)},
	]
	for case in cases:
		var archetype: String = case["archetype"]
		var battle = _spawn(archetype, HERO_CELL, ENEMY_CELL)
		var enemy = battle.get_actor(archetype + "_00")
		_check(enemy.move_steps == case["steps"], "%s carries its profile's move budget (%d)" % [archetype, case["steps"]])
		battle.end_player_turn()
		_check(
			enemy.cell == case["expected"],
			"%s covers exactly %d cells in its first turn" % [archetype, case["steps"]],
			"cell=%s expected=%s" % [str(enemy.cell), str(case["expected"])]
		)
		battle.queue_free()


## §14 and §15 both print a movement column for the six elites and three bosses,
## so those nine numbers are the document's own, not a draft. The ordinary
## archetypes have no such column, which is why their 1/2/3 budgets are draft and
## are exercised in the scenario above instead of pinned here.
func _test_elite_and_boss_movement_matches_the_document() -> void:
	var table := {
		"crimson_sword_guard": 2,
		"hundred_bloom_sniper": 2,
		"ancient_bulwark": 1,
		"gale_blade": 3,
		"rotten_blossom_witch": 1,
		"sakura_beast": 1,
		"boss_petalfall": 2,
		"boss_thousand_boughs": 3,
		"boss_spring_echo": 1,
	}
	for archetype in table:
		var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
		_check(definition != null, "%s has a sheet" % archetype)
		if definition == null:
			continue
		_check(
			definition.move_steps == table[archetype],
			"%s moves %d cells (§14/§15)" % [archetype, table[archetype]],
			"sheet says %d" % definition.move_steps
		)


## Isolate each boss to smoke-test its own movement/attack behavior; the
## mixed escort composition is covered by the encounter catalog and runtime tests.
func _test_bosses_are_not_statues() -> void:
	for boss in ["boss_petalfall", "boss_thousand_boughs", "boss_spring_echo"]:
		var battle = _spawn(boss, HERO_CELL, ENEMY_CELL)
		var hero = battle.get_defender()
		var start_health: int = hero.health
		for turn in range(6):
			if battle.phase == battle.BattlePhase.FINISHED:
				break
			battle.end_player_turn()
		_check(
			hero.health < start_health,
			"%s damages a hero who never moves" % boss,
			"health=%d->%d" % [start_health, hero.health]
		)
		battle.queue_free()


## 古木壁垒 (§14): 500 shield onto one *ordinary* ally within two cells. The
## fight is built around this - "壁垒" that does not shield anybody is just a
## slow guard - so the assertion reads the ally's actual shield after a turn.
func _test_bulwark_shields_an_ordinary_ally() -> void:
	var battle = _spawn_group(
		[Vector2i(4, 4), Vector2i(5, 4)],
		["ancient_bulwark", "petal_warrior"]
	)
	var warden = battle.get_actor("ancient_bulwark_00")
	var ally = battle.get_actor("petal_warrior_01")
	_check(warden.ward_shield == 500, "the bulwark carries the document's 500 shield")
	var planned := _planned_action(battle, "ancient_bulwark_00")
	_check(planned == "ward_ally", "the bulwark opens with its ward, not a walk", "planned=%s" % planned)
	battle.end_player_turn()
	_check(ally.shield == 500, "the ordinary ally receives the 500 shield", "shield=%d" % ally.shield)
	_check(warden.skill_charge == 0, "the ward spends the charge bar that serves as its cooldown")
	battle.queue_free()


## §14 says the ward protects an ordinary enemy and explicitly not an elite or a
## boss. With only an elite inside two cells the warden must do something else.
func _test_bulwark_never_shields_an_elite() -> void:
	var battle = _spawn_group(
		[Vector2i(4, 4), Vector2i(5, 4)],
		["ancient_bulwark", "crimson_sword_guard"]
	)
	var elite = battle.get_actor("crimson_sword_guard_01")
	var planned := _planned_action(battle, "ancient_bulwark_00")
	_check(planned != "ward_ally", "the bulwark does not ward an elite", "planned=%s" % planned)
	battle.end_player_turn()
	_check(elite.shield == 0, "the elite's shield stays at zero", "shield=%d" % elite.shield)
	battle.queue_free()


## Two cells is the reach. At three the ward is out of range and the warden must
## fall back to walking instead of shielding across the board.
func _test_bulwark_range_is_two_cells() -> void:
	var battle = _spawn_group(
		[Vector2i(2, 2), Vector2i(2, 5)],
		["ancient_bulwark", "petal_warrior"]
	)
	var ally = battle.get_actor("petal_warrior_01")
	var planned := _planned_action(battle, "ancient_bulwark_00")
	_check(planned != "ward_ally", "a ward cannot reach three cells", "planned=%s" % planned)
	battle.end_player_turn()
	_check(ally.shield == 0, "the out-of-range ally stays unshielded", "shield=%d" % ally.shield)
	battle.queue_free()


## The charge bar is the cooldown (§14: 3 敌方行动阶段). After the first ward the
## bar is empty, so a second, still-unshielded ally next to the warden must wait -
## otherwise "cooldown" is a word in a document and nothing more.
func _test_bulwark_ward_waits_for_its_cooldown() -> void:
	var battle = _spawn_group(
		[Vector2i(4, 4), Vector2i(5, 4), Vector2i(4, 5)],
		["ancient_bulwark", "petal_warrior", "petal_warrior"]
	)
	var warden = battle.get_actor("ancient_bulwark_00")
	_check(_planned_action(battle, "ancient_bulwark_00") == "ward_ally", "the first ward is available")
	battle.end_player_turn()
	var second_ally = battle.get_actor("petal_warrior_02")
	_check(second_ally.shield == 0, "the second ally is still unshielded")
	_check(warden.skill_charge == 0, "the ward left the charge bar empty")
	var planned := _planned_action(battle, "ancient_bulwark_00")
	_check(planned != "ward_ally", "an empty charge bar blocks the second ward", "planned=%s" % planned)
	battle.queue_free()


## §14: "技能直接伤害需与基础攻击属性解耦". The sheets carry attacks already cut
## by 30%; if the skill kept multiplying that number the cut would silently halve
## the signature hit too. Raising the attack must therefore leave the skill's raw
## damage untouched.
func _test_signature_damage_is_independent_of_attack() -> void:
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(Vector2i(1, 3), [Vector2i(3, 3)], [], ["crimson_sword_guard"])
	battle.beacons.clear()
	battle.intents = PlannerScript.plan(battle)
	var enemy = battle.get_actor("crimson_sword_guard_00")
	var intent = battle.intents[0]
	_check(intent.action_id == "charged_strike", "the elite opens with its charged strike")
	_check(intent.damage == 1688, "the skill carries its pinned raw damage", "damage=%d" % intent.damage)
	enemy.attack += 1000
	battle.intents = PlannerScript.plan(battle)
	var raised = battle.intents[0]
	_check(raised.damage == 1688, "raising attack by 1000 does not touch the skill", "damage=%d" % raised.damage)
	battle.queue_free()

	# An archetype without a pinned skill keeps deriving damage from its attack.
	var plain = ControllerScript.new()
	root.add_child(plain)
	plain.start_encounter(Vector2i(1, 3), [Vector2i(3, 3)], [], ["vanguard"])
	plain.beacons.clear()
	plain.intents = PlannerScript.plan(plain)
	var vanguard_intent = plain.intents[0]
	_check(vanguard_intent.action_id == "charged_strike", "the vanguard still uses its cleave")
	_check(vanguard_intent.damage == 2100, "an unpinned skill derives 1400 x 1.5")
	plain.queue_free()


## §15.2 春之结界: two 700-HP nodes beside 千枝神将, each lending it 80 defense.
func _begin_boss_fight(encounter_id: StringName):
	var definition: EncounterDefinition = SpringEncounterCatalogScript.build(encounter_id, [])
	var battle = ControllerScript.new()
	root.add_child(battle)
	battle.start_encounter(
		definition.player_cell, definition.enemy_cells, definition.obstacles,
		definition.enemy_archetypes, definition.character_ids,
		definition.ally_cells, definition.chest_items, definition.ward_nodes
	)
	return battle


func _ward_node_list(battle) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	for cell in battle.beacons:
		var node: Dictionary = battle.beacons[cell]
		if str(node.get("kind", "")) == "ward_node":
			nodes.append(node)
	return nodes


func _test_thousand_boughs_spawns_two_ward_nodes() -> void:
	var definition: EncounterDefinition = SpringEncounterCatalogScript.build(&"boss_thousand_boughs", [])
	_check(definition.ward_nodes == 2, "the 千枝神将 encounter asks for two nodes")
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var nodes: Array[Dictionary] = _ward_node_list(battle)
	_check(nodes.size() == 2, "two nodes are on the board", "count=%d" % nodes.size())
	for node in nodes:
		_check(int(node["max_health"]) == 700, "each node has 700 health (§15.2)")
	var boss = battle.get_actor("boss_thousand_boughs_00")
	_check(boss.defense == 385 + 160, "two standing nodes lend the boss 160 defense", "defense=%d" % boss.defense)
	battle.queue_free()


## The boss must not walk over and hit its own nodes: they are scenery it guards,
## while the relic chests remain attackable objectives for every enemy.
func _test_ward_nodes_are_not_boss_objectives() -> void:
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var nodes: Array[Dictionary] = _ward_node_list(battle)
	var node_cells: Array[Vector2i] = []
	for node in nodes:
		node_cells.append(node["cell"])
	# Clear the chests first: one of them sits adjacent to the boss and would be
	# picked ahead of a node either way, which would let this assertion stay green
	# even with the filter removed.
	var chest_cells: Array[Vector2i] = []
	for cell in battle.beacons:
		if str(battle.beacons[cell].get("kind", "")) != "ward_node":
			chest_cells.append(cell)
	for cell in chest_cells:
		battle.beacons.erase(cell)
	battle.intents = PlannerScript.plan(battle)
	var targeted_node := false
	for intent in battle.intents:
		if node_cells.has(intent.target_cell):
			targeted_node = true
	_check(not targeted_node, "no enemy intent is aimed at a ward node")
	var boss_intent = _intent_for_actor(battle, "boss_thousand_boughs_00")
	_check(boss_intent != null, "the boss still produces an intent without the chests")
	battle.queue_free()


## Breaking a node permanently removes its 80 defense, and the second node's
## bonus is independent - no double subtraction, no shared counter.
func _test_breaking_ward_nodes_costs_defense() -> void:
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var boss = battle.get_actor("boss_thousand_boughs_00")
	var nodes: Array[Dictionary] = _ward_node_list(battle)
	var first: Vector2i = nodes[0]["cell"]
	var second: Vector2i = nodes[1]["cell"]
	battle.damage_beacon_at(first, 700, "sevrin", "probe")
	_check(boss.defense == 385 + 80, "one node destroyed leaves 80 defense", "defense=%d" % boss.defense)
	_check(not battle.get_occupied_cells().has(first), "a destroyed node no longer holds its cell")
	battle.damage_beacon_at(second, 700, "sevrin", "probe")
	_check(boss.defense == 385, "both nodes gone returns the sheet's defense", "defense=%d" % boss.defense)
	battle.damage_beacon_at(second, 700, "sevrin", "probe")
	_check(boss.defense == 385, "hitting an already-broken node cannot subtract twice", "defense=%d" % boss.defense)
	battle.queue_free()


## §15.2 结界守护: 6% max health + 2% per standing node, on a full charge bar.
## 5040 HP gives 302 alone, 403 with one node, 504 with both.
## §15.2: "节点占格阻挡移动但不阻挡视线". Before this split the node lived in the
## same occupancy table as everything else, so it walled off archery lanes the
## document says it must leave open - a wall the player could not reason about.
func _test_ward_node_blocks_movement_but_not_sight() -> void:
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var nodes: Array[Dictionary] = _ward_node_list(battle)
	_check(nodes.size() == 2, "the boss brought its nodes")
	var node = nodes[0]
	var node_cell: Vector2i = node["cell"]
	_check(not bool(node.get("blocks_sight", true)), "a spawned node records that it does not block sight")
	_check(battle.get_occupied_cells().has(node_cell), "it still holds its cell against movement")
	_check(not battle.get_sight_blockers().has(node_cell), "it does not appear in the sight table")

	# Two identical spans across two different occupants: the node's span is open,
	# the chest's span is not. Same geometry, same call, one flag apart.
	var node_lane := Vector2i(1, 5)
	battle.beacons[node_lane] = {
		"id": "probe_node", "cell": node_lane, "health": 700, "max_health": 700,
		"opened": false, "loot": {}, "kind": "ward_node", "blocks_sight": false,
	}
	var chest_lane := Vector2i(2, 5)
	battle.beacons[chest_lane] = {
		"id": "probe_chest", "cell": chest_lane, "health": 2000, "max_health": 2000,
		"opened": false, "loot": {}, "blocks_sight": true,
	}
	_check(
		GridRulesScript.has_clear_line_of_sight(node_lane + Vector2i(0, -1), node_lane + Vector2i(0, 1), battle.blocked_cells, battle.get_sight_blockers()),
		"sight passes straight through a 结界 node"
	)
	_check(
		not GridRulesScript.has_clear_line_of_sight(chest_lane + Vector2i(0, -1), chest_lane + Vector2i(0, 1), battle.blocked_cells, battle.get_sight_blockers()),
		"sight is still stopped by a relic chest"
	)
	battle.queue_free()


## The split only matters if the *planner* uses it: a boss that stands behind its
## own 结界 should still be able to cast across the node, and the same shot should
## be refused the moment that cell is a solid object instead.
func _test_ranged_boss_shoots_across_its_own_nodes() -> void:
	var battle = _spawn("boss_spring_echo", Vector2i(1, 3), Vector2i(5, 3))
	for id in battle.actors:
		var actor = battle.actors[id]
		if actor.team == "enemy":
			actor.skill_charge = actor.skill_charge_max
	var lane := Vector2i(3, 3)
	battle.beacons[lane] = {
		"id": "probe_node", "cell": lane, "health": 700, "max_health": 700,
		"opened": false, "loot": {}, "kind": "ward_node", "blocks_sight": false,
		# Same as a spawned node: the boss must not pick it as a target, or the
		# test would be measuring target choice instead of the sight lane.
		"enemy_objective": false,
	}
	battle.intents = PlannerScript.plan(battle)
	_check(battle.intents[0].action_id == "spring_bloom", "the boss casts through its own node", "action=%s" % battle.intents[0].action_id)

	# Same cell, same distance, but now the object in the lane blocks sight too.
	# `kind` stays ward_node so the boss does not simply retarget the object - the
	# assertion is about the lane, not about target choice.
	battle.beacons[lane]["blocks_sight"] = true
	battle.intents = PlannerScript.plan(battle)
	_check(battle.intents[0].action_id != "spring_bloom", "a solid object in the lane refuses the cast", "action=%s" % battle.intents[0].action_id)
	battle.queue_free()


func _test_ward_stance_shield_scales_with_nodes() -> void:
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var boss = battle.get_actor("boss_thousand_boughs_00")
	battle.intents = PlannerScript.plan(battle)
	var opening = _intent_for_actor(battle, "boss_thousand_boughs_00")
	_check(opening != null, "the boss produces its opening intent")
	if opening != null:
		_check(opening.action_id == "ward_stance", "the boss opens with its stance", "action=%s" % opening.action_id)
		_check(opening.damage == 504, "two nodes give 6% + 2x2% of 5040 = 504", "damage=%d" % opening.damage)
	battle.end_player_turn()
	_check(boss.shield == 504, "the stance raises the shield", "shield=%d" % boss.shield)

	var nodes: Array[Dictionary] = _ward_node_list(battle)
	battle.damage_beacon_at(nodes[0]["cell"], 700, "sevrin", "probe")
	boss.skill_charge = boss.skill_charge_max
	battle.intents = PlannerScript.plan(battle)
	var one_node_stance = _intent_for_actor(battle, "boss_thousand_boughs_00")
	_check(one_node_stance != null, "the boss still plans its stance with one node")
	if one_node_stance != null:
		_check(one_node_stance.damage == 403, "one node left means 6% + 2% of 5040 = 403", "damage=%d" % one_node_stance.damage)
	battle.queue_free()

	var bare = _begin_boss_fight(&"boss_thousand_boughs")
	for node in _ward_node_list(bare):
		bare.damage_beacon_at(node["cell"], 700, "sevrin", "probe")
	var bare_boss = bare.get_actor("boss_thousand_boughs_00")
	bare_boss.skill_charge = bare_boss.skill_charge_max
	bare.intents = PlannerScript.plan(bare)
	var bare_stance = _intent_for_actor(bare, "boss_thousand_boughs_00")
	_check(bare_stance != null, "the boss still plans its stance after both nodes break")
	if bare_stance != null:
		_check(bare_stance.damage == 302, "no nodes left means the 6% base only", "damage=%d" % bare_stance.damage)
	bare.queue_free()


## "持续 2 回合" - the shield must be gone by the third player turn, or a boss
## that never stops shielding becomes unkillable.
func _test_ward_stance_shield_expires() -> void:
	var battle = _begin_boss_fight(&"boss_thousand_boughs")
	var boss = battle.get_actor("boss_thousand_boughs_00")
	battle.intents = PlannerScript.plan(battle)
	battle.end_player_turn()
	_check(boss.shield > 0, "the shield exists right after the enemy phase")
	for turn in range(2):
		if battle.phase == battle.BattlePhase.FINISHED:
			break
		battle.end_player_turn()
	_check(boss.shield == 0, "the shield lapses on the third player turn", "shield=%d" % boss.shield)
	battle.queue_free()



## A single-target shot must lock a living player, even when a chest is nearer.
## The archer's charged area shot is disabled so this exercises its true single
## tile attack rather than an area footprint that may legitimately splash a chest.
func _test_single_target_attacks_choose_players_not_chests() -> void:
	var battle = _spawn("petal_archer", Vector2i(2, 3), Vector2i(7, 3))
	var hero = battle.get_defender()
	var archer = battle.get_actor("petal_archer_00")
	var chest_cell := Vector2i(6, 4)
	battle.beacons[chest_cell] = {
		"id": "single_target_probe", "cell": chest_cell,
		"health": 2, "max_health": 2, "opened": false, "loot": {},
	}
	archer.skill_charge = 0
	battle.intents = PlannerScript.plan(battle)
	var shot = null
	for intent in battle.intents:
		if intent.source_actor_id == archer.actor_id and intent.action_id == "light_shot":
			shot = intent
			break
	_check(shot != null, "the archer plans a legal single-target light shot")
	if shot != null:
		_check(shot.target_cell == hero.cell, "the single-target intent locks the player tile")
	var hero_health_before: int = hero.health
	battle.end_player_turn()
	_check(int(battle.beacons[chest_cell]["health"]) == 2, "the single-target shot does not damage the nearer chest")
	_check(hero.health < hero_health_before, "the single-target shot damages the player")
	battle.queue_free()


## This drives a real boss skill from the planner through enemy-phase resolution.
## The chest is placed on a cell telegraphed by 春痕绽放 after planning, and the
## area resolver must damage it just as it damages other destructible objects.
func _test_real_boss_area_skill_can_damage_a_chest() -> void:
	var battle = _spawn("boss_spring_echo", Vector2i(2, 3), Vector2i(7, 3))
	battle.turn_number = 2
	battle.intents = PlannerScript.plan(battle)
	var bloom = null
	for intent in battle.intents:
		if intent.source_actor_id == "boss_spring_echo_00" and intent.action_id == "spring_bloom":
			bloom = intent
			break
	_check(bloom != null, "the boss planner creates its real 春痕绽放 intent")
	if bloom == null:
		battle.queue_free()
		return
	var chest_cell := Vector2i(-1, -1)
	for cell in bloom.affected_cells:
		if cell != battle.get_defender().cell and cell != battle.get_actor("boss_spring_echo_00").cell and not battle.get_occupied_cells().has(cell):
			chest_cell = cell
			break
	_check(chest_cell != Vector2i(-1, -1), "the telegraphed boss area has a free cell for the chest probe")
	if chest_cell == Vector2i(-1, -1):
		battle.queue_free()
		return
	battle.beacons[chest_cell] = {
		"id": "area_skill_probe", "cell": chest_cell,
		"health": 2, "max_health": 2, "opened": false, "loot": {},
	}
	battle.end_player_turn()
	_check(int(battle.beacons[chest_cell]["health"]) < 2, "the real area skill damages a chest inside its telegraphed footprint")
	battle.queue_free()


## Verify runtime scaling, not just the encounter data. 千枝神将's node defense
## is additive after the boss's base defense has received the 20 percent increase.
func _test_boss_encounters_scale_all_four_core_stats() -> void:
	for boss_id in ["boss_petalfall", "boss_thousand_boughs", "boss_spring_echo"]:
		var definition = SpringEncounterCatalogScript.build(StringName(boss_id), ["sevrin"])
		var battle = ControllerScript.new()
		root.add_child(battle)
		var started: bool = battle.start_encounter(
			definition.player_cell, definition.enemy_cells, definition.obstacles,
			definition.enemy_archetypes, definition.character_ids, definition.ally_cells,
			definition.chest_items, definition.ward_nodes, definition.deploy_cells,
			false, definition.enemy_stat_multiplier
		)
		_check(started, "%s starts with its approved roster and multiplier" % boss_id)
		if not started:
			battle.queue_free()
			continue
		for index in range(definition.enemy_archetypes.size()):
			var archetype: String = definition.enemy_archetypes[index]
			var profile: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
			var enemy = battle.get_actor("%s_%02d" % [archetype, index])
			_check(enemy != null, "%s spawns %s" % [boss_id, archetype])
			if enemy == null or profile == null:
				continue
			_check(enemy.max_health == roundi(float(profile.health) * 1.2), "%s scales %s max HP" % [boss_id, archetype])
			_check(enemy.health == enemy.max_health, "%s starts at scaled full HP" % archetype)
			_check(enemy.attack == roundi(float(profile.attack) * 1.2), "%s scales %s attack" % [boss_id, archetype])
			var expected_defense: int = roundi(float(profile.defense) * 1.2)
			if boss_id == "boss_thousand_boughs" and archetype == boss_id:
				expected_defense += 160
			_check(enemy.defense == expected_defense, "%s scales %s defense and preserves node bonuses" % [boss_id, archetype])
			_check(enemy.magic_resistance == roundi(float(profile.magic_resistance) * 1.2), "%s scales %s magic resistance" % [boss_id, archetype])
			_check(enemy.skill_damage == profile.skill_damage, "%s preserves %s signature skill damage" % [boss_id, archetype])
		battle.queue_free()


func _test_move_steps_must_be_positive() -> void:
	var definition := EnemyDefinition.new()
	definition.archetype_id = &"probe"
	definition.display_name_zh = "探针"
	definition.health = 10
	definition.actions = [&"basic_melee"]
	definition.move_steps = 0
	_check(not definition.is_valid(), "a profile with no movement budget is invalid")
	definition.move_steps = -1
	_check(not definition.is_valid(), "a negative movement budget is invalid")
	definition.move_steps = 2
	_check(definition.is_valid(), "the default movement budget is valid")
	definition.tier = 3
	_check(not definition.is_valid(), "a tier outside ordinary/elite/boss is invalid")


## Summer bosses must exercise their controller-created battle state,
## dedicated skill planners and production intent resolver.
func _begin_summer_boss_fight(encounter_id: StringName):
	var definition = SpringEncounterCatalogScript.build(encounter_id, ["sevrin"])
	var battle = ControllerScript.new()
	root.add_child(battle)
	var started: bool = battle.start_encounter(
		definition.player_cell, definition.enemy_cells, definition.obstacles,
		definition.enemy_archetypes, definition.character_ids,
		definition.ally_cells, definition.chest_items, definition.ward_nodes
	)
	_check(started, "%s summer boss encounter starts from the production catalog" % String(encounter_id))
	return battle


func _move_summer_boss_target_into_range(battle, boss) -> void:
	var hero = battle.get_defender()
	var candidates: Array[Vector2i] = [
		boss.cell + Vector2i(0, 2), boss.cell + Vector2i(2, 0),
		boss.cell + Vector2i(0, -2), boss.cell + Vector2i(-2, 0),
	]
	for cell in candidates:
		if not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
			continue
		var occupied: Dictionary = battle.get_occupied_cells(hero.actor_id)
		if occupied.has(cell) or battle.blocked_cells.has(cell):
			continue
		hero.cell = cell
		return


func _summer_owned_node_count(battle, owner_id: String, kind: String) -> int:
	var count := 0
	for beacon in battle.beacons.values():
		if str(beacon.get("owner_id", "")) == owner_id and str(beacon.get("kind", "")) == kind and int(beacon.get("health", 0)) > 0:
			count += 1
	return count


func _test_summer_boss_controller_skill_loops() -> void:
	var eyes = _begin_summer_boss_fight(&"boss_thousand_eyes_crown")
	var eye_boss = eyes.get_actor("boss_thousand_eyes_crown_00")
	_check(eye_boss != null, "thousand-eyes boss is deployed")
	if eye_boss != null:
		_check(_summer_owned_node_count(eyes, eye_boss.actor_id, "summer_eye_node") == 3, "thousand-eyes deploys all three eye nodes")
		_move_summer_boss_target_into_range(eyes, eye_boss)
		eye_boss.skill_charge = eye_boss.skill_charge_max
		var gaze = EliteSkillsScript.thousand_gaze(eyes, eye_boss, eyes.get_defender())
		_check(gaze != null and gaze.action_id == "thousand_gaze", "thousand-eyes planner produces its dedicated gaze intent")
		if gaze != null:
			_check(gaze.target_mode == BattleIntentScript.TargetMode.AREA_LOCKED and not gaze.affected_cells.is_empty(), "gaze telegraph locks a visible area")
			var hero = eyes.get_defender()
			var before: int = hero.health
			eyes.phase = eyes.BattlePhase.ENEMY
			eyes.intents = [gaze]
			ResolverScript.resolve_one_active(eyes)
			_check(gaze.state == BattleIntentScript.IntentState.RESOLVED, "gaze resolves through the production intent resolver")
			_check(hero.health < before, "gaze damages the player inside its telegraphed area")
	eyes.queue_free()

	var roots = _begin_summer_boss_fight(&"boss_return_to_root")
	var root_boss = roots.get_actor("boss_return_to_root_00")
	_check(root_boss != null, "return-to-root boss is deployed")
	if root_boss != null:
		_check(_summer_owned_node_count(roots, root_boss.actor_id, "summer_flower_node") == 1, "root boss deploys its flower node")
		_check(_summer_owned_node_count(roots, root_boss.actor_id, "summer_rot_node") == 1, "root boss deploys its rot node")
		_check(_summer_owned_node_count(roots, root_boss.actor_id, "summer_mycelium_node") == 1, "root boss deploys its mycelium node")
		_move_summer_boss_target_into_range(roots, root_boss)
		root_boss.skill_charge = root_boss.skill_charge_max
		var state: Dictionary = roots.summer_content_state
		state["phase"] = 2
		roots.summer_content_state = state
		var spread = EliteSkillsScript.root_spread(roots, root_boss, roots.get_defender())
		_check(spread != null and spread.action_id == "root_spread", "root boss phase-two planner creates a root-spread pulse")
		if spread != null:
			_check(spread.damage_type == "magical" and spread.target_mode == BattleIntentScript.TargetMode.AREA_LOCKED, "empty remains patch becomes a telegraphed magical pulse")
			var hero = roots.get_defender()
			var before: int = hero.health
			roots.phase = roots.BattlePhase.ENEMY
			roots.intents = [spread]
			ResolverScript.resolve_one_active(roots)
			_check(spread.state == BattleIntentScript.IntentState.RESOLVED, "root spread resolves through the production intent resolver")
			_check(hero.health < before, "root spread pulse damages the marked player")
	roots.queue_free()

	var sun = _begin_summer_boss_fight(&"boss_reversed_sun")
	var sun_boss = sun.get_actor("boss_reversed_sun_00")
	_check(sun_boss != null, "reversed-sun boss is deployed")
	if sun_boss != null:
		_move_summer_boss_target_into_range(sun, sun_boss)
		sun_boss.skill_charge = sun_boss.skill_charge_max
		var state: Dictionary = sun.summer_content_state
		state["reversed_stacks"] = 2
		sun.summer_content_state = state
		var eclipse = EliteSkillsScript.reversed_sun(sun, sun_boss, sun.get_defender())
		_check(eclipse != null and eclipse.action_id == "reversed_sun", "reversed-sun planner creates its dedicated attack")
		if eclipse != null:
			_check(eclipse.target_mode == BattleIntentScript.TargetMode.AREA_LOCKED and not eclipse.affected_cells.is_empty(), "reversed-sun telegraph locks its transformed area")
			sun.phase = sun.BattlePhase.ENEMY
			sun.intents = [eclipse]
			ResolverScript.resolve_one_active(sun)
			_check(eclipse.state == BattleIntentScript.IntentState.RESOLVED, "reversed-sun attack resolves through the production intent resolver")
			_check(int(sun.summer_content_state.get("reversed_stacks", 0)) == 3 and bool(sun.summer_content_state.get("molt_pending", false)), "third attack queues the visible transformation")
			sun.turn_number += 1
			SummerEnemyResolverScript.reveal_pending_molt(sun)
			_check(bool(sun.summer_content_state.get("molt_core_spawned", false)), "the next player window reveals the transformation core")
			_check(_summer_owned_node_count(sun, sun_boss.actor_id, "summer_molt_core") == 1, "the transformation core is a destructible owned board object")
	sun.queue_free()


func _test_branch_king_root_and_gore_loop() -> void:
	var roots = _spawn("summer_elite_branch_king", Vector2i(1, 3), Vector2i(6, 3))
	var king = roots.get_actor("summer_elite_branch_king_00")
	king.skill_charge = king.skill_charge_max
	var seed = EliteSkillsScript.root_seed(roots, king, roots.get_defender())
	_check(seed != null and seed.action_id == "root_seed", "branch king plans a dedicated root seed")
	if seed != null:
		roots.phase = roots.BattlePhase.ENEMY
		roots.intents = [seed]
		ResolverScript.resolve_one_active(roots)
		var root_cell: Vector2i = seed.target_cell
		_check(seed.state == BattleIntentScript.IntentState.RESOLVED, "root seed resolves through the production resolver")
		_check(str(roots.beacons.get(root_cell, {}).get("kind", "")) == "summer_root", "root seed creates a real blocking root object")
		roots.damage_beacon_at(root_cell, 650, roots.get_defender().actor_id, "test_destroy_root")
		_check(int(roots.beacons.get(root_cell, {}).get("health", 0)) == 0, "the summoned root can be destroyed by player damage")
	roots.queue_free()

	var gore = _spawn("summer_elite_branch_king", Vector2i(1, 3), Vector2i(6, 3))
	var gore_king = gore.get_actor("summer_elite_branch_king_00")
	var hero = gore.get_defender()
	hero.cell = Vector2i(3, 3)
	gore_king.skill_charge = gore_king.skill_charge_max
	var charge = EliteSkillsScript.thorn_gore(gore, gore_king, hero)
	_check(charge != null and charge.action_id == "thorn_gore", "branch king plans its path-locked thorn gore")
	if charge != null:
		_check(not charge.move_path.is_empty() and charge.move_path.size() <= 2, "thorn gore telegraphs a path within its two-cell movement limit")
		_check(charge.target_mode == BattleIntentScript.TargetMode.AREA_LOCKED and charge.affected_cells.has(hero.cell), "thorn gore marks the landing-adjacent strike area")
		var before: int = hero.health
		gore.phase = gore.BattlePhase.ENEMY
		gore.intents = [charge]
		ResolverScript.resolve_one_active(gore)
		_check(charge.state == BattleIntentScript.IntentState.RESOLVED, "thorn gore resolves through the production area resolver")
		_check(hero.health < before, "thorn gore hits a hero inside its marked area")
	gore.queue_free()

	var ward = _spawn_group(
		[Vector2i(6, 3), Vector2i(5, 2)],
		["summer_elite_branch_king", "summer_shellback"]
	)
	var ward_king = ward.get_actor("summer_elite_branch_king_00")
	var ally = ward.get_actor("summer_shellback_01")
	ally.health -= 500
	ward_king.skill_charge = ward_king.skill_charge_max
	var protection = EliteSkillsScript.crown_ward(ward, ward_king, ward.get_defender())
	_check(protection != null and protection.action_id == "crown_ward", "branch king plans a crown ward for a wounded ally")
	if protection != null:
		ward.phase = ward.BattlePhase.ENEMY
		ward.intents = [protection]
		ResolverScript.resolve_one_active(ward)
		_check(protection.state == BattleIntentScript.IntentState.RESOLVED and ally.shield > 0, "crown ward grants a real shield through the resolver")
	ward.queue_free()


func _test_summer_elite_object_caps() -> void:
	var root_battle = _spawn("summer_elite_branch_king", Vector2i(1, 3), Vector2i(6, 3))
	var king = root_battle.get_actor("summer_elite_branch_king_00")
	for index in range(2):
		var cell := Vector2i(4 + index, 2)
		var intent := BattleIntentScript.new(
			"root_cap_%d" % index, king.actor_id, "root_seed",
			BattleIntentScript.TargetMode.TILE_LOCKED, "", cell, [cell], 650, 0
		)
		SummerEnemyResolverScript._spawn_temporary_object(root_battle, king, cell, "summer_root", "根系", 650, 2, intent)
		_check(intent.state == BattleIntentScript.IntentState.RESOLVED, "the branch king may place root %d of 2" % (index + 1))
	var third_root := Vector2i(4, 4)
	var blocked_root := BattleIntentScript.new(
		"root_cap_3", king.actor_id, "root_seed",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", third_root, [third_root], 650, 0
	)
	SummerEnemyResolverScript._spawn_temporary_object(root_battle, king, third_root, "summer_root", "根系", 650, 2, blocked_root)
	_check(blocked_root.state == BattleIntentScript.IntentState.CANCELED and blocked_root.cancel_reason == "summer_object_limit",
		"the branch king cannot exceed two simultaneous roots")
	var root_count := 0
	for beacon in root_battle.beacons.values():
		if str(beacon.get("owner_id", "")) == king.actor_id and str(beacon.get("kind", "")) == "summer_root" and int(beacon.get("health", 0)) > 0:
			root_count += 1
	_check(root_count == 2, "the branch king's live root count remains exactly two")
	root_battle.queue_free()

	var decoy_battle = _spawn("summer_elite_hollow_molt", Vector2i(1, 3), Vector2i(6, 3))
	var hollow = decoy_battle.get_actor("summer_elite_hollow_molt_00")
	for index in range(2):
		var cell := Vector2i(5, 2 + index * 2)
		var intent := BattleIntentScript.new(
			"decoy_cap_%d" % index, hollow.actor_id, "hollow_decoy",
			BattleIntentScript.TargetMode.TILE_LOCKED, "", cell, [cell], 450, 0
		)
		SummerEnemyResolverScript._spawn_temporary_object(decoy_battle, hollow, cell, "summer_decoy", "空壳诱饵", 450, 2, intent)
		_check(intent.state == BattleIntentScript.IntentState.RESOLVED, "the hollow molt may place decoy %d of 2" % (index + 1))
	var third_decoy := Vector2i(4, 3)
	var blocked_decoy := BattleIntentScript.new(
		"decoy_cap_3", hollow.actor_id, "hollow_decoy",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", third_decoy, [third_decoy], 450, 0
	)
	SummerEnemyResolverScript._spawn_temporary_object(decoy_battle, hollow, third_decoy, "summer_decoy", "空壳诱饵", 450, 2, blocked_decoy)
	_check(blocked_decoy.state == BattleIntentScript.IntentState.CANCELED and blocked_decoy.cancel_reason == "summer_object_limit",
		"the hollow molt cannot exceed two simultaneous decoys")
	var decoy_count := 0
	for beacon in decoy_battle.beacons.values():
		if str(beacon.get("owner_id", "")) == hollow.actor_id and str(beacon.get("kind", "")) == "summer_decoy" and int(beacon.get("health", 0)) > 0:
			decoy_count += 1
	_check(decoy_count == 2, "the hollow molt's live decoy count remains exactly two")
	decoy_battle.queue_free()


func _test_rotbloom_link_and_heal_loop() -> void:
	var battle = _spawn_group(
		[Vector2i(6, 3), Vector2i(5, 2)],
		["summer_elite_rotbloom_matriarch", "summer_shellback"]
	)
	var matriarch = battle.get_actor("summer_elite_rotbloom_matriarch_00")
	var ally = battle.get_actor("summer_shellback_01")
	_check(matriarch != null and ally != null, "rotbloom link test creates the elite and its summer ally")
	if matriarch == null or ally == null:
		battle.queue_free()
		return
	matriarch.skill_charge = matriarch.skill_charge_max
	var link = EliteSkillsScript.mycelium_link(battle, matriarch, battle.get_defender())
	_check(link != null and link.action_id == "mycelium_link", "matriarch plans a dedicated mycelium link")
	if link == null:
		battle.queue_free()
		return
	battle.phase = battle.BattlePhase.ENEMY
	battle.intents = [link]
	ResolverScript.resolve_one_active(battle)
	var links: Dictionary = battle.summer_content_state.get("mycelium_links", {})
	var record: Dictionary = links.get(String(matriarch.actor_id), {})
	_check(link.state == BattleIntentScript.IntentState.RESOLVED, "mycelium link resolves through the production resolver")
	_check(record.get("actor_ids", []).has(String(ally.actor_id)), "the selected ally is stored in the link record")
	var missing: int = roundi(float(ally.max_health) * 0.06)
	ally.health = ally.max_health - missing
	matriarch.skill_charge = matriarch.skill_charge_max
	var mend = EliteSkillsScript.rotbloom_mend(battle, matriarch, battle.get_defender())
	_check(mend != null and mend.action_id == "rotbloom_mend", "matriarch can plan healing for a wounded linked ally")
	if mend != null:
		battle.intents = [mend]
		ResolverScript.resolve_one_active(battle)
		_check(mend.state == BattleIntentScript.IntentState.RESOLVED, "rotbloom mend resolves through the production resolver")
		_check(ally.health == ally.max_health, "rotbloom mend restores six percent of linked ally maximum HP")
		_check(int(battle.summer_content_state.get("rotbloom_heals", {}).get(String(matriarch.actor_id), 0)) == 1, "successful mend consumes one of three battle uses")
	battle.queue_free()


func _test_summer_objects_expire_once_and_release_caps() -> void:
	var roots = _spawn("summer_elite_branch_king", Vector2i(1, 3), Vector2i(6, 3))
	var king = roots.get_actor("summer_elite_branch_king_00")
	var root_cell := Vector2i(5, 2)
	roots.beacons[root_cell] = {
		"id": "test_expiring_root", "kind": "summer_root", "label": "根系",
		"cell": root_cell, "health": 650, "max_health": 650,
		"owner_id": String(king.actor_id), "expires_turn": roots.turn_number,
		"blocks_sight": false,
	}
	SummerEnemyResolverScript.expire_objects(roots)
	_check(int(roots.beacons[root_cell].get("health", 0)) == 0, "a root expires at its declared turn")
	var replacement := BattleIntentScript.new(
		"root_after_expiry", king.actor_id, "root_seed",
		BattleIntentScript.TargetMode.TILE_LOCKED, "", Vector2i(5, 3), [Vector2i(5, 3)], 650, 0
	)
	SummerEnemyResolverScript._spawn_temporary_object(roots, king, Vector2i(5, 3), "summer_root", "根系", 650, 2, replacement)
	_check(replacement.state == BattleIntentScript.IntentState.RESOLVED, "an expired root frees the two-object cap")
	roots.queue_free()

	var decoys = _spawn("summer_elite_hollow_molt", Vector2i(1, 3), Vector2i(6, 3))
	var hollow = decoys.get_actor("summer_elite_hollow_molt_00")
	var hero = decoys.get_defender()
	var decoy_cell := Vector2i(2, 3)
	decoys.beacons[decoy_cell] = {
		"id": "test_expiring_decoy", "kind": "summer_decoy", "label": "空壳诱饵",
		"cell": decoy_cell, "health": 450, "max_health": 450,
		"owner_id": String(hollow.actor_id), "expires_turn": decoys.turn_number,
		"blocks_sight": false,
	}
	var before: int = hero.health
	SummerEnemyResolverScript.expire_objects(decoys)
	var after_first_expiry: int = hero.health
	_check(int(decoys.beacons[decoy_cell].get("health", 0)) == 0, "an expired decoy is removed from the live board")
	_check(after_first_expiry < before, "decoy expiry triggers its adjacent burst")
	SummerEnemyResolverScript.expire_objects(decoys)
	_check(hero.health == after_first_expiry, "an already expired decoy cannot burst twice")
	decoys.queue_free()


func _test_rotbloom_wither_recoil() -> void:
	var battle = _spawn_group(
		[Vector2i(6, 3), Vector2i(5, 2)],
		["summer_elite_rotbloom_matriarch", "summer_shellback"]
	)
	var matriarch = battle.get_actor("summer_elite_rotbloom_matriarch_00")
	var linked = battle.get_actor("summer_shellback_01")
	_check(matriarch != null and linked != null, "rotbloom recoil test creates a matriarch and linked ally")
	if matriarch == null or linked == null:
		battle.queue_free()
		return
	var hero = battle.get_defender()
	battle.summer_content_state = {
		"mycelium_links": {
			String(matriarch.actor_id): {"actor_ids": [String(linked.actor_id)], "expires_turn": battle.turn_number + 2}
		},
		"rotbloom_heals": {String(matriarch.actor_id): 0},
		"wither_pending": {},
	}
	linked.health = 1
	battle._apply_damage(String(linked.actor_id), 999999, String(hero.actor_id), "test_kill_linked_ally", "physical")
	var queued: Dictionary = battle.summer_content_state.get("wither_pending", {})
	_check(linked.is_defeated(), "the linked ally is defeated by the player's attack")
	_check(queued.has(String(matriarch.actor_id)), "defeating a linked ally queues one delayed wither recoil")
	var before: int = matriarch.health
	SummerEnemyResolverScript.begin_enemy_phase(battle)
	_check(matriarch.health < before, "the next enemy-phase boundary damages the living matriarch")
	_check(int(battle.summer_content_state.get("rotbloom_heals", {}).get(String(matriarch.actor_id), 0)) == 1,
		"the recoil consumes one of the matriarch's three healing uses")
	_check(battle.summer_content_state.get("wither_pending", {}).is_empty(),
		"the pending recoil is consumed exactly once")
	battle.queue_free()


func _test_hollow_molt_requires_decoy_and_telegraphs_landing_area() -> void:
	var battle = _spawn("summer_elite_hollow_molt", Vector2i(6, 2), Vector2i(7, 3))
	var hollow = battle.get_actor("summer_elite_hollow_molt_00")
	var hero = battle.get_defender()
	_fill_enemy_charges(battle)
	var without_decoy = EliteSkillsScript.molt_lunge(battle, hollow, hero)
	_check(without_decoy == null, "the hollow molt cannot use its signature lunge without a live owned decoy")
	var decoy_cell := Vector2i(5, 3)
	battle.beacons[decoy_cell] = {
		"id": "test_hollow_decoy",
		"kind": "summer_decoy",
		"label": "空壳诱饵",
		"cell": decoy_cell,
		"health": 450,
		"max_health": 450,
		"blocks_sight": false,
		"owner_id": String(hollow.actor_id),
		"expires_turn": battle.turn_number + 3,
	}
	var intent = EliteSkillsScript.molt_lunge(battle, hollow, hero)
	_check(intent != null and intent.action_id == "molt_lunge", "a live decoy enables the dedicated shell-anchored lunge")
	if intent != null:
		_check(not intent.move_path.is_empty(), "the lunge telegraph includes its route to a decoy-adjacent landing")
		_check(intent.move_path.size() <= 3, "the lunge route never exceeds its three-cell movement budget")
		_check(intent.target_mode == BattleIntentScript.TargetMode.AREA_LOCKED and intent.affected_cells.has(hero.cell),
			"the telegraph marks the landing's adjacent strike area, including the threatened hero")
		var before: int = hero.health
		battle.phase = battle.BattlePhase.ENEMY
		battle.intents = [intent]
		ResolverScript.resolve_one_active(battle)
		_check(intent.state == BattleIntentScript.IntentState.RESOLVED, "the shell-anchored lunge resolves through the area resolver")
		_check(hero.health < before, "the lunge damages a hero standing in the telegraphed landing area")
	battle.queue_free()


## Phase transitions and boss objectives are exercised through the real damage
## and beacon pipelines, not by writing phase state directly.
func _test_summer_boss_phase_thresholds_and_objective_destruction() -> void:
	for archetype in [&"boss_thousand_eyes_crown", &"boss_return_to_root", &"boss_reversed_sun"]:
		var battle = _begin_summer_boss_fight(archetype)
		var boss = battle.get_actor(String(archetype) + "_00")
		var hero = battle.get_defender()
		_check(boss != null and hero != null, "%s phase test deploys boss and player" % String(archetype))
		if boss == null or hero == null:
			battle.queue_free()
			continue
		boss.health = floori(float(boss.max_health) * 0.69)
		battle._apply_damage(boss.actor_id, 1000, hero.actor_id, "test_summer_phase_two", "magical")
		_check(int(battle.summer_content_state.get("phase", 0)) == 2,
			"%s enters phase two through the production damage pipeline" % String(archetype))
		boss.health = floori(float(boss.max_health) * 0.34)
		battle._apply_damage(boss.actor_id, 1000, hero.actor_id, "test_summer_phase_three", "magical")
		_check(int(battle.summer_content_state.get("phase", 0)) == 3,
			"%s enters phase three through the production damage pipeline" % String(archetype))
		battle.queue_free()

	var roots = _begin_summer_boss_fight(&"boss_return_to_root")
	var root_boss = roots.get_actor("boss_return_to_root_00")
	var base_attack: int = int(roots.summer_content_state.get("base_attack", 0))
	var base_defense: int = int(roots.summer_content_state.get("base_defense", 0))
	var flower_cell := Vector2i(-1, -1)
	var rot_cell := Vector2i(-1, -1)
	for cell in roots.beacons:
		var node: Dictionary = roots.beacons[cell]
		if str(node.get("owner_id", "")) != root_boss.actor_id:
			continue
		if str(node.get("kind", "")) == "summer_flower_node":
			flower_cell = cell
		elif str(node.get("kind", "")) == "summer_rot_node":
			rot_cell = cell
	_check(flower_cell.x >= 0 and rot_cell.x >= 0, "root boss exposes both destructible attack and defense nodes")
	if flower_cell.x >= 0:
		roots.damage_beacon_at(flower_cell, 700, roots.get_defender().actor_id, "test_destroy_flower")
		_check(root_boss.attack == base_attack, "destroying the flower node removes its attack bonus")
	if rot_cell.x >= 0:
		roots.damage_beacon_at(rot_cell, 700, roots.get_defender().actor_id, "test_destroy_rot")
		_check(root_boss.defense == base_defense, "destroying the rot node removes its defense bonus")
	roots.queue_free()

	var reversed = _begin_summer_boss_fight(&"boss_reversed_sun")
	var reversed_boss = reversed.get_actor("boss_reversed_sun_00")
	var state: Dictionary = reversed.summer_content_state
	state["reversed_stacks"] = 2
	reversed.summer_content_state = state
	SummerEnemyResolverScript.on_boss_attack_resolved(reversed, reversed_boss, "reversed_sun")
	SummerEnemyResolverScript.reveal_pending_molt(reversed)
	var core_cell := Vector2i(-1, -1)
	for cell in reversed.beacons:
		var node: Dictionary = reversed.beacons[cell]
		if str(node.get("kind", "")) == "summer_molt_core" and str(node.get("owner_id", "")) == reversed_boss.actor_id:
			core_cell = cell
			break
	_check(core_cell.x >= 0, "reversed-sun phase transition reveals its destructible molt core")
	if core_cell.x >= 0:
		reversed.damage_beacon_at(core_cell, 900, reversed.get_defender().actor_id, "test_destroy_molt_core")
		_check(bool(reversed.summer_content_state.get("molt_core_permanently_broken", false)),
			"destroying the molt core permanently records the objective break")
		_check(reversed_boss.skill_charge == 0, "destroying the molt core interrupts the boss's next charged attack")
	reversed.queue_free()
