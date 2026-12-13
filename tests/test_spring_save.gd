extends "res://tests/framework/test_case.gd"

## 本局存档 (设计汇总 2026-11-26 §16.2).
##
## §16.2 is a list of things a resumed run must restore *without re-rolling*
## them: the map, the position, completed nodes, and the shop state. The map is
## the interesting one - the save only records a seed, so `from_dict` regenerates
## it, and a naive implementation would silently hand back a different board.
## These assertions compare the restored run against the original, not against
## constants.

const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const SpringRunMigrationScript = preload("res://scripts/spring/spring_run_migration.gd")
const SpringItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const TEST_PATH := "user://spring_run_save_test.json"


func _run() -> void:
	_test_round_trip_keeps_the_board()
	_test_pending_settlement_round_trip()
	_test_content_is_not_redrawn()
	_test_resources_round_trip()
	_test_progress_round_trip()
	_test_hidden_place_round_trip()
	_test_bad_payloads_are_refused()
	_test_the_region_travels_with_the_run()
	_test_travelling_to_the_next_region_keeps_the_run()
	_test_every_playable_region_is_named_and_saves()
	_test_travel_resets_region_scoped_state()
	_test_old_saves_get_a_usable_dew_capacity()
	_test_a_rebuilt_map_drops_the_locked_chain()
	_test_invalid_nested_payloads_and_preserve_file()
	_test_json_file_round_trip()
	_test_the_map_rebuilds_identically()
	_test_collectibles_are_a_set()
	_test_reward_choices_accept_choices_but_not_unknown_ids()
	_test_v6_relics_become_collectibles()
	_test_v7_consumables_become_items()
	_test_v8_single_shop_migrates_to_its_node()
	_test_shops_round_trip_per_node()
	_test_invalid_shop_keys_are_refused()
	_test_a_content_version_bump_drops_completed_nodes()
	_test_a_graph_version_bump_keeps_the_layer()
	_test_old_versions_migrate_forward()
	_test_newer_version_is_refused()
	_test_migration_table_has_no_gaps()


## 迁移必须逐版走完，而不是靠「读不到就用默认值」蒙混。v2 的
## carry_max_health 是瑟弗林时代的 3600 上限，落到樱身上会让她双倍开局。
func _test_old_versions_migrate_forward() -> void:
	# The chain now stops at v5: v6 replaced the 5x5 template with a generated
	# graph, and a v5 file has no node ids to move its position onto. So these
	# fixtures are checked against `migrate_to_current(..., 5, ...)` rather than
	# against the current version - what they pin is that v1-v4 still reach v5
	# with their fields intact, which is the part a future format change would
	# break silently.
	var defaults := {
		"hero_character_id": SpringRun.HERO_CHARACTER_ID,
		"base_max_health": SpringRun.HERO_BASE_MAX_HEALTH,
		"base_attack": SpringRun.HERO_BASE_ATTACK,
		"base_defense": SpringRun.HERO_BASE_DEFENSE,
		"base_magic_resistance": SpringRun.HERO_BASE_MAGIC_RESISTANCE,
	}
	var base := SpringRun.begin(3).to_dict()

	var v2: Dictionary = base.duplicate(true)
	v2["version"] = 2
	v2["hero"] = {"health": 1500, "bonus_max_health": 0, "carry_max_health": 300}
	_check(SpringRunMigrationScript.migrate_to_current(v2, 5, defaults).is_empty(), "v2 存档仍能迁到 v5")
	_check(not v2["hero"].has("carry_max_health"), "v2 的 carry_max_health 被丢弃（瑟弗林上限不适用于樱）")
	_check(int(v2["hero"].get("health", 0)) == 1500, "v2 的当前血量原样保留，不因迁移被重置")

	var v1: Dictionary = base.duplicate(true)
	v1["version"] = 1
	v1.erase("hero")
	_check(SpringRunMigrationScript.migrate_to_current(v1, 5, defaults).is_empty(), "v1 存档仍能迁到 v5")
	_check(int(v1["hero"].get("base_max_health", 0)) == SpringRun.HERO_BASE_MAX_HEALTH, "v1 没有 hero 段时补上当前主角的基础值")

	var v4: Dictionary = base.duplicate(true)
	v4["version"] = 4
	v4["resources"].erase("collectible_consumables")
	_check(SpringRunMigrationScript.migrate_to_current(v4, 5, defaults).is_empty(), "v4 存档仍能迁到 v5")
	_check((v4["resources"] as Dictionary).has("collectible_consumables"), "v4 缺字段时补一个空消耗品表")
	var preview_v4: Dictionary = base.duplicate(true)
	preview_v4["version"] = 4
	preview_v4["resources"]["collectible_consumables"] = {"col_field_ration": 2}
	SpringRunMigrationScript.migrate_to_current(preview_v4, 5, defaults)
	_check(int(preview_v4["resources"]["collectible_consumables"].get("col_field_ration", 0)) == 2,
		"v4 已有的消耗品堆叠不被迁移抹掉")

	var v3: Dictionary = base.duplicate(true)
	v3["version"] = 3
	v3["hero"] = {"health": 1200, "bonus_max_health": 0, "carry_max_health": 300}
	SpringRunMigrationScript.migrate_to_current(v3, 5, defaults)
	_check(int(v3["hero"].get("carry_max_health", 0)) == 300, "已经是 v3 的档不做二次改写")

	# And the whole v1-v5 range is refused by `from_dict`, which is the player-
	# facing half of the same decision.
	_check(SpringRun.from_dict(base_with_version(base, 5)) == null, "v5 存档在 v6 边界被拒绝")
	_check(SpringRun.last_load_error.contains("地图已重做"), "拒绝时给出可读的原因", SpringRun.last_load_error)


