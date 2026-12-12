extends RefCounted

## Runtime hooks for the 9 Autumn-exclusive passive collectibles.
## All per-battle budgets live in BattleLedger so suspended fights resume cleanly
## without replaying procs.

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")

const SUPPORTED_RULE_IDS: Array[String] = [
	"autumn_frost_sickle",
	"autumn_gale_plume",
	"autumn_husk_plate",
	"autumn_rime_lantern",
	"autumn_reaping_bell",
	"autumn_amber_scale",
	"autumn_crimson_bough",
	"autumn_harvest_crown",
	"autumn_echo_balance",
]


static func supports_rule(rule_id: String) -> bool:
	return SUPPORTED_RULE_IDS.has(rule_id)


static func _owns(battle, suffix: String) -> bool:
	return Shared.owns(battle, StringName("col_autumn_" + suffix))


static func _team(battle) -> Array:
	return Shared._team_actors(battle)


static func _emit(battle, suffix: String, actor_id: String = "", target_id: String = "", amount: int = 0, effect: String = "trigger") -> void:
	battle._emit_event(
		"collectible_effect_resolved", actor_id, target_id,
		"collectible=col_autumn_%s effect=%s amount=%d" % [suffix, effect, amount],
		{"amount": amount}
	)


static func preview_incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	if target == null or target.team != "player" or raw_amount <= 0:
		return 0
	if _owns(battle, "husk_plate") and not bool(battle.ledger.collectible_triggered.get("autumn_husk_plate", false)):
		var no_extra: Array[int] = []
		var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_extra, crit_multiplier)
		return mini(160, roundi(float(preview) * 0.15))
	return 0


static func commit_incoming_reduction(battle, target, _attacker, reduced: int) -> void:
	if reduced <= 0 or target == null or target.team != "player":
		return
	if _owns(battle, "husk_plate") and not bool(battle.ledger.collectible_triggered.get("autumn_husk_plate", false)):
		battle.ledger.collectible_triggered["autumn_husk_plate"] = true
		_emit(battle, "husk_plate", "", target.actor_id, reduced, "damage_reduction")


static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	if action_id.begins_with("collectible:") or attacker == null or target == null:
		return 1.0
	if attacker.team != "player" or target.team != "enemy":
		return 1.0
	var extra: float = 0.0
	if _owns(battle, "frost_sickle"):
		var used: int = int(battle.ledger.collectible_flags.get("autumn_frost_sickle_count", 0))
		var last_turn: int = int(battle.ledger.collectible_flags.get("autumn_frost_sickle_turn", -1))
		if used < 3 and last_turn != battle.turn_number and float(target.health) < float(target.max_health) * 0.60:
			battle.ledger.collectible_flags["autumn_frost_sickle_count"] = used + 1
			battle.ledger.collectible_flags["autumn_frost_sickle_turn"] = battle.turn_number
			extra += 0.14
			_emit(battle, "frost_sickle", attacker.actor_id, target.actor_id, 14, "damage_bonus")
	if _owns(battle, "amber_scale"):
		var scale_used: int = int(battle.ledger.collectible_flags.get("autumn_amber_scale_count", 0))
		var full_charge: bool = target.skill_charge_max > 0 and target.skill_charge >= target.skill_charge_max
		if scale_used < 3 and (target.shield > 0 or full_charge):
			battle.ledger.collectible_flags["autumn_amber_scale_count"] = scale_used + 1
			extra += 0.15
			_emit(battle, "amber_scale", attacker.actor_id, target.actor_id, 15, "damage_bonus")
	if _owns(battle, "crimson_bough") and int(battle.ledger.collectible_flags.get("autumn_crimson_bough_turn", -1)) == battle.turn_number:
		extra += 0.12
	if _owns(battle, "harvest_crown") and battle.turn_number <= 3:
		extra += 0.10
	if _owns(battle, "echo_balance") and int(battle.ledger.collectible_flags.get("autumn_echo_balance_turn", -1)) == battle.turn_number:
		extra += 0.18
	return 1.0 + extra


