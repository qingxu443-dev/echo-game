extends "res://tests/framework/test_case.gd"

## 区域内容档案（`RealmContent`）与生成器的接线。
##
## 这道缝存在的意义是：夏之境加内容时只加一份档案，不复制生成器。所以这里钉四件事——
##   - 春之境的档案与它原来的常量逐项一致（外置没有偷偷改数据）；
##   - 没有档案的区域查不到内容、生成器拒绝出图，而不是悄悄生成一张春之境地图形状的图；
##   - 夏之境能按自己的档案生成，且**真的用上了自己的池子**；
##   - 抽签不会污染档案：`_shuffle` 是原地打乱的，池子必须每局复制。

const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const SaveScript = preload("res://scripts/spring/spring_run_save.gd")
const ProgressionScript = preload("res://scripts/spring/spring_region_progression.gd")
const EncounterScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventScript = preload("res://scripts/spring/spring_event_catalog.gd")


const PlaceScript = preload("res://scripts/spring/spring_place.gd")


func _run() -> void:
	_test_implemented_regions()
	_test_every_declared_region_scene_exists()
	_test_spring_can_hand_off_to_summer()
	_test_spring_profile_matches_the_old_tables()
	_test_pools_cover_every_catalogue_entry()
	_test_region_without_a_profile_refuses_to_generate()
	_test_summer_generates_a_valid_map()
	_test_autumn_and_winter_generate_their_own_maps()
	_test_autumn_and_winter_use_their_own_pools()
	_test_summer_uses_its_own_pools()
	_test_begin_refuses_a_region_without_a_profile()
	_test_a_spring_run_can_travel_into_summer()
	_test_a_summer_run_builds_from_its_own_pool()
	_test_a_summer_save_restores_a_summer_run()
	_test_drawing_never_mutates_the_profile()
	_test_a_seed_still_fills_the_same_way()


func _test_implemented_regions() -> void:
	_check(RealmScript.is_implemented(RealmScript.SPRING), "春之境 has a content profile")
	_check(RealmScript.is_implemented(RealmScript.SUMMER), "夏之境 has a content profile")
	_check(RealmScript.implemented_regions() == [RealmScript.SPRING, RealmScript.SUMMER, RealmScript.AUTUMN, RealmScript.WINTER, RealmScript.FINALE],
		"all five playable realms including Finale are listed as implemented")


## `REGION_SCENE_PATHS` 声明了四个区域各自的地图场景。少一个文件，那一格在推进时会被
## 判定成 `content_unavailable`，而它后面还排着三个区域——夏之境就曾因此把整条链卡死在
## 第一步：夏之境有内容、秋/冬/终章都做好了，但 `scenes/summer/summer_map.tscn` 不存在。
func _test_every_declared_region_scene_exists() -> void:
	for region in ProgressionScript.REGION_SCENE_PATHS.keys():
		var path: String = ProgressionScript.scene_path_for(StringName(region))
		_check(ResourceLoader.exists(path), "%s 的地图场景存在" % region, path)


## 用真实存在性喂 `resolve_next`，走的是 `spring_map_flow` 的同一套判定。
func _test_spring_can_hand_off_to_summer() -> void:
	var next_path: String = ProgressionScript.scene_path_for(RealmScript.SUMMER)
	var outcome: Dictionary = ProgressionScript.resolve_next(
		RealmScript.SPRING, [RealmScript.SPRING, RealmScript.SUMMER], ResourceLoader.exists(next_path))
	_check(bool(outcome.get("can_enter", false)), "解锁后的春之境能交接到夏之境", str(outcome.get("status")))
	_check(str(outcome.get("next_region_name", "")) == "夏之境", "交接目标报的是夏之境")


func _test_spring_profile_matches_the_old_tables() -> void:
	var profile := RealmScript.profile(RealmScript.SPRING)
	_check(not profile.is_empty(), "the spring profile resolves")
	_check(int(profile.get("layer_count", 0)) == GeneratorScript.LAYER_COUNT, "layer count matches the generator's constant")
	_check((profile.get("layer_spec", []) as Array).size() == int(profile.get("layer_count", 0)), "every layer has a spec row")
	_check(profile.get("hidden_layers", []) == GeneratorScript.HIDDEN_LAYERS, "hidden layers match the generator's constant")
	_check((profile.get("bands", []) as Array).size() == int(profile.get("layer_count", 0)), "every layer has a difficulty band")
	_check(str(profile.get("anchor_event", "")) == "unsent_letter", "the story anchor is unchanged")
	_check(str(profile.get("reveal_only_event", "")) == "hidden_hoard", "the reveal-only event is unchanged")


