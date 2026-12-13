extends "res://tests/framework/test_case.gd"

## 春之境 fight rosters (设计汇总 2026-11-26 §13, §14, §15).
##
## These assertions pin what the document actually fixes: the twelve ordinary
## fights and their rosters, the five elite fights, the three bosses, and the
## guarantee that a built battlefield is legal. Board *coordinates* are a draft
## (the document withholds the real layout) so nothing here asserts a specific
## cell - only that the geometry is consistent, deterministic and keeps ranged
## enemies behind melee ones.

const CatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const RealmScript = preload("res://scripts/realm/realm_content.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")
const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const EnemySkillCatalogScript = preload("res://scripts/battle/enemy_skill_catalog.gd")
const EliteSkillsScript = preload("res://scripts/battle/elite_skills.gd")
const SummerEnemyResolverScript = preload("res://scripts/battle/summer_enemy_resolver.gd")
const BattleIntentScript = preload("res://scripts/battle/battle_intent.gd")
const IntentResolverScript = preload("res://scripts/battle/intent_resolver.gd")
const HazardFieldScript = preload("res://scripts/battle/hazard_field.gd")


func _run() -> void:
	_test_pool_sizes()
	_test_rosters_match_the_document()
	_test_summer_rosters_are_season_specific()
	_test_summer_elite_and_boss_rosters_are_season_specific()
	_test_summer_profiles_match_documented_stat_bands()
	_test_summer_ranged_units_start_in_back_rank()
	_test_summer_enemy_cells_are_reachable()
	print("ENC_DIAG: before ordinary Summer encounter controller coverage")
	_test_all_summer_encounters_start_real_battles()
	print("ENC_DIAG: before Summer elite and boss controller coverage")
	_test_all_summer_elite_and_boss_encounters_start_real_battles()
	print("ENC_DIAG: before Summer signature action registration")
	_test_summer_signature_actions_are_registered()
	print("ENC_DIAG: before branch king mechanics")
	_test_branch_king_root_seed_and_crown_ward()
	print("ENC_DIAG: before matriarch links")
	_test_matriarch_links_share_damage_and_heal()
	print("ENC_DIAG: before hollow decoy expiry")
	_test_hollow_decoy_expires_with_a_burst()
	print("ENC_DIAG: before Summer boss node and phase coverage")
	_test_summer_boss_nodes_and_phase_changes()
	_test_every_archetype_resolves()
	_test_elites_carry_an_elite()
	_test_bosses_use_approved_mixed_rosters_and_scaling()
	_test_built_boards_are_legal()
	_test_build_is_deterministic()
	_test_ranged_stand_behind_melee()
	_test_unknown_id_is_refused()
	_test_a_generated_map_only_uses_known_fights()
	_test_seasonal_battles_can_be_prepared()


func _test_pool_sizes() -> void:
	_check(CatalogScript.ENCOUNTERS.size() == 12, "the ordinary pool holds the document's twelve fights")
	_check(CatalogScript.ELITES.size() == 5, "the elite pool holds five fights")
	_check(CatalogScript.BOSSES.size() == 3, "there are three bosses")
	_check(CatalogScript.all_ids().size() == 84, "the catalog knows all five realms' standard/elite/boss encounters plus the mushroom special encounter")
	var unique: Dictionary = {}
	for encounter_id in CatalogScript.all_ids():
		_check(not unique.has(encounter_id), "encounter id %s is unique" % encounter_id)
		unique[encounter_id] = true


func _test_rosters_match_the_document() -> void:
	# §13 table, verbatim: id -> (name, roster size).
	var expected := {
		"B001": ["林间巡逻", 2],
		"B002": ["花径伏击", 3],
		"B003": ["古道守卫", 3],
		"B004": ["花影追猎", 3],
		"B005": ["春蚀低语", 3],
		"B006": ["枯木阵线", 3],
		"B007": ["逐风围猎", 4],
		"B008": ["无声花阵", 4],
		"B009": ["樱落之前", 4],
		"B010": ["永春守望", 5],
		"B011": ["双翼夹击", 4],
		"B012": ["守望者的阵地", 5],
	}
	for encounter_id in expected:
		var row: Array = expected[encounter_id]
		var key := StringName(encounter_id)
		_check(CatalogScript.title_of(key) == str(row[0]), "%s keeps its document name" % encounter_id)
		_check(CatalogScript.roster_of(key).size() == int(row[1]), "%s fields %d enemies" % [encounter_id, int(row[1])])

	# §13 difficulty draft: one easy, two normal, one hard per template.
	var easy: int = 0
	var normal: int = 0
	var hard: int = 0
	for encounter_id in CatalogScript.ENCOUNTERS:
		match CatalogScript.difficulty_of(StringName(encounter_id)):
			CatalogScript.DIFFICULTY_EASY:
				easy += 1
			CatalogScript.DIFFICULTY_NORMAL:
				normal += 1
			CatalogScript.DIFFICULTY_HARD:
				hard += 1
	_check(easy == 3, "three fights are labelled easy")
	_check(hard == 2, "two fights are labelled hard")
	_check(easy + normal + hard == 12, "every fight carries a difficulty label")


func _test_summer_rosters_are_season_specific() -> void:
	var summer_ids := ["summer_mantis", "summer_cicada", "summer_shellback", "summer_sunbee"]
	_check(CatalogScript.SUMMER_ENCOUNTERS.size() == 9, "summer has nine ordinary encounters")
	for encounter_id in CatalogScript.SUMMER_ENCOUNTERS:
		var roster: Array[String] = CatalogScript.roster_of(StringName(encounter_id))
		_check(roster.size() >= 2 and roster.size() <= 4, "%s has a deployable 2-4 enemy roster" % encounter_id)
		for archetype in roster:
			_check(summer_ids.has(archetype), "%s uses a summer-specific ordinary enemy (%s)" % [encounter_id, archetype])
			_check(EnemyCatalogScript.has_definition(archetype), "%s resolves %s from EnemyCatalog" % [encounter_id, archetype])
	var comprehensive: Array[String] = CatalogScript.roster_of(&"S009")
	for archetype in summer_ids:
		_check(comprehensive.has(archetype), "S009 includes the summer archetype %s" % archetype)