static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"battle_started":
			if _owns(battle, "rime_lantern") and not bool(battle.ledger.collectible_triggered.get("autumn_rime_lantern", false)):
				battle.ledger.collectible_triggered["autumn_rime_lantern"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 90, "col_autumn_rime_lantern")
				_emit(battle, "rime_lantern", "", "", 90, "shield")
			if _owns(battle, "harvest_crown") and not bool(battle.ledger.collectible_triggered.get("autumn_harvest_crown_start", false)):
				battle.ledger.collectible_triggered["autumn_harvest_crown_start"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 140, "col_autumn_harvest_crown")
				_emit(battle, "harvest_crown", "", "", 140, "shield")
		"actor_moved":
			var moved = battle.actors.get(str(event.get("actor_id", "")))
			if moved != null and moved.team == "player" and _owns(battle, "gale_plume"):
				battle.ledger.collectible_flags["autumn_gale_plume_ready:%s" % moved.actor_id] = battle.turn_number
		"damage_applied":
			var target = battle.actors.get(str(event.get("target_id", "")))
			var attacker = battle.actors.get(str(event.get("actor_id", "")))
			var action_id: String = str(event.get("action_id", ""))
			if target != null and target.team == "player" and int(event.get("applied", 0)) > 0:
				battle.ledger.collectible_flags["autumn_echo_balance_damaged_turn"] = battle.turn_number
			if _owns(battle, "gale_plume") and attacker != null and attacker.team == "player" and target != null and target.team == "enemy" and not action_id.begins_with("collectible:"):
				var ready_key: String = "autumn_gale_plume_ready:%s" % attacker.actor_id
				var plume_used: int = int(battle.ledger.collectible_flags.get("autumn_gale_plume_count", 0))
				if plume_used < 2 and int(battle.ledger.collectible_flags.get(ready_key, -1)) == battle.turn_number and target.is_alive():
					battle.ledger.collectible_flags.erase(ready_key)
					battle.ledger.collectible_flags["autumn_gale_plume_count"] = plume_used + 1
					Shared._collectible_damage(battle, target.actor_id, 75, attacker.actor_id, "collectible:autumn_gale_plume")
					_emit(battle, "gale_plume", attacker.actor_id, target.actor_id, 75, "bonus_damage")
					battle._check_battle_end()
		"enemy_skill_interrupted":
			if _owns(battle, "crimson_bough") and not bool(battle.ledger.collectible_triggered.get("autumn_crimson_bough", false)):
				battle.ledger.collectible_triggered["autumn_crimson_bough"] = true
				battle.ledger.collectible_flags["autumn_crimson_bough_turn"] = battle.turn_number
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 120, "col_autumn_crimson_bough")
				_emit(battle, "crimson_bough", str(event.get("actor_id", "")), str(event.get("target_id", "")), 120, "interrupt_boost")
		"actor_defeated":
			var defeated = battle.actors.get(str(event.get("target_id", "")))
			if defeated != null and defeated.team == "enemy" and _owns(battle, "reaping_bell") and not bool(battle.ledger.collectible_triggered.get("autumn_reaping_bell", false)):
				battle.ledger.collectible_triggered["autumn_reaping_bell"] = true
				if battle.ap.current < battle.ap.temporary_maximum():
					battle.ap.current += 1
				var active = battle.get_active_character()
				var healed: int = 0
				if active != null and active.is_alive():
					var heal_amt: int = mini(120, roundi(float(active.max_health) * 0.06))
					healed = int(HealingPipelineScript.apply(battle, active.actor_id, heal_amt, "", "autumn_reaping_bell", true).get("healing", 0))
				_emit(battle, "reaping_bell", "", active.actor_id if active != null else "", healed, "reap_ap_heal")
		"player_turn_started":
			if _owns(battle, "echo_balance") and battle.turn_number >= 2 and not bool(battle.ledger.collectible_triggered.get("autumn_echo_balance", false)):
				var prev_turn: int = battle.turn_number - 1
				if int(battle.ledger.collectible_flags.get("autumn_echo_balance_damaged_turn", -1)) != prev_turn:
					battle.ledger.collectible_triggered["autumn_echo_balance"] = true
					battle.ledger.collectible_flags["autumn_echo_balance_turn"] = battle.turn_number
					for actor in _team(battle):
						Shared._grant_shield(battle, actor, 100, "col_autumn_echo_balance")
					_emit(battle, "echo_balance", "", "", 100, "unscathed_boost")
		"battle_victory":
			if _owns(battle, "harvest_crown") and not bool(battle.ledger.collectible_triggered.get("autumn_harvest_crown_victory", false)):
				battle.ledger.collectible_triggered["autumn_harvest_crown_victory"] = true
				for actor in _team(battle):
					var heal_amt: int = mini(160, roundi(float(actor.max_health) * 0.08))
					HealingPipelineScript.apply(battle, actor.actor_id, heal_amt, "", "autumn_harvest_crown", true)
				_emit(battle, "harvest_crown", "", "", 8, "victory_heal")
