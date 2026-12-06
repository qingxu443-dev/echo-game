class_name SummerEnemyResolver
extends RefCounted

## Summer-only encounter mechanics: destructible growths, decoys, links and boss phases.
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const CombatMathScript = preload("res://scripts/battle/combat_math.gd")

const SUMMER_BOSSES := ["boss_thousand_eyes_crown", "boss_return_to_root", "boss_reversed_sun"]


static func configure_boss(battle) -> void:
	var boss = null
	for actor in battle.actors.values():
		if actor.team == "enemy" and SUMMER_BOSSES.has(String(actor.archetype)):
			boss = actor
			break
	if boss == null:
		return
	var state: Dictionary = {
		"boss_id": String(boss.actor_id),
		"phase": 1,
		"mycelium_links": {},
		"rotbloom_heals": {},
		"molt_core_destroyed": false,
		"molt_core_spawned": false,
		"molt_core_permanently_broken": false,
		"reversed_stacks": 0,
		"molt_pending": false,
		"molt_form": 0,
		"base_attack": boss.attack,
		"base_defense": boss.defense,
	}
	battle.summer_content_state = state
	var opening_phase := {
		"boss_thousand_eyes_crown": "初次凝视",
		"boss_return_to_root": "丰饶残骸",
		"boss_reversed_sun": "向阳生长",
	}
	match String(boss.archetype):
		"boss_thousand_eyes_crown":
			for index in range(3):
				_spawn_boss_node(battle, boss, "summer_eye_node", "眼花节点", 650, index)
		"boss_return_to_root":
			_spawn_boss_node(battle, boss, "summer_flower_node", "花化节点", 700, 0)
			_spawn_boss_node(battle, boss, "summer_rot_node", "腐殖节点", 700, 1)
			_spawn_boss_node(battle, boss, "summer_mycelium_node", "菌丝节点", 700, 2)
			_recalculate_root_boss_stats(battle, boss)
	battle._emit_event("summer_boss_ready", boss.actor_id, "",
		"boss=%s phase=%s" % [String(boss.archetype), opening_phase.get(String(boss.archetype), "第一阶段")],
		{"phase_name": opening_phase.get(String(boss.archetype), "第一阶段")})


static func _spawn_boss_node(battle, boss, kind: String, label: String, health: int, index: int) -> bool:
	var offsets: Array[Vector2i] = [
		Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2),
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
		Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3), Vector2i(0, 3),
	]
	if kind == "summer_eye_node":
		offsets = [
			Vector2i(-2, 2), Vector2i(2, 2), Vector2i(0, -2),
			Vector2i(-2, -2), Vector2i(2, -2), Vector2i(0, 2),
			Vector2i(-3, 1), Vector2i(3, 1), Vector2i(-3, -1), Vector2i(3, -1),
		]
	var occupied: Dictionary = battle.get_occupied_cells()
	for offset in offsets:
		var cell: Vector2i = boss.cell + offset
		if not GridRulesScript.is_inside_bounds(cell, battle.grid_size) or occupied.has(cell) or battle.blocked_cells.has(cell):
			continue
		battle.beacons[cell] = {
			"id": "%s_%02d" % [kind, index + 1],
			"kind": kind,
			"label": label,
			"cell": cell,
			"health": health,
			"max_health": health,
			"blocks_sight": false,
			"owner_id": String(boss.actor_id),
			"expires_turn": -1,
		}
		battle._emit_event("summer_node_spawned", boss.actor_id, "%s_%02d" % [kind, index + 1],
			"kind=%s cell=%s health=%d" % [kind, str(cell), health])
		return true
	return false


static func _recalculate_root_boss_stats(battle, boss) -> void:
	var state: Dictionary = battle.summer_content_state
	var base_attack: int = int(state.get("base_attack", boss.attack))
	var base_defense: int = int(state.get("base_defense", boss.defense))
	var flower_alive := false
	var rot_alive := false
	for beacon in battle.beacons.values():
		if str(beacon.get("owner_id", "")) != String(boss.actor_id) or int(beacon.get("health", 0)) <= 0:
			continue
		if str(beacon.get("kind", "")) == "summer_flower_node":
			flower_alive = true
		elif str(beacon.get("kind", "")) == "summer_rot_node":
			rot_alive = true
	boss.attack = roundi(float(base_attack) * (1.08 if flower_alive else 1.0))
	boss.defense = roundi(float(base_defense) * (1.08 if rot_alive else 1.0))


