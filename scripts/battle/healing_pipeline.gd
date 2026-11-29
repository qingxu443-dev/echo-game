class_name HealingPipeline
extends RefCounted

## The single settlement path for direct HP restoration.
## Revives remain a separate operation and must use BattleActor.revive().
## Skill implementations should call this pipeline instead of writing actor.health.

static func apply(
	battle,
	target_actor_id: String,
	base_amount: int,
	source_actor_id: String,
	action_id: String
) -> Dictionary:
	if base_amount <= 0:
		return {"healed": false, "healing": 0, "reason": "non_positive_amount"}
	var target = battle.actors.get(target_actor_id)
	if target == null or not target.is_alive() or target.is_benched:
		return {"healed": false, "healing": 0, "reason": "invalid_target"}
	var scaled_amount: int = target.scaled_healing_amount(base_amount)
	var actual_healing: int = mini(scaled_amount, maxi(0, target.max_health - target.health))
	if actual_healing <= 0:
		return {"healed": false, "healing": 0, "reason": "already_full"}
	target.health += actual_healing
	battle._emit_event(
		"healing_applied",
		source_actor_id,
		target_actor_id,
		"action=%s base=%d scaled=%d applied=%d health=%d max_health=%d" % [
			action_id,
			base_amount,
			scaled_amount,
			actual_healing,
			target.health,
			target.max_health,
		]
	)
	return {
		"healed": true,
		"healing": actual_healing,
		"base_amount": base_amount,
		"scaled_amount": scaled_amount,
	}