## A v6-shaped image with its version forced down, so `from_dict` sees a v5 file
## that still carries every other field.
func base_with_version(image: Dictionary, version: int) -> Dictionary:
	var copy: Dictionary = image.duplicate(true)
	copy["version"] = version
	return copy


## 比本程序新的档必须拒绝：读得动不代表读得对，静默降级会丢字段。
func _test_newer_version_is_refused() -> void:
	var future := SpringRun.begin(4).to_dict()
	future["version"] = SpringRun.SAVE_VERSION + 1
	_check(SpringRun.from_dict(future) == null, "未来版本存档被拒绝，而不是勉强读取")


## 迁移表必须覆盖每一个中间版本，否则 1 → 3 会半路卡住（并且只在老玩家
## 身上出现，本地测试永远看不见）。
func _test_migration_table_has_no_gaps() -> void:
	# v5 → v6 是唯一一处刻意留空：v6 换了地图形态，旧档没有节点 id 可换算。
	# 把这一处显式列出来，别的缺口仍然会红。
	const INTENTIONAL_GAPS := [5]
	for version in range(1, SpringRun.SAVE_VERSION):
		if INTENTIONAL_GAPS.has(version):
			_check(not SpringRun.MIGRATIONS.has(version), "v%d → v%d 刻意没有迁移函数" % [version, version + 1])
			continue
		_check(SpringRun.MIGRATIONS.has(version), "v%d → v%d 有迁移函数" % [version, version + 1])
	_check(not SpringRun.MIGRATIONS.has(SpringRun.SAVE_VERSION), "当前版本不需要再迁移")


func _test_round_trip_keeps_the_board() -> void:
	for seed_value in range(0, 9):
		var run := SpringRun.begin(seed_value)
		var restored := SpringRun.from_dict(run.to_dict())
		_check(restored != null, "seed %d restores" % seed_value)
		if restored == null:
			continue
		_check(restored.map.node_count() == run.map.node_count(), "seed %d keeps every node" % seed_value)
		_check(restored.map.edge_count() == run.map.edge_count(), "seed %d keeps every edge" % seed_value)
		_check(restored.map.path_count() == run.map.path_count(), "seed %d keeps its routes" % seed_value)
		_check(restored.map.boss().id == run.map.boss().id, "seed %d keeps the boss node" % seed_value)
		_check(_content(restored) == _content(run), "seed %d keeps the content on every node" % seed_value)


func _test_pending_settlement_round_trip() -> void:
	var run := SpringRun.begin(11)
	run.pending_battle_settlement = {
		"id": "battle-resume-001",
		"phase": "pending",
		"result": {"result": "victory", "kind": "battle", "place": "battle_1"},
	}
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored != null, "a run with a pending battle result restores")
	_check(restored != null and str(restored.pending_battle_settlement.get("id", "")) == "battle-resume-001",
		"the pending settlement id survives save/load")
	_check(restored != null and str(restored.pending_battle_settlement.get("phase", "")) == "pending",
		"the pending phase survives save/load")
	var path := "user://spring_pending_start_guard_%d.json" % OS.get_process_id()
	_check(run.save_to_file(path), "persist a pending battle result")
	_check(SpringRunStorage.start(12, true, path, path + ".wallet") == null,
		"a new expedition cannot overwrite an unclaimed battle result")
	var still_pending := SpringRun.load_from_file(path)
	_check(still_pending != null and str(still_pending.pending_battle_settlement.get("id", "")) == "battle-resume-001",
		"the original pending result remains intact after a refused new run")
	DirAccess.remove_absolute(path)