static func boss_phase(enemy) -> int:
	var ratio: float = float(enemy.health) / float(maxi(1, enemy.max_health))
	return 3 if ratio <= 0.35 else (2 if ratio <= 0.70 else 1)


static func on_enemy_hit(battle, enemy) -> void:
	if enemy == null or not SUMMER_BOSSES.has(String(enemy.archetype)) or not enemy.is_alive():
		return
	var state: Dictionary = battle.summer_content_state
	if String(state.get("boss_id", "")) != String(enemy.actor_id):
		return
	var next_phase: int = boss_phase(enemy)
	var old_phase: int = int(state.get("phase", 1))
	if next_phase <= old_phase:
		return
	state["phase"] = next_phase
	battle.summer_content_state = state
	var labels: Dictionary = {
		"boss_thousand_eyes_crown": {2: "百目齐开", 3: "无法闭合"},
		"boss_return_to_root": {2: "腐殖循环", 3: "万物归根"},
		"boss_reversed_sun": {2: "逆光蜕皮", 3: "日落倒悬"},
	}
	var phase_name: String = str(labels.get(String(enemy.archetype), {}).get(next_phase, "阶段变化"))
	battle._emit_event("summer_boss_phase_changed", enemy.actor_id, "",
		"phase=%d label=%s health=%d/%d" % [next_phase, phase_name, enemy.health, enemy.max_health],
		{"phase": next_phase, "phase_name": phase_name})
	if String(enemy.archetype) == "boss_return_to_root" and _has_node(battle, enemy.actor_id, "summer_mycelium_node"):
		var healed: int = mini(enemy.max_health - enemy.health, roundi(float(enemy.max_health) * 0.04))
		if healed > 0:
			enemy.health += healed
			battle._emit_event("summer_root_phase_heal", enemy.actor_id, enemy.actor_id, "healed=%d" % healed, {"healed": healed})


static func _has_node(battle, owner_id: String, kind: String) -> bool:
	for beacon in battle.beacons.values():
		if str(beacon.get("owner_id", "")) == owner_id and str(beacon.get("kind", "")) == kind and int(beacon.get("health", 0)) > 0:
			return true
	return false


static func begin_enemy_phase(battle) -> void:
	var state: Dictionary = battle.summer_content_state
	state["mycelium_absorbed"] = {}
	var pending: Dictionary = state.get("wither_pending", {})
	var heal_counts: Dictionary = state.get("rotbloom_heals", {})
	for owner_id in pending:
		var mother = battle.actors.get(String(owner_id))
		if mother == null or not mother.is_alive():
			continue
		var damage: int = roundi(float(mother.max_health) * 0.05)
		battle._apply_damage(String(mother.actor_id), damage, String(mother.actor_id), "wither_recoil", "magical", false)
		var used: int = int(heal_counts.get(String(owner_id), 0))
		heal_counts[String(owner_id)] = mini(3, used + 1)
		battle._emit_event("summer_wither_recoil", String(owner_id), "",
			"damage=%d heal_uses=%d/3" % [damage, int(heal_counts[String(owner_id)])],
			{"damage": damage, "heal_uses_used": int(heal_counts[String(owner_id)])})
	state["wither_pending"] = {}
	state["rotbloom_heals"] = heal_counts
	battle.summer_content_state = state


static func on_linked_ally_defeated(battle, defeated_actor) -> void:
	var state: Dictionary = battle.summer_content_state
	var links: Dictionary = state.get("mycelium_links", {})
	var pending: Dictionary = state.get("wither_pending", {})
	var changed := false
	for owner_id in links.keys():
		var entry = links[owner_id]
		var linked_ids: Array = entry.get("actor_ids", []) if entry is Dictionary else entry
		if not linked_ids.has(String(defeated_actor.actor_id)):
			continue
		linked_ids.erase(String(defeated_actor.actor_id))
		var mother = battle.actors.get(String(owner_id))
		if mother != null and mother.is_alive() and String(mother.archetype) == "summer_elite_rotbloom_matriarch":
			pending[String(owner_id)] = true
			battle._emit_event("summer_mycelium_link_broken", String(owner_id), String(defeated_actor.actor_id),
				"reason=linked_target_defeated")
		if linked_ids.is_empty():
			links.erase(owner_id)
		else:
			entry["actor_ids"] = linked_ids
			links[owner_id] = entry
		changed = true
	if changed:
		state["mycelium_links"] = links
		state["wither_pending"] = pending
		battle.summer_content_state = state


