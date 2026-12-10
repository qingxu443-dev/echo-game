extends RefCounted

## Places the two relic chests after actors, obstacles and fixed loot have been
## placed. The candidates must not trap an enemy or erase its opening sightline.
const GridRulesScript = preload("res://scripts/battle/grid_rules.gd")
const LootCatalogScript = preload("res://scripts/battle/loot_catalog.gd")


static func spawn_default_beacons(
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
		if _blocks_enemy_spawn_sightline(c, enemy_cells, spawn_cells):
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
			"blocks_sight": true,
			"loot": loot,
		}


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


static func _blocks_enemy_spawn_sightline(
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