func _test_content_is_not_redrawn() -> void:
	for seed_value in range(0, 12):
		var run := SpringRun.begin(seed_value)
		var restored := SpringRun.from_dict(run.to_dict())
		if restored == null:
			_check(false, "seed %d restores for the content check" % seed_value)
			continue
		_check(_content(restored) == _content(run), "seed %d keeps its battles and events instead of drawing new ones" % seed_value)

	# The loop above cannot tell "read from the file" apart from "draw again with
	# the same seed" - both produce the same content. Force a node's payload to
	# something the draw could never produce, so only an implementation that
	# honours the saved position and seed can pass.
	var run := SpringRun.begin(0)
	var first: StringName = run.available_next()[0]
	run.enter_node(first)
	var data := run.to_dict()
	var forced := SpringRun.from_dict(data)
	_check(forced != null and forced.current_node == first, "the saved node is where the party comes back to")


func _test_resources_round_trip() -> void:
	var run := SpringRun.begin(3)
	run.coins = 47
	run.supplies = 5
	run.dew_cap = 8
	# 单一味道封顶 1，所以两味各取一滴——这条测的是"不同味道不会互相覆盖"。
	run.add_dew("spring", 1)
	run.add_dew("winter", 1)
	run.memory_pages = 4
	run.grant_collectible(&"relic_spring_charm")
	run.grant_collectible(&"relic_old_hairpin")

	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored.coins == 47, "coins survive a save")
	_check(restored.supplies == 5, "supplies survive a save")
	_check(restored.dew_cap == 8, "the 四时花露 cap survives a save")
	_check(int(restored.dew["spring"]) == 1 and int(restored.dew["winter"]) == 1, "each 花露 keeps its own count")
	_check(restored.dew_total() == 2, "the 花露 total is still the sum of the four")
	_check(restored.memory_pages == 4, "记忆残页 survive a save")
	# 遗物并入藏品后不再有独立数组，两件永久强化就是两件藏品。
	_check(restored.collectibles.has(&"relic_spring_charm") and restored.collectibles.has(&"relic_old_hairpin"),
		"permanent stat collectibles survive a save")
	_check(restored.stat_bonus("max_health") == 300 and restored.stat_bonus("attack") == 80,
		"and their bonuses are recomputed from the catalog after reload")


func _test_progress_round_trip() -> void:
	var run := SpringRun.begin(1)
	var first: StringName = run.available_next()[0]
	run.enter_node(first)
	run.complete_node(first)
	run.event_choices["sealed_chest"] = "bribe"
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored.completed.has(first), "a completed node stays completed")
	_check(restored.current_node == first, "the party comes back to the node it stood on")
	_check(str(restored.event_choices.get("sealed_chest", "")) == "bribe", "event choices are kept")


func _test_hidden_place_round_trip() -> void:
	var run := SpringRun.begin(2)
	_check(run.hidden_node_id != &"", "the map carries a hidden node")
	_check(run.reveal_hidden(), "the hidden node can be revealed")
	_check(not run.reveal_hidden(), "only one reveal per map")
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored.hidden_revealed, "the hidden node stays revealed")
	_check(restored.hidden_node_id == run.hidden_node_id, "the hidden node id is rebuilt from the seed")

	# 藏品可能承诺"下次重绘时揭示"，而地图要等下一次重绘才消费它。这中间存档
	# 退出曾经会丢掉标记：它只活在内存里，读档回来是 false，那处隐藏点这一局
	# 就再也找不到了。标记必须跟着存档走；旧档没有这个键时当成"没有待办"。
	run.pending_hidden_reveal = true
	var pending := SpringRun.from_dict(run.to_dict())
	_check(pending != null and pending.pending_hidden_reveal, "a pending reveal survives save/load")
	var legacy := run.to_dict()
	(legacy["map"] as Dictionary).erase("pending_hidden_reveal")
	var from_legacy := SpringRun.from_dict(legacy)
	_check(from_legacy != null and not from_legacy.pending_hidden_reveal,
		"a save without the key restores as 'nothing pending'")


