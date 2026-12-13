class_name MushroomBossRuntime
extends RefCounted

## Encounter-local rules for 天才少蘑. This module is deliberately isolated from
## TacticalPressure: this boss has its own five-spore phase transition.
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const EnemyActorFactoryScript = preload("res://scripts/battle/enemy_actor_factory.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

const BOSS_ARCHETYPE: String = "mushroom_boss"
const SPORE_ARCHETYPE: String = "mushroom_spore"
const BOSS_HEALTH: int = 5200
const BOSS_DEFENSE: int = 1200
const BOSS_MAGIC_RESISTANCE: int = 500
const SPORE_HEALTH: int = 650
const SPORE_DEFENSE: int = 80
const SPORE_MAGIC_RESISTANCE: int = 50
const SPORE_MAX_HEALTH_LOSS_PERCENT: int = 5
const SPORE_BOSS_HEAL_PERCENT: int = 10
const SPORE_DEFENSE_GROWTH: int = 120
const MAX_SPORES: int = 5
const BOSS_FOOTPRINT: Vector2i = Vector2i(3, 3)

const SPAWN_RING: Array[Vector2i] = [
	Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2),
	Vector2i(2, -2), Vector2i(2, -1), Vector2i(2, 0), Vector2i(2, 1),
	Vector2i(2, 2), Vector2i(1, 2), Vector2i(0, 2), Vector2i(-1, 2),
	Vector2i(-2, 2), Vector2i(-2, 1), Vector2i(-2, 0), Vector2i(-2, -1),
]


static func is_boss(actor) -> bool:
	return actor != null and String(actor.archetype) == BOSS_ARCHETYPE


static func is_spore(actor) -> bool:
	return actor != null and String(actor.archetype) == SPORE_ARCHETYPE


static func configure(battle, boss_actor_id: String) -> bool:
	var boss = battle.actors.get(boss_actor_id)
	if not is_boss(boss):
		return false
	boss.footprint_size = BOSS_FOOTPRINT
	boss.mushroom_spore_index = 0
	boss.mushroom_resolved = false
	boss.mushroom_skill_cycle = 0
	var base_maxima: Dictionary = {}
	var initial_spore_ids: Array[String] = []
	for actor in battle.actors.values():
		if actor.team == "player":
			base_maxima[String(actor.actor_id)] = actor.max_health
		elif is_spore(actor):
			actor.mushroom_spore_index = 0
			actor.mushroom_boss_id = boss_actor_id
			actor.mushroom_resolved = false
			actor.skill_charge = 0
			actor.skill_charge_max = 0
			actor.melee_tolerance = 0
			actor.melee_tolerance_max = 0
			initial_spore_ids.append(String(actor.actor_id))
	battle.mushroom_boss_state = {
		"boss_id": boss_actor_id,
		"spawned": 0,
		"resolved": 0,
		"defeated": 0,
		"stage": 1,
		"spore_ids": [],
		"initial_spore_ids": initial_spore_ids,
		"base_max_health": base_maxima,
		"canceled": false,
		"defense_growth": maxi(1, roundi(float(boss.defense) * 0.10)),
	}
	return true


static func plan_actor(battle, enemy, target):
	if not is_boss(enemy) and not is_spore(enemy):
		return null
	if battle.mushroom_boss_state.is_empty() or bool(battle.mushroom_boss_state.get("canceled", false)):
		return null
	if is_spore(enemy):
		if enemy.mushroom_resolved or not enemy.is_alive():
			return null
		if target == null or not target.is_alive():
			return null
		return BattleIntentScript.new(
			"mushroom_spore_%s_t%d" % [enemy.actor_id, battle.turn_number],
			enemy.actor_id, "mushroom_spore_erosion",
			BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell,
			[target.cell], 0, EnemySkillCatalog.get_skill(&"mushroom_spore_erosion").execution_priority
		)
	var state: Dictionary = battle.mushroom_boss_state
	if int(state.get("stage", 1)) == 1:
		if int(state.get("spawned", 0)) >= MAX_SPORES:
			return null
		var spawn_cell: Vector2i = find_spawn_cell(battle, enemy)
		if spawn_cell == Vector2i(-1, -1):
			return BattleIntentScript.new(
				"mushroom_wait_%d" % battle.turn_number, enemy.actor_id,
				"wait", BattleIntentScript.TargetMode.NONE, "", enemy.cell, [], 0, 99
			)
		return BattleIntentScript.new(
			"mushroom_summon_%d" % (int(state.get("spawned", 0)) + 1),
			enemy.actor_id, "mushroom_summon",
			BattleIntentScript.TargetMode.TILE_LOCKED, "", spawn_cell,
			[spawn_cell], 0, EnemySkillCatalog.get_skill(&"mushroom_summon").execution_priority
		)
	return _plan_final_skill(battle, enemy, _pick_lowest_health_target(battle, target))