func _test_pools_cover_every_catalogue_entry() -> void:
	var profile := RealmScript.profile(RealmScript.SPRING)
	var battles: Array = profile.get("battle_pool", [])
	var elites: Array = profile.get("elite_pool", [])
	var bosses: Array = profile.get("boss_pool", [])
	var events: Array = profile.get("event_pool", [])
	_check(battles.size() == EncounterScript.ENCOUNTERS.size(), "every normal encounter is drawable", "got %d" % battles.size())
	_check(elites.size() == EncounterScript.ELITES.size(), "every elite is drawable", "got %d" % elites.size())
	_check(bosses.size() == EncounterScript.BOSSES.size(), "every boss is drawable", "got %d" % bosses.size())
	_check(events.size() == EventScript.EVENTS.size() - 2, "the event pool excludes the anchor and the reveal-only event", "got %d" % events.size())
	_check(not events.has("unsent_letter") and not events.has("hidden_hoard"), "the excluded events are really excluded")
	for pool in [battles, elites, bosses, events]:
		var sorted_pool: Array = pool.duplicate()
		sorted_pool.sort()
		_check(pool == sorted_pool, "pools stay sorted so insertion order cannot leak into a draw")


## 秋/冬现在有自己的档案（层数、难度带、Boss 都是自己的），所以"未实装"的例子
## 换成一个真正不存在的区域 id——这条守的是"没有档案就绝不生成"，不是"只有春之境"。
func _test_region_without_a_profile_refuses_to_generate() -> void:
	_check(RealmScript.profile(&"no_such_region").is_empty(), "an unknown region has no profile")
	var map = GeneratorScript.generate(0, &"no_such_region")
	_check(map == null, "generating a region without a profile returns nothing instead of an empty map")


func _test_summer_generates_a_valid_map() -> void:
	var map = GeneratorScript.generate(11, RealmScript.SUMMER)
	_check(map != null, "夏之境 generates a map")
	if map == null:
		return
	var problems := GeneratorScript.validate(map, RealmScript.SUMMER)
	_check(problems.is_empty(), "the summer map passes the same invariants", str(problems.slice(0, 3)))
	_check(map.places_of(SpringPlace.Kind.BOSS).size() == 1, "a summer run has exactly one boss node")
	var first := _filled_signature(11, RealmScript.SUMMER)
	var second := _filled_signature(11, RealmScript.SUMMER)
	_check(first == second, "the same summer seed fills the same way twice")