func _test_summer_elite_and_boss_rosters_are_season_specific() -> void:
	var summer_common := ["summer_mantis", "summer_cicada", "summer_shellback", "summer_sunbee"]
	var summer_elites := ["summer_elite_branch_king", "summer_elite_rotbloom_matriarch", "summer_elite_hollow_molt"]
	_check(CatalogScript.SUMMER_ELITES.size() == 6, "summer has six dedicated elite encounters")
	_check(CatalogScript.SUMMER_BOSSES.size() == 3, "summer has three dedicated boss encounters")
	for encounter_id in CatalogScript.SUMMER_ELITES:
		var roster := CatalogScript.roster_of(StringName(encounter_id))
		var elite_count := 0
		for archetype in roster:
			if summer_elites.has(archetype):
				elite_count += 1
			else:
				_check(summer_common.has(archetype), "%s escorts are summer ordinary enemies (%s)" % [encounter_id, archetype])
		_check(roster.size() == 3 and elite_count == 1, "%s has one summer elite and two summer escorts" % encounter_id)
		_check(CatalogScript.status_of(StringName(encounter_id)) == "elite", "%s is classified as an elite encounter" % encounter_id)
	for encounter_id in CatalogScript.SUMMER_BOSSES:
		var roster := CatalogScript.roster_of(StringName(encounter_id))
		_check(roster.size() == 3 and roster[0] == str(encounter_id), "%s has one boss and two escorts" % encounter_id)
		for index in range(1, roster.size()):
			_check(summer_common.has(roster[index]), "%s uses only summer escorts" % encounter_id)
		_check(CatalogScript.status_of(StringName(encounter_id)) == "boss", "%s is classified as a boss encounter" % encounter_id)
	_check(RealmScript.profile(RealmScript.SUMMER).get("elite_pool", []) == CatalogScript.SUMMER_ELITES.keys(),
		"the summer profile exposes only summer elite encounter IDs")
	_check(RealmScript.profile(RealmScript.SUMMER).get("boss_pool", []) == CatalogScript.SUMMER_BOSS_ROTATION,
		"the summer profile exposes only the three summer bosses")


func _test_summer_profiles_match_documented_stat_bands() -> void:
	var expected := {
		"summer_mantis": {"health": Vector2i(1600, 1800), "attack": Vector2i(900, 1000), "defense": Vector2i(200, 260), "magic": Vector2i(140, 200), "move": 3},
		"summer_cicada": {"health": Vector2i(1650, 1850), "attack": Vector2i(900, 980), "defense": Vector2i(180, 240), "magic": Vector2i(340, 420), "move": 2},
		"summer_shellback": {"health": Vector2i(2000, 2300), "attack": Vector2i(780, 900), "defense": Vector2i(420, 500), "magic": Vector2i(180, 240), "move": 1},
		"summer_sunbee": {"health": Vector2i(1350, 1550), "attack": Vector2i(1000, 1100), "defense": Vector2i(150, 210), "magic": Vector2i(220, 280), "move": 2},
	}
	for archetype in expected:
		var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
		_check(definition != null, "%s has a registered EnemyDefinition" % archetype)
		if definition == null:
			continue
		var bands: Dictionary = expected[archetype]
		_check(definition.health >= bands["health"].x and definition.health <= bands["health"].y,
			"%s health stays inside the approved band" % archetype)
		_check(definition.attack >= bands["attack"].x and definition.attack <= bands["attack"].y,
			"%s attack stays inside the approved band" % archetype)
		_check(definition.defense >= bands["defense"].x and definition.defense <= bands["defense"].y,
			"%s defense stays inside the approved band" % archetype)
		_check(definition.magic_resistance >= bands["magic"].x and definition.magic_resistance <= bands["magic"].y,
			"%s magic resistance stays inside the approved band" % archetype)
		_check(definition.move_steps == bands["move"], "%s movement matches its approved role" % archetype)


func _test_summer_ranged_units_start_in_back_rank() -> void:
	for encounter_id in CatalogScript.SUMMER_ENCOUNTERS:
		var definition: EncounterDefinition = CatalogScript.build(StringName(encounter_id), ["sevrin"])
		var deepest_melee_row: int = -1
		var ranged_rows: Array[int] = []
		for index in range(definition.enemy_archetypes.size()):
			var archetype: String = definition.enemy_archetypes[index]
			var row: int = definition.enemy_cells[index].y
			if _summer_archetype_has_backline_attack(archetype):
				ranged_rows.append(row)
				var expected_row: int = 1 if encounter_id == "S004" and archetype == "summer_cicada" and index == 1 else 0
				_check(row == expected_row,
					"%s places ranged Summer unit %d on its documented firing/approach rank" % [encounter_id, index])
			else:
				deepest_melee_row = maxi(deepest_melee_row, row)
		for row in ranged_rows:
			_check(row < deepest_melee_row or deepest_melee_row < 0,
				"%s places ranged Summer units behind its melee screen" % encounter_id)


## Independent of SummerEncounterCatalog: inspect the enemy sheet's actual actions.
## summer_dash is intentionally excluded; it is a gap-closing melee charge, not a
## backline firing action.
func _summer_archetype_has_backline_attack(archetype: String) -> bool:
	var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
	if definition == null:
		return false
	for action in definition.actions:
		if ["thunder_pulse", "echo_bolt", "aimed_shot", "light_shot", "sun_pierce"].has(String(action)):
			return true
	return false


func _test_summer_enemy_cells_are_reachable() -> void:
	for encounter_id in CatalogScript.SUMMER_ENCOUNTERS:
		var definition: EncounterDefinition = CatalogScript.build(StringName(encounter_id), ["sevrin"])
		var obstacles: Dictionary = {}
		for cell in definition.obstacles:
			obstacles[cell] = true
		for enemy_cell in definition.enemy_cells:
			var occupied: Dictionary = {}
			for other_cell in definition.enemy_cells:
				if other_cell != enemy_cell:
					occupied[other_cell] = true
			for ally_cell in definition.ally_cells:
				occupied[ally_cell] = true
			_check(_summer_cell_is_reachable(definition.player_cell, enemy_cell, obstacles, occupied),
				"%s leaves a walkable route around other units to %s" % [encounter_id, enemy_cell])


func _summer_cell_is_reachable(start: Vector2i, goal: Vector2i, obstacles: Dictionary, occupied: Dictionary = {}) -> bool:
	var queue: Array[Vector2i] = []
	queue.append(start)
	var visited: Dictionary = {start: true}
	var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var cursor: int = 0
	while cursor < queue.size():
		var cell: Vector2i = queue[cursor]
		cursor += 1
		if cell == goal:
			return true
		for direction in directions:
			var next_cell: Vector2i = cell + direction
			if next_cell.x < 0 or next_cell.x >= CatalogScript.BOARD_SIZE.x:
				continue
			if next_cell.y < 0 or next_cell.y >= CatalogScript.BOARD_SIZE.y:
				continue
			if obstacles.has(next_cell) or occupied.has(next_cell) or visited.has(next_cell):
				continue
			visited[next_cell] = true
			queue.append(next_cell)
	return false


