extends RefCounted

## Runtime hooks for the 9 Winter-exclusive passive collectibles.
## All per-battle state lives in BattleLedger so suspended fights resume cleanly.

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")

const SUPPORTED_RULE_IDS: Array[String] = [
	"winter_ice_buckle",
	"winter_snow_boot",
	"winter_hearth_coal",
	"winter_frost_needle",
	"winter_glacier_mirror",
	"winter_bell_clapper",
	"winter_long_night_cloak",
	"winter_permafrost_seal",
	"winter_solstice_lantern",
]


static func supports_rule(rule_id: String) -> bool:
	return SUPPORTED_RULE_IDS.has(rule_id)


static func _owns(battle, suffix: String) -> bool:
	return Shared.owns(battle, StringName("col_winter_" + suffix))


static func _team(battle) -> Array:
	return Shared._team_actors(battle)


static func _emit(battle, suffix: String, actor_id: String = "", target_id: String = "", amount: int = 0, effect: String = "trigger") -> void:
	battle._emit_event(
		"collectible_effect_resolved", actor_id, target_id,
		"collectible=col_winter_%s effect=%s amount=%d" % [suffix, effect, amount],
		{"amount": amount}
	)


static func preview_incoming_flat_reduction(battle, target, attacker, raw_amount: int, damage_type: String, crit_multiplier: float = 1.0) -> int:
	if target == null or target.team != "player" or raw_amount <= 0 or attacker == null or attacker.team != "enemy":
		return 0
	if _owns(battle, "snow_boot"):
		var used: int = int(battle.ledger.collectible_flags.get("winter_snow_boot_count", 0))
		var ready_turn: int = int(battle.ledger.collectible_flags.get("winter_snow_boot_ready:%s" % target.actor_id, -1))
		if used < 2 and ready_turn == battle.turn_number:
			var no_extra: Array[int] = []
			var preview: int = target.mitigated_damage(raw_amount, damage_type, 0, no_extra, crit_multiplier)
			return mini(180, roundi(float(preview) * 0.18))
	return 0


static func commit_incoming_reduction(battle, target, _attacker, reduced: int) -> void:
	if reduced <= 0 or target == null or target.team != "player":
		return
	if _owns(battle, "snow_boot"):
		var used: int = int(battle.ledger.collectible_flags.get("winter_snow_boot_count", 0))
		var key: String = "winter_snow_boot_ready:%s" % target.actor_id
		if used < 2 and int(battle.ledger.collectible_flags.get(key, -1)) == battle.turn_number:
			battle.ledger.collectible_flags.erase(key)
			battle.ledger.collectible_flags["winter_snow_boot_count"] = used + 1
			_emit(battle, "snow_boot", "", target.actor_id, reduced, "damage_reduction")


static func outgoing_damage_multiplier(battle, attacker, target, action_id: String) -> float:
	if action_id.begins_with("collectible:") or attacker == null or target == null:
		return 1.0
	if attacker.team != "player" or target.team != "enemy":
		return 1.0
	var extra: float = 0.0
	if _owns(battle, "frost_needle"):
		var needle_used: int = int(battle.ledger.collectible_flags.get("winter_frost_needle_count", 0))
		var on_hazard: bool = battle.hazards.has(target.cell)
		var def_broken: bool = int(target.defense_penalty) > 0 or battle.statuses.has_status(target.actor_id, &"armor_break")
		if needle_used < 3 and (on_hazard or def_broken):
			battle.ledger.collectible_flags["winter_frost_needle_count"] = needle_used + 1
			extra += 0.15
			_emit(battle, "frost_needle", attacker.actor_id, target.actor_id, 15, "damage_bonus")
	if _owns(battle, "permafrost_seal") and attacker.shield > 0:
		extra += 0.14
	if _owns(battle, "solstice_lantern") and int(battle.ledger.collectible_flags.get("winter_solstice_lantern_turn", -1)) == battle.turn_number:
		extra += 0.12
	return 1.0 + extra