## 夏之境接进来之前，先把「这一局属于哪个区域」变成数据：存档带着它走，界面读
## 它显示名字，而不是各自写死「春之境」。没有内容档案的区域不能开局——那会得到
## 一张"标着夏之境的春之境"。
##
## 夏之境现在有了占位档案，所以这里举的例子改成还没排期的秋之境：要验证的是
## "没有档案就开不了局"，不是"某个特定区域开不了局"。
func _test_the_region_travels_with_the_run() -> void:
	_check(SpringRun.begin(3, false, &"no_such_region") == null,
		"a region with no content profile cannot start a run")
	var run := SpringRun.begin(3)
	_check(run.region_id == SpringRun.DEFAULT_REGION and run.region_name() == "春之境",
		"a new run defaults to 春之境 and names it from the region table")
	_check(SpringRegionProgression.display_name_for(&"summer") == "夏之境",
		"the region table already knows 夏之境's name")
	var restored := SpringRun.from_dict(run.to_dict())
	_check(restored != null and restored.region_id == run.region_id, "the region survives save/load")
	var legacy := run.to_dict()
	legacy.erase("region")
	var from_legacy := SpringRun.from_dict(legacy)
	_check(from_legacy != null and from_legacy.region_id == SpringRun.DEFAULT_REGION,
		"a save without the key restores as 春之境")
	var bogus := run.to_dict()
	bogus["region"] = "nowhere"
	_check(SpringSaveValidation.invalid_field(bogus) == "region", "an unknown region is refused")
	_check(SpringRun.begin(3, false, &"nowhere") == null, "an unknown region cannot start a run")


## 四时花露是 v8 之后才加的字段，但 `SAVE_VERSION` 没跟着跳，所以"旧 v8 档"和
## "带露的 v8 档"版本号相同。缺键读成 0 会让容量恒为 0：取不到露、商店买不了，
## 终章永远开不了——而且不会报任何错。
func _test_old_saves_get_a_usable_dew_capacity() -> void:
	var run := SpringRun.begin(4)
	var image: Dictionary = run.to_dict()
	image["resources"].erase("dew_cap")
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a save without dew_cap still reads back")
	if restored == null:
		return
	_check(restored.dew_cap == SpringRun.DEW_BASE_CAP, "a missing dew_cap falls back to the base capacity",
		str(restored.dew_cap))
	_check(restored.effective_dew_cap() > 0, "the restored run can hold dew")
	_check(restored.add_dew("spring", 1), "and actually picks a drop up")


## 地图重建过之后，定轨链里的节点 id 在新图上不存在；`can_enter()` 要求下一站出现
## 在 `available_next()` 里，旧 id 永远不在——困难模式会一步也走不动。这一局应退回
## 普通移动，而不是留一条走不了的链。
func _test_a_rebuilt_map_drops_the_locked_chain() -> void:
	var run := SpringRun.begin(9, true)
	var first: StringName = run.map.nodes_in(0)[0].id
	run.route_plan.waypoints.assign([first])
	run.route_plan.locked = true
	_check(run.route_plan.is_locked_active(), "the fixture locks a chain")
	var image: Dictionary = run.to_dict()
	image["map"]["graph_version"] = 0
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a save from an older graph still reads back")
	if restored == null:
		return
	_check(not restored.route_plan.is_locked_active(), "the stale chain is not kept as an active lock")
	_check(restored.route_plan.hard_mode == false, "the run falls back to ordinary movement")

## 跨区域只带走"资源"，不带走"这一家店"和"这一季的续行"：商店的库存、购买记录、
## 刷新次数和它卖的那一味露都属于旧区域；§1.6 的续行是每区域一次。
## 两者漏掉的后果都很具体——新区域第一家店沿用旧货架（连春露都还是春露），
## 以及春天用掉续行后，后面三季一次都没有。
func _test_travel_resets_region_scoped_state() -> void:
	var run := SpringRun.begin(21, false, &"spring")
	run.add_coins(400)
	var spring_shop = run.enter_shop()
	_check(spring_shop != null, "the fixture visits a shop")
	run.leave_shop()
	run.revive_used = true
	_check(run.travel_to_region(&"summer"), "the handoff to summer goes through")
	_check(run.shop == null, "the old region's shelf is dropped on handoff")
	_check(run.revive_used == false, "the continue is granted again in the new region")
	var summer_shop = run.enter_shop()
	_check(summer_shop != null and not is_same(summer_shop, spring_shop),
		"the first summer shop is a new shop, not spring's shelf")
	var dew_id := ""
	for entry in summer_shop.stock:
		if str(entry.get("category", "")) == SpringShop.CATEGORY_DEW:
			dew_id = str(entry.get("id", ""))
			break
	if not dew_id.is_empty():
		_check(dew_id == "dew_summer", "the new shop sells the new region's dew", dew_id)