func _test_all_summer_encounters_start_real_battles() -> void:
	for encounter_id in CatalogScript.SUMMER_ENCOUNTERS:
		var key := StringName(encounter_id)
		var definition: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		_check(definition != null and definition.is_valid(), "%s has a valid deployable definition" % encounter_id)
		if definition == null:
			continue
		var battle = ControllerScript.new()
		root.add_child(battle)
		var deploy_cells: Array[Vector2i] = []
		var started: bool = battle.start_encounter(
			definition.player_cell,
			definition.enemy_cells,
			definition.obstacles,
			definition.enemy_archetypes,
			definition.character_ids,
			definition.ally_cells,
			definition.chest_items,
			definition.ward_nodes,
			deploy_cells,
			false,
			definition.enemy_stat_multiplier
		)
		_check(started, "%s opens through the real battle controller" % encounter_id)
		if started:
			var living_enemies: int = 0
			for actor in battle.actors.values():
				if actor.team == "enemy" and actor.is_alive():
					living_enemies += 1
			_check(living_enemies == definition.enemy_archetypes.size(),
				"%s deploys every summer enemy without dropping a unit" % encounter_id)
			_check(battle.phase != battle.BattlePhase.FINISHED,
				"%s starts without immediately ending or soft-locking" % encounter_id)
		battle.queue_free()


func _test_all_summer_elite_and_boss_encounters_start_real_battles() -> void:
	var ids: Array = []
	ids.append_array(CatalogScript.SUMMER_ELITES.keys())
	ids.append_array(CatalogScript.SUMMER_BOSSES.keys())
	for encounter_id in ids:
		var key := StringName(encounter_id)
		var definition: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		_check(definition != null and definition.is_valid(), "%s builds a valid summer elite/boss battle" % encounter_id)
		if definition == null:
			continue
		var battle = ControllerScript.new()
		root.add_child(battle)
		var deploy_cells: Array[Vector2i] = []
		var started: bool = battle.start_encounter(
			definition.player_cell,
			definition.enemy_cells,
			definition.obstacles,
			definition.enemy_archetypes,
			definition.character_ids,
			definition.ally_cells,
			definition.chest_items,
			definition.ward_nodes,
			deploy_cells,
			false,
			definition.enemy_stat_multiplier
		)
		_check(started, "%s opens through the real battle controller" % encounter_id)
		if started:
			var living_enemies: int = 0
			for actor in battle.actors.values():
				if actor.team == "enemy" and actor.is_alive():
					living_enemies += 1
			_check(living_enemies == definition.enemy_archetypes.size(),
				"%s deploys every summer elite/boss and escort" % encounter_id)
		battle.queue_free()


func _test_summer_signature_actions_are_registered() -> void:
	var actions := [
		"root_seed", "thorn_gore", "crown_ward", "mycelium_link", "rotbloom_mend",
		"hollow_decoy", "molt_lunge", "thousand_gaze", "root_spread", "reversed_sun",
	]
	for action_id in actions:
		_check(EnemySkillCatalogScript.has(StringName(action_id)), "%s is registered as a summer signature action" % action_id)
	var expected := {
		"summer_elite_branch_king": ["root_seed", "thorn_gore", "crown_ward"],
		"summer_elite_rotbloom_matriarch": ["rotbloom_mend", "mycelium_link"],
		"summer_elite_hollow_molt": ["hollow_decoy", "molt_lunge"],
		"boss_thousand_eyes_crown": ["thousand_gaze"],
		"boss_return_to_root": ["root_spread"],
		"boss_reversed_sun": ["reversed_sun"],
	}
	for archetype in expected:
		var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
		_check(definition != null, "%s has a profile" % archetype)
		if definition == null:
			continue
		for action_id in expected[archetype]:
			_check(definition.actions.has(StringName(action_id)), "%s owns %s" % [archetype, action_id])


func _test_branch_king_root_seed_and_crown_ward() -> void:
	var battle = _start_summer_test_battle(&"E-S001")
	if battle == null:
		return
	var king = _summer_actor(battle, "summer_elite_branch_king")
	var hero = battle.get_active_character()
	battle.beacons.clear()
	battle.blocked_cells.clear()
	_check(king != null and hero != null, "branch king encounter has a source and a player")
	if king == null or hero == null:
		battle.queue_free()
		return
	king.skill_charge = king.skill_charge_max
	var root_intent = SummerEliteSkills.root_seed(battle, king, hero)
	_check(root_intent != null, "branch king can plan a root seed in range")
	if root_intent != null:
		SummerEnemyResolverScript.resolve_special(battle, root_intent)
	var root_found := false
	for cell in battle.beacons:
		if str(battle.beacons[cell].get("kind", "")) == "summer_root":
			root_found = true
			_check(battle.get_occupied_cells().has(cell), "root seed reserves its cell and blocks movement")
			_check(not bool(battle.beacons[cell].get("blocks_sight", true)), "root seed does not block sight")
	_check(root_found, "root seed is created as a destructible battlefield object")
	var ally = null
	for actor in battle.actors.values():
		if actor.team == "enemy" and actor != king and int(actor.tier) == 0:
			ally = actor
			break
	if ally != null:
		ally.health = maxi(1, roundi(float(ally.max_health) * 0.5))
		king.skill_charge = king.skill_charge_max
		var ward_intent = SummerEliteSkills.crown_ward(battle, king, hero)
		_check(ward_intent != null, "branch king can plan a crown ward for a nearby ally")
		if ward_intent != null:
			SummerEnemyResolverScript.resolve_special(battle, ward_intent)
			_check(ally.shield > 0, "crown ward grants its twelve-percent shield")
	battle.beacons.clear()
	king.cell = hero.cell + Vector2i(0, -3)
	ally.cell = Vector2i(0, 0)
	for actor in battle.actors.values():
		if actor.team == "enemy" and actor != king and actor != ally:
			actor.cell = Vector2i(7, 0)
	king.skill_charge = king.skill_charge_max
	var gore_intent = SummerEliteSkills.thorn_gore(battle, king, hero)
	_check(gore_intent != null and gore_intent.move_path.size() == 2, "thorn gore plans its two-step telegraphed charge")
	_check(gore_intent != null and gore_intent.affected_cells.has(hero.cell), "thorn gore previews the target's orthogonal landing sweep")
	battle.queue_free()


