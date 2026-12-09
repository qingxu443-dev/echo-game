extends "res://tests/framework/test_case.gd"

class FacingProbe extends RefCounted:
	var actors := {}
	var intents := []

func _run() -> void:
	for definition in EnemyCatalog.all_definitions():
		var id := String(definition.archetype_id)
		var actor := BattleActor.new("art_" + id, "enemy", Vector2i(2, 3), 100, id, 10, 0, 0)
		actor.archetype = id
		actor.tier = definition.tier
		var front := BoardObjectsView._resolve_actor_texture(actor, false)
		var back := BoardObjectsView._resolve_actor_texture(actor, true)
		_check(front != null, id + " has a real board standee")
		_check(back != null and back != front, id + " has its own rear view instead of front fallback")
		if back != null:
			_check(_is_cutout(back), id + " rear view has transparent margins and a visible subject")
			var rear_size := ActorArtLayout.standee_size(actor, back.get_size())
			var rear_width_cap := 160.0 if actor.tier == 0 else 148.0
			var rear_height_cap := 96.0 if actor.tier == 0 else (114.0 if actor.tier == 1 else 148.0)
			_check(rear_size.x <= rear_width_cap and rear_size.y <= rear_height_cap,
				id + " rear view fits its board bounds", "%.0fx%.0f vs cap %.0fx%.0f" % [rear_size.x, rear_size.y, rear_width_cap, rear_height_cap])
		var portrait := TextureCache.get_texture("res://assets/actors/portraits/" + id + ".png")
		if portrait == null:
			portrait = TextureCache.get_texture("res://assets/actors/portraits/" + id + ".svg")
		_check(portrait != null, id + " inspector portrait loads")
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
	# The item bar is its own catalogue: leaving it out is what let five consumables
	# ship without icons when #178 split them out of the collectible list.
	for id in SpringItemCatalog.all_ids(): ids[id] = true
	for id in ids:
		var icon := ItemArtView.texture_for(id)
		_check(icon != null, id + " inventory icon loads")
		if icon != null:
			_check(icon.get_size() == Vector2(256, 256) and _is_cutout(icon), id + " icon is a normalized transparent square")
	_check(ItemArtView.texture_for("supply_bundle") == ItemArtView.texture_for("col_dried_ration"), "shop supplies use the same ration art")
	_check(ItemArtView.texture_for("../../ui/main_menu_background") == null, "custom item id cannot select arbitrary resource art")
	_check(ItemArtView.texture_for("unknown_old_item") == null, "unknown legacy items keep a text-only fallback")
	_test_dedicated_spring_icons()
	_test_rank_scale()
	_test_app_icon()
	_test_facing()

func _test_dedicated_spring_icons() -> void:
	# A reused icon passes the generic load/size checks. Check actual resource
	# identity too, so catalogue expansion cannot silently borrow unrelated art.
	var ids: Array[String] = SpringCollectibleCatalog.all_ids()
	for id in SpringItemCatalog.all_ids():
		# These three names moved catalogues without changing the physical item.
		if id not in ["item_field_ration", "item_medicinal_pouch", "item_silk_bandage"]:
			ids.append(id)
	for id in ids:
		var icon := ItemArtView.texture_for(id)
		var own_paths := [ItemArtView.DIRECTORY + id + ".png", ItemArtView.DIRECTORY + id + ".svg"]
		_check(icon != null and icon.resource_path in own_paths, id + " uses its own Spring illustration")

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

## The project and the Windows preset both pointed at nothing, so builds shipped with
## the engine's default icon. Pin both, so the wiring cannot quietly disappear again.
func _test_app_icon() -> void:
	var project_icon: String = str(ProjectSettings.get_setting("application/config/icon", ""))
	_check(not project_icon.is_empty(), "the project declares a window icon")
	if not project_icon.is_empty():
		var texture := TextureCache.get_texture(project_icon)
		_check(texture != null, "the project icon loads: " + project_icon)
		if texture != null:
			_check(texture.get_width() == texture.get_height(), "the project icon is square")
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(not preset.is_empty(), "the export preset is readable from the project")
	_check(not preset.contains('application/icon=""'), "the Windows preset ships an app icon")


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