static func expire_links(battle) -> void:
	var state: Dictionary = battle.summer_content_state
	var links: Dictionary = state.get("mycelium_links", {})
	var expired: Array[String] = []
	for owner_id in links:
		var expiry: int = int(links[owner_id].get("expires_turn", -1)) if links[owner_id] is Dictionary else -1
		if expiry > 0 and battle.turn_number >= expiry:
			expired.append(String(owner_id))
	for owner_id in expired:
		links.erase(owner_id)
		battle._emit_event("summer_mycelium_link_expired", owner_id, "", "reason=duration")
	state["mycelium_links"] = links
	battle.summer_content_state = state


static func on_linked_ally_defeated(battle, target) -> void:
	if target == null:
		return
	var state: Dictionary = battle.summer_content_state
	var links: Dictionary = state.get("mycelium_links", {})
	var pending: Array = state.get("wither_recoil_pending", [])
	var changed := false
	for owner_id in links.keys():
		var entry = links[owner_id]
		var linked_ids: Array = entry.get("actor_ids", []) if entry is Dictionary else entry
		if not linked_ids.has(String(target.actor_id)):
			continue
		var owner = battle.actors.get(String(owner_id))
		if owner != null and owner.is_alive() and String(owner.archetype) == "summer_elite_rotbloom_matriarch":
			if not pending.has(String(owner_id)):
				pending.append(String(owner_id))
			linked_ids.erase(String(target.actor_id))
			if linked_ids.is_empty():
				links.erase(owner_id)
			elif entry is Dictionary:
				entry["actor_ids"] = linked_ids
				links[owner_id] = entry
			else:
				links[owner_id] = linked_ids
			changed = true
	if changed:
		state["mycelium_links"] = links
		state["wither_recoil_pending"] = pending
		battle.summer_content_state = state
		battle._emit_event("summer_wither_recoil_queued", String(target.actor_id), "",
			"next_enemy_phase=true", {"defeated_linked_actor_id": String(target.actor_id)})


static func on_linked_ally_damaged(battle, target, applied: int, attacker) -> void:
	if applied <= 0 or target == null or attacker == null or attacker.team != "player":
		return
	var state: Dictionary = battle.summer_content_state
	var links: Dictionary = state.get("mycelium_links", {})
	var absorbed: Dictionary = state.get("mycelium_absorbed", {})
	for owner_id in links:
		var owner = battle.actors.get(String(owner_id))
		if owner == null or not owner.is_alive() or String(owner.archetype) != "summer_elite_rotbloom_matriarch":
			continue
		var entry = links[owner_id]
		var linked_ids: Array = entry.get("actor_ids", []) if entry is Dictionary else entry
		if not linked_ids.has(String(target.actor_id)):
			continue
		var used: int = int(absorbed.get(String(owner_id), 0))
		var cap: int = roundi(float(owner.max_health) * 0.08)
		var remaining: int = maxi(0, cap - used)
		var transfer: int = mini(remaining, roundi(float(applied) * 0.12))
		if transfer <= 0:
			continue
		absorbed[String(owner_id)] = used + transfer
		state["mycelium_absorbed"] = absorbed
		battle.summer_content_state = state
		battle._apply_damage(String(owner.actor_id), transfer, String(attacker.actor_id), "mycelium_absorb", "magical", false)
		battle._emit_event("summer_mycelium_absorb", String(owner.actor_id), String(target.actor_id),
			"transferred=%d cap=%d/%d" % [transfer, used + transfer, cap],
			{"transferred": transfer, "absorbed_total": used + transfer, "absorbed_cap": cap})
		break


static func resolve_shell_guard(battle, intent) -> void:
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		intent.cancel("source_defeated")
		return
	if source.shield > 0:
		intent.cancel("shell_already_guarded")
		return
	var granted: int = source.grant_shield(intent.damage)
	source.shield_expiry_turn = battle.turn_number + 2
	if source.skill_charge_max > 0:
		source.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event("enemy_shell_guard_raised", intent.source_actor_id, intent.source_actor_id,
		"requested=%d shield=%d expires=%d" % [intent.damage, granted, source.shield_expiry_turn])