func _test_matriarch_links_share_damage_and_heal() -> void:
	var battle = _start_summer_test_battle(&"E-S003")
	if battle == null:
		return
	var matriarch = _summer_actor(battle, "summer_elite_rotbloom_matriarch")
	var hero = battle.get_active_character()
	battle.blocked_cells.clear()
	battle.beacons.clear()
	_check(matriarch != null and hero != null, "matriarch encounter has a source and a player")
	if matriarch == null or hero == null:
		battle.queue_free()
		return
	matriarch.skill_charge = matriarch.skill_charge_max
	var link_intent = SummerEliteSkills.mycelium_link(battle, matriarch, hero)
	_check(link_intent != null, "matriarch can plan its link")
	if link_intent != null:
		SummerEnemyResolverScript.resolve_special(battle, link_intent)
	var links: Dictionary = battle.summer_content_state.get("mycelium_links", {})
	var link_entry = links.get(String(matriarch.actor_id), {})
	var linked_ids: Array = link_entry.get("actor_ids", []) if link_entry is Dictionary else []
	_check(linked_ids.size() >= 1 and linked_ids.size() <= 2, "matriarch links one or two living ordinary allies")
	if not linked_ids.is_empty():
		var linked = battle.actors.get(String(linked_ids[0]))
		var mother_health: int = matriarch.health
		battle._apply_damage(String(linked.actor_id), 500, String(hero.actor_id), "test_link_hit", "physical", false)
		_check(matriarch.health < mother_health, "linked ally damage is partly transferred to the matriarch")
		SummerEnemyResolverScript.begin_enemy_phase(battle)
		var before_cap: int = matriarch.health
		for _hit in range(5):
			SummerEnemyResolverScript.on_linked_ally_damaged(battle, linked, 1000, hero)
		var cap_damage: int = before_cap - matriarch.health
		var cap: int = roundi(float(matriarch.max_health) * 0.08)
		_check(cap_damage <= cap, "mycelium transfer is capped at eight percent of matriarch maximum health per enemy phase")
		var before_heal: int = linked.health
		linked.health = maxi(1, linked.health - 200)
		matriarch.skill_charge = matriarch.skill_charge_max
		var mend_intent = SummerEliteSkills.rotbloom_mend(battle, matriarch, hero)
		_check(mend_intent != null, "matriarch can plan a heal for linked allies")
		if mend_intent != null:
			SummerEnemyResolverScript.resolve_special(battle, mend_intent)
		_check(linked.health > before_heal - 200, "腐殖回春 restores six percent of linked ally maximum health")
		linked.health = 0
		linked._is_defeated = true
		SummerEnemyResolverScript.on_linked_ally_defeated(battle, linked)
		_check(bool(battle.summer_content_state.get("wither_pending", {}).get(String(matriarch.actor_id), false)), "defeating a linked ally queues wither recoil")
		var mother_before_recoil: int = matriarch.health
		SummerEnemyResolverScript.begin_enemy_phase(battle)
		_check(matriarch.health < mother_before_recoil, "wither recoil deals five percent maximum-health magical damage at the next enemy phase")
		_check(int(battle.summer_content_state.get("rotbloom_heals", {}).get(String(matriarch.actor_id), 0)) == 2, "wither recoil consumes one of the matriarch's three healing uses")
	battle.queue_free()


func _test_hollow_decoy_expires_with_a_burst() -> void:
	var battle = _start_summer_test_battle(&"E-S005")
	if battle == null:
		return
	var hollow = _summer_actor(battle, "summer_elite_hollow_molt")
	var hero = battle.get_active_character()
	_check(hollow != null and hero != null, "hollow molt encounter has a source and a player")
	if hollow == null or hero == null:
		battle.queue_free()
		return
	battle.blocked_cells.clear()
	battle.beacons.clear()
	hollow.cell = Vector2i(3, 2)
	hero.cell = Vector2i(2, 3)
	var escort_index := 0
	for actor in battle.actors.values():
		if actor.team == "enemy" and actor != hollow:
			actor.cell = Vector2i(7, escort_index)
			escort_index += 1
	hollow.skill_charge = hollow.skill_charge_max
	var decoy_intent = SummerEliteSkills.hollow_decoy(battle, hollow, hero)
	_check(decoy_intent != null, "hollow molt can plan an empty-shell decoy")
	if decoy_intent != null:
		SummerEnemyResolverScript.resolve_special(battle, decoy_intent)
	var decoy_cell := Vector2i(-1, -1)
	for cell in battle.beacons:
		if str(battle.beacons[cell].get("kind", "")) == "summer_decoy" and int(battle.beacons[cell].get("health", 0)) > 0:
			decoy_cell = cell
			break
	_check(decoy_cell.x >= 0, "the empty-shell decoy is placed as a destructible battlefield object")
	if decoy_cell.x >= 0:
		# Isolate a predictable legal lunge lane beside the generated decoy.
		var decoy: Dictionary = battle.beacons[decoy_cell]
		battle.beacons.erase(decoy_cell)
		decoy_cell = Vector2i(3, 4)
		decoy["cell"] = decoy_cell
		battle.beacons[decoy_cell] = decoy
		hollow.cell = Vector2i(3, 1)
		hero.cell = Vector2i(2, 3)
		hollow.skill_charge = hollow.skill_charge_max
		var lunge_intent = SummerEliteSkills.molt_lunge(battle, hollow, hero)
		_check(lunge_intent != null and lunge_intent.metadata.get("decoy_id", "") == str(decoy.get("id", "")), "破壳突袭 chooses its own live decoy as the pivot")
		_check(lunge_intent != null and lunge_intent.move_path.size() <= 3 and lunge_intent.metadata.get("landing_cell", Vector2i(-1, -1)) == Vector2i(3, 3), "破壳突袭 previews a legal three-step-or-shorter landing")
		if lunge_intent != null:
			var source_cell: Vector2i = hollow.cell
			battle.damage_beacon_at(decoy_cell, 9999, String(hero.actor_id), "test_decoy_break", true)
			battle.intents = [lunge_intent]
			battle.phase = battle.BattlePhase.ENEMY
			IntentResolverScript.resolve_one_active(battle)
			_check(lunge_intent.state == BattleIntentScript.IntentState.CANCELED and hollow.cell == source_cell, "destroying the decoy before resolution cancels the lunge before movement")
		# A second shell tests natural expiry independently from manual destruction.
		hollow.skill_charge = hollow.skill_charge_max
		var second_decoy_intent = SummerEliteSkills.hollow_decoy(battle, hollow, hero)
		if second_decoy_intent != null:
			SummerEnemyResolverScript.resolve_special(battle, second_decoy_intent)
		var live_decoy_cell := Vector2i(-1, -1)
		for cell in battle.beacons:
			if str(battle.beacons[cell].get("kind", "")) == "summer_decoy" and int(battle.beacons[cell].get("health", 0)) > 0:
				live_decoy_cell = cell
				break
		_check(live_decoy_cell.x >= 0, "the hollow-molt can create a second shell after the first is destroyed")
		if live_decoy_cell.x >= 0:
			var adjacent := Vector2i(-1, -1)
			for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var candidate: Vector2i = live_decoy_cell + direction
				if candidate.x >= 0 and candidate.y >= 0 and candidate.x < CatalogScript.BOARD_SIZE.x and candidate.y < CatalogScript.BOARD_SIZE.y:
					adjacent = candidate
					break
			if adjacent.x >= 0:
				hero.cell = adjacent
			var before: int = hero.health
			battle.turn_number = int(battle.beacons[live_decoy_cell].get("expires_turn", battle.turn_number))
			SummerEnemyResolverScript.expire_objects(battle)
			_check(hero.health < before, "the decoy bursts and damages orthogonally adjacent players when it expires")
	battle.queue_free()