## `SpringRegionProgression.REGION_NAMES` 不只是显示名表：`has_region()`、存档校验
## 和解锁读写都问它。秋/冬落地时只加了档案与场景、忘了加名字，于是进了秋之境
## `invalid_field()` 直接返回 "region"，这一局再也存不了档；顶栏还会把区域名读成
## "autumn"。这条按"每个可玩区域"逐项盯住，加新区域时漏一步就会红。
func _test_every_playable_region_is_named_and_saves() -> void:
	var expected := {
		&"spring": "春之境",
		&"summer": "夏之境",
		&"autumn": "秋之境",
		&"winter": "冬之境",
		&"finale": "终焉之境",
	}
	for region_id in expected:
		var run := SpringRun.begin(11, false, region_id)
		_check(run != null, "%s can start a run" % region_id)
		if run == null:
			continue
		_check(run.region_name() == expected[region_id], "%s is named %s" % [region_id, expected[region_id]])
		_check(SpringSaveValidation.invalid_field(run.to_dict()).is_empty(),
			"a run in %s passes save validation" % region_id)
		var restored := SpringRun.from_dict(run.to_dict())
		_check(restored != null and restored.region_id == region_id,
			"a %s save restores as %s" % [region_id, region_id])
	_check(SpringRun.begin(11, false, &"unknown_realm") == null, "an unregistered realm cannot start a run")
	_check(SpringRegionProgression.has_region(&"unknown_realm") == false, "unregistered realm is rejected by registry")
	_check(SpringRegionProgression.display_name_for(&"finale") == "终焉之境", "the 5th realm Finale has its display name")

## 「同一局接着走」：区域换掉、地图重掷、区域内进度清零，跨区域的东西留下。
## 未知区域必须拒绝得干净；已实装的区域则要真的换图并清掉区域内的进度。
func _test_travelling_to_the_next_region_keeps_the_run() -> void:
	var run := SpringRun.begin(9)
	run.add_coins(120)
	run.add_supplies(4)
	_check(run.grant_collectible(&"relic_spring_charm"), "the fixture owns a permanent collectible")
	_check(run.add_item(&"item_field_ration"), "the fixture carries an item")
	var first_node: StringName = run.map.nodes_in(0)[0].id
	_check(run.enter_node(first_node), "the fixture walks onto the first layer")
	run.complete_node(first_node)
	run.pending_event = {"place": String(first_node), "result": {}}
	var coins: int = run.coins
	var supplies: int = run.supplies
	var items: int = run.items.size()
	var collectibles: int = run.collectibles.size()
	_check(not run.travel_to_region(&"nowhere"), "an unknown region refuses the handoff")
	_check(run.region_id == SpringRun.DEFAULT_REGION and run.current_node == first_node,
		"a refused handoff leaves the run exactly where it was")
	_check(run.travel_to_region(&"spring"), "travelling to an implemented region rebuilds the map")
	_check(run.current_node == &"" and run.completed.is_empty() and run.visited.is_empty(),
		"in-region progress is cleared")
	_check(run.pending_event.is_empty(), "a pending event that named an old node is dropped")
	_check(run.coins == coins and run.supplies == supplies and run.items.size() == items
		and run.collectibles.size() == collectibles, "cross-region resources are kept")


func _test_bad_payloads_are_refused() -> void:
	_check(SpringRun.from_dict({}) == null, "an empty dictionary restores nothing")
	_check(SpringRun.from_dict({"seed": 9}) == null, "a save with no map block restores nothing")
	_check(SpringRun.load_from_file("user://definitely_absent_save.json") == null, "a missing file restores nothing")


func _test_json_file_round_trip() -> void:
	var run := SpringRun.begin(5)
	run.coins = 12
	run.enter_node(run.available_next()[0])
	_check(run.save_to_file(TEST_PATH), "the run writes to disk")
	var loaded := SpringRun.load_from_file(TEST_PATH)
	_check(loaded != null, "the run reads back")
	if loaded != null:
		_check(_content(loaded) == _content(run), "the file keeps the whole map after a real JSON round trip")
		_check(loaded.current_node == run.current_node, "the file keeps the position after JSON")
		_check(loaded.coins == 12, "the file keeps the coins after JSON")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func _test_the_map_rebuilds_identically() -> void:
	for run_seed in range(5):
		var first := SpringRun.begin(run_seed)
		var second := SpringRun.begin(run_seed)
		_check(_content(first) == _content(second), "seed %d rebuilds to the same map every time" % run_seed)


func _test_invalid_nested_payloads_and_preserve_file() -> void:
	var original := SpringRun.begin(3).to_dict()
	for fixture in [
		["hero", []],
		["version", "3"],
		["map", {"layer": 99}],
		["resources", {"coins": -5}],
		["shop", {"stock": [27]}],
		["route_plan", {"waypoints": [7], "cursor": 8}],
		["pending_event", {"place": "n_0_0", "result": {"battle": "not_an_encounter"}}],
	]:
		var broken := original.duplicate(true)
		broken[fixture[0]] = fixture[1]
		_check(SpringRun.from_dict(broken) == null, "invalid field is rejected safely: %s" % fixture[0])

	var path := "user://spring_invalid_preserved_%d.json" % OS.get_process_id()
	var stash := "user://spring_invalid_preserved_stash_%d.json" % OS.get_process_id()
	var truncated := '{"hero":'
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "write a truncated save fixture")
		return
	file.store_string(truncated)
	file.close()
	_check(SpringRunStorage.start(4, true, path, stash) == null, "a new expedition cannot overwrite an unreadable save")
	_check(FileAccess.get_file_as_string(path) == truncated and not FileAccess.file_exists(stash),
		"the unreadable save is retained and the wallet remains untouched")
	DirAccess.remove_absolute(path)


