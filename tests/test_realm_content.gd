extends "res://tests/framework/test_case.gd"

## 区域内容档案（`RealmContent`）与生成器的接线。
##
## 这道缝存在的意义是：夏之境加内容时只加一份档案，不复制生成器。所以这里钉三件事——
##   - 春之境的档案与它原来的常量逐项一致（外置没有偷偷改数据）；
##   - 未实现的区域查不到档案、生成器拒绝出图，而不是悄悄生成一张春之境地图形状的图；
##   - 抽签不会污染档案：`_shuffle` 是原地打乱的，池子必须每局复制。

const RealmScript = preload("res://scripts/realm/realm_content.gd")
const GeneratorScript = preload("res://scripts/spring/spring_map_generator.gd")
const ContentScript = preload("res://scripts/spring/spring_map_content.gd")
const EncounterScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventScript = preload("res://scripts/spring/spring_event_catalog.gd")


func _run() -> void:
	_test_only_spring_is_implemented()
	_test_spring_profile_matches_the_old_tables()
	_test_pools_cover_every_catalogue_entry()
	_test_unimplemented_region_refuses_to_generate()
	_test_drawing_never_mutates_the_profile()
	_test_a_seed_still_fills_the_same_way()


func _test_only_spring_is_implemented() -> void:
	_check(RealmScript.is_implemented(RealmScript.SPRING), "春之境 has a content profile")
	_check(not RealmScript.is_implemented(RealmScript.SUMMER), "夏之境 is not implemented yet")
	_check(RealmScript.implemented_regions() == [RealmScript.SPRING], "only spring is listed as playable")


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


func _test_unimplemented_region_refuses_to_generate() -> void:
	_check(RealmScript.profile(RealmScript.SUMMER).is_empty(), "夏之境 has no profile yet")
	var map = GeneratorScript.generate(0, RealmScript.SUMMER)
	_check(map == null, "generating an unimplemented region returns nothing instead of an empty map")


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
	var first := _filled_signature(7)
	var second := _filled_signature(7)
	_check(first == second, "the same seed fills the same payloads twice", first.substr(0, 60))


func _filled_signature(run_seed: int) -> String:
	var map = GeneratorScript.generate(run_seed)
	ContentScript.fill(map, run_seed)
	var parts: Array[String] = []
	for layer in range(map.layer_count()):
		for place in map.nodes_in(layer):
			parts.append("%s:%s:%s" % [place.id, String(place.payload), place.title_zh])
	return "|".join(parts)