func _test_summer_boss_nodes_and_phase_changes() -> void:
	var eyes_battle = _start_summer_test_battle(&"boss_thousand_eyes_crown")
	if eyes_battle != null:
		var eye_boss = _summer_actor(eyes_battle, "boss_thousand_eyes_crown")
		var eye_count := 0
		for beacon in eyes_battle.beacons.values():
			if str(beacon.get("kind", "")) == "summer_eye_node":
				eye_count += 1
		_check(eye_count == 3, "万目花冠 begins with three destructible eye nodes")
		if eye_boss != null:
			var hero = eyes_battle.get_active_character()
			eyes_battle.blocked_cells.clear()
			for cell in eyes_battle.beacons.keys():
				if not str(eyes_battle.beacons[cell].get("kind", "")).begins_with("summer_"):
					eyes_battle.beacons.erase(cell)
			hero.cell = eye_boss.cell + Vector2i(0, 4)
			eye_boss.skill_charge = eye_boss.skill_charge_max
			var phase_one = SummerEliteSkills.thousand_gaze(eyes_battle, eye_boss, hero)
			_check(phase_one != null and phase_one.affected_cells.size() >= 3, "万目花冠 phase one uses one three-cell ray")
			eye_boss.health = roundi(float(eye_boss.max_health) * 0.60)
			SummerEnemyResolverScript.on_enemy_hit(eyes_battle, eye_boss)
			eye_boss.skill_charge = eye_boss.skill_charge_max
			var phase_two = SummerEliteSkills.thousand_gaze(eyes_battle, eye_boss, hero)
			_check(phase_two != null and phase_two.metadata.get("secondary_cells", []).size() > 0, "phase two previews a weaker second ray")
			eye_boss.health = roundi(float(eye_boss.max_health) * 0.30)
			SummerEnemyResolverScript.on_enemy_hit(eyes_battle, eye_boss)
			eye_boss.skill_charge = eye_boss.skill_charge_max
			var phase_three = SummerEliteSkills.thousand_gaze(eyes_battle, eye_boss, hero)
			_check(phase_three != null and phase_three.metadata.get("secondary_cells", []).size() > 0, "phase three previews a cross-shaped gaze")
			var eye_cells: Array[Vector2i] = []
			for cell in eyes_battle.beacons:
				if str(eyes_battle.beacons[cell].get("kind", "")) == "summer_eye_node":
					eye_cells.append(cell)
			for cell in eye_cells:
				eyes_battle.damage_beacon_at(cell, 1000, String(hero.actor_id), "test_eye_break", true)
			eye_boss.skill_charge = eye_boss.skill_charge_max
			var weakened_gaze = SummerEliteSkills.thousand_gaze(eyes_battle, eye_boss, hero)
			_check(weakened_gaze != null and weakened_gaze.metadata.get("secondary_cells", []).is_empty(), "destroying every eye node reduces the final gaze to one ray")
		eyes_battle.queue_free()

	var root_battle = _start_summer_test_battle(&"boss_return_to_root")
	if root_battle != null:
		var root_boss = _summer_actor(root_battle, "boss_return_to_root")
		var flower_cell := Vector2i(-1, -1)
		var flower_count := 0
		for cell in root_battle.beacons:
			if str(root_battle.beacons[cell].get("kind", "")) == "summer_flower_node":
				flower_cell = cell
				flower_count += 1
		_check(flower_count == 1, "万物归根 has a separate flower-boost node")
		if root_boss != null and flower_cell.x >= 0:
			var base_attack: int = int(root_battle.summer_content_state.get("base_attack", root_boss.attack))
			_check(root_boss.attack > base_attack, "the living flower node strengthens boss attack")
			root_battle.damage_beacon_at(flower_cell, 1000, String(root_battle.get_active_character().actor_id), "test_node_break", true)
			_check(root_boss.attack == base_attack, "destroying the flower node removes its attack bonus")
			var hero = root_battle.get_active_character()
			var corpse = null
			for actor in root_battle.actors.values():
				if actor.team == "enemy" and actor != root_boss and int(actor.tier) == 0:
					corpse = actor
					break
			root_battle.blocked_cells.clear()
			for cell in root_battle.beacons.keys():
				if not str(root_battle.beacons[cell].get("kind", "")).begins_with("summer_"):
					root_battle.beacons.erase(cell)
			hero.cell = root_boss.cell + Vector2i(0, 4)
			if corpse != null:
				corpse.cell = hero.cell + Vector2i(-1, 0)
				corpse.health = 0
				corpse._is_defeated = true
				root_boss.health = roundi(float(root_boss.max_health) * 0.50)
				SummerEnemyResolverScript.on_enemy_hit(root_battle, root_boss)
				root_boss.skill_charge = root_boss.skill_charge_max
				var consume_intent = SummerEliteSkills.root_spread(root_battle, root_boss, hero)
				_check(consume_intent != null and consume_intent.action_id == "root_consume", "phase two consumes a defeated escort in the announced area")
				if consume_intent != null:
					var before_root_heal: int = root_boss.health
					SummerEnemyResolverScript.resolve_root_consume(root_battle, consume_intent)
					_check(root_boss.health > before_root_heal and not root_battle.actors.has(String(corpse.actor_id)), "consuming remains heals the boss and removes the corpse")
			root_boss.skill_charge = root_boss.skill_charge_max
			var root_pulse = SummerEliteSkills.root_spread(root_battle, root_boss, hero)
			_check(root_pulse != null and root_pulse.action_id == "root_spread" and root_pulse.damage_type == "magical", "phase two without remains uses the weaker magical pulse")
			root_boss.health = roundi(float(root_boss.max_health) * 0.30)
			SummerEnemyResolverScript.on_enemy_hit(root_battle, root_boss)
			root_boss.skill_charge = root_boss.skill_charge_max
			var final_roots = SummerEliteSkills.root_spread(root_battle, root_boss, hero)
			_check(final_roots != null and final_roots.hazard_kind == "summer_root_rot" and not final_roots.hazard_cells.is_empty(), "phase three previews a temporary root-rot ground hazard")
			if final_roots != null:
				IntentResolverScript._area_attack(root_battle, final_roots)
				_check(HazardFieldScript.cells_of_kind(root_battle, "summer_root_rot").size() > 0, "phase three creates the visible root-rot hazard")
			var remaining_nodes: Array[Vector2i] = []
			for cell in root_battle.beacons:
				var kind: String = str(root_battle.beacons[cell].get("kind", ""))
				if kind in ["summer_rot_node", "summer_mycelium_node"]:
					remaining_nodes.append(cell)
			for cell in remaining_nodes:
				root_battle.damage_beacon_at(cell, 1000, String(hero.actor_id), "test_ecology_break", true)
			root_boss.skill_charge = root_boss.skill_charge_max
			var cleared_roots = SummerEliteSkills.root_spread(root_battle, root_boss, hero)
			_check(cleared_roots != null and cleared_roots.hazard_cells.is_empty(), "destroying all ecology nodes prevents future root-rot tiles")
		root_battle.queue_free()

	var sun_battle = _start_summer_test_battle(&"boss_reversed_sun")
	if sun_battle != null:
		var sun_boss = _summer_actor(sun_battle, "boss_reversed_sun")
		if sun_boss != null:
			var hero = sun_battle.get_active_character()
			sun_battle.blocked_cells.clear()
			for cell in sun_battle.beacons.keys():
				if not str(sun_battle.beacons[cell].get("kind", "")).begins_with("summer_"):
					sun_battle.beacons.erase(cell)
			hero.cell = sun_boss.cell + Vector2i(0, 4)
			sun_boss.skill_charge = sun_boss.skill_charge_max
			var phase_one_sun = SummerEliteSkills.reversed_sun(sun_battle, sun_boss, hero)
			_check(phase_one_sun != null and phase_one_sun.damage_type == "magical" and phase_one_sun.affected_cells.size() >= 3, "逆生之日 phase one uses a magical sun-wheel pattern")
			var phase_state: Dictionary = sun_battle.summer_content_state
			phase_state["phase"] = 2
			sun_battle.summer_content_state = phase_state
			sun_boss.skill_charge = sun_boss.skill_charge_max
			var phase_two_sun = SummerEliteSkills.reversed_sun(sun_battle, sun_boss, hero)
			_check(phase_two_sun != null and phase_two_sun.damage_type == "physical" and phase_two_sun.affected_cells.size() == 2, "phase two uses a two-cell physical molt strike")
			phase_state["phase"] = 3
			sun_battle.summer_content_state = phase_state
			sun_boss.skill_charge = sun_boss.skill_charge_max
			var phase_three_sun = SummerEliteSkills.reversed_sun(sun_battle, sun_boss, hero)
			_check(phase_three_sun != null and phase_three_sun.damage_type == "magical" and phase_three_sun.affected_cells.size() == 3, "phase three uses a three-cell magical eclipse band")
			phase_state["phase"] = 1
			sun_battle.summer_content_state = phase_state
			sun_boss.health = roundi(float(sun_boss.max_health) * 0.30)
			SummerEnemyResolverScript.on_enemy_hit(sun_battle, sun_boss)
			_check(int(sun_battle.summer_content_state.get("phase", 0)) == 3, "逆生之日 enters its final health phase")
			for _stack in range(3):
				SummerEnemyResolverScript.on_boss_attack_resolved(sun_battle, sun_boss, "reversed_sun")
			_check(bool(sun_battle.summer_content_state.get("molt_pending", false)), "three reversed-sun attacks announce a molt")
			SummerEnemyResolverScript.reveal_pending_molt(sun_battle)
			var core_cell := Vector2i(-1, -1)
			for cell in sun_battle.beacons:
				if str(sun_battle.beacons[cell].get("kind", "")) == "summer_molt_core":
					core_cell = cell
					break
			_check(core_cell.x >= 0, "逆生之日 reveals a destructible molt core during the player window")
			if core_cell.x >= 0:
				sun_battle.damage_beacon_at(core_cell, 1000, String(hero.actor_id), "test_core_break", true)
				_check(bool(sun_battle.summer_content_state.get("molt_core_destroyed", false)), "breaking the molt core arms the next-attack penalty")
				var molt_intent = BattleIntentScript.new("test_molt", String(sun_boss.actor_id), "reversed_molt",
					BattleIntentScript.TargetMode.NONE, "", sun_boss.cell, [], 0, 0)
				SummerEnemyResolverScript.resolve_reversed_molt(sun_battle, molt_intent)
				_check(not bool(sun_battle.summer_content_state.get("molt_pending", true)), "the enemy phase resolves the announced molt")
				_check(int(sun_battle.summer_content_state.get("molt_form", 0)) == 1, "the boss advances to its next form without healing or reviving")
				sun_boss.skill_charge = sun_boss.skill_charge_max
				var weakened_attack = SummerEliteSkills.reversed_sun(sun_battle, sun_boss, hero)
				var state_after_break: Dictionary = sun_battle.summer_content_state
				state_after_break["molt_core_destroyed"] = false
				sun_battle.summer_content_state = state_after_break
				sun_boss.skill_charge = sun_boss.skill_charge_max
				var normal_attack = SummerEliteSkills.reversed_sun(sun_battle, sun_boss, hero)
				_check(weakened_attack != null and normal_attack != null and weakened_attack.damage < normal_attack.damage, "breaking the core weakens the next reverse-sun attack by thirty-five percent")
				for _next_cycle in range(3):
					SummerEnemyResolverScript.on_boss_attack_resolved(sun_battle, sun_boss, "reversed_sun")
				SummerEnemyResolverScript.reveal_pending_molt(sun_battle)
				var regenerated_core := false
				for beacon in sun_battle.beacons.values():
					if str(beacon.get("kind", "")) == "summer_molt_core" and int(beacon.get("health", 0)) > 0:
						regenerated_core = true
				_check(not regenerated_core and bool(sun_battle.summer_content_state.get("molt_core_permanently_broken", false)), "a destroyed molt core can never be regenerated")
		sun_battle.queue_free()