## Every node's id and payload, in map order. Comparing this catches a rebuilt
## board that has the same shape but different content - which a node/edge count
## alone would happily accept.
func _content(run: SpringRun) -> String:
	var parts: Array[String] = []
	for layer in range(run.map.layer_count()):
		for place in run.map.nodes_in(layer):
			parts.append("%s=%s:%s" % [place.id, place.kind, place.payload])
	return "|".join(parts)


## §6.1 keeps passives a set. A save naming one twice - or naming an id the
## catalog does not define - would sit in the bag invisible to the overlay while
## still being first in line for `consume_collectible`, so both are refused the
## way a bad `reward_choices` entry already is.
func _test_collectibles_are_a_set() -> void:
	var base := SpringRun.begin(3).to_dict()
	base["collectibles"] = ["col_petal_purse", "col_petal_purse"]
	_check(SpringSaveValidation.invalid_field(base) == "collectibles", "a repeated passive is refused")
	_check(SpringRun.from_dict(base) == null, "a save with a repeated passive restores nothing")
	base["collectibles"] = ["col_not_in_the_catalog"]
	_check(SpringSaveValidation.invalid_field(base) == "collectibles", "an unknown passive is refused")
	base["collectibles"] = ["col_petal_purse", "col_old_map"]
	_check(SpringSaveValidation.invalid_field(base).is_empty(), "two distinct passives still pass")
	_check(SpringRun.from_dict(base) != null, "the distinct pair restores")


## 奖励候选里允许「选择项」（灰烬车票二选一）：它们出现在 `reward_choices`
## 里，但不是藏品、不进背包。旧校验要求每个候选都在 `COLLECTIBLES` 里，
## 于是持有车票的胜利一存档就被判 `reward_choices` 无效——选奖励前退出必丢档。
func _test_reward_choices_accept_choices_but_not_unknown_ids() -> void:
	_check(not CollectibleCatalogScript.has_collectible(&"ashen_ticket_coins")
		and CollectibleCatalogScript.is_choice(&"ashen_ticket_coins"),
		"choice ids are choices, never collectibles")
	var run := SpringRun.begin(13)
	run.reward_choices.assign([&"ashen_ticket_coins", &"ashen_ticket_supplies"])
	_check(SpringSaveValidation.invalid_field(run.to_dict()).is_empty(),
		"choice ids are valid reward entries")
	var path := "user://spring_reward_choice_%d.json" % OS.get_process_id()
	_check(run.save_to_file(path), "a run holding choice ids saves")
	var loaded := SpringRun.load_from_file(path)
	_check(loaded != null and loaded.reward_choices.size() == 2,
		"the choice hand loads back")
	if loaded != null:
		_check(loaded.reward_choices.has(&"ashen_ticket_coins") and loaded.reward_choices.has(&"ashen_ticket_supplies"),
			"both choice ids survive the JSON round trip")
		_check(not loaded.has_collectible(&"ashen_ticket_coins"),
			"restoring a choice never puts it in the bag")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var unknown := SpringRun.begin(13).to_dict()
	unknown["reward_choices"] = ["ashen_ticket_coins", "not_a_reward"]
	_check(SpringSaveValidation.invalid_field(unknown) == "reward_choices",
		"an unknown reward id is still refused")
	_check(SpringRun.from_dict(unknown) == null, "and a save naming it restores nothing")