static func is_molt_decoy_valid(battle, intent) -> bool:
	var wanted_id: String = str(intent.metadata.get("decoy_id", ""))
	if wanted_id.is_empty():
		return false
	for beacon in battle.beacons.values():
		if str(beacon.get("id", "")) == wanted_id \
				and str(beacon.get("kind", "")) == "summer_decoy" \
				and str(beacon.get("owner_id", "")) == String(intent.source_actor_id) \
				and int(beacon.get("health", 0)) > 0:
			return true
	return false


static func resolve_special(battle, intent) -> void:
	var source = battle.actors.get(intent.source_actor_id)
	if source == null or not source.is_alive():
		intent.cancel("source_defeated")
		return
	match intent.action_id:
		"root_seed":
			_spawn_temporary_object(battle, source, intent.target_cell, "summer_root", "根系", intent.damage, 2, intent)
		"hollow_decoy":
			_spawn_temporary_object(battle, source, intent.target_cell, "summer_decoy", "空壳诱饵", intent.damage, 2, intent)
		"crown_ward":
			var target = battle.actors.get(intent.target_actor_id)
			if target == null or not target.is_alive() or GridRulesScript.manhattan_distance(source.cell, target.cell) > 2:
				intent.cancel("crown_ward_target_invalid")
				return
			var granted: int = target.grant_shield(intent.damage)
			target.shield_expiry_turn = battle.turn_number + 2
			source.skill_charge = 0
			intent.mark_resolved()
			battle._emit_event("summer_crown_ward", source.actor_id, target.actor_id, "shield=%d" % granted, {"shield": granted})
		"mycelium_link":
			var links: Array[String] = []
			for actor_id in intent.metadata.get("linked_actor_ids", []):
				var ally = battle.actors.get(String(actor_id))
				if ally != null and ally.is_alive() and ally.team == "enemy" and int(ally.tier) == 0 \
						and GridRulesScript.manhattan_distance(source.cell, ally.cell) <= 5 \
						and GridRulesScript.has_clear_line_of_sight(source.cell, ally.cell, battle.blocked_cells, battle.get_sight_blockers(source.actor_id)):
					links.append(String(actor_id))
			if links.is_empty():
				intent.cancel("mycelium_no_valid_targets")
				return
			var state: Dictionary = battle.summer_content_state
			var all_links: Dictionary = state.get("mycelium_links", {})
			all_links[String(source.actor_id)] = {"actor_ids": links, "expires_turn": battle.turn_number + 2}
			state["mycelium_links"] = all_links
			battle.summer_content_state = state
			source.skill_charge = 0
			intent.mark_resolved()
			battle._emit_event("summer_mycelium_linked", source.actor_id, "", "targets=%s" % ",".join(links), {"target_ids": links})
		"rotbloom_mend":
			var state: Dictionary = battle.summer_content_state
			var heal_counts: Dictionary = state.get("rotbloom_heals", {})
			var used: int = int(heal_counts.get(String(source.actor_id), 0))
			if used >= 3:
				intent.cancel("rotbloom_heal_limit")
				return
			var healed_total: int = 0
			for actor_id in intent.metadata.get("heal_target_ids", []):
				var ally = battle.actors.get(String(actor_id))
				if ally == null or not ally.is_alive():
					continue
				var amount: int = mini(ally.max_health - ally.health, roundi(float(ally.max_health) * 0.06))
				if amount > 0:
					ally.health += amount
					healed_total += amount
					battle._emit_event("summer_rotbloom_heal", source.actor_id, ally.actor_id, "healed=%d" % amount, {"healed": amount})
			if healed_total <= 0:
				intent.cancel("rotbloom_no_wounded_links")
				return
			heal_counts[String(source.actor_id)] = used + 1
			state["rotbloom_heals"] = heal_counts
			battle.summer_content_state = state
			source.skill_charge = 0
			intent.mark_resolved()
			battle._emit_event("summer_rotbloom_mend", source.actor_id, "", "total=%d uses=%d/3" % [healed_total, used + 1], {"healed": healed_total, "uses": used + 1})
		_:
			intent.cancel("unknown_summer_special")


