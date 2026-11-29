extends "res://tests/framework/test_case.gd"

const Collections = preload("res://scripts/spring/spring_collectible_overlay_view.gd")

class FacingProbe extends RefCounted:
	var actors := {}
	var intents := []

class CollectionProbe extends "res://scripts/spring/spring_map_view.gd":
	var saves := 0
	func _ready() -> void:
		run = SpringRun.begin(17)
		set_process(false)
	func _save() -> bool:
		saves += 1
		return true

func _run() -> void:
	for definition in EnemyCatalog.definitions():
		var id := String(definition.archetype_id)
		var actor := BattleActor.new("art_" + id, "enemy", Vector2i(2, 3), 100, id, 10, 0, 0)
		actor.archetype = id
		actor.tier = definition.tier
		var front := BoardObjectsView._resolve_actor_texture(actor, false)
		var back := BoardObjectsView._resolve_actor_texture(actor, true)
		_check(front != null, id + " has a real board standee")
		_check(back != null and back != front, id + " has its own rear view instead of front fallback")
		_check(TextureCache.get_texture("res://assets/actors/portraits/" + id + ".png") != null, id + " inspector portrait loads")
		if front != null:
			_check(_is_cutout(front), id + " standee has real transparent margins and opaque subject")
			var size := ActorArtLayout.standee_size(actor, front.get_size())
			var width_cap := 160.0 if actor.tier == 0 else 148.0
			var height_cap := 96.0 if actor.tier == 0 else (114.0 if actor.tier == 1 else 148.0)
			_check(size.x <= width_cap and size.y <= height_cap, id + " fits its board bounds", "%.0fx%.0f vs cap %.0fx%.0f" % [size.x, size.y, width_cap, height_cap])
			if actor.tier > 0:
				_check(size.y > 96.0, id + " outranks a common soldier in height", "%.1f" % size.y)
		_check(actor.cell == Vector2i(2, 3) and actor.health == 100, id + " art lookup leaves combat state untouched")
	for definition in CharacterCatalog.all_definitions():
		for path in [definition.portrait_path, definition.battlefield_sprite_path, definition.battlefield_sprite_back_path]:
			if not path.is_empty(): _check(TextureCache.get_texture(path) != null, String(definition.character_id) + " declared art exists: " + path)
	var ids := {}
	for id in LootCatalog.all_ids(): ids[String(id)] = true
	for recipe in AtelierStash.RECIPES: ids[str(recipe.id)] = true
	for id in SpringCollectibleCatalog.all_ids(): ids[id] = true
	for id in ids:
		var icon := ItemArtView.texture_for(id)
		_check(icon != null, id + " inventory icon loads")
		if icon != null:
			_check(icon.get_size() == Vector2(256, 256) and _is_cutout(icon), id + " icon is a normalized transparent square")
	_check(ItemArtView.texture_for("supply_bundle") == ItemArtView.texture_for("col_dried_ration"), "shop supplies use the same ration art")
	_check(ItemArtView.texture_for("../../ui/main_menu_background") == null, "custom item id cannot select arbitrary resource art")
	_check(ItemArtView.texture_for("unknown_old_item") == null, "unknown legacy items keep a text-only fallback")
	_test_rank_scale()
	_test_facing()
	await _test_collectible_pages()

func _is_cutout(texture: Texture2D) -> bool:
	var image := texture.get_image()
	if image == null or image.is_empty(): return false
	if image.is_compressed(): image.decompress()
	if image.detect_alpha() == Image.ALPHA_NONE: return false
	var w := image.get_width()
	var h := image.get_height()
	var opaque := 0
	for y in range(0, h, maxi(1, h / 16)):
		for x in range(0, w, maxi(1, w / 16)):
			if image.get_pixel(x, y).a > 0.9: opaque += 1
	return image.get_pixel(0, 0).a == 0 and image.get_pixel(w - 1, h - 1).a == 0 and opaque > 8

func _test_rank_scale() -> void:
	var actor := BattleActor.new("scale", "enemy", Vector2i(1, 1), 100, "vanguard", 10, 0, 0)
	var ordinary := ActorArtLayout.standee_size(actor, Vector2(128, 256))
	actor.tier = 1
	var elite := ActorArtLayout.standee_size(actor, Vector2(128, 256))
	actor.tier = 2
	var boss := ActorArtLayout.standee_size(actor, Vector2(128, 256))
	_check(boss.y > elite.y and elite.y > ordinary.y, "ordinary, elite and boss retain a clear height hierarchy")
	var wide := ActorArtLayout.standee_size(actor, Vector2(512, 256))
	_check(wide.x <= 148 and is_equal_approx(wide.x / wide.y, 2), "wide boss keeps proportions within board width cap")
	# The real wide elites (guardian beast 365x256, bulwark 315x256) used to be
	# squeezed below the common soldier by a 1.5-tile cap, inverting the hierarchy.
	actor.tier = 1
	var wide_elite := ActorArtLayout.standee_size(actor, Vector2(365, 256))
	_check(wide_elite.y > ordinary.y, "a wide elite silhouette still stands taller than a common soldier", "%.1f vs %.1f" % [wide_elite.y, ordinary.y])
	actor.team = "player"
	_check(ActorArtLayout.standee_size(actor, Vector2(128, 256)) == ordinary, "enemy rank never resizes player art")