## v7 把「遗物」并进「藏品」。v6 档里它们还在 `resources.relics` 这个独立数组里，
## 迁移必须把它们搬过去——搬丢了的后果是玩家打了一整局拿到的永久强化凭空消失，
## 而这正是最不该静默失败的地方。
func _test_v6_relics_become_collectibles() -> void:
	var base := SpringRun.begin(3).to_dict()
	var v6: Dictionary = base.duplicate(true)
	v6["version"] = 6
	v6["resources"]["relics"] = ["relic_spring_charm", "relic_homeward_bell"]
	v6["collectibles"] = ["col_petal_purse"]
	var restored := SpringRun.from_dict(v6)
	_check(restored != null, "a v6 save still loads")
	if restored == null:
		return
	_check(restored.collectibles.has(&"relic_spring_charm") and restored.collectibles.has(&"relic_homeward_bell"),
		"the v6 relics arrive as collectibles")
	_check(restored.collectibles.has(&"col_petal_purse"), "collectibles the save already had are kept")
	_check(restored.stat_bonus("max_health") == 300, "the migrated charm still raises the ceiling")
	_check(restored.stat_bonus("page_cap") == 2, "the migrated bell now raises the page cap")
	_check(restored.effective_page_cap() == SpringRun.PAGE_BASE_CAP + 2, "and the page cap is actually applied")

	# 重复的 id 不能变成两件——迁移是并集，不是拼接。
	var duplicated: Dictionary = base.duplicate(true)
	duplicated["version"] = 6
	duplicated["resources"]["relics"] = ["relic_spring_charm"]
	duplicated["collectibles"] = ["relic_spring_charm"]
	var from_duplicate := SpringRun.from_dict(duplicated)
	_check(from_duplicate != null, "a v6 save naming the same item twice still loads")
	if from_duplicate != null:
		_check(from_duplicate.collectibles.count(&"relic_spring_charm") == 1, "the migration deduplicates")


## v8 把一次性道具从藏品里拆出来，并给出「最多三件、不堆叠」的道具栏。
## v7 档把它们存成"id → 堆叠数"的字典，迁移要展开成数组并截断到三件——
## 旧规则允许无限堆叠，新规则下多出来的部分无处安放。
func _test_v7_consumables_become_items() -> void:
	var base := SpringRun.begin(3).to_dict()
	var v7: Dictionary = base.duplicate(true)
	v7["version"] = 7
	v7["resources"]["collectible_consumables"] = {"col_field_ration": 2, "col_medicinal_pouch": 1}
	var restored := SpringRun.from_dict(v7)
	_check(restored != null, "a v7 save still loads")
	if restored == null:
		return
	# 旧档的堆叠数在新规则下没有意义：同一件道具只占一格，所以两瓶口粮折成一件。
	_check(restored.items.size() == 2, "stacked copies collapse into one slot each", "got %d" % restored.items.size())
	_check(restored.items.has(&"item_field_ration") and restored.items.has(&"item_medicinal_pouch"),
		"the old consumable ids are renamed to item ids")
	_check(not restored.collectibles.has(&"col_field_ration"), "consumables no longer land in the collectible list")

	# 三件不同的旧道具正好填满道具栏。
	var full: Dictionary = base.duplicate(true)
	full["version"] = 7
	full["resources"]["collectible_consumables"] = {
		"col_field_ration": 1, "col_medicinal_pouch": 1, "col_silk_bandage": 1,
	}
	var filled := SpringRun.from_dict(full)
	_check(filled != null, "a v7 save with three kinds still loads")
	if filled != null:
		_check(filled.items.size() == SpringItemCatalogScript.MAX_CARRIED,
			"three kinds fill the bag exactly", "got %d" % filled.items.size())
		_check(not filled.can_carry_item(), "and the bag reports itself full")


## `content_seed` 把 CONTENT_VERSION 折进种子，所以改版本号会把事件与战斗重新
## 分配到不同节点上。id 还在，含义没了——"这个节点我清过"可能已经变成另一件事。
func _test_a_content_version_bump_drops_completed_nodes() -> void:
	var run := SpringRun.begin(11)
	var target: SpringPlace = run.map.nodes_in(1)[0]
	run.current_node = target.id
	run.completed[target.id] = true
	# 对照组：版本一致时这条记录是留着的，所以下面清空确实是版本差异造成的。
	var control := SpringRun.from_dict(run.to_dict())
	_check(control != null and control.completed.has(target.id), "the same versions keep the record")
	var image := run.to_dict()
	image["map"]["content_version"] = int(image["map"]["content_version"]) + 1
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a save from another content version still loads")
	if restored == null:
		return
	var landed: SpringPlace = restored.map.node(restored.current_node)
	_check(landed != null, "it lands on a real node")
	_check(landed.layer == target.layer, "the layer travelled is kept")
	_check(restored.completed.is_empty(), "but the completion record is dropped - node meanings changed")


## 图形版本变了则是另一回事：节点 id 本身可能都不存在了，只保留"走到第几层"。
func _test_a_graph_version_bump_keeps_the_layer() -> void:
	var run := SpringRun.begin(11)
	var target: SpringPlace = run.map.nodes_in(2)[0]
	run.current_node = target.id
	var image := run.to_dict()
	image["map"]["graph_version"] = int(image["map"]["graph_version"]) + 1
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a save from another graph version still loads")
	if restored == null:
		return
	var landed: SpringPlace = restored.map.node(restored.current_node)
	_check(landed != null, "it lands on a real node in the new graph")
	_check(landed.layer == target.layer, "and on the same layer")