static func on_event(battle, event: Dictionary) -> void:
	if battle.run_state == null:
		return
	match str(event.get("type", "")):
		"battle_started":
			if _owns(battle, "ice_buckle") and not bool(battle.ledger.collectible_triggered.get("winter_ice_buckle", false)):
				battle.ledger.collectible_triggered["winter_ice_buckle"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 110, "col_winter_ice_buckle")
				_emit(battle, "ice_buckle", "", "", 110, "shield")
			if _owns(battle, "permafrost_seal") and not bool(battle.ledger.collectible_triggered.get("winter_permafrost_seal_start", false)):
				battle.ledger.collectible_triggered["winter_permafrost_seal_start"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 160, "col_winter_permafrost_seal")
				_emit(battle, "permafrost_seal", "", "", 160, "shield")
		"actor_moved":
			var moved = battle.actors.get(str(event.get("actor_id", "")))
			if moved != null and moved.team == "player" and _owns(battle, "snow_boot"):
				battle.ledger.collectible_flags["winter_snow_boot_ready:%s" % moved.actor_id] = battle.turn_number
		"turn_ended":
			if _owns(battle, "hearth_coal"):
				var coal_used: int = int(battle.ledger.collectible_flags.get("winter_hearth_coal_count", 0))
				var active = battle.get_active_character()
				if coal_used < 2 and active != null and active.is_alive() and active.team == "player" and active.shield > 0:
					battle.ledger.collectible_flags["winter_hearth_coal_count"] = coal_used + 1
					var heal_amt: int = mini(130, maxi(1, roundi(float(active.max_health) * 0.06)))
					var healed: int = int(HealingPipelineScript.apply(battle, active.actor_id, heal_amt, "", "winter_hearth_coal", true).get("healing", 0))
					_emit(battle, "hearth_coal", active.actor_id, active.actor_id, healed, "shield_heal")
		"damage_applied":
			var target = battle.actors.get(str(event.get("target_id", "")))
			var attacker = battle.actors.get(str(event.get("actor_id", "")))
			var action_id: String = str(event.get("action_id", ""))
			if target != null and target.team == "player" and target.is_alive():
				if _owns(battle, "long_night_cloak") and not bool(battle.ledger.collectible_triggered.get("winter_long_night_cloak", false)):
					if float(target.health) < float(target.max_health) * 0.40:
						battle.ledger.collectible_triggered["winter_long_night_cloak"] = true
						Shared._grant_shield(battle, target, 220, "col_winter_long_night_cloak")
						_emit(battle, "long_night_cloak", "", target.actor_id, 220, "emergency_shield")
				if _owns(battle, "glacier_mirror") and attacker != null and attacker.team == "enemy" and attacker.is_alive() and not action_id.begins_with("collectible:") and not action_id.begins_with("hazard_"):
					var mirror_used: int = int(battle.ledger.collectible_flags.get("winter_glacier_mirror_count", 0))
					var shield_blocked: int = int(event.get("absorbed", 0))
					if mirror_used < 3 and (target.shield > 0 or shield_blocked > 0):
						battle.ledger.collectible_flags["winter_glacier_mirror_count"] = mirror_used + 1
						Shared._collectible_damage(battle, attacker.actor_id, 110, target.actor_id, "collectible:winter_glacier_mirror")
						_emit(battle, "glacier_mirror", target.actor_id, attacker.actor_id, 110, "reflect_damage")
						battle._check_battle_end()
		"enemy_skill_interrupted":
			if _owns(battle, "bell_clapper") and not bool(battle.ledger.collectible_triggered.get("winter_bell_clapper", false)):
				battle.ledger.collectible_triggered["winter_bell_clapper"] = true
				for actor in _team(battle):
					Shared._grant_shield(battle, actor, 130, "col_winter_bell_clapper")
				var active_c = battle.get_active_character()
				if active_c != null and active_c.is_alive():
					active_c.gain_ultimate_energy(1)
				_emit(battle, "bell_clapper", str(event.get("actor_id", "")), str(event.get("target_id", "")), 130, "interrupt_shield_energy")
		"skill_resolved":
			var caster = battle.actors.get(str(event.get("actor_id", "")))
			if caster != null and caster.team == "player" and caster.is_alive() and _owns(battle, "solstice_lantern"):
				var lantern_used: int = int(battle.ledger.collectible_flags.get("winter_solstice_lantern_count", 0))
				if lantern_used < 2:
					battle.ledger.collectible_flags["winter_solstice_lantern_count"] = lantern_used + 1
					battle.ledger.collectible_flags["winter_solstice_lantern_turn"] = battle.turn_number
					Shared._grant_shield(battle, caster, 90, "col_winter_solstice_lantern")
					_emit(battle, "solstice_lantern", caster.actor_id, caster.actor_id, 90, "skill_shield_boost")
