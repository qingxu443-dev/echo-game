class_name SummerEnemyResolver
extends RefCounted

## Resolves Summer Realm actions that need seasonal execution rules.
static func resolve_shell_guard(battle, intent) -> void:
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		intent.cancel("source_defeated")
		return
	if source.shield > 0:
		intent.cancel("shell_already_guarded")
		return
	var granted: int = source.grant_shield(intent.damage)
	# The shield covers the next complete player turn and expires at its end.
	source.shield_expiry_turn = battle.turn_number + 2
	if source.skill_charge_max > 0:
		source.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event("enemy_shell_guard_raised", intent.source_actor_id, intent.source_actor_id,
		"requested=%d shield=%d expires=%d" % [intent.damage, granted, source.shield_expiry_turn])
