class_name MushroomBossResolver
extends RefCounted

## Resolves the five encounter-specific actions while keeping the shared
## IntentResolver under the project's module-size limit.
const RuntimeScript = preload("res://scripts/battle/mushroom_boss_runtime.gd")


static func resolve(battle, intent) -> void:
	match intent.action_id:
		"mushroom_summon":
			_resolve_mushroom_summon(battle, intent)
		"mushroom_spore_erosion":
			_resolve_mushroom_spore(battle, intent)
		"mushroom_cap_slam":
			_resolve_mushroom_cap_slam(battle, intent)
		"mushroom_spore_burst":
			_resolve_mushroom_spore_burst(battle, intent)
		"mushroom_mycelium":
			_resolve_mushroom_mycelium(battle, intent)
		_:
			intent.cancel("unknown_mushroom_action")


static func _resolve_mushroom_summon(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	if boss == null or not boss.is_alive():
		intent.cancel("boss_gone")
		return
	if RuntimeScript.spawn_next_spore(battle, boss.actor_id, intent.target_cell):
		intent.mark_resolved()
		battle._emit_event("enemy_action_resolved", boss.actor_id, "", "mushroom_summon")
	else:
		intent.cancel("spore_spawn_cell_unavailable")


static func _resolve_mushroom_spore(battle, intent) -> void:
	var spore = battle.actors.get(intent.source_actor_id)
	if spore == null or not spore.is_alive():
		intent.cancel("spore_gone")
		return
	if RuntimeScript.resolve_spore_attack(battle, spore, intent.target_actor_id):
		intent.mark_resolved()
		battle._emit_event("enemy_action_resolved", spore.actor_id, intent.target_actor_id, "mushroom_spore_erosion")
	else:
		intent.cancel("spore_target_unavailable")


static func _resolve_mushroom_cap_slam(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	var target = battle.actors.get(intent.target_actor_id)
	if boss == null or not boss.is_alive() or target == null or not target.is_alive():
		intent.cancel("mushroom_slam_target_gone")
		return
	battle._apply_damage(target.actor_id, intent.damage, boss.actor_id, intent.action_id, intent.damage_type, true, intent.intent_id)
	intent.mark_resolved()
	RuntimeScript.complete_final_skill(boss)
	battle._emit_event("enemy_action_resolved", boss.actor_id, target.actor_id, "mushroom_cap_slam")


static func _resolve_mushroom_spore_burst(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	if boss == null or not boss.is_alive():
		intent.cancel("boss_gone")
		return
	var targets: Array[String] = []
	for actor_id in battle.actors:
		var target = battle.actors[actor_id]
		if target.team == "player" and target.is_alive() and intent.affected_cells.has(target.cell):
			targets.append(String(actor_id))
	for target_id in targets:
		battle._apply_damage(target_id, intent.damage, boss.actor_id, intent.action_id, intent.damage_type, true, intent.intent_id)
	intent.mark_resolved()
	RuntimeScript.complete_final_skill(boss)
	battle._emit_event("enemy_action_resolved", boss.actor_id, "", "mushroom_spore_burst targets=%d" % targets.size())


static func _resolve_mushroom_mycelium(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	if boss == null or not boss.is_alive():
		intent.cancel("boss_gone")
		return
	var targets: Array[String] = []
	for actor_id in battle.actors:
		var target = battle.actors[actor_id]
		if target.team == "player" and target.is_alive() and intent.affected_cells.has(target.cell):
			targets.append(String(actor_id))
	for target_id in targets:
		battle._apply_damage(target_id, intent.damage, boss.actor_id, intent.action_id, intent.damage_type, true, intent.intent_id)
		var target = battle.actors.get(target_id)
		if target != null and target.is_alive():
			target.mushroom_slowed_until_turn = battle.turn_number + 1
			battle._emit_event("mushroom_slow_applied", boss.actor_id, target_id,
				"until_turn=%d" % target.mushroom_slowed_until_turn,
				{"expires_turn": target.mushroom_slowed_until_turn})
	intent.mark_resolved()
	RuntimeScript.complete_final_skill(boss)
	battle._emit_event("enemy_action_resolved", boss.actor_id, "", "mushroom_mycelium targets=%d" % targets.size())