## 夏之境不再沿用春之境的池子：遭遇是 S 开头那一组、事件是 summer_* 那一组，
## 骨架是它自己的 10 层（一家商店、两个精英）。Boss 仍从四季轮换名册里取——
## 新 Boss 要先有立绘（`BOSS_ROTATION` 的注释里写着为什么）。
func _test_summer_uses_its_own_pools() -> void:
	var summer_bosses := {}
	for run_seed in range(12):
		var map = GeneratorScript.generate(run_seed, RealmScript.SUMMER)
		ContentScript.fill(map, run_seed, RealmScript.SUMMER)
		for place in map.all_nodes():
			var payload := String(place.payload)
			if place.kind == PlaceScript.Kind.BATTLE:
				_check(EncounterScript.SUMMER_ENCOUNTERS.has(payload),
					"seed %d: %s is a summer encounter" % [run_seed, payload])
			elif place.kind == PlaceScript.Kind.ELITE:
				_check(EncounterScript.SUMMER_ELITES.has(payload), "seed %d: %s is a summer elite encounter" % [run_seed, payload])
			elif place.kind == PlaceScript.Kind.BOSS:
				_check(EncounterScript.SUMMER_BOSSES.has(payload), "seed %d: %s is a summer boss" % [run_seed, payload])
			elif place.kind == PlaceScript.Kind.EVENT:
				_check(payload.begins_with("summer_") or payload == RealmScript.SUMMER_GUARANTEED_EVENT,
					"seed %d: %s comes from the summer event table or its guaranteed special event" % [run_seed, payload])
		summer_bosses[_boss_of(run_seed, RealmScript.SUMMER)] = true
	_check(summer_bosses.size() == EncounterScript.SUMMER_BOSS_ROTATION.size(),
		"the summer boss pool rotates every candidate", str(summer_bosses.keys()))

	# The mushroom event is mandatory once per summer run, but its node is
	# selected from all eligible event nodes rather than pinned to a fixed layer.
	var positions := {"front": 0, "middle": 0, "back": 0}
	for run_seed in range(64):
		var map = GeneratorScript.generate(run_seed, RealmScript.SUMMER)
		ContentScript.fill(map, run_seed, RealmScript.SUMMER)
		var mushroom_places: Array = []
		for place in map.all_nodes():
			if place.kind == PlaceScript.Kind.EVENT and String(place.payload) == RealmScript.SUMMER_GUARANTEED_EVENT:
				mushroom_places.append(place)
		_check(mushroom_places.size() == 1, "summer seed %d has exactly one guaranteed mushroom event" % run_seed)
		if mushroom_places.size() == 1:
			var layer: int = map.layer_of(mushroom_places[0].id)
			if layer <= 2:
				positions["front"] += 1
			elif layer <= 6:
				positions["middle"] += 1
			else:
				positions["back"] += 1
	_check(positions["front"] > 0, "the guaranteed event can appear in the front section", str(positions))
	_check(positions["middle"] > 0, "the guaranteed event can appear in the middle section", str(positions))
	_check(positions["back"] > 0, "the guaranteed event can appear in the back section", str(positions))
	_check(not RealmScript.profile(RealmScript.SUMMER).get("event_pool", []).has(RealmScript.SUMMER_GUARANTEED_EVENT),
		"the guaranteed event is not left in the ordinary random event pool")

	var sample = GeneratorScript.generate(3, RealmScript.SUMMER)
	var elites := 0
	var shops := 0
	for place in sample.all_nodes():
		if place.kind == PlaceScript.Kind.ELITE:
			elites += 1
		elif place.kind == PlaceScript.Kind.SHOP:
			shops += 1
	_check(elites >= 2, "a summer run has two elite layers, not one", str(elites))
	_check(shops == 1, "a summer run trades at one shop instead of two", str(shops))
	_check(int(RealmScript.profile(RealmScript.SUMMER).get("layer_count", 0)) == 10,
		"summer keeps the ten-layer length")


## `begin()` 只允许已有档案的区域凭空开局；夏之境要走 `travel_to_region()`。
func _test_begin_refuses_a_region_without_a_profile() -> void:
	_check(SpringRun.begin(0, false, &"no_such_region") == null, "a run cannot start in a region with no content profile")
	_check(SpringRun.begin(0, false, RealmScript.SUMMER) != null, "a run can start in 夏之境 now that it has a profile")


## 这一条是本批的实际产出：夏之境档案存在之前，`travel_to_region(summer)` 永远返回 false。
func _test_a_spring_run_can_travel_into_summer() -> void:
	var run = SpringRun.begin(3)
	_check(run.region_id == RealmScript.SPRING, "a fresh run starts in 春之境")
	_check(run.travel_to_region(RealmScript.SUMMER), "a spring run can walk into 夏之境")
	_check(run.region_id == RealmScript.SUMMER, "the run moved to summer")
	_check(run.map != null, "the summer map exists")
	if run.map != null:
		_check(EncounterScript.SUMMER_BOSS_ROTATION.has(_boss_of_run(run)), "the summer map came from the summer pool", _boss_of_run(run))
	_check(not run.travel_to_region(&"no_such_region"), "an unknown region is refused")
	_check(run.region_id == RealmScript.SUMMER, "a refused travel leaves the run where it was")