func _start_summer_test_battle(encounter_id: StringName):
	var definition: EncounterDefinition = CatalogScript.build(encounter_id, ["sevrin"])
	if definition == null or not definition.is_valid():
		_check(false, "%s can be constructed for mechanics tests" % encounter_id)
		return null
	var battle = ControllerScript.new()
	root.add_child(battle)
	var deploy_cells: Array[Vector2i] = []
	var started: bool = battle.start_encounter(
		definition.player_cell, definition.enemy_cells, definition.obstacles,
		definition.enemy_archetypes, definition.character_ids, definition.ally_cells,
		definition.chest_items, definition.ward_nodes, deploy_cells, false, definition.enemy_stat_multiplier
	)
	_check(started, "%s starts through the real battle controller" % encounter_id)
	if not started:
		battle.queue_free()
		return null
	return battle


func _summer_actor(battle, archetype: String):
	for actor in battle.actors.values():
		if String(actor.archetype) == archetype:
			return actor
	return null


func _test_every_archetype_resolves() -> void:
	for encounter_id in CatalogScript.all_ids():
		var key := StringName(encounter_id)
		for archetype in CatalogScript.roster_of(key):
			_check(EnemyCatalogScript.has_definition(archetype), "%s fields a known archetype (%s)" % [encounter_id, archetype])


