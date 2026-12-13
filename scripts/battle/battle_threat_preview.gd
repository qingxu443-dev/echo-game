class_name BattleThreatPreview
extends RefCounted

## Projects announced actions for one cell, holding the board fixed. Keeping a
## private defender lets consecutive hits share the same shield, health and
## defence-penalty state. Movement interceptions and reactive attacks have
## separate caution markers and are resolved on the live board.


static func defender_at(battle, cell: Vector2i) -> BattleActor:
	var hero = battle.get_active_character()
	for actor in battle.actors.values():
		if actor.is_alive() and actor.cell == cell:
			if actor.team != "player":
				return null
			hero = actor
			break
	if hero == null or not hero.is_alive():
		return null
	var projected := BattleActor.new(
		hero.actor_id, hero.team, cell, hero.max_health, hero.archetype,
		hero.attack, hero.defense, hero.magic_resistance
	)
	projected.health = hero.health
	projected.shield = hero.shield
	projected.angry_mushroom_turns = hero.angry_mushroom_turns
	projected.enchanted_rice_turns = hero.enchanted_rice_turns
	projected.defense_penalty = hero.defense_penalty
	projected.attenuation_k = hero.attenuation_k
	return projected


static func targets_cell(intent, defender: BattleActor, cell: Vector2i) -> bool:
	if intent.target_mode == BattleIntent.TargetMode.ACTOR_LOCKED:
		return defender != null and intent.target_actor_id == defender.actor_id
	if intent.target_mode == BattleIntent.TargetMode.AREA_LOCKED:
		return intent.affected_cells.has(cell)
	return intent.target_cell == cell


## The old cell is vacated when checking a hypothetical move. A hero cannot
## break a tracking shot by walking straight behind their own starting cell.
static func can_reach(battle, intent, defender: BattleActor) -> bool:
	var source = battle.get_actor(intent.source_actor_id)
	if source == null or not source.is_alive(): return false
	if intent.action_id == "molt_lunge" and not SummerEnemyResolver.is_molt_decoy_valid(battle, intent): return false
	if defender == null: return true
	var origin: Vector2i = source.cell if intent.move_path.is_empty() else intent.move_path.back()
	if intent.action_id == "rot_curse":
		return IntentResolver.rot_curse_position_failure(battle, source.actor_id, origin, defender.cell, defender.actor_id).is_empty()
	if intent.action_id in ["locked_shot", "sun_pierce", "lock_on", "sun_mark"]:
		var dist: int = GridRules.manhattan_distance(origin, defender.cell)
		var minimum := IntentResolver.LOCK_ON_MIN_RANGE if intent.action_id in ["lock_on", "sun_mark"] else 1
		if dist < minimum or dist > IntentResolver.LOCK_ON_MAX_RANGE:
			return false
		return GridRules.has_clear_line_of_sight(origin, defender.cell, battle.blocked_cells, battle.get_sight_blockers(source.actor_id, defender.actor_id))
	if intent.action_id in ["shadow_raid", "summer_dash"]:
		if intent.move_path.has(defender.cell):
			return intent.action_id == "shadow_raid"
		return GridRules.manhattan_distance(origin, defender.cell) == 1
	return true


static func apply(battle, intent, defender: BattleActor) -> int:
	if not can_reach(battle, intent, defender): return 0
	if defender == null: return intent.damage
	if not defender.is_alive(): return 0
	if intent.action_id == "rot_curse":
		defender.defense_penalty = maxi(defender.defense_penalty, intent.damage)
		return 0
	if intent.action_id in ["lock_on", "sun_mark"]: return 0
	var source = battle.get_actor(intent.source_actor_id)
	var collectible_runtime := preload("res://scripts/battle/spring_collectible_battle_runtime.gd")
	var scaled_dmg: int = intent.scaled_damage_at(battle, source, defender)
	var flat_reduction: int = collectible_runtime.preview_incoming_flat_reduction(battle, defender, source, scaled_dmg, intent.damage_type)
	var no_extra: Array[int] = []
	return int(defender.apply_damage_with_result(scaled_dmg, intent.damage_type, 0, no_extra, 1.0, flat_reduction)["health_damage"])