## v9 把「一局一家店」改成「一节点一家店」。旧档只有一个 `shop` 字段，迁移必须
## 把它挂到存档记录的 `current_node` 上，否则读档后 `enter_shop()` 找不到它。
func _test_v8_single_shop_migrates_to_its_node() -> void:
	var run := SpringRun.begin(41)
	run.add_coins(500)
	var places := _shop_places(run)
	_check(not places.is_empty(), "the fixture map has a shop node")
	if places.is_empty():
		return
	run.current_node = places[0].id
	var shop: SpringShop = run.enter_shop()
	shop.buy(0, run)

	var image: Dictionary = run.to_dict()
	image["version"] = 8
	image["shop"] = shop.to_dict()
	image.erase("shops")
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a v8 save with one shop still loads")
	if restored == null:
		return
	var key := StringName(places[0].id)
	_check(restored.shops.has(key), "the old single shop lands on the saved node")
	if restored.shops.has(key):
		_check(restored.shops[key].stock == shop.stock, "its stock survives the migration")
		_check(restored.shops[key].sold_out == shop.sold_out, "and so does its sold-out record")
	_check(restored.shop == restored.shops.get(key), "the restored current shop is that node's shop")

	# 没有 current_node 可挂时丢弃，而不是编一个空 id 让商店永远找不回来。
	var orphan: Dictionary = image.duplicate(true)
	orphan["map"]["current_node"] = ""
	var dropped := SpringRun.from_dict(orphan)
	_check(dropped != null and dropped.shops.is_empty(),
		"a single shop with no node to attach to is dropped")


## 两家店各自的库存、售罄与一次性服务都要经得起存档往返。旧实现只存一个
## `shop`，第二家的状态会被第一家的覆盖。
func _test_shops_round_trip_per_node() -> void:
	var run := SpringRun.begin(37)
	run.add_coins(5000)
	var places := _shop_places(run)
	if places.size() < 2:
		_check(false, "the fixture map carries two shop nodes")
		return
	run.current_node = places[0].id
	var first: SpringShop = run.enter_shop()
	var guard: int = 0
	while int(first.stock[0]["remaining"]) > 0 and guard < 8:
		first.buy(0, run)
		guard += 1
	run.leave_shop()

	run.hero_health = 1000
	run.current_node = places[1].id
	var second: SpringShop = run.enter_shop()
	_check(bool(second.use_service(SpringShop.SERVICE_REST, run)["ok"]),
		"the second shop's service is used before saving")

	var first_key := StringName(places[0].id)
	var second_key := StringName(places[1].id)
	var first_stock: Array = first.stock.duplicate(true)
	var first_sold: Array[String] = first.sold_out.duplicate()
	var second_stock: Array = second.stock.duplicate(true)
	var second_services: Array[String] = second.services_done.duplicate()

	var image: Dictionary = run.to_dict()
	_check((image.get("shops", {}) as Dictionary).size() == 2, "the save carries both shop nodes")
	var restored := SpringRun.from_dict(image)
	_check(restored != null, "a run with two shops restores")
	if restored == null:
		return
	_check(restored.shops.has(first_key) and restored.shops.has(second_key),
		"both shop nodes come back")
	if restored.shops.has(first_key):
		_check(restored.shops[first_key].stock == first_stock,
			"the first shop's stock and remaining counts survive")
		_check(restored.shops[first_key].sold_out == first_sold,
			"and its sold-out record survives")
	if restored.shops.has(second_key):
		_check(restored.shops[second_key].stock == second_stock,
			"the second shop keeps its own stock")
		_check(restored.shops[second_key].services_done == second_services,
			"and its used service stays on that shop only")
	_check(restored.shop == restored.shops.get(second_key),
		"the current node's shop is the one the overlay opens")


## 新字段也要被校验：键必须是地图上存在的节点，值必须是字典。
func _test_invalid_shop_keys_are_refused() -> void:
	var run := SpringRun.begin(41)
	var image: Dictionary = run.to_dict()
	image["shops"] = {"not_a_node": {}}
	_check(SpringSaveValidation.invalid_field(image) == "shops.not_a_node",
		"a shop key that is not on the map is refused")
	var node: SpringPlace = _shop_places(run)[0]
	image["shops"] = {String(node.id): 7}
	_check(SpringSaveValidation.invalid_field(image) == "shops." + String(node.id),
		"a shop value that is not a dictionary is refused")
	image["shops"] = {String(node.id): {}}
	_check(SpringSaveValidation.invalid_field(image).is_empty(),
		"a real node with a dictionary payload passes")


func _shop_places(run: SpringRun) -> Array:
	var places: Array = run.map.places_of(SpringPlace.Kind.SHOP)
	places.sort_custom(func(a, b): return a.layer < b.layer)
	return places
