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
	var mirror_skill_id: String = str(battle.ledger.collectible_flags.get("mirror_tax_active_skill_id", ""))
	if not mirror_skill_id.is_empty() and bool(battle.ledger.collectible_flags.get("mirror_tax_boosted", false)) and (action_id == mirror_skill_id or action_id.contains(mirror_skill_id)):
		scaled_amount = roundi(float(scaled_amount) * 1.25)
	if target.team == "player" and bool(battle.ledger.collectible_flags.get("cracked_porcelain_healing_penalty", false)):
		scaled_amount = maxi(1, floori(float(scaled_amount) * 0.92))
	
	# 慈悲之盐：只在目标确为全队最低生命比例时补充治疗；治疗生命比例高于施法者时，
	# 先承担 15% 的原治疗折损。此处统一结算，所有治疗来源都遵守同一规则。
	if target.team == "player" and battle.run_state != null and battle.run_state.collectible_ids.has(&"col_salt_of_mercy"):
		var healer_ratio: float = 1.0
		if healer != null and healer.team == "player":
			healer_ratio = float(healer.health) / maxf(1.0, float(healer.max_health))
		var target_ratio: float = float(target.health) / maxf(1.0, float(target.max_health))
		if healer != null and healer.team == "player" and target_ratio > healer_ratio:
			scaled_amount = maxi(1, floori(float(scaled_amount) * 0.85))
		var lowest_ratio: float = target_ratio
		for actor_id in battle.actors:
			var candidate = battle.actors[actor_id]
			if candidate.team == "player" and candidate.is_alive():
				lowest_ratio = minf(lowest_ratio, float(candidate.health) / maxf(1.0, float(candidate.max_health)))
		var salt_key: String = "salt_of_mercy_turn:%d" % battle.turn_number
		var salt_triggered: bool = false
		if target_ratio <= lowest_ratio + 0.0001 and not bool(battle.ledger.collectible_flags.get(salt_key, false)):
			scaled_amount += mini(120, roundi(float(target.max_health) * 0.06))
			salt_triggered = true
		var actual_salt_preview: int = mini(scaled_amount, maxi(0, target.max_health - target.health))
		if salt_triggered and actual_salt_preview > 0:
			battle.ledger.collectible_flags[salt_key] = true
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
			"action_id": action_id,
		}
	)
	return {
		"healed": true,
		"healing": actual_healing,
		"base_amount": base_amount,
		"scaled_amount": scaled_amount,
	}
