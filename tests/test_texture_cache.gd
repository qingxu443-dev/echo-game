extends "res://tests/framework/test_case.gd"

## TextureCache is the shared loader the three views use instead of reaching into
## a sibling view's private helper. These pins keep the two properties that made
## the extraction worth doing: one instance per path, and misses are remembered.

const EXISTING_PORTRAIT: String = "res://assets/actors/portraits/marksman.png"
const MISSING_TEXTURE: String = "res://assets/actors/portraits/__definitely_missing__.png"


func _run() -> void:
	_test_repeated_lookups_share_one_instance()
	_test_missing_texture_is_cached_as_null()
	_test_clear_forgets_every_entry()
	_report()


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
