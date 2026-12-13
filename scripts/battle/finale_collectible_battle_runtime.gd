extends RefCounted

## Runtime hooks for the 4 Finale-exclusive passive collectibles (`region: "finale"`).

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")

const SUPPORTED_RULE_IDS: Array[String] = [
	"finale_four_season_chalice",
	"finale_chronicle_pendulum",
	"finale_unending_petal",
	"finale_dawn_crown",
]


static func supports_rule(rule_id: String) -> bool:
	return SUPPORTED_RULE_IDS.has(rule_id)


static func _owns(battle, suffix: String) -> bool:
	return Shared.owns(battle, StringName("col_finale_" + suffix))


static func _team(battle) -> Array:
	return Shared._team_actors(battle)


static func _emit(battle, suffix: String, actor_id: String = "", target_id: String = "", amount: int = 0, effect: String = "trigger") -> void:
	battle._emit_event(
		"collectible_effect_resolved", actor_id, target_id,
		"collectible=col_finale_%s effect=%s amount=%d" % [suffix, effect, amount],
		{"amount": amount}
	)


static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	if action_id.begins_with("collectible:") or attacker == null or target == null:
		return 1.0
	if attacker.team != "player" or target.team != "enemy":
		return 1.0
	if _owns(battle, "unending_petal"):
		return 1.16
	return 1.0


static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"battle_started":
			if _owns(battle, "four_season_chalice") and not bool(battle.ledger.collectible_triggered.get("finale_four_season_chalice", false)):
				battle.ledger.collectible_triggered["finale_four_season_chalice"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 140, "col_finale_four_season_chalice")
					var heal_amt: int = mini(140, maxi(1, roundi(float(actor.max_health) * 0.06)))
					HealingPipelineScript.apply(battle, actor.actor_id, heal_amt, "", "finale_four_season_chalice", true)
				_emit(battle, "four_season_chalice", "", "", 140, "shield_and_heal")
			if _owns(battle, "dawn_crown") and not bool(battle.ledger.collectible_triggered.get("finale_dawn_crown_start", false)):
				battle.ledger.collectible_triggered["finale_dawn_crown_start"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 180, "col_finale_dawn_crown")
					actor.gain_ultimate_energy(1)
				_emit(battle, "dawn_crown", "", "", 180, "shield_and_energy")
		"skill_resolved":
			var caster = battle.actors.get(str(event.get("actor_id", "")))
			if caster != null and caster.team == "player" and caster.is_alive() and _owns(battle, "chronicle_pendulum") and not bool(battle.ledger.collectible_triggered.get("finale_chronicle_pendulum", false)):
				battle.ledger.collectible_triggered["finale_chronicle_pendulum"] = true
				if battle.ap.current < battle.ap.temporary_maximum():
					battle.ap.current += 1
				Shared._grant_shield(battle, caster, 100, "col_finale_chronicle_pendulum")
				_emit(battle, "chronicle_pendulum", caster.actor_id, caster.actor_id, 100, "ap_and_shield")
		"actor_defeated":
			var defeated = battle.actors.get(str(event.get("target_id", "")))
			if defeated != null and defeated.team == "enemy" and _owns(battle, "unending_petal") and not bool(battle.ledger.collectible_triggered.get("finale_unending_petal_kill", false)):
				battle.ledger.collectible_triggered["finale_unending_petal_kill"] = true
				var active = battle.get_active_character()
				if active != null and active.is_alive():
					active.gain_ultimate_energy(1)
					_emit(battle, "unending_petal", active.actor_id, active.actor_id, 1, "kill_energy")
		"enemy_skill_interrupted":
			if _owns(battle, "dawn_crown"):
				var crown_used: int = int(battle.ledger.collectible_flags.get("finale_dawn_crown_interrupts", 0))
				if crown_used < 2:
					battle.ledger.collectible_flags["finale_dawn_crown_interrupts"] = crown_used + 1
					var total_healed: int = 0
					for actor in _team(battle):
						var heal_amt: int = mini(130, maxi(1, roundi(float(actor.max_health) * 0.06)))
						total_healed += int(HealingPipelineScript.apply(battle, actor.actor_id, heal_amt, "", "finale_dawn_crown", true).get("healing", 0))
					_emit(battle, "dawn_crown", str(event.get("actor_id", "")), str(event.get("target_id", "")), total_healed, "interrupt_heal")