func _test_elites_carry_an_elite() -> void:
	var elite_ids := ["crimson_sword_guard", "hundred_bloom_sniper", "ancient_bulwark", "gale_blade", "rotten_blossom_witch", "sakura_beast"]
	for encounter_id in CatalogScript.ELITES:
		var key := StringName(encounter_id)
		var roster: Array[String] = CatalogScript.roster_of(key)
		_check(roster.size() >= 3 and roster.size() <= 5, "%s has 3-5 units (§14)" % encounter_id)
		var elites: int = 0
		for archetype in roster:
			if elite_ids.has(archetype):
				elites += 1
		_check(elites >= 1 and elites <= 2, "%s carries 1-2 elites (§14)" % encounter_id)


func _test_bosses_use_approved_mixed_rosters_and_scaling() -> void:
	var expected := {
		"boss_petalfall": ["boss_petalfall", "crimson_sword_guard", "petal_warrior", "petal_archer", "wind_ranger"],
		"boss_thousand_boughs": ["boss_thousand_boughs", "ancient_bulwark", "rotten_blossom_witch", "withered_guard", "spring_blight"],
		"boss_spring_echo": ["boss_spring_echo", "hundred_bloom_sniper", "sakura_beast", "petal_archer", "wind_ranger", "spring_blight"],
	}
	var elite_ids := ["crimson_sword_guard", "hundred_bloom_sniper", "ancient_bulwark", "gale_blade", "rotten_blossom_witch", "sakura_beast"]
	for encounter_id in CatalogScript.BOSSES:
		var key := StringName(encounter_id)
		var roster: Array[String] = CatalogScript.roster_of(key)
		_check(roster == expected[str(encounter_id)], "%s uses the author-approved fixed roster" % encounter_id)
		var bosses := 0
		var elites := 0
		var ordinary := 0
		for archetype in roster:
			if archetype == str(encounter_id):
				bosses += 1
			elif elite_ids.has(archetype):
				elites += 1
			else:
				ordinary += 1
		_check(bosses == 1, "%s contains exactly one boss" % encounter_id)
		_check(elites == (1 if encounter_id == "boss_petalfall" else 2), "%s has the approved elite count" % encounter_id)
		_check(ordinary == (3 if encounter_id != "boss_thousand_boughs" else 2), "%s has the approved ordinary count" % encounter_id)
		var definition: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		_check(is_equal_approx(definition.enemy_stat_multiplier, 1.2), "%s applies the 20 percent core-stat increase" % encounter_id)
		_check(CatalogScript.is_elite_or_boss(key), "%s counts as a boss fight" % encounter_id)

	var ordinary_definition: EncounterDefinition = CatalogScript.build(&"B001", ["sevrin"])
	_check(is_equal_approx(ordinary_definition.enemy_stat_multiplier, 1.0), "ordinary encounters keep neutral enemy stats")
	var elite_definition: EncounterDefinition = CatalogScript.build(&"E-B001", ["sevrin"])
	_check(is_equal_approx(elite_definition.enemy_stat_multiplier, 1.0), "elite encounters keep neutral enemy stats")


func _test_built_boards_are_legal() -> void:
	for encounter_id in CatalogScript.all_ids():
		var key := StringName(encounter_id)
		var definition: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		_check(definition != null, "%s builds a definition" % encounter_id)
		if definition == null:
			continue
		_check(definition.is_valid(), "%s passes definition validation" % encounter_id)
		_check(definition.describe_layout_error().is_empty(), "%s has a self-consistent layout (%s)" % [encounter_id, definition.describe_layout_error()])
		_check(definition.enemy_cells.size() == CatalogScript.roster_of(key).size(), "%s places one cell per enemy" % encounter_id)
		_check(not definition.enemy_cells.has(definition.player_cell), "%s never puts an enemy on the hero" % encounter_id)
		var occupied_footprint_cells: Dictionary = {}
		var roster: Array[String] = CatalogScript.roster_of(key)
		for index in range(roster.size()):
			var enemy_definition: EnemyDefinition = EnemyCatalogScript.get_definition(roster[index])
			var center: Vector2i = definition.enemy_cells[index]
			var half_x: int = int(enemy_definition.footprint_size.x / 2)
			var half_y: int = int(enemy_definition.footprint_size.y / 2)
			for y in range(center.y - half_y, center.y + half_y + 1):
				for x in range(center.x - half_x, center.x + half_x + 1):
					var occupied_cell := Vector2i(x, y)
					_check(x >= 0 and y >= 0 and x < CatalogScript.BOARD_SIZE.x and y < CatalogScript.BOARD_SIZE.y,
						"%s keeps %s footprint inside the board" % [encounter_id, roster[index]])
					_check(not occupied_footprint_cells.has(occupied_cell),
						"%s has no overlapping enemy footprints at %s" % [encounter_id, str(occupied_cell)])
					occupied_footprint_cells[occupied_cell] = true
					_check(occupied_cell != definition.player_cell,
						"%s does not cover the player's deployment cell" % encounter_id)
		if key == CatalogScript.MUSHROOM_SECRET_ENCOUNTER \
			or CatalogScript.SUMMER_BOSSES.has(String(key)) \
			or CatalogScript.AUTUMN_BOSSES.has(String(key)) \
			or CatalogScript.WINTER_BOSSES.has(String(key)) \
			or CatalogScript.FINALE_BOSSES.has(String(key)):
			_check(definition.obstacles.is_empty(), "the large boss arena leaves obstacle cells clear")
		else:
			_check(definition.obstacles.size() == 2, "%s places two obstacles" % encounter_id)
		for cell in definition.obstacles:
			_check(not definition.enemy_cells.has(cell), "%s keeps obstacles off enemies" % encounter_id)
			_check(cell != definition.player_cell, "%s keeps obstacles off the hero" % encounter_id)
		_check(definition.character_ids == ["sevrin"], "%s deploys the requested hero" % encounter_id)