## 这一条盯的是**开局链路**而不是生成器：`SpringRun._build_map()` 曾经固定走春之境，
## 于是存档里记的 region 只改标题、地图仍是春之境。所以要遍历种子，并且要求其中至少
## 一个种子在春之境规则下会抽到别的 Boss —— 否则这条断言可能只是碰巧成立
## （seed 5 在春之境下正好也是 boss_petalfall，单看一个种子抓不到这个 bug）。
func _test_a_summer_run_builds_from_its_own_pool() -> void:
	for run_seed in range(6):
		var run = SpringRun.begin(run_seed, false, RealmScript.SUMMER)
		_check(run != null, "seed %d: a summer run starts" % run_seed)
		if run == null:
			continue
		_check(run.map.layer_count() == RealmScript.SUMMER_LAYER_COUNT,
			"seed %d: the run is built on the summer skeleton" % run_seed, str(run.map.layer_count()))
		var saw_summer_fight := false
		for layer in range(run.map.layer_count()):
			for place in run.map.nodes_in(layer):
				if place.kind != PlaceScript.Kind.BATTLE:
					continue
				_check(EncounterScript.SUMMER_ENCOUNTERS.has(String(place.payload)),
					"seed %d: %s is a summer encounter" % [run_seed, place.payload])
				saw_summer_fight = true
		_check(saw_summer_fight, "seed %d: a summer run has fights to open" % run_seed)
		_check(EncounterScript.SUMMER_BOSS_ROTATION.has(_boss_of_run(run)),
			"seed %d: the boss comes from the rotation" % run_seed, _boss_of_run(run))


func _test_a_summer_save_restores_a_summer_run() -> void:
	var run = SpringRun.begin(0, false, RealmScript.SUMMER)
	_check(run.region_id == RealmScript.SUMMER, "a summer run keeps its region id")
	_check(run.region_name() == "夏之境", "the run reports the summer name", run.region_name())
	var boss_before := _boss_of_run(run)
	_check(EncounterScript.SUMMER_BOSS_ROTATION.has(boss_before), "the summer run drew from the rotation", boss_before)
	var restored = SaveScript.restore(SaveScript.image(run))
	_check(restored != null, "the summer save reads back")
	if restored == null:
		return
	_check(restored.region_id == RealmScript.SUMMER, "the restored run is still a summer run")
	# 恢复不重抽：同一 seed + 同一档案，重建出来的终局战必须还是原来那个。
	_check(_boss_of_run(restored) == boss_before, "the restored summer map keeps the same boss",
		_boss_of_run(restored))


func _test_drawing_never_mutates_the_profile() -> void:
	var profile := RealmScript.profile(RealmScript.SPRING)
	var before: Array = (profile.get("elite_pool", []) as Array).duplicate()
	var boss_before: Array = (profile.get("boss_pool", []) as Array).duplicate()
	# fill() 会原地打乱精英与 Boss 池；如果它拿的是档案里的共享数组，第二次开局就会
	# 抽到不同顺序，且春之境的地图会随"之前开过几局"而变。
	for run_seed in range(6):
		var map = GeneratorScript.generate(run_seed)
		ContentScript.fill(map, run_seed)
	_check(profile.get("elite_pool", []) == before, "drawing leaves the elite pool untouched")
	_check(profile.get("boss_pool", []) == boss_before, "drawing leaves the boss pool untouched")


func _test_a_seed_still_fills_the_same_way() -> void:
	var first := _filled_signature(7, RealmScript.SPRING)
	var second := _filled_signature(7, RealmScript.SPRING)
	_check(first == second, "the same seed fills the same payloads twice", first.substr(0, 60))


func _boss_of(run_seed: int, region: StringName) -> String:
	var map = GeneratorScript.generate(run_seed, region)
	ContentScript.fill(map, run_seed, region)
	return _boss_of_map(map)


func _boss_of_run(run) -> String:
	return _boss_of_map(run.map)


func _boss_of_map(map) -> String:
	var bosses: Array = map.places_of(SpringPlace.Kind.BOSS)
	return String(bosses[0].payload) if not bosses.is_empty() else ""


func _filled_signature(run_seed: int, region: StringName) -> String:
	var map = GeneratorScript.generate(run_seed, region)
	ContentScript.fill(map, run_seed, region)
	var parts: Array[String] = []
	for layer in range(map.layer_count()):
		for place in map.nodes_in(layer):
			parts.append("%s:%s:%s" % [place.id, String(place.payload), place.title_zh])
	return "|".join(parts)


