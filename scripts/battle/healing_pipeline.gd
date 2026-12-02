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
	action_id: String,
	allow_benched: bool = false
) -> Dictionary:
	if base_amount <= 0:
		return {"healed": false, "healing": 0, "reason": "non_positive_amount"}
	var target = battle.actors.get(target_actor_id)
	var target_is_valid: bool = target != null and (target.is_alive() or (allow_benched and target.is_available() and target.is_benched))
	if not target_is_valid:
		return {"healed": false, "healing": 0, "reason": "invalid_target"}
	# Healing efficiency belongs to the source of the heal, not the recipient.
	# Environmental heals with no source actor use the unmodified base amount.
	var healer = battle.actors.get(source_actor_id)
	var scaled_amount: int = healer.scaled_healing_amount(base_amount) if healer != null else base_amount
	if target.team == "player" and bool(battle.ledger.collectible_flags.get("cracked_porcelain_healing_penalty", false)):
		scaled_amount = maxi(1, floori(float(scaled_amount) * 0.92))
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
		],
		{
			"applied": actual_healing,
			"base": base_amount,
			"scaled": scaled_amount,
			"health": target.health,
			"max_health": target.max_health,
		}
	)
	return {
		"healed": true,
		"healing": actual_healing,
		"base_amount": base_amount,
		"scaled_amount": scaled_amount,
	}
