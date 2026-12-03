extends "res://tests/framework/test_case.gd"

## TextureCache is the shared loader the three views use instead of reaching into
## a sibling view's private helper. These pins keep the two properties that made
## the extraction worth doing: one instance per path, and misses are remembered.

const CatalogueDrawFixture = preload("res://tests/fixtures/spring_collectible_draw_fixture.gd")

const EXISTING_PORTRAIT: String = "res://assets/actors/portraits/marksman.png"
const MISSING_TEXTURE: String = "res://assets/actors/portraits/__definitely_missing__.png"


func _run() -> void:
	_test_repeated_lookups_share_one_instance()
	_test_missing_texture_is_cached_as_null()
	_test_clear_forgets_every_entry()
	_test_png_and_vector_illustrations()
	_test_catalogue_lookup_does_not_block_on_first_frame()
	await _test_collectible_catalogue_executes_real_draw_path()


func _test_catalogue_lookup_does_not_block_on_first_frame() -> void:
	TextureCache.clear()
	var first_frame: Texture2D = TextureCache.get_illustration_async("res://assets/actors/portraits/marksman")
	_check(first_frame == null, "first catalogue lookup schedules background loading instead of synchronously decoding")
	_check(TextureCache.cached_path_count() == 0, "pending illustration is not stored as a completed cache entry")
	TextureCache.clear()



func _test_collectible_catalogue_executes_real_draw_path() -> void:
	TextureCache.clear()
	ItemArtView._known_ids.clear()
	var fixture := CatalogueDrawFixture.new()
	fixture.size = Vector2(1280.0, 720.0)
	root.add_child(fixture)
	fixture.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	_check(ItemArtView._known_ids.size() > 0, "opening the collectible catalogue reaches the real item-art draw path")
	_check(TextureCache.cached_path_count() + TextureCache._threaded_requests.size() > 0,
		"catalogue drawing starts illustration lookups without waiting for image decoding")
	fixture.queue_free()
	await process_frame
	TextureCache.clear()
	ItemArtView._known_ids.clear()

func _test_repeated_lookups_share_one_instance() -> void:
	TextureCache.clear()
	var first: Texture2D = TextureCache.get_texture(EXISTING_PORTRAIT)
	_check(first != null, "a shipped portrait loads through the cache")
	var second: Texture2D = TextureCache.get_texture(EXISTING_PORTRAIT)
	_check(second == first, "a second lookup returns the same instance instead of reloading")
	_check(TextureCache.cached_path_count() == 1, "one path occupies exactly one cache slot")


func _test_missing_texture_is_cached_as_null() -> void:
	TextureCache.clear()
	_check(TextureCache.get_texture(MISSING_TEXTURE) == null, "a missing texture resolves to null")
	_check(TextureCache.cached_path_count() == 1, "the miss is remembered rather than retried every frame")
	_check(TextureCache.get_texture(MISSING_TEXTURE) == null, "a cached miss still resolves to null")


func _test_clear_forgets_every_entry() -> void:
	TextureCache.get_texture(EXISTING_PORTRAIT)
	TextureCache.get_texture(MISSING_TEXTURE)
	_check(TextureCache.cached_path_count() == 2, "both probes are cached")
	TextureCache.clear()
	_check(TextureCache.cached_path_count() == 0, "clear drops every entry")


func _test_png_and_vector_illustrations() -> void:
	TextureCache.clear()
	var painted := TextureCache.get_illustration("res://assets/actors/portraits/marksman")
	_check(painted != null and painted.resource_path.ends_with("/marksman.png"), "painted portraits retain their PNG resource")
	for id in ["mushroom_boss", "mushroom_spore"]:
		var portrait := TextureCache.get_illustration("res://assets/actors/portraits/" + id)
		_check(portrait != null and portrait.resource_path.ends_with("/%s.svg" % id), id + " vector portrait loads through the shared illustration path")
	var missing := "res://assets/actors/portraits/__missing_illustration__"
	var before := TextureCache.cached_path_count()
	_check(TextureCache.get_illustration(missing) == null, "unknown illustrations retain the empty fallback")
	_check(TextureCache.cached_path_count() == before + 2, "both supported format misses are remembered")
	_check(TextureCache.get_illustration(missing) == null and TextureCache.cached_path_count() == before + 2, "repeated missing illustrations do not grow the cache")