func _test_collectible_pages() -> void:
	var view := CollectionProbe.new()
	root.add_child(view)
	for id in SpringCollectibleCatalog.all_ids():
		if SpringCollectibleCatalog.is_consumable(StringName(id)): view.run.collectible_consumables[id] = 2
		else: view.run.collectibles.append(StringName(id))
	var all := Collections.owned_ids(view)
	var first := Collections.visible_ids(view)
	_check(all.size() == SpringCollectibleCatalog.all_ids().size() and first.size() == Collections.PAGE_SIZE, "a full collection is paged rather than drawn beyond the panel")
	# Walk every page once: the catalogue order is data, so the test must not assume
	# how many pages exist or which one holds the bandage. Merging the relics into
	# the catalogue moved both.
	var collected: Array = first.duplicate()
	var bandage_page := -1
	var guard := 0
	while guard < 32:
		var page_before: int = view.collectible_page
		Collections.handle_collectible_tap(view, Collections.NEXT_PAGE.get_center())
		if view.collectible_page == page_before:
			break
		var page := Collections.visible_ids(view)
		collected.append_array(page)
		if bandage_page < 0 and page.find("col_silk_bandage") >= 0:
			bandage_page = view.collectible_page
		guard += 1
	_check(collected == all, "paging reaches every held collectible in catalog order")
	for row in range(Collections.PAGE_SIZE):
		var button := Collections.use_rect(row)
		_check(view.COLLECTIBLE_PANEL.encloses(button) and not button.intersects(Collections.NEXT_PAGE) and not button.intersects(Collections.PREVIOUS_PAGE), "collection action row %d stays inside its panel and above page controls" % row)
	# Back to the bandage's page through the buttons, then act on its row.
	while view.collectible_page > bandage_page:
		Collections.handle_collectible_tap(view, Collections.PREVIOUS_PAGE.get_center())
	var index := Collections.visible_ids(view).find("col_silk_bandage")
	_check(bandage_page > 0 and index >= 0, "the expanded catalog's active silk bandage is reachable on a later page")
	if index >= 0:
		view.run.hero_health = 1000
		Collections.handle_collectible_tap(view, Collections.use_rect(index).get_center())
		_check(int(view.run.collectible_consumables.get("col_silk_bandage", 0)) == 1 and int(view.run.collectible_consumables.get("col_field_ration", 0)) == 2, "using a second-page row consumes that item, not the hidden first-page row")
		_check(view.saves == 1 and view.run.hero_health > 1000, "a paged consumable applies its real effect and requests one save")
	Collections.handle_collectible_tap(view, Collections.PREVIOUS_PAGE.get_center())
	_check(view.collectible_page == 0, "previous page restores the first page")
	view.run.collectibles.clear()
	view.run.collectible_consumables.clear()
	view.collectible_page = 999
	_check(Collections.visible_ids(view).is_empty() and view.collectible_page == 0, "removing the last held items clamps stale page state safely")
	view.queue_free()
	await process_frame

func _test_facing() -> void:
	var old_quadrant := UiPalette.camera_quadrant
	var old_grid := UiPalette.board_grid_size
	UiPalette.board_grid_size = Vector2i(8, 8)
	var enemy := BattleActor.new("archer", "enemy", Vector2i(3, 3), 100, "petal_archer")
	var player := BattleActor.new("dest", "player", Vector2i(1, 2), 100)
	player.character_id = &"dest_lee"
	var controller := FacingProbe.new()
	controller.actors = {"archer": enemy, "dest": player}
	for quadrant in range(4):
		UiPalette.camera_quadrant = quadrant
		for actor in [enemy, player]:
			var target: BattleActor = player if actor == enemy else enemy
			var from := UiPalette.cell_center(actor.cell)
			var to := UiPalette.cell_center(target.cell)
			var facing := BoardObjectsView._compute_facing(controller, actor.actor_id, actor, from, {})
			var points_right: bool = bool(facing.use_back) if actor == enemy else not bool(facing.use_back)
			if facing.flip_h: points_right = not points_right
			_check(points_right == (to.x >= from.x), "%s artwork faces its actual target in camera %d" % [actor.actor_id, quadrant])
			_check(bool(facing.use_back) == (to.y - from.y < -6), "%s uses the correct front/rear plane in camera %d" % [actor.actor_id, quadrant])
	UiPalette.camera_quadrant = old_quadrant
	UiPalette.board_grid_size = old_grid