static func _spawn_temporary_object(battle, source, cell: Vector2i, kind: String, label: String, health: int, duration: int, intent) -> void:
	# The design caps each creator at two simultaneous objects. Count only live
	# objects owned by this actor; another elite's roots/decoys do not consume
	# this creator's allowance, and expired/destroyed objects free a slot.
	var owned_live_objects: int = 0
	for beacon in battle.beacons.values():
		if str(beacon.get("owner_id", "")) == String(source.actor_id) \
				and str(beacon.get("kind", "")) == kind \
				and int(beacon.get("health", 0)) > 0:
			owned_live_objects += 1
	if owned_live_objects >= 2:
		intent.cancel("summer_object_limit")
		battle._emit_event("summer_object_spawn_canceled", source.actor_id, "",
			"kind=%s reason=owner_limit count=%d limit=2" % [kind, owned_live_objects])
		return
	if not GridRulesScript.is_inside_bounds(cell, battle.grid_size) or battle.get_occupied_cells().has(cell) or battle.blocked_cells.has(cell):
		intent.cancel("summer_object_cell_blocked")
		battle._emit_event("summer_object_spawn_canceled", source.actor_id, "", "kind=%s cell=%s" % [kind, str(cell)])
		return
	battle.beacons[cell] = {
		"id": "%s_%d_%d" % [kind, battle.turn_number, battle.event_sequence],
		"kind": kind,
		"label": label,
		"cell": cell,
		"health": health,
		"max_health": health,
		"blocks_sight": false,
		"owner_id": String(source.actor_id),
		"expires_turn": battle.turn_number + duration + 1,
	}
	source.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event("summer_object_spawned", source.actor_id, str(battle.beacons[cell]["id"]),
		"kind=%s cell=%s health=%d expires=%d" % [kind, str(cell), health, battle.turn_number + duration])


static func on_beacon_destroyed(battle, cell: Vector2i, beacon: Dictionary, source_actor_id: String) -> void:
	var kind: String = str(beacon.get("kind", ""))
	var owner_id: String = str(beacon.get("owner_id", ""))
	var owner = battle.actors.get(owner_id)
	if kind == "summer_decoy":
		_husk_burst(battle, cell, owner, source_actor_id, "destroyed")
	elif kind == "summer_flower_node" or kind == "summer_rot_node":
		var boss = battle.actors.get(owner_id)
		if boss != null and boss.is_alive() and String(boss.archetype) == "boss_return_to_root":
			_recalculate_root_boss_stats(battle, boss)
			battle._emit_event("summer_ecology_node_destroyed", source_actor_id, str(beacon.get("id", "")), "kind=%s attack=%d defense=%d" % [kind, boss.attack, boss.defense])
	elif kind == "summer_molt_core":
		var state: Dictionary = battle.summer_content_state
		state["molt_core_destroyed"] = true
		state["molt_core_permanently_broken"] = true
		battle.summer_content_state = state
		if owner != null and owner.is_alive():
			owner.skill_charge = 0
		battle._emit_event("summer_molt_core_destroyed", source_actor_id, owner_id, "boss_next_attack_weakened=true")


static func _husk_burst(battle, cell: Vector2i, owner, source_actor_id: String, reason: String) -> void:
	if owner == null:
		return
	var damage: int = roundi(float(owner.attack) * 0.45)
	for actor in battle.actors.values():
		if actor.team != "player" or not actor.is_alive() or GridRulesScript.manhattan_distance(cell, actor.cell) > 1:
			continue
		battle._apply_damage(String(actor.actor_id), damage, String(owner.actor_id), "husk_burst", "magical", false)
	battle._emit_event("summer_husk_burst", String(owner.actor_id), "", "cell=%s reason=%s damage=%d" % [str(cell), reason, damage])


static func expire_objects(battle) -> void:
	var expired: Array[Vector2i] = []
	for cell in battle.beacons:
		var beacon: Dictionary = battle.beacons[cell]
		var expiry: int = int(beacon.get("expires_turn", -1))
		if str(beacon.get("kind", "")).begins_with("summer_") and int(beacon.get("health", 0)) > 0 and expiry > 0 and battle.turn_number >= expiry:
			expired.append(cell)
	for cell in expired:
		var beacon: Dictionary = battle.beacons[cell]
		beacon["health"] = 0
		battle.beacons[cell] = beacon
		if str(beacon.get("kind", "")) == "summer_decoy":
			_husk_burst(battle, cell, battle.actors.get(str(beacon.get("owner_id", ""))), "", "expired")
		battle._emit_event("summer_object_expired", str(beacon.get("owner_id", "")), str(beacon.get("id", "")), "kind=%s cell=%s" % [str(beacon.get("kind", "")), str(cell)])