static func find_spawn_cell(battle, boss) -> Vector2i:
	var occupied: Dictionary = battle.get_occupied_cells()
	var center: Vector2i = boss.cell
	for offset in SPAWN_RING:
		var cell: Vector2i = center + offset
		if not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
			continue
		if occupied.has(cell) or battle.blocked_cells.has(cell) or _has_live_beacon(battle, cell):
			continue
		return cell
	# If the immediate ring is full, search outward in deterministic distance order.
	for distance in range(3, maxi(battle.grid_size.x, battle.grid_size.y) + 1):
		for y in range(battle.grid_size.y):
			for x in range(battle.grid_size.x):
				var cell := Vector2i(x, y)
				if GridRulesScript.manhattan_distance(center, cell) != distance:
					continue
				if occupied.has(cell) or battle.blocked_cells.has(cell) or _has_live_beacon(battle, cell):
					continue
				return cell
	return Vector2i(-1, -1)


static func _has_live_beacon(battle, cell: Vector2i) -> bool:
	if not battle.beacons.has(cell):
		return false
	return int(battle.beacons[cell].get("health", 0)) > 0


static func _is_spawn_cell_legal(battle, cell: Vector2i) -> bool:
	if not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
		return false
	if battle.blocked_cells.has(cell) or battle.get_occupied_cells().has(cell) or _has_live_beacon(battle, cell):
		return false
	return true


static func spawn_next_spore(battle, boss_actor_id: String, requested_cell: Vector2i) -> bool:
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty() or bool(state.get("canceled", false)):
		return false
	if int(state.get("spawned", 0)) >= MAX_SPORES:
		return false
	var boss = battle.actors.get(boss_actor_id)
	if not is_boss(boss) or not boss.is_alive():
		return false
	var cell: Vector2i = requested_cell
	# Revalidate the telegraphed tile, not the current first-free tile. A previous
	# spore may die during the player turn and free an earlier ring slot; that must
	# not invalidate this already-visible summon location.
	if not _is_spawn_cell_legal(battle, cell):
		return false
	var profile = EnemyCatalogScript.get_definition(SPORE_ARCHETYPE)
	if profile == null:
		push_error("MushroomBossRuntime: missing mushroom_spore EnemyDefinition")
		return false
	var index: int = int(state.get("spawned", 0)) + 1
	var spore_id: String = "mushroom_summoned_spore_%02d" % index
	if battle.actors.has(spore_id):
		return false
	var spore = EnemyActorFactoryScript.create(profile, spore_id, cell, -1, 1.0, battle.attenuation_k)
	spore.mushroom_spore_index = index
	spore.mushroom_boss_id = boss_actor_id
	spore.mushroom_resolved = false
	spore.skill_charge_max = 0
	spore.melee_tolerance_max = 0
	battle.actors[spore_id] = spore
	state["spawned"] = index
	var ids: Array = state.get("spore_ids", [])
	ids.append(spore_id)
	state["spore_ids"] = ids
	battle.mushroom_boss_state = state
	battle._emit_event("mushroom_spore_spawned", boss_actor_id, spore_id,
		"index=%d cell=%s" % [index, str(cell)],
		{"spore_index": index, "cell": cell})
	return true


## CONTRACT: _test_surviving_spore_erosion_and_heal
static func spore_costs(battle, spore, target) -> Dictionary:
	var state: Dictionary = battle.mushroom_boss_state
	var boss = battle.actors.get(String(state.get("boss_id", "")))
	var base: int = maxi(1, int(state.get("base_max_health", {}).get(String(target.actor_id), target.max_health)))
	var erosion := maxi(1, roundi(float(base) * float(SPORE_MAX_HEALTH_LOSS_PERCENT) / 100.0))
	var missing := 0
	var growth := 0
	if boss != null and boss.is_alive():
		missing = maxi(0, boss.max_health - boss.health)
		if spore.mushroom_spore_index > 0:
			growth = spore_defense_gain(state)
	return {
		"loss": mini(erosion, maxi(0, target.max_health - 1)),
		"healing": mini(missing, floori(float(missing) * float(SPORE_BOSS_HEAL_PERCENT) / 100.0)),
		"growth": growth,
	}


static func spore_defense_gain(state: Dictionary) -> int:
	return maxi(1, int(state.get("defense_growth", SPORE_DEFENSE_GROWTH)))