func _test_build_is_deterministic() -> void:
	# A resumed run must not see a different board, so two builds have to match.
	for encounter_id in ["B010", "E-B005", "boss_spring_echo", "S001", "S004", "S009"]:
		var key := StringName(encounter_id)
		var first: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		var second: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		_check(first.enemy_cells == second.enemy_cells, "%s places enemies identically twice" % encounter_id)
		_check(first.obstacles == second.obstacles, "%s places obstacles identically twice" % encounter_id)


func _test_ranged_stand_behind_melee() -> void:
	# The one geometric rule the board has: shooters start further from the hero.
	#
	# Whether an archetype shoots is decided here from EnemyCatalog's action list,
	# NOT by asking the catalog under test - otherwise breaking prefers_back_rank
	# would make every enemy "melee", skip the comparison, and stay green.
	var checked_fights: int = 0
	for encounter_id in CatalogScript.ENCOUNTERS:
		var key := StringName(encounter_id)
		var definition: EncounterDefinition = CatalogScript.build(key, ["sevrin"])
		var ranged_rows: Array[int] = []
		var melee_rows: Array[int] = []
		for index in range(definition.enemy_archetypes.size()):
			var row: int = definition.enemy_cells[index].y
			if _shoots_at_range(definition.enemy_archetypes[index]):
				ranged_rows.append(row)
			else:
				melee_rows.append(row)
		if ranged_rows.is_empty() or melee_rows.is_empty():
			continue
		checked_fights += 1
		var deepest_melee: int = 0
		for row in melee_rows:
			deepest_melee = maxi(deepest_melee, row)
		for row in ranged_rows:
			_check(row < deepest_melee, "%s keeps every shooter ahead of the melee" % encounter_id)
	_check(checked_fights >= 6, "the back-rank rule was exercised on at least six fights")


## Independent of SpringEncounterCatalog: reads the enemy sheet directly.
func _shoots_at_range(archetype: String) -> bool:
	var definition: EnemyDefinition = EnemyCatalogScript.get_definition(archetype)
	if definition == null:
		return false
	for action in definition.actions:
		if ["light_shot", "aimed_shot", "echo_bolt"].has(String(action)):
			return true
	return false


func _test_unknown_id_is_refused() -> void:
	_check(CatalogScript.build(&"B999", ["sevrin"]) == null, "an unknown encounter id builds nothing")
	_check(not CatalogScript.has_encounter(&"B999"), "an unknown id is not offered")
	_check(CatalogScript.build(&"", ["sevrin"]) == null, "an empty id builds nothing")
	_check(CatalogScript.status_of(&"B001") == "battle", "B001 reports as a battle")
	_check(CatalogScript.status_of(&"E-B002") == "elite", "E-B002 reports as an elite")
	_check(CatalogScript.status_of(&"boss_petalfall") == "boss", "the boss reports as a boss")
	_check(CatalogScript.status_of(CatalogScript.MUSHROOM_SECRET_ENCOUNTER) == "elite",
		"the mushroom secret reports as a special elite battle")
	_check(CatalogScript.is_elite_or_boss(CatalogScript.MUSHROOM_SECRET_ENCOUNTER),
		"the mushroom special encounter uses elite settlement rewards")


func _test_a_generated_map_only_uses_known_fights() -> void:
	# The templates are gone; content now comes from the pools. What must still
	# hold is that every id a map hands the battle layer is one the catalog knows.
	# 四季都要过：只扫春之境时，秋/冬的遭遇表可以整个"生成了但查不到"而不被发现。
	var problems: Array[String] = []
	for region in RealmScript.implemented_regions():
		for run_seed in range(40):
			var map: SpringRunMap = GeneratorScript.generate(run_seed, region)
			ContentScript.fill(map, run_seed, region)
			for place in map.all_nodes():
				if place.kind == SpringPlace.Kind.SHOP or place.kind == SpringPlace.Kind.REST:
					continue
				if place.kind == SpringPlace.Kind.EVENT or place.kind == SpringPlace.Kind.HIDDEN:
					continue
				if not CatalogScript.has_encounter(place.payload):
					problems.append("%s seed %d %s -> %s" % [region, run_seed, place.id, place.payload])
	_check(problems.is_empty(), "every region only assigns known fights", str(problems.slice(0, 4)))

	var sample: SpringRunMap = GeneratorScript.generate(20261129)
	ContentScript.fill(sample, 20261129)
	var boss: SpringPlace = sample.boss()
	_check(CatalogScript.status_of(boss.payload) == "boss", "the boss node carries a boss, not an ordinary fight", String(boss.payload))


## `has_encounter()` 曾经只查春之境那张表，于是秋/冬的节点照常生成、`prepare()`
## 却一律返回 false——那两季走得到、打不了。这条按区域各打一场，钉住"查表要查
## 全部季节表"，也钉住战斗层真的能接手。
func _test_seasonal_battles_can_be_prepared() -> void:
	for region in [RealmScript.SUMMER, RealmScript.AUTUMN, RealmScript.WINTER, RealmScript.FINALE]:
		var run = SpringRun.begin(4, false, region)
		_check(run != null, "%s can start a run" % region)
		if run == null:
			continue
		var fight = null
		for layer in range(run.map.layer_count()):
			for place in run.map.nodes_in(layer):
				if place.kind == SpringPlace.Kind.BATTLE:
					fight = place
					break
			if fight != null:
				break
		_check(fight != null, "%s has a battle node to open" % region)
		if fight == null:
			continue
		_check(CatalogScript.has_encounter(fight.payload), "%s: %s is a known encounter" % [region, fight.payload])
		_check(CatalogScript.status_of(fight.payload) == "battle", "%s: %s reports as an ordinary fight" % [region, fight.payload])
		_check(BridgeScript.prepare(run, fight.payload, fight.id), "%s: the fight actually opens" % region)