static func on_boss_attack_resolved(battle, boss, action_id: String) -> void:
	if String(boss.archetype) != "boss_reversed_sun" or action_id != "reversed_sun":
		return
	var state: Dictionary = battle.summer_content_state
	if bool(state.get("molt_core_destroyed", false)):
		state["molt_core_destroyed"] = false
		battle._emit_event("summer_reversed_sun_weakened", boss.actor_id, "", "core_break_consumed=true")
	var stacks: int = int(state.get("reversed_stacks", 0)) + 1
	state["reversed_stacks"] = stacks
	battle._emit_event("summer_reversed_stack_changed", boss.actor_id, "", "stacks=%d/3" % mini(stacks, 3), {"stacks": mini(stacks, 3)})
	if stacks >= 3 and not bool(state.get("molt_pending", false)):
		state["molt_pending"] = true
		battle._emit_event("summer_reversed_molt_telegraph", boss.actor_id, "",
			"stacks=3/3 next=逆生蜕变", {"stacks": 3})
	battle.summer_content_state = state


static func reveal_pending_molt(battle) -> void:
	var state: Dictionary = battle.summer_content_state
	if not bool(state.get("molt_pending", false)) or bool(state.get("molt_core_spawned", false)):
		return
	var boss = battle.actors.get(String(state.get("boss_id", "")))
	if boss == null or not boss.is_alive():
		return
	if bool(state.get("molt_core_permanently_broken", false)):
		state["molt_core_spawned"] = true
		battle.summer_content_state = state
		battle._emit_event("summer_molt_core_unavailable", boss.actor_id, "", "reason=permanently_destroyed")
		return
	var spawned: bool = _spawn_boss_node(battle, boss, "summer_molt_core", "蜕变核心", 900, 0)
	if spawned:
		state["molt_core_spawned"] = true
		battle.summer_content_state = state
		battle._emit_event("summer_molt_core_revealed", boss.actor_id, "", "player_window=1_turn")


static func resolve_root_consume(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	var corpse_id: String = str(intent.metadata.get("corpse_id", ""))
	var corpse = battle.actors.get(corpse_id)
	if boss == null or not boss.is_alive() or corpse == null or corpse.team != "enemy" or not corpse.is_defeated():
		intent.cancel("root_consume_corpse_missing")
		return
	var amount: int = mini(boss.max_health - boss.health, roundi(float(boss.max_health) * 0.05))
	boss.health += amount
	boss.skill_charge = 0
	battle.actors.erase(corpse_id)
	intent.mark_resolved()
	battle._emit_event("summer_root_consumed_remains", boss.actor_id, corpse_id,
		"healed=%d" % amount, {"healed": amount})


static func resolve_reversed_molt(battle, intent) -> void:
	var boss = battle.actors.get(intent.source_actor_id)
	if boss == null or not boss.is_alive() or String(boss.archetype) != "boss_reversed_sun":
		intent.cancel("reversed_molt_source_missing")
		return
	var state: Dictionary = battle.summer_content_state
	if not bool(state.get("molt_pending", false)):
		intent.cancel("reversed_molt_not_pending")
		return
	for cell in battle.beacons.keys():
		var beacon: Dictionary = battle.beacons[cell]
		if str(beacon.get("kind", "")) == "summer_molt_core" and str(beacon.get("owner_id", "")) == String(boss.actor_id):
			beacon["health"] = 0
			battle.beacons[cell] = beacon
	state["molt_pending"] = false
	state["molt_core_spawned"] = false
	state["reversed_stacks"] = 0
	battle._emit_event("summer_reversed_stack_changed", boss.actor_id, "", "stacks=0/3", {"stacks": 0})
	state["molt_form"] = int(state.get("molt_form", 0)) + 1
	battle.summer_content_state = state
	boss.skill_charge = 0
	intent.mark_resolved()
	battle._emit_event("summer_reversed_molt_resolved", boss.actor_id, "",
		"form=%d core_broken=%s" % [int(state["molt_form"]), str(bool(state.get("molt_core_destroyed", false)))],
		{"form": int(state["molt_form"]), "core_broken": bool(state.get("molt_core_destroyed", false))})


static func on_boss_defeated(battle, boss) -> void:
	for cell in battle.beacons.keys():
		var beacon: Dictionary = battle.beacons[cell]
		if str(beacon.get("owner_id", "")) == String(boss.actor_id) and str(beacon.get("kind", "")).begins_with("summer_"):
			beacon["health"] = 0
			battle.beacons[cell] = beacon
	battle.summer_content_state = {}
	battle._emit_event("summer_boss_objects_cleared", boss.actor_id, "", "reason=boss_defeated")