static func resolve_spore_attack(battle, spore, target_actor_id: String) -> bool:
	if not is_spore(spore) or spore.mushroom_resolved or not spore.is_alive():
		return false
	var target = battle.actors.get(target_actor_id)
	if target == null or target.team != "player" or not target.is_alive():
		return false
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty() or bool(state.get("canceled", false)):
		return false
	var base_maxima: Dictionary = state.get("base_max_health", {})
	if not base_maxima.has(target_actor_id):
		base_maxima[target_actor_id] = target.max_health
	var costs := spore_costs(battle, spore, target)
	var actual_loss: int = costs.loss
	target.max_health = maxi(1, target.max_health - actual_loss)
	target.health = mini(target.health, target.max_health)
	state["base_max_health"] = base_maxima
	battle.mushroom_boss_state = state
	battle._emit_event("mushroom_max_health_eroded", spore.actor_id, target_actor_id,
		"spore=%d loss=%d max_health=%d" % [spore.mushroom_spore_index, actual_loss, target.max_health],
		{"applied": actual_loss, "max_health": target.max_health, "spore_index": spore.mushroom_spore_index})

	var boss = battle.actors.get(String(state.get("boss_id", "")))
	var healed: int = 0
	if boss != null and boss.is_alive():
		healed = costs.healing
		if healed > 0:
			boss.health += healed
			battle._emit_event("mushroom_boss_healed", boss.actor_id, boss.actor_id,
				"amount=%d health=%d spore=%d" % [healed, boss.health, spore.mushroom_spore_index],
				{"applied": healed, "health": boss.health})
	spore.mushroom_resolved = true
	if spore.mushroom_spore_index > 0:
		_mark_spore_resolved(battle, spore)
	spore.defeat_without_damage()
	battle._emit_event("mushroom_spore_resolved", spore.actor_id, target_actor_id,
		"result=survived index=%d" % spore.mushroom_spore_index,
		{"spore_index": spore.mushroom_spore_index, "boss_healed": healed})
	if spore.mushroom_spore_index > 0:
		_try_enter_final_stage(battle)
	return true


static func on_spore_defeated(battle, spore) -> void:
	if not is_spore(spore) or spore.mushroom_resolved:
		return
	spore.mushroom_resolved = true
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty() or bool(state.get("canceled", false)):
		return
	if spore.mushroom_spore_index <= 0:
		battle._emit_event("mushroom_initial_spore_defeated", spore.actor_id, String(state.get("boss_id", "")), "not_counted_as_summon")
		return
	var boss = battle.actors.get(String(state.get("boss_id", "")))
	if boss != null and boss.is_alive():
		state["defeated"] = int(state.get("defeated", 0)) + 1
		battle.mushroom_boss_state = state
		var growth := spore_defense_gain(state)
		boss.defense += growth
		battle._emit_event("mushroom_boss_defense_gained", spore.actor_id, boss.actor_id,
			"amount=%d defense=%d" % [growth, boss.defense],
			{"applied": growth, "defense": boss.defense})
	_mark_spore_resolved(battle, spore)
	_try_enter_final_stage(battle)


static func on_boss_defeated(battle, boss) -> void:
	if not is_boss(boss):
		return
	cancel_unresolved_spores(battle)


static func cancel_unresolved_spores(battle) -> void:
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty():
		return
	state["canceled"] = true
	battle.mushroom_boss_state = state
	var all_spore_ids: Array = state.get("spore_ids", []).duplicate()
	all_spore_ids.append_array(state.get("initial_spore_ids", []))
	for actor_id in all_spore_ids:
		var spore = battle.actors.get(String(actor_id))
		if spore != null and spore.is_alive():
			spore.mushroom_resolved = true
			spore.defeat_without_damage()
			battle._emit_event("mushroom_spore_canceled", String(actor_id), String(state.get("boss_id", "")), "reason=boss_defeated")


static func restore_temporary_max_health(battle) -> void:
	for actor in battle.actors.values():
		actor.mushroom_slowed_until_turn = -1
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty():
		return
	var base_maxima: Dictionary = state.get("base_max_health", {})
	for actor_id in base_maxima:
		var actor = battle.actors.get(String(actor_id))
		if actor == null:
			continue
		actor.max_health = maxi(1, int(base_maxima[actor_id]))
		actor.health = mini(actor.health, actor.max_health)
	battle.mushroom_boss_state = {}


static func _mark_spore_resolved(battle, spore) -> void:
	var state: Dictionary = battle.mushroom_boss_state
	state["resolved"] = int(state.get("resolved", 0)) + 1
	battle.mushroom_boss_state = state


static func final_stats_from_defense(current_defense: int) -> Dictionary:
	var converted_attack: int = floori(float(current_defense) * 0.30)
	return {
		"attack": converted_attack,
		"defense": current_defense - converted_attack,
	}


