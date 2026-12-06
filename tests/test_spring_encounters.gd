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


func _run() -> void:
	_test_pool_sizes()
	_test_rosters_match_the_document()
	_test_summer_rosters_are_season_specific()
	_test_summer_elite_and_boss_rosters_are_season_specific()
	_test_summer_profiles_match_documented_stat_bands()
	_test_summer_ranged_units_start_in_back_rank()
	_test_summer_enemy_cells_are_reachable()
	_test_all_summer_encounters_start_real_battles()
	_test_all_summer_elite_and_boss_encounters_start_real_battles()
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
	_check(CatalogScript.all_ids().size() == 39, "the catalog knows twenty standard encounters plus the mushroom special encounter")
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
				_check(row == 0, "%s places each ranged Summer unit on the back rank" % encounter_id)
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
	var queue: Array[Vector2i] = [start]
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
		var started: bool = battle.start_encounter(
			definition.player_cell,
			definition.enemy_cells,
			definition.obstacles,
			definition.enemy_archetypes,
			definition.character_ids,
			definition.ally_cells,
			definition.chest_items,
			definition.ward_nodes,
			[],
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
		var started: bool = battle.start_encounter(
			definition.player_cell,
			definition.enemy_cells,
			definition.obstacles,
			definition.enemy_archetypes,
			definition.character_ids,
			definition.ally_cells,
			definition.chest_items,
			definition.ward_nodes,
			[],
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
		if key == CatalogScript.MUSHROOM_SECRET_ENCOUNTER:
			_check(definition.obstacles.is_empty(), "the 3x3 mushroom boss arena leaves obstacle cells clear")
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
	for region in [RealmScript.SUMMER, RealmScript.AUTUMN, RealmScript.WINTER]:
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
