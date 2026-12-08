extends RefCounted

const Shared = preload("res://scripts/battle/spring_collectible_runtime_shared.gd")
const RulesEndless = preload("res://scripts/battle/spring_collectible_rules_endless.gd")
const HealingPipelineScript = preload("res://scripts/battle/healing_pipeline.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")

static func _apply_last_petals(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_last_petals") or bool(battle.ledger.collectible_triggered.get("last_petals", false)):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "player" or not target.is_alive():
		return
	if float(target.health) / maxf(1.0, float(target.max_health)) > 0.25:
		return
	if Shared._grant_shield(battle, target, 300, "col_last_petals") > 0:
		battle.ledger.collectible_triggered["last_petals"] = true


static func _apply_copper_choir(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_copper_choir"):
		return
	var attacker = battle.actors.get(str(event.get("actor_id", "")))
	if attacker == null or attacker.team != "player":
		return
	var key: String = "copper_choir_actors:%d" % battle.turn_number
	var actors: Array = battle.ledger.collectible_flags.get(key, [])
	if actors.has(attacker.actor_id):
		return
	actors.append(attacker.actor_id)
	battle.ledger.collectible_flags[key] = actors
	if actors.size() == 2 and not bool(battle.ledger.collectible_triggered.get(key, false)):
		battle.ledger.collectible_triggered[key] = true
		Shared._grant_shield(battle, attacker, 140, "col_copper_choir")


static func _apply_red_thread_engine(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_red_thread_engine"):
		return
	var attacker = battle.actors.get(str(event.get("actor_id", "")))
	var target = battle.actors.get(str(event.get("target_id", "")))
	if attacker == null or target == null or attacker.team != "player" or target.team != "enemy":
		return
	var key: String = "red_thread_attackers:%d:%s" % [battle.turn_number, target.actor_id]
	var attackers: Array = battle.ledger.collectible_flags.get(key, [])
	if not attackers.has(attacker.actor_id):
		attackers.append(attacker.actor_id)
		battle.ledger.collectible_flags[key] = attackers
	if attackers.size() < 2:
		return
	# 每目标每回合只挂一次：键里带回合号，下一回合自然重新可触发；
	# 否则同回合第三、四次命中会反复重写易伤，把「下一次攻击 +18%」变成常驻。
	var applied_key: String = "red_thread_applied:%d:%s" % [battle.turn_number, target.actor_id]
	if bool(battle.ledger.collectible_flags.get(applied_key, false)):
		return
	battle.ledger.collectible_flags[applied_key] = true
	battle.ledger.collectible_flags[Shared.vulnerability_key("col_red_thread_engine", target.actor_id, battle.turn_number)] = 0.18


static func _apply_broken_mask(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_broken_mask"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not Shared._is_controlled(battle, target.actor_id):
		return
	var key: String = "broken_mask_turn:%d" % battle.turn_number
	if int(battle.ledger.collectible_flags.get(key, 0)) > 0:
		return
	battle.ledger.collectible_flags[key] = 1
	battle.ledger.collectible_flags[Shared.vulnerability_key("col_broken_mask", target.actor_id, battle.turn_number)] = 0.20


static func _apply_opening_theatre(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_opening_theatre"):
		return
	var target_id: String = str(event.get("actor_id", ""))
	if target_id.is_empty():
		return
	var key: String = "opening_theatre_turn:%d" % battle.turn_number
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	battle.ledger.collectible_flags[Shared.vulnerability_key("col_opening_theatre", target_id, battle.turn_number)] = 0.25


static func _apply_downed_collectibles(battle, event: Dictionary) -> void:
	var downed_id: String = str(event.get("target_id", ""))
	if Shared.owns(battle, &"col_empty_throne"):
		var stacks: int = mini(2, int(battle.ledger.collectible_flags.get("empty_throne_stacks", 0)) + 1)
		battle.ledger.collectible_flags["empty_throne_stacks"] = stacks
	if Shared.owns(battle, &"col_disgraced_will") and not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		battle.ledger.collectible_triggered["disgraced_will"] = true
		battle.ledger.collectible_flags["disgraced_will_until"] = battle.turn_number + 2
	if Shared.owns(battle, &"col_crown_of_zero") and not bool(battle.ledger.collectible_triggered.get("crown_of_zero", false)):
		battle.ledger.collectible_triggered["crown_of_zero"] = true
		battle.ledger.collectible_flags["crown_zero_until"] = battle.turn_number + 2
		for actor in Shared._team_actors(battle):
			Shared._grant_shield(battle, actor, 360, "col_crown_of_zero")
	battle._emit_event("collectible_effect_resolved", downed_id, "",
		"collectible=team_downed_reactions", {})


static func _apply_skewed_astrolabe_action(battle, event: Dictionary, action_kind: String) -> void:
	if not Shared.owns(battle, &"col_skewed_astrolabe") or bool(battle.ledger.collectible_triggered.get("skewed_astrolabe", false)):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "skewed_actions:%s:%d" % [actor_id, battle.turn_number]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current < limit:
			battle.ap.current += 1
			RulesEndless._record_endless_equation_tag(battle, "rhythm_scheduling")
			battle.ledger.collectible_triggered["skewed_astrolabe"] = true
			battle.ledger.collectible_flags["skewed_astrolabe_ready:%s" % actor_id] = true
			battle._emit_event("collectible_effect_resolved", actor_id, "",
				"collectible=col_skewed_astrolabe effect=temporary_ap amount=1", {"amount": 1})


static func _apply_clockwork_action(battle, event: Dictionary, action_kind: String) -> void:
	if not Shared.owns(battle, &"col_clockwork_kingdom"):
		return
	var actor_id: String = str(event.get("actor_id", ""))
	var actor = battle.actors.get(actor_id)
	if actor == null or actor.team != "player":
		return
	var key: String = "clockwork_actions:%d:%s" % [battle.turn_number, actor_id]
	var actions: Dictionary = battle.ledger.collectible_flags.get(key, {})
	actions[action_kind] = true
	battle.ledger.collectible_flags[key] = actions
	if actions.has("move") and actions.has("attack") and actions.has("skill"):
		var count_key: String = "clockwork_count:%d" % battle.turn_number
		var count: int = int(battle.ledger.collectible_flags.get(count_key, 0))
		if count >= 1 or int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) >= 3:
			return
		var limit: int = battle.ap.temporary_maximum()
		if battle.ap.current >= limit:
			return
		battle.ap.current += 1
		RulesEndless._record_endless_equation_tag(battle, "rhythm_scheduling")
		battle.ledger.collectible_flags[count_key] = count + 1
		battle.ledger.collectible_flags["clockwork_battle_count"] = int(battle.ledger.collectible_flags.get("clockwork_battle_count", 0)) + 1
		battle._emit_event("collectible_effect_resolved", actor_id, "",
			"collectible=col_clockwork_kingdom effect=temporary_ap amount=1", {"amount": 1})


static func _apply_stillwater_formation(battle) -> void:
	if not Shared.owns(battle, &"col_stillwater_formation"):
		return
	var count: int = int(battle.ledger.collectible_flags.get("stillwater_count", 0))
	if count >= 3:
		return
	for actor in Shared._team_actors(battle):
		Shared._grant_shield(battle, actor, 150, "col_stillwater_formation")
	battle.ledger.collectible_flags["stillwater_count"] = count + 1


static func _apply_iron_weather(battle) -> void:
	if not Shared.owns(battle, &"col_iron_weather"):
		return
	var team: Array = Shared._team_actors(battle)
	if team.is_empty():
		return
	if team.size() == 1:
		battle.ledger.collectible_flags["iron_weather_buff_turn"] = battle.turn_number
		return
	var any_adjacent: bool = false
	for i in range(team.size()):
		for j in range(i + 1, team.size()):
			if abs(team[i].cell.x - team[j].cell.x) + abs(team[i].cell.y - team[j].cell.y) == 1:
				any_adjacent = true
	if not any_adjacent:
		for actor in team:
			Shared._grant_shield(battle, actor, 130, "col_iron_weather")
		return
	var visited: Dictionary = {}
	var queue: Array = [team[0].actor_id]
	visited[team[0].actor_id] = true
	while not queue.is_empty():
		var current_id: String = str(queue.pop_front())
		var current = battle.actors.get(current_id)
		for candidate in team:
			if visited.has(candidate.actor_id):
				continue
			if abs(current.cell.x - candidate.cell.x) + abs(current.cell.y - candidate.cell.y) == 1:
				visited[candidate.actor_id] = true
				queue.append(candidate.actor_id)
	if visited.size() == team.size():
		battle.ledger.collectible_flags["iron_weather_buff_turn"] = battle.turn_number


static func _apply_borrowed_sun_start(battle) -> void:
	if not Shared.owns(battle, &"col_borrowed_sun") or bool(battle.ledger.collectible_triggered.get("borrowed_sun", false)):
		return
	battle.ledger.collectible_triggered["borrowed_sun"] = true
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = true


static func _resolve_borrowed_sun(battle) -> void:
	if not Shared.owns(battle, &"col_borrowed_sun") or battle.turn_number < 3:
		return
	if not bool(battle.ledger.collectible_flags.get("borrowed_sun_cost_pending", false)):
		return
	battle.ledger.collectible_flags["borrowed_sun_cost_pending"] = false
	for actor in Shared._team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.max_health) * 0.10))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied
		battle._emit_event("collectible_effect_resolved", "", actor.actor_id,
			"collectible=col_borrowed_sun effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_black_spring_start(battle) -> void:
	if not Shared.owns(battle, &"col_black_spring") or bool(battle.ledger.collectible_triggered.get("black_spring", false)):
		return
	battle.ledger.collectible_triggered["black_spring"] = true
	for actor in Shared._team_actors(battle):
		var heal: int = maxi(1, roundi(float(actor.max_health) * 0.06))
		HealingPipelineScript.apply(battle, actor.actor_id, heal, "", "black_spring", true)
		Shared._grant_shield(battle, actor, 180, "col_black_spring")


static func _track_black_spring_healing(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_black_spring") or str(event.get("action_id", "")) == "black_spring":
		return
	var current: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	battle.ledger.collectible_flags["black_spring_other_healing"] = current + int(event.get("applied", 0))


static func _apply_black_spring_cost(battle) -> void:
	if not Shared.owns(battle, &"col_black_spring"):
		return
	var holder = battle.actors.get(battle.active_character_id)
	if holder == null or holder.team != "player" or not holder.is_alive():
		return
	var healed: int = int(battle.ledger.collectible_flags.get("black_spring_other_healing", 0))
	var cost: int = mini(roundi(float(healed) * 0.25), roundi(float(holder.max_health) * 0.08))
	cost = mini(cost, maxi(0, holder.health - 1))
	if cost > 0:
		holder.health -= cost
		battle.damage_taken += cost
		battle._emit_event("collectible_effect_resolved", holder.actor_id, holder.actor_id,
			"collectible=col_black_spring effect=health_cost amount=%d" % cost, {"amount": cost})


static func _apply_disgraced_will_cost(battle) -> void:
	if not Shared.owns(battle, &"col_disgraced_will") or not bool(battle.ledger.collectible_triggered.get("disgraced_will", false)):
		return
	for actor in Shared._team_actors(battle):
		var cost: int = maxi(1, roundi(float(actor.health) * 0.06))
		var applied: int = mini(cost, maxi(0, actor.health - 1))
		actor.health -= applied
		battle.damage_taken += applied


static func _apply_fate_spindle(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_fate_spindle") or bool(battle.ledger.collectible_triggered.get("fate_spindle", false)):
		return
	var overflow: int = maxi(0, int(event.get("scaled", 0)) - int(event.get("applied", 0)))
	if overflow <= 0:
		return
	battle.ledger.collectible_triggered["fate_spindle"] = true
	var shield_total: int = mini(360, roundi(float(overflow) * 0.50))
	var team: Array = Shared._team_actors(battle)
	if team.is_empty():
		return
	var each: int = maxi(1, floori(float(shield_total) / float(team.size())))
	for actor in team:
		Shared._grant_shield(battle, actor, each, "col_fate_spindle")


static func _track_scales_of_worlds(battle, event: Dictionary, category: String) -> void:
	if not Shared.owns(battle, &"col_scales_of_worlds") or bool(battle.ledger.collectible_triggered.get("scales_of_worlds", false)):
		return
	if category == "attack":
		var attacker = battle.actors.get(str(event.get("actor_id", "")))
		if attacker == null or attacker.team != "player":
			return
	var action_id: String = str(event.get("action_id", event.get("sequence", "")))
	if action_id.is_empty():
		action_id = "%s:%d" % [category, battle.event_sequence]
	var key: String = "scales_of_worlds_categories"
	var categories: Dictionary = battle.ledger.collectible_flags.get(key, {})
	categories[category] = action_id
	battle.ledger.collectible_flags[key] = categories
	if categories.size() >= 4 and categories.values().size() == 4:
		var unique: Dictionary = {}
		for value in categories.values():
			unique[str(value)] = true
		if unique.size() < 4:
			return
		battle.ledger.collectible_triggered["scales_of_worlds"] = true
		battle.ledger.collectible_flags["scales_of_worlds_until"] = battle.turn_number + 2


static func _track_kill_source(battle, event: Dictionary) -> void:
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target != null and target.team == "enemy" and target.is_defeated():
		battle.ledger.collectible_flags["last_kill_source"] = str(event.get("actor_id", ""))
		battle.ledger.collectible_flags["last_kill_action"] = str(event.get("action_id", ""))


static func _apply_hungry_blade_kill(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_hungry_blade"):
		return
	var source_id: String = str(battle.ledger.collectible_flags.get("last_kill_source", ""))
	var source = battle.actors.get(source_id)
	if source == null or source.team != "player":
		return
	var count: int = int(battle.ledger.collectible_flags.get("hungry_blade_kills", 0))
	if count >= 3:
		return
	var action_key: String = "%d:%s" % [battle.turn_number, str(battle.ledger.collectible_flags.get("last_kill_action", ""))]
	var used: Dictionary = battle.ledger.collectible_flags.get("hungry_blade_action_keys", {})
	if used.has(action_key):
		return
	used[action_key] = true
	battle.ledger.collectible_flags["hungry_blade_action_keys"] = used
	var cost: int = mini(80, maxi(1, roundi(float(source.max_health) * 0.03)))
	var applied: int = mini(cost, maxi(0, source.health - 1))
	source.health -= applied
	battle.ledger.collectible_flags["hungry_blade_kills"] = count + 1
	battle.damage_taken += applied
	battle._emit_event("collectible_effect_resolved", source_id, source_id,
		"collectible=col_hungry_blade effect=health_cost amount=%d" % applied, {"amount": applied})


static func _apply_myriad_shard(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_myriad_shard"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not target.is_alive():
		return
	var count: int = int(battle.ledger.collectible_flags.get("myriad_shard_count", 0))
	if count >= 2:
		return
	var statuses: Dictionary = battle.statuses._statuses_by_actor.get(target.actor_id, {})
	if statuses.size() < 2:
		return
	battle.ledger.collectible_flags["myriad_shard_count"] = count + 1
	battle._apply_damage(target.actor_id, 140, "", "col_myriad_shard", "true", false)
	var adjacent: Array = []
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) == 1:
			adjacent.append(candidate)
	for index in range(mini(2, adjacent.size())):
		battle._apply_damage(adjacent[index].actor_id, 140, "", "col_myriad_shard", "true", false)


static func _apply_prisoner_chain(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_prisoner_chain"):
		return
	var target = battle.actors.get(str(event.get("target_id", "")))
	if target == null or target.team != "enemy" or not Shared._is_controlled(battle, target.actor_id):
		return
	var action_id: String = str(event.get("action_id", ""))
	var key: String = "prisoner_chain_action:%d:%s" % [battle.turn_number, action_id]
	if bool(battle.ledger.collectible_flags.get(key, false)):
		return
	battle.ledger.collectible_flags[key] = true
	var base: int = mini(120, floori(float(event.get("applied", 0)) * 0.25))
	if base <= 0:
		return
	var count: int = 0
	for actor_id in battle.actors:
		var candidate = battle.actors[actor_id]
		if count >= 2:
			break
		if candidate.team != "enemy" or not candidate.is_alive() or candidate.actor_id == target.actor_id:
			continue
		if abs(candidate.cell.x - target.cell.x) + abs(candidate.cell.y - target.cell.y) != 1:
			continue
		Shared._collectible_damage(battle, candidate.actor_id, base, "", "collectible:prisoner_chain", "true")
		count += 1
	if count > 0:
		battle._check_battle_end()


static func _apply_second_shadow(battle, event: Dictionary) -> void:
	if not Shared.owns(battle, &"col_second_shadow") or bool(battle.ledger.collectible_triggered.get("second_shadow", false)):
		return
	var target_id: String = str(event.get("target_id", ""))
	var actor_id: String = str(event.get("actor_id", ""))
	var target = battle.actors.get(target_id)
	var actor = battle.actors.get(actor_id)
	if target == null or actor == null or target.team != "enemy" or not target.is_alive() or actor.team != "player":
		return
	var detail: String = str(event.get("detail", ""))
	if detail.contains("hits=0") or detail.contains("ap=0"):
		return
	var amount: int = mini(260, maxi(1, roundi(float(actor.combat_attack()) * 0.35)))
	battle.ledger.collectible_triggered["second_shadow"] = true
	battle._apply_damage(target_id, amount, actor_id, "collectible:second_shadow", "physical", false)

## Returns whether an enemy currently carries a damage-over-time status.
## Status ids are intentionally inspected rather than hard-coded to one character:
## all sources (skills, enemy abilities and future generic status effects) share
## BattleStatusCollection's actor -> status dictionary.
