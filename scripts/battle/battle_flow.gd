class_name BattleFlow
extends RefCounted

## Turn boundaries, encounter setup and termination.
##
## Everything that decides "whose turn is it, is the fight over, what gets reset"
## lives here. The phase enum and the battle_finished signal stay on the
## controller because tests and the view read them from there.

const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const BattleActorScript = preload("res://scripts/actors/battle_actor.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const IntentPlannerScript = preload("res://scripts/battle/intent_planner.gd")
const IntentResolverScript = preload("res://scripts/battle/intent_resolver.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const LootCatalogScript = preload("res://scripts/battle/loot_catalog.gd")
const TacticalPressureScript = preload("res://scripts/battle/tactical_pressure.gd")
const MushroomBossRuntimeScript = preload("res://scripts/battle/mushroom_boss_runtime.gd")
const FragmentStoreScript = preload("res://scripts/fragments/fragment_store.gd")
const CollectibleBattleRuntimeScript = preload("res://scripts/battle/spring_collectible_battle_runtime.gd")


## Validates the whole setup before touching live state: a rejected call must
## leave the previous encounter exactly as it was.
static func start_encounter(
	battle,
	player_cell: Vector2i,
	enemy_cells: Array[Vector2i],
	obstacles: Array[Vector2i] = [],
	enemy_archetypes: Array[String] = [],
	character_ids: Array[String] = [],
	ally_cells: Array[Vector2i] = [],
	chest_items: Array[StringName] = [],
	ward_nodes: int = 0,
	deploy_zone_cells: Array[Vector2i] = [],
	defer_start: bool = false,
	enemy_stat_multiplier: float = 1.0, anomaly_overrides: Dictionary = {}
) -> bool:
	if battle.grid_size.x <= 0 or battle.grid_size.y <= 0 or battle.team_ap <= 0:
		return false
	if not is_finite(enemy_stat_multiplier) or enemy_stat_multiplier <= 0.0:
		return false
	var laws := EncounterLaws.resolve(anomaly_overrides, battle.team_ap)
	if laws.is_empty(): return false
	if not GridRulesScript.is_inside_bounds(player_cell, battle.grid_size):
		return false
	if enemy_cells.is_empty():
		return false
	if not enemy_archetypes.is_empty() and enemy_archetypes.size() != enemy_cells.size():
		return false
	for archetype in enemy_archetypes:
		if not EnemyCatalogScript.has_definition(archetype):
			return false

	# Deployed characters come from data. character_ids[0] takes player_cell and
	# every later one takes ally_cells[i - 1], so a roster and its cells must
	# agree in length before anything is spawned.
	var roster: Array[String] = []
	roster.append_array(character_ids)
	if roster.is_empty():
		roster.append(CharacterCatalogScript.default_id())
	if roster.size() != ally_cells.size() + 1:
		return false
	var seen_roster := {}
	for character_id in roster:
		if seen_roster.has(character_id): return false
		seen_roster[character_id] = true
		if not CharacterCatalogScript.has_definition(character_id):
			return false

	var spawn_cells: Array[Vector2i] = [player_cell]
	spawn_cells.append_array(ally_cells)
	var seen_cells: Dictionary = {}
	for cell in spawn_cells:
		if not GridRulesScript.is_inside_bounds(cell, battle.grid_size) or seen_cells.has(cell):
			return false
		seen_cells[cell] = true

	var candidate_blockers: Dictionary = {}
	for cell in obstacles:
		if not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
			return false
		candidate_blockers[cell] = true
	for cell in spawn_cells:
		if candidate_blockers.has(cell):
			return false

	var candidate_enemy_cells: Dictionary = {}
	for index in range(enemy_cells.size()):
		var anchor: Vector2i = enemy_cells[index]
		if not GridRulesScript.is_inside_bounds(anchor, battle.grid_size) or seen_cells.has(anchor):
			return false
		var archetype: String = EnemyCatalogScript.DEFAULT_ARCHETYPE if enemy_archetypes.is_empty() else enemy_archetypes[index]
		var profile: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
		if profile == null:
			return false
		var left: int = floori(float(profile.footprint_size.x - 1) / 2.0)
		var top: int = floori(float(profile.footprint_size.y - 1) / 2.0)
		for fy in range(profile.footprint_size.y):
			for fx in range(profile.footprint_size.x):
				var cell: Vector2i = anchor + Vector2i(fx - left, fy - top)
				if not GridRulesScript.is_inside_bounds(cell, battle.grid_size):
					return false
				if seen_cells.has(cell) or candidate_blockers.has(cell) or candidate_enemy_cells.has(cell):
					return false
				candidate_enemy_cells[cell] = true

	battle.ap.maximum = laws.ap_pool
	battle.law_overrides = anomaly_overrides.duplicate(true)
	battle.attenuation_k = laws.attenuation_k
	if battle.single_active_party and battle.run_state != null and not battle.run_state.party_loadouts.is_empty(): PartyLoadout.capture(battle)
	battle.actors.clear()
	battle.mushroom_boss_state = {}
	battle.beacons.clear()
	battle.dropped_loot.clear()
	battle.statuses.clear_all()
	battle.ledger.reset_for_encounter()
	battle.enemy_stat_multiplier = enemy_stat_multiplier
	TacticalPressureScript.reset_turn_tolerance(battle)
	battle.blocked_cells = candidate_blockers
	battle.intents.clear()
	battle.event_sequence = 0
	battle.turn_number = 0
	battle.battle_result = ""
	battle.damage_dealt = 0
	battle.damage_taken = 0
	battle.enemies_defeated = 0
	battle.hazards.clear()
	battle.deploy_zone = deploy_zone_cells.duplicate() if not deploy_zone_cells.is_empty() else default_deploy_zone(battle)
	battle.deploy_order.clear()
	battle.deploy_index = 0

	for index in range(roster.size()):
		var character_id: String = roster[index]
		var sheet: CharacterDefinition = CharacterCatalogScript.get_definition(character_id)
		var unit = BattleActorScript.new(character_id, "player", spawn_cells[index], sheet.max_health, String(sheet.character_id), sheet.attack, sheet.defense, sheet.magic_resistance)
		unit.character_id = sheet.character_id
		unit.portrait_path = sheet.portrait_path
		unit.full_illustration_path = sheet.full_illustration_path
		unit.battlefield_sprite_path = sheet.battlefield_sprite_path
		unit.battlefield_sprite_back_path = sheet.battlefield_sprite_back_path
		unit.glyph = sheet.glyph
		unit.display_name_zh = sheet.display_name_zh
		unit.role_label_zh = sheet.role_label_zh
		unit.resource_id = sheet.resource_id
		unit.resource_name_zh = sheet.resource_name_zh
		unit.resource_max = sheet.resource_max
		unit.ultimate_energy_max = maxi(1, sheet.ultimate_energy_max)
		unit.resource_current = 0
		unit.attenuation_k = battle.attenuation_k
		if battle.single_active_party:
			PartyLoadout.prepare_actor(battle, unit, index)
		elif index == 0 and battle.run_state != null:
			battle.run_state.apply_to_actor(unit)
		_apply_fragment_modules(unit, character_id)
		if battle.single_active_party and battle.run_state != null:
			var row: Dictionary = battle.run_state.party_loadouts[character_id]
			var hp: int = int(row.hero_health)
			unit.health = 0 if hp <= 0 else clampi(hp + unit.max_health - int(row.hero_max_health), 1, unit.max_health)
		battle.actors[character_id] = unit
		if index == 0:
			battle.active_character_id = roster[0]
		if battle.single_active_party and battle.run_state != null:
			battle.run_state.party_loadouts[character_id].hero_health = unit.health
			battle.run_state.party_loadouts[character_id].hero_max_health = unit.max_health
		# Legacy deployment places each role; rotation setup below keeps one slot.
		battle.deploy_order.append(character_id)
	for index in range(enemy_cells.size()):
		var cell: Vector2i = enemy_cells[index]
		var archetype := EnemyCatalogScript.DEFAULT_ARCHETYPE if enemy_archetypes.is_empty() else enemy_archetypes[index]
		var enemy_id := "%s_%02d" % [archetype, index]
		var profile: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
		var enemy_unit = EnemyActorFactory.create(profile, enemy_id, cell, -1, battle.enemy_stat_multiplier, battle.attenuation_k)
		# Start encounter with full charge so turn 1 immediately showcases each enemy's signature threat
		enemy_unit.skill_charge = 3
		TacticalPressureScript.init_enemy_pressure(enemy_unit)
		battle.actors[enemy_id] = enemy_unit
		if MushroomBossRuntimeScript.is_boss(enemy_unit):
			enemy_unit.skill_charge_max = 0

	# Configure after the full roster is spawned so initial spores can be linked
	# to the boss without being mistaken for its five later summons.
	var mushroom_boss_id := ""
	for actor_id in battle.actors:
		if MushroomBossRuntimeScript.is_boss(battle.actors[actor_id]):
			mushroom_boss_id = String(actor_id)
			break
	if not mushroom_boss_id.is_empty():
		MushroomBossRuntimeScript.configure(battle, mushroom_boss_id)

	var health_bonus_multiplier: float = maxf(1.0, battle.enemy_health_bonus_multiplier)
	if health_bonus_multiplier > 1.0:
		for actor_id in battle.actors:
			var enemy = battle.actors[actor_id]
			if enemy.team != "enemy" or not enemy.is_alive():
				continue
			enemy.max_health = maxi(1, roundi(float(enemy.max_health) * health_bonus_multiplier))
			enemy.health = enemy.max_health
		battle.ledger.collectible_flags["ashen_ticket_enemy_health_bonus_applied"] = health_bonus_multiplier - 1.0

	if battle.single_active_party: PartyRotation.setup(battle, roster)

	# Spawn 2 Relic Beacons as stationary defense objectives on the board
	_spawn_default_beacons(battle, spawn_cells, enemy_cells, candidate_blockers, chest_items)
	# After the chests, so a node never lands on one and the fight still has the
	# loot the player expects.
	if ward_nodes > 0:
		battle.spawn_ward_nodes(ward_nodes)

	# §11.1: the board, the enemies, the obstacles and the chests are all placed
	# before deployment, and the deployment phase itself spends no AP, advances no
	# turn and lets no enemy act. So the only thing "defer" changes is that the
	# first player turn waits for request_begin_battle().
	if defer_start:
		battle.phase = battle.BattlePhase.DEPLOY
		if battle.single_active_party and battle.get_defender() == null:
			finish_battle(battle, "defeat")
			return true
		battle.turn_number = 0
		battle.ap.reset()
		battle._emit_event("deployment_started", "", "", "zone=%d roster=%d" % [battle.deploy_zone.size(), battle.deploy_order.size()])
		return true
	battle.phase = battle.BattlePhase.PLAYER
	if battle.single_active_party and battle.get_defender() == null:
		finish_battle(battle, "defeat")
		return true
	begin_player_turn(battle)
	return true


static func _apply_fragment_modules(unit, character_id: String) -> void:
	var store = FragmentStoreScript.load_store()
	if store == null:
		push_warning("BattleFlow: fragment inventory is invalid; this encounter uses character base stats.")
		return
	for stat in FragmentCatalog.STAT_KEYS:
		unit.fragment_bonuses[stat] = store.total_bonus(character_id, stat)
	var hp_bonus: float = unit.fragment_bonuses.health
	var old_max := maxi(1, int(unit.max_health))
	var old_health := int(unit.health)
	var new_max := maxi(1, roundi(float(old_max) * (1.0 + hp_bonus / 100.0)))
	unit.max_health = new_max
	unit.health = clampi(roundi(float(old_health) * float(new_max) / float(old_max)), 1, new_max)
	unit.attack = maxi(0, roundi(float(unit.attack) * (1.0 + store.total_bonus(character_id, "attack") / 100.0)))
	unit.defense = maxi(0, roundi(float(unit.defense) * (1.0 + store.total_bonus(character_id, "defense") / 100.0)))
	unit.magic_resistance = maxi(0, roundi(float(unit.magic_resistance) * (1.0 + store.total_bonus(character_id, "magic_resistance") / 100.0)))
	unit.crit_rate = clampf(store.total_bonus(character_id, "crit_rate"), 0.0, 100.0)
	unit.crit_damage = 150.0 + store.total_bonus(character_id, "crit_damage")
	unit.healing_efficiency = store.total_bonus(character_id, "healing_efficiency")


static func _spawn_default_beacons(
	battle,
	spawn_cells: Array[Vector2i],
	enemy_cells: Array[Vector2i],
	blockers: Dictionary,
	fixed_items: Array[StringName] = []
) -> void:
	var preferred: Array[Vector2i] = [
		Vector2i(1, 5),
		Vector2i(3, 1),
		Vector2i(5, 2),
		Vector2i(2, 6),
		Vector2i(1, 2),
		Vector2i(4, 1),
	]
	var used: Dictionary = {}
	for c in spawn_cells:
		used[c] = true
	for c in enemy_cells:
		used[c] = true
	for c in blockers:
		used[c] = true
	# Large units reserve their complete footprint; relic chests must not spawn
	# inside the visual or collision area of the 3x3 mushroom boss.
	for occupied_cell in battle.get_occupied_cells():
		used[occupied_cell] = true
	var owned_mods: Array[StringName] = []
	var excluded_upgrades: Array[StringName] = []
	if battle.run_state != null:
		owned_mods = battle.run_state.mods.duplicate()
		for bag_item in battle.run_state.backpack:
			if str(bag_item.get("kind", "")) == LootCatalogScript.KIND_SKILL_UPGRADE:
				excluded_upgrades.append(StringName(str(bag_item.get("id", ""))))
	var roster: Array[String] = (battle.party_order if battle.single_active_party else battle.deploy_order).duplicate()
	var placed: int = 0
	for c in preferred:
		if placed >= 2:
			break
		if not GridRulesScript.is_inside_bounds(c, battle.grid_size) or used.has(c):
			continue
		if _would_seal_enemy_exit(battle, c, enemy_cells, blockers, used):
			continue
		if _blocks_enemy_spawn_sightline(battle, c, enemy_cells, spawn_cells):
			continue
		placed += 1
		used[c] = true
		var loot: Dictionary = {}
		if placed <= fixed_items.size():
			var fixed_id: StringName = fixed_items[placed - 1]
			loot = LootCatalogScript.get_item(fixed_id)
			if loot.is_empty():
				push_error("LevelCatalog: unknown chest item id '%s', falling back to a random roll" % str(fixed_id))
			elif not LootCatalogScript.is_item_usable_by_roster(loot, roster):
				loot = {}
		if loot.is_empty():
			loot = LootCatalogScript.roll_item_for_roster(roster, owned_mods, excluded_upgrades)
		if str(loot.get("kind", "")) == LootCatalogScript.KIND_SKILL_UPGRADE:
			excluded_upgrades.append(StringName(str(loot.get("id", ""))))
		battle.beacons[c] = {
			"id": "beacon_%02d" % placed,
			"cell": c,
			"health": 2,
			"max_health": 2,
			"opened": false,
			# A chest is a solid box: it blocks both movement and sight, unlike the
			# 结界 nodes, which §15.2 limits to movement.
			"blocks_sight": true,
			"loot": loot,
		}


## A chest may sit beside an enemy only when it does not take away that
## enemy's final legal orthogonal exit. This matters for ranged units deployed
## against the top edge with their neighbours already occupying both sides.
static func _would_seal_enemy_exit(
	battle,
	candidate: Vector2i,
	enemy_cells: Array[Vector2i],
	blockers: Dictionary,
	used: Dictionary
) -> bool:
	for enemy_cell in enemy_cells:
		if GridRulesScript.manhattan_distance(candidate, enemy_cell) != 1:
			continue
		var has_alternative_exit := false
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbour: Vector2i = enemy_cell + direction
			if neighbour == candidate:
				continue
			if not GridRulesScript.is_inside_bounds(neighbour, battle.grid_size):
				continue
			if blockers.has(neighbour) or used.has(neighbour):
				continue
			has_alternative_exit = true
			break
		if not has_alternative_exit:
			return true
	return false

## Do not put a solid relic chest directly on an enemy's initial firing ray
## toward a deployed player. The chest would otherwise suppress an intended
## opening mark/shot before either side has had a chance to reposition.
static func _blocks_enemy_spawn_sightline(
	battle,
	candidate: Vector2i,
	enemy_cells: Array[Vector2i],
	spawn_cells: Array[Vector2i]
) -> bool:
	for enemy_cell in enemy_cells:
		for player_cell in spawn_cells:
			var dx: int = player_cell.x - enemy_cell.x
			var dy: int = player_cell.y - enemy_cell.y
			if not (dx == 0 or dy == 0 or absi(dx) == absi(dy)):
				continue
			var step := Vector2i(signi(dx), signi(dy))
			var cursor: Vector2i = enemy_cell + step
			while cursor != player_cell:
				if cursor == candidate:
					return true
				cursor += step
	return false

static func start_enemy_phase_stepped(battle) -> bool:
	if battle.phase != battle.BattlePhase.PLAYER:
		return false
	expire_oath_shields_for_current_turn(battle)
	var expired_statuses: int = battle.statuses.expire_all_boundary(&"player_phase_end")
	if expired_statuses > 0:
		battle._emit_event("statuses_expired", "", "", "boundary=player_phase_end count=%d" % expired_statuses)
	var ap_remaining: int = battle.ap.current
	battle.ap.clear()
	TacticalPressureScript.reset_turn_tolerance(battle)
	battle.phase = battle.BattlePhase.ENEMY
	battle._emit_event("turn_ended", battle.active_character_id, "", "turn=%d" % battle.turn_number, {"ap_remaining": ap_remaining})
	return true


static func resolve_next_enemy_intent(battle) -> bool:
	return IntentResolverScript.resolve_one_active(battle)


static func finish_enemy_phase_stepped(battle) -> void:
	IntentResolverScript.finish_phase(battle)


## §11.1 部署区. The document leaves the shape open ("部署区形状可变化"), so the
## default is stated in one place - the southern three rows, the edge the hero
## already enters from - and a level that wants another shape passes its own
## cells through `EncounterDefinition.deploy_cells`.
const DEFAULT_DEPLOY_ROWS: int = 3


static func default_deploy_zone(battle) -> Array[Vector2i]:
	var zone: Array[Vector2i] = []
	var start_row: int = maxi(0, battle.grid_size.y - DEFAULT_DEPLOY_ROWS)
	for y in range(start_row, battle.grid_size.y):
		for x in range(battle.grid_size.x):
			zone.append(Vector2i(x, y))
	return zone


## Places the next character waiting for deployment, or slides the last one
## already placed. §11.1 lets the player adjust before confirming, and with a
## one-character roster "the last one placed" is the same character, so a second
## tap simply relocates them.
static func request_deploy(battle, cell: Vector2i) -> bool:
	if battle.phase != battle.BattlePhase.DEPLOY:
		return false
	if battle.deploy_order.is_empty():
		return false
	if not battle.deploy_zone.has(cell):
		battle._emit_event("action_rejected", "", "", "outside_deploy_zone cell=%s" % str(cell))
		return false
	if battle.blocked_cells.has(cell):
		battle._emit_event("action_rejected", "", "", "deploy_on_obstacle cell=%s" % str(cell))
		return false
	var pending: bool = battle.deploy_index < battle.deploy_order.size()
	var actor_id: String = battle.deploy_order[battle.deploy_index] if pending else battle.deploy_order[battle.deploy_order.size() - 1]
	var occupant: String = _actor_at(battle, cell)
	if not occupant.is_empty() and occupant != actor_id:
		battle._emit_event("action_rejected", actor_id, occupant, "deploy_cell_taken cell=%s" % str(cell))
		return false
	var actor = battle.actors[actor_id]
	if actor == null or actor.team != "player":
		return false
	actor.cell = cell
	if pending:
		battle.deploy_index += 1
	battle._emit_event("actor_deployed", actor_id, "", "cell=%s placed=%d/%d" % [str(cell), battle.deploy_index, battle.deploy_order.size()])
	return true


## §11.1 "点击确认部署后才正式开始战斗". Only after the whole roster is placed:
## starting with a character still off the board would be a battle the player
## cannot act in.
static func request_begin_battle(battle) -> bool:
	if battle.phase != battle.BattlePhase.DEPLOY:
		return false
	if battle.deploy_index < battle.deploy_order.size():
		battle._emit_event("action_rejected", "", "", "deployment_incomplete %d/%d" % [battle.deploy_index, battle.deploy_order.size()])
		return false
	# Everything that "fires at battle start" - resource gain, ultimate energy,
	# relic procs - lives inside begin_player_turn, so deferring that call is what
	# keeps them out of deployment without a second list of exceptions.
	battle.phase = battle.BattlePhase.PLAYER
	begin_player_turn(battle)
	battle._emit_event("battle_started", battle.active_character_id, "", "turn=%d" % battle.turn_number)
	return true


static func _actor_at(battle, cell: Vector2i) -> String:
	# Use the battle's single occupancy authority so actors, relic chests and
	# ward nodes all reserve their cells. Undeployed party members are removed
	# from the temporary view because their initial cells are not placements.
	var occupied: Dictionary = battle.get_occupied_cells()
	var pending_ids: Dictionary = {}
	for pending_index in range(battle.deploy_index, battle.deploy_order.size()):
		var pending_id: String = battle.deploy_order[pending_index]
		pending_ids[pending_id] = true
		var pending_actor = battle.actors.get(pending_id)
		if pending_actor != null and str(occupied.get(pending_actor.cell, "")) == pending_id:
			occupied.erase(pending_actor.cell)

	# Multiple party members may share placeholder coordinates before they are
	# deployed. Removing a pending placeholder must never erase a placed actor
	# that now occupies that same cell.
	for actor_id in battle.actors:
		var placed_id := String(actor_id)
		if pending_ids.has(placed_id):
			continue
		var placed_actor = battle.actors[actor_id]
		if placed_actor.blocks_cell():
			occupied[placed_actor.cell] = placed_id
	return str(occupied.get(cell, ""))


static func end_player_turn(battle) -> bool:
	if battle.phase != battle.BattlePhase.PLAYER:
		return false
	expire_oath_shields_for_current_turn(battle)
	var expired_statuses: int = battle.statuses.expire_all_boundary(&"player_phase_end")
	if expired_statuses > 0:
		battle._emit_event("statuses_expired", "", "", "boundary=player_phase_end count=%d" % expired_statuses)
	var ap_remaining: int = battle.ap.current
	battle.ap.clear()
	TacticalPressureScript.reset_turn_tolerance(battle)
	battle.phase = battle.BattlePhase.ENEMY
	battle._emit_event("turn_ended", battle.active_character_id, "", "turn=%d" % battle.turn_number, {"ap_remaining": ap_remaining})
	IntentResolverScript.resolve_phase(battle)
	return true


static func expire_oath_shields_for_current_turn(battle) -> void:
	var expired_ids: Array[String] = []
	for actor_id in battle.ledger.oath_shield_expiry_turn.keys():
		if int(battle.ledger.oath_shield_expiry_turn[actor_id]) <= battle.turn_number:
			expired_ids.append(String(actor_id))
	for actor_id in expired_ids:
		if battle.actors.has(actor_id):
			var actor = battle.actors[actor_id]
			var removed: int = actor.shield
			actor.shield = 0
			battle._emit_event("oath_shield_expired", actor_id, actor_id, "removed=%d turn=%d" % [removed, battle.turn_number])
		battle.ledger.oath_shield_expiry_turn.erase(actor_id)


## Temp shields from 结界守护 (§15.2) live on the actor. Swept at the start of a
## player turn, the same boundary the player's oath shield uses, so both kinds of
## shield expire where the player expects them to.
static func _expire_enemy_stance_shields(battle) -> void:
	for actor_id in battle.actors:
		var actor = battle.actors[actor_id]
		if actor.team != "enemy" or actor.shield_expiry_turn < 0:
			continue
		if battle.turn_number < actor.shield_expiry_turn:
			continue
		var removed: int = actor.shield
		actor.shield = 0
		actor.shield_expiry_turn = -1
		if removed > 0:
			battle._emit_event("enemy_shield_expired", String(actor_id), String(actor_id), "removed=%d turn=%d" % [removed, battle.turn_number])


static func begin_player_turn(battle) -> void:
	var expired_statuses: int = battle.statuses.expire_all_boundary(&"player_phase_start")
	if expired_statuses > 0:
		battle._emit_event("statuses_expired", "", "", "boundary=player_phase_start count=%d" % expired_statuses)
	battle.turn_number += 1
	SupplyFoodEffects.tick(battle)
	battle.ap.reset()
	_expire_enemy_stance_shields(battle)
	# Ground hazards run on the same player-turn clock: sweep the lapsed ones
	# first, then bill whoever is still standing on a live tile. Doing it in the
	# other order would charge for a tile that expires this very turn.
	HazardFieldScript.expire(battle)
	if HazardFieldScript.tick_player_turn_start(battle) > 0:
		battle._check_battle_end()
		if battle.phase == battle.BattlePhase.FINISHED:
			return
	battle.ledger.reset_for_player_turn()
	TacticalPressureScript.reset_turn_tolerance(battle)
	for actor_id in battle.actors.keys():
		var player_actor = battle.actors[actor_id]
		if player_actor.team != "player" or not player_actor.is_alive():
			continue
		var energy_before: int = player_actor.ultimate_energy
		player_actor.gain_ultimate_energy(1)
		if player_actor.ultimate_energy != energy_before:
			battle._emit_event("ultimate_energy_gained", String(actor_id), String(actor_id), "source=player_turn_start energy=%d" % player_actor.ultimate_energy)
	# §19: one stack at turn start, outside the per-turn action budget.
	for actor_id in battle.actors:
		var member = battle.actors[actor_id]
		if member.team == "player" and member.is_alive() and member.has_resource():
			member.gain_resource(1)
	SupplyFoodEffects.grant_turn_ap(battle)
	battle.phase = battle.BattlePhase.PLAYER
	# The commanded member may have gone down during the enemy phase. Hand command
	# to the first one still standing, otherwise the turn starts on a character
	# who cannot act and nothing on screen says why.
	var active = battle.get_active_character()
	if active == null or not active.is_alive():
		for actor_id in battle.actors:
			var member = battle.actors[actor_id]
			if member.team == "player" and member.is_alive():
				battle.active_character_id = String(actor_id)
				break
	battle.intents = IntentPlannerScript.plan(battle)
	CollectibleBattleRuntimeScript.on_intents_planned(battle)
	# Emitted after the handover above, so the id is the member who actually
	# holds command for this turn - the view rebuilds the bar from this event.
	battle._emit_event("player_turn_started", battle.active_character_id, "", "turn=%d" % battle.turn_number)


static func check_battle_end(battle) -> void:
	if battle.phase == battle.BattlePhase.FINISHED:
		return
	PartyRotation.ensure_active(battle)
	# §12: defeat only when the whole party is down. A single downed member is
	# still revivable while anyone else stands. Any party counts - naming Sevrin
	# here meant a party without him could never lose.
	var party_size := 0
	var living_party := 0
	for actor in battle.actors.values():
		if actor.team != "player":
			continue
		party_size += 1
		if actor.is_alive():
			living_party += 1
	if party_size > 0 and living_party == 0:
		finish_battle(battle, "defeat")
		return
	var living_enemies := 0
	for actor in battle.actors.values():
		if actor.team == "enemy" and actor.is_alive():
			living_enemies += 1
	if living_enemies == 0:
		finish_battle(battle, "victory")


static func finish_battle(battle, result: String) -> void:
	if battle.phase == battle.BattlePhase.FINISHED:
		return
	MushroomBossRuntimeScript.cancel_unresolved_spores(battle)
	MushroomBossRuntimeScript.restore_temporary_max_health(battle)
	if battle.run_state != null and battle.run_state.mushroom_war_spirit_enabled:
		var final_stacks: int = battle.run_state.mushroom_war_spirit_stacks
		battle.run_state.mushroom_war_spirit_stacks = 0
		battle._emit_event("mushroom_war_spirit_cleared", "", "",
			"reason=battle_finished previous_stacks=%d" % final_stacks,
			{"previous_stacks": final_stacks})
	battle.phase = battle.BattlePhase.FINISHED
	battle.battle_result = result
	for intent in battle.intents:
		if intent.state == BattleIntentScript.IntentState.ACTIVE:
			intent.cancel("battle_finished")
	var removed_statuses: int = battle.statuses.clear_all()
	if removed_statuses > 0:
		battle._emit_event("statuses_cleared", "", "", "reason=battle_finished count=%d" % removed_statuses)
	battle.battle_finished.emit(result)
	battle._emit_event("battle_" + result, "", "", result)
