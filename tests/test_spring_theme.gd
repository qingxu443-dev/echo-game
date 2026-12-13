extends "res://tests/framework/test_case.gd"

const ThemeScript = preload("res://scripts/spring/spring_theme_view.gd")
const LobbyScript = preload("res://scripts/ui/lobby_view.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const ItemCatalogScript = preload("res://scripts/spring/spring_item_catalog.gd")
const EnemyCatalogScript = preload("res://scripts/battle/enemy_catalog.gd")
const BridgeScript = preload("res://scripts/spring/spring_battle_bridge.gd")


func _run() -> void:
	_test_lobby_routes_to_theme()
	await _test_compendium_uses_live_catalogs()
	await _test_enemy_roster_is_complete()
	await _test_click_only_selects_a_drawn_row()
	await _test_journey_archive_navigation()
	await _test_navigation_and_map_handoff()


func _test_lobby_routes_to_theme() -> void:
	var spring_entry: Dictionary = LobbyScript.MAP_ENTRIES[1]
	_check(str(spring_entry.get("scene_path", "")) == "res://scenes/spring/spring_theme.tscn",
		"choosing the spring chapter opens the dedicated theme scene")
	_check(ResourceLoader.exists("res://scenes/spring/spring_theme.tscn"),
		"the spring theme scene resource exists")
	_check(str(spring_entry.get("cta", "")) == "进入主题界面",
		"the chapter card communicates the new intermediate destination")


func _test_journey_archive_navigation() -> void:
	var view = ThemeScript.new()
	root.add_child(view)
	await process_frame
	view.size = Vector2(1280, 720)
	var recent: Array = []
	for index in JourneyArchive.MAX_HISTORY:
		recent.append({"id": str(index), "region": "spring", "reason": "cleared", "mode": "normal", "layer": index})
	view.archive = {"items": {}, "enemies": {}, "events": {}, "recent": recent}
	view.open_page(view.PAGE_STORY)
	_check(view.selected_index == 0 and view.list_scroll == 0, "the archive opens on the global discovery overview")
	view._handle_click(Vector2(900, 301))
	_check(view.selected_index == 1, "clicking the first visible journey selects its record")
	var key := InputEventKey.new()
	key.keycode = KEY_DOWN
	key.pressed = true
	for index in JourneyArchive.MAX_HISTORY:
		view._unhandled_key_input(key)
	_check(view.selected_index == JourneyArchive.MAX_HISTORY and view.list_scroll > 0,
		"keyboard movement reveals every retained journey")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	view._gui_input(wheel)
	_check(view.list_scroll == JourneyArchive.MAX_HISTORY - view.ROWS_VISIBLE,
		"mouse wheel scrolls the archive without changing the selected record")
	view._handle_click(Vector2(900, 555))
	_check(view.selected_index == JourneyArchive.MAX_HISTORY,
		"clicking below the visible archive buttons does not select an off-screen journey")
	view.open_page(view.PAGE_STORY)
	_check(view.selected_index == 0 and view.list_scroll == 0, "reopening the archive returns to all discoveries")
	view.queue_free()
	await process_frame


func _test_compendium_uses_live_catalogs() -> void:
	var view = ThemeScript.new()
	root.add_child(view)
	await process_frame
	var entries: Array[Dictionary] = view.collectible_entries()
	_check(entries.size() == CollectibleCatalogScript.COLLECTIBLES.size() + ItemCatalogScript.ITEMS.size(),
		"the compendium includes every collectible and every item")
	var seen: Dictionary = {}
	for entry in entries:
		var id := str(entry.get("id", ""))
		_check(not id.is_empty() and not seen.has(id), "compendium IDs are nonempty and unique: " + id)
		seen[id] = true
		_check(not str(entry.get("name", "")).is_empty(), "compendium entry has a display name: " + id)
		_check(not str(entry.get("desc", "")).is_empty(), "compendium entry has an effect description: " + id)
	var epic_count := 0
	for raw_id in CollectibleCatalogScript.all_ids():
		if CollectibleCatalogScript.rarity_of(StringName(raw_id)) == CollectibleCatalogScript.RARITY_EPIC:
			epic_count += 1
	_check(view.filter_tabs().size() == 5, "the filter offers 全部 plus four rarities", "got %d" % view.filter_tabs().size())
	view.collectible_filter = "史诗"
	_check(view.filtered_collectibles().size() == epic_count,
		"the 史诗 filter narrows the list to that tier", "%d vs %d" % [view.filtered_collectibles().size(), epic_count])
	view.collectible_filter = "传说"
	var legendary_count := 0
	for raw_id in CollectibleCatalogScript.all_ids():
		if CollectibleCatalogScript.rarity_of(StringName(raw_id)) == CollectibleCatalogScript.RARITY_LEGENDARY:
			legendary_count += 1
	_check(view.filtered_collectibles().size() == legendary_count and legendary_count == 21,
		"the 传说 filter finds all twenty-one legendary collectibles across all five realms")
	view.queue_free()
	await process_frame


func _test_enemy_roster_is_complete() -> void:
	var view = ThemeScript.new()
	root.add_child(view)
	await process_frame
	var entries: Array[Dictionary] = view.enemy_entries()
	var expected := (
		EnemyCatalogScript.SPRING_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.SPRING_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.SPRING_BOSS_DEFINITIONS.size()
		+ EnemyCatalogScript.SUMMER_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.SUMMER_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.SUMMER_BOSS_DEFINITIONS.size()
		+ EnemyCatalogScript.AUTUMN_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.AUTUMN_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.AUTUMN_BOSS_DEFINITIONS.size()
		+ EnemyCatalogScript.WINTER_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.WINTER_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.WINTER_BOSS_DEFINITIONS.size()
		+ EnemyCatalogScript.FINALE_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.FINALE_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.FINALE_BOSS_DEFINITIONS.size()
	)
	_check(entries.size() == expected, "the bestiary contains every registered five-realm enemy")
	_check(view.filtered_enemies().size() == EnemyCatalogScript.SPRING_COMMON_DEFINITIONS.size(),
		"ordinary filter contains the complete ordinary roster")
	view.enemy_filter = "精英"
	_check(view.filtered_enemies().size() == EnemyCatalogScript.SPRING_ELITE_DEFINITIONS.size(),
		"elite filter contains the complete elite roster")
	view.enemy_filter = "首领"
	_check(view.filtered_enemies().size() == EnemyCatalogScript.SPRING_BOSS_DEFINITIONS.size(),
		"boss filter contains the complete boss roster")
	view.enemy_filter = "夏之境"
	_check(view.filtered_enemies().size() == (
		EnemyCatalogScript.SUMMER_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.SUMMER_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.SUMMER_BOSS_DEFINITIONS.size()
	), "summer realm filter contains all summer enemies, elites and bosses")
	for entry in view.filtered_enemies():
		var definition: EnemyDefinition = entry.definition
		_check(not definition.lore_zh.is_empty() and not definition.mechanics_zh.is_empty(),
			"summer bestiary entries include lore and counterplay: " + str(definition.archetype_id))
	for definition in EnemyCatalogScript.SUMMER_BOSS_DEFINITIONS:
		_check(definition.footprint_size == Vector2i(3, 3), "summer bosses use their intended 3x3 footprint")
	view.enemy_filter = "秋之境"
	_check(view.filtered_enemies().size() == (
		EnemyCatalogScript.AUTUMN_COMMON_DEFINITIONS.size()
		+ EnemyCatalogScript.AUTUMN_ELITE_DEFINITIONS.size()
		+ EnemyCatalogScript.AUTUMN_BOSS_DEFINITIONS.size()
	), "autumn realm filter contains all autumn enemies, elites and bosses")
	for entry in view.filtered_enemies():
		var definition: EnemyDefinition = entry.definition
		_check(not definition.lore_zh.is_empty() and not definition.mechanics_zh.is_empty(),
			"autumn bestiary entries include lore and counterplay: " + str(definition.archetype_id))
	for definition in EnemyCatalogScript.AUTUMN_BOSS_DEFINITIONS:
		_check(definition.footprint_size == Vector2i(3, 3), "autumn bosses use their intended 3x3 footprint")
	for entry in entries:
		var definition: EnemyDefinition = entry.definition
		_check(definition.is_valid(), "enemy profile is valid: " + str(definition.archetype_id))
		_check(not definition.actions.is_empty(), "enemy has at least one declared action: " + str(definition.archetype_id))
	view.queue_free()
	await process_frame


## The list paints at most eight rows, but the click test used to walk every
## entry: with twelve compendium entries a click in the empty space under the
## eighth row selected the ninth, which was never drawn, so the detail panel
## jumped to an entry the player could not see.
func _test_click_only_selects_a_drawn_row() -> void:
	var view = ThemeScript.new()
	root.add_child(view)
	await process_frame
	view.size = Vector2(1280.0, 720.0)
	view.open_page(ThemeScript.PAGE_COLLECTIBLES)
	view.collectible_filter = "全部"
	var entries: Array[Dictionary] = view.filtered_collectibles()
	_check(entries.size() > ThemeScript.ROWS_VISIBLE, "the full compendium is longer than one page")
	_check(view._visible_rows(entries) == ThemeScript.ROWS_VISIBLE, "a full list fills the viewport")
	view.list_scroll = entries.size() - 2
	_check(view._visible_rows(entries) == 2, "the last page only offers the rows that exist")
	view.list_scroll = 0
	view.selected_index = 0
	view._handle_click(view._list_row_rect(ThemeScript.ROWS_VISIBLE).get_center())
	_check(view.selected_index == 0, "a click below the drawn rows selects nothing")
	view._handle_click(view._list_row_rect(3).get_center())
	_check(view.selected_index == 3, "a drawn row still selects")
	view.queue_free()
	await process_frame


func _test_navigation_and_map_handoff() -> void:
	var view = ThemeScript.new()
	root.add_child(view)
	await process_frame
	view.open_page("collectibles")
	_check(view.page == "collectibles" and view.selected_index == 0,
		"opening the collectible archive resets its selection")
	view.open_page("enemies")
	_check(view.page == "enemies" and view.selected_index == 0,
		"opening the bestiary resets its selection")
	view.open_page("story")
	_check(view.page == "story", "the story recall page is reachable")
	view.open_page("home")
	var observed: Dictionary = {}
	view.scene_change = func(_tree, path: String, title: String) -> Error:
		observed["path"] = path
		observed["title"] = title
		return OK
	BridgeScript.requested_mode = ""
	_check(view.transition_to_map("hard"), "a successful chapter transition is accepted")
	_check(str(observed.get("path", "")) == "res://scenes/spring/spring_map.tscn",
		"the start-travel action targets the actual spring exploration map")
	_check(str(observed.get("title", "")) == "踏入春之境",
		"the map transition uses the spring chapter title")
	_check(BridgeScript.requested_mode == "hard",
		"the selected hard-route mode is handed to the map initializer")
	view.scene_change = func(_tree, _path: String, _title: String) -> Error:
		return ERR_CANT_OPEN
	_check(not view.transition_to_map("normal"), "a failed map transition is rejected")
	_check(BridgeScript.requested_mode.is_empty(), "a failed transition clears the pending mode handoff")
	view.queue_free()
	await process_frame
	BridgeScript.requested_mode = ""