## 秋/冬不是春之境的拷贝：层数、难度带、Boss 都不同，生成器要能出图。
func _test_autumn_and_winter_generate_their_own_maps() -> void:
	for region in [RealmScript.AUTUMN, RealmScript.WINTER]:
		var map = GeneratorScript.generate(11, region)
		_check(map != null, "%s generates a map" % region)
		if map == null:
			continue
		var profile: Dictionary = RealmScript.profile(region)
		_check(map.layer_count() == int(profile["layer_count"]),
			"%s has its own layer count" % region,
			"%d vs %d" % [map.layer_count(), int(profile["layer_count"])])
		_check(map.boss() != null, "%s still ends on a boss" % region)
		# 生成器只搭骨架，Boss 的 payload 要等内容装配才填；这里断言池子本身是
		# 各自的一份，而不是等图填完再比对。
		_check((profile["boss_pool"] as Array).size() >= 1, "%s has a boss pool" % region)
	_check(RealmScript.AUTUMN_LAYER_COUNT < RealmScript.SPRING_LAYER_COUNT, "autumn is shorter than spring")
	_check(RealmScript.WINTER_LAYER_COUNT < RealmScript.AUTUMN_LAYER_COUNT, "winter is the shortest")
	# 三个区域各自指向不同的 Boss，不是同一份池子换标签。
	var spring_boss: Array = RealmScript.profile(RealmScript.SPRING)["boss_pool"]
	var autumn_boss: Array = RealmScript.profile(RealmScript.AUTUMN)["boss_pool"]
	var winter_boss: Array = RealmScript.profile(RealmScript.WINTER)["boss_pool"]
	_check(autumn_boss != spring_boss, "autumn rotates the boss")
	_check(winter_boss != spring_boss and winter_boss != autumn_boss, "winter rotates it again")


## 池子必须是自己的一份，而且每一条都查得到——查不到的 id 会让节点空着，
## 玩家点上去什么也不会发生。
func _test_autumn_and_winter_use_their_own_pools() -> void:
	var spring_battles: Array = RealmScript.profile(RealmScript.SPRING)["battle_pool"]
	var autumn_battles: Array = RealmScript.profile(RealmScript.AUTUMN)["battle_pool"]
	var winter_battles: Array = RealmScript.profile(RealmScript.WINTER)["battle_pool"]
	_check(autumn_battles != spring_battles, "autumn draws its own encounters")
	_check(winter_battles != spring_battles and winter_battles != autumn_battles, "winter draws its own too")
	for pool in [autumn_battles, winter_battles]:
		for encounter_id in pool:
			var entry: Dictionary = EncounterScript._entry(StringName(encounter_id))
			_check(not entry.is_empty(), "%s resolves in the catalogue" % encounter_id)
			_check((entry.get("roster", []) as Array).size() >= 2, "%s has a real roster" % encounter_id)

	var spring_events: Array = RealmScript.profile(RealmScript.SPRING)["event_pool"]
	var autumn_events: Array = RealmScript.profile(RealmScript.AUTUMN)["event_pool"]
	var winter_events: Array = RealmScript.profile(RealmScript.WINTER)["event_pool"]
	_check(autumn_events != spring_events and winter_events != spring_events, "each season has its own events")
	for pool in [autumn_events, winter_events]:
		for event_id in pool:
			_check(EventScript.has_event(StringName(event_id)), "%s is a real event" % event_id)
			_check(EventScript.title_of(StringName(event_id)) != String(event_id),
				"%s has a title" % event_id)
	# 春之境的剧情锚点不该被塞进别的季节。
	_check(not autumn_events.has(String(RealmScript.SPRING_ANCHOR_EVENT)), "autumn has no spring anchor")
	_check(not winter_events.has(String(RealmScript.SPRING_ANCHOR_EVENT)), "winter has no spring anchor")

	# 装完之后每个节点的 payload 都要查得到，否则那个节点是死的。
	for region in [RealmScript.AUTUMN, RealmScript.WINTER]:
		var map = GeneratorScript.generate(11, region)
		if map == null:
			continue
		ContentScript.fill(map, 11, region)
		var all_places: Array = []
		for layer in range(map.layer_count()):
			all_places.append_array(map.nodes_in(layer))
		_check(not all_places.is_empty(), "%s fills nodes" % region)
		for place in all_places:
			if place.kind == PlaceScript.Kind.EVENT:
				_check(EventScript.has_event(place.payload), "%s event %s resolves" % [region, place.payload])
			elif place.kind == PlaceScript.Kind.BATTLE or place.kind == PlaceScript.Kind.ELITE 				or place.kind == PlaceScript.Kind.BOSS:
				_check(not EncounterScript._entry(place.payload).is_empty(),
					"%s encounter %s resolves" % [region, place.payload])