static func _try_enter_final_stage(battle) -> void:
	var state: Dictionary = battle.mushroom_boss_state
	if state.is_empty() or int(state.get("stage", 1)) != 1:
		return
	if int(state.get("spawned", 0)) < MAX_SPORES or int(state.get("resolved", 0)) < MAX_SPORES:
		return
	var boss = battle.actors.get(String(state.get("boss_id", "")))
	if boss == null or not boss.is_alive():
		return
	var before: int = boss.defense
	var final_stats: Dictionary = final_stats_from_defense(before)
	var converted_attack: int = int(final_stats.get("attack", 0))
	boss.attack = converted_attack
	boss.defense = int(final_stats.get("defense", before))
	state["stage"] = 2
	battle.mushroom_boss_state = state
	battle._emit_event("mushroom_boss_transformed", boss.actor_id, "",
		"attack=%d defense=%d" % [boss.attack, boss.defense],
		{"attack": boss.attack, "defense": boss.defense, "defense_lost": converted_attack})


static func _pick_lowest_health_target(battle, fallback):
	var guardian_id: String = battle.get_absolute_guardian()
	if not guardian_id.is_empty():
		var guardian = battle.actors.get(guardian_id)
		if guardian != null and guardian.is_alive():
			return guardian
	var best = fallback
	var best_ratio: float = 2.0
	for actor in battle.actors.values():
		if actor.team != "player" or not actor.is_alive():
			continue
		var ratio: float = float(actor.health) / float(maxi(1, actor.max_health))
		if ratio < best_ratio:
			best_ratio = ratio
			best = actor
	return best


static func _plan_final_skill(battle, boss, target):
	if target == null or not target.is_alive():
		return null
	var cycle: int = posmod(boss.mushroom_skill_cycle, 3)
	var intent_id: String = "mushroom_final_%d_t%d" % [cycle, battle.turn_number]
	var action: StringName = [&"mushroom_cap_slam", &"mushroom_spore_burst", &"mushroom_mycelium"][cycle]
	var spec = EnemySkillCatalog.get_skill(action)
	var raw := roundi(float(boss.attack) * spec.damage_multiplier)
	if cycle == 0:
		return BattleIntentScript.new(intent_id, boss.actor_id, String(action),
			BattleIntentScript.TargetMode.ACTOR_LOCKED, target.actor_id, target.cell,
			[target.cell], raw, spec.execution_priority, spec.damage_type)
	if cycle == 1:
		var center: Vector2i = _best_burst_center(battle, target)
		var cells: Array[Vector2i] = _square_cells(center, 1, battle.grid_size)
		return BattleIntentScript.new(intent_id, boss.actor_id, String(action),
			BattleIntentScript.TargetMode.AREA_LOCKED, "", center, cells,
			raw, spec.execution_priority, spec.damage_type)
	var ring: Array[Vector2i] = _boss_outer_ring(boss, battle.grid_size)
	return BattleIntentScript.new(intent_id, boss.actor_id, String(action),
		BattleIntentScript.TargetMode.AREA_LOCKED, "", boss.cell, ring,
		raw, spec.execution_priority, spec.damage_type)


static func _best_burst_center(battle, fallback_target) -> Vector2i:
	var best: Vector2i = fallback_target.cell
	var best_hits: int = -1
	var best_distance: int = 2147483647
	for y in range(battle.grid_size.y):
		for x in range(battle.grid_size.x):
			var center := Vector2i(x, y)
			var cells := _square_cells(center, 1, battle.grid_size)
			var hits: int = 0
			for actor in battle.actors.values():
				if actor.team == "player" and actor.is_alive() and cells.has(actor.cell):
					hits += 1
			var distance: int = GridRulesScript.manhattan_distance(center, fallback_target.cell)
			if hits > best_hits or (hits == best_hits and distance < best_distance):
				best = center
				best_hits = hits
				best_distance = distance
	return best


static func _square_cells(center: Vector2i, radius: int, grid_size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var cell := Vector2i(x, y)
			if GridRulesScript.is_inside_bounds(cell, grid_size):
				cells.append(cell)
	return cells


static func _boss_outer_ring(boss, grid_size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var half: Vector2i = Vector2i(1, 1)
	for y in range(boss.cell.y - half.y - 1, boss.cell.y + half.y + 2):
		for x in range(boss.cell.x - half.x - 1, boss.cell.x + half.x + 2):
			var cell := Vector2i(x, y)
			var inside_footprint: bool = absi(x - boss.cell.x) <= half.x and absi(y - boss.cell.y) <= half.y
			if not inside_footprint and GridRulesScript.is_inside_bounds(cell, grid_size):
				cells.append(cell)
	return cells


static func complete_final_skill(boss) -> void:
	boss.mushroom_skill_cycle = (boss.mushroom_skill_cycle + 1) % 3
