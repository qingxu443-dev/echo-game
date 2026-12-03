class_name TextureCache
extends RefCounted

## Shared texture loader for the presentation layer.
##
## BoardObjectsView, HudView and PartyPortraitView all draw the same portraits and
## standees. Before this module, the other two called
## `BoardObjectsView._load_cached_texture()` directly - a private function on a
## sibling view - so the layer had a sideways dependency that only existed by
## accident, and a rename would have broken portraits with no compile error.
##
## Misses are cached too: a missing sprite costs one filesystem probe per session
## instead of one per frame.

static var _cache: Dictionary = {}
static var _threaded_requests: Dictionary = {}


## Non-blocking illustration lookup for mobile catalogue screens. Requests both
## supported formats in the background and only collects a resource after Godot
## reports that decoding has completed.
static func get_illustration_async(path_stem: String) -> Texture2D:
	for suffix in [".png", ".svg"]:
		var path: String = path_stem + suffix
		if _cache.has(path):
			var cached: Texture2D = _cache[path]
			if cached != null:
				return cached
			continue
		if _threaded_requests.has(path):
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				var resource := ResourceLoader.load_threaded_get(path)
				var texture: Texture2D = resource as Texture2D
				_cache[path] = texture
				_threaded_requests.erase(path)
				if texture != null:
					return texture
				continue
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_cache[path] = null
				_threaded_requests.erase(path)
				continue
			# Do not start the SVG fallback while the preferred PNG is still loading.
			return null
		if ResourceLoader.exists(path, "Texture2D"):
			var err := ResourceLoader.load_threaded_request(path, "Texture2D", true)
			if err == OK:
				_threaded_requests[path] = true
				return null
		_cache[path] = null
	return null

## Returns the texture for `path`, or null when it cannot be loaded. Repeated calls
## with the same path always hand back the same instance.
static func get_texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var loaded: Texture2D = null
	if ResourceLoader.exists(path, "Texture2D"):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			loaded = res
	if loaded == null:
		# Assets that exist on disk but were never imported still have to draw.
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				loaded = ImageTexture.create_from_image(img)
	_cache[path] = loaded
	return loaded


## CONTRACT: _test_png_and_vector_illustrations
## PNG paintings and SVG cutouts share one lookup policy across battle and menus.
static func get_illustration(path_stem: String) -> Texture2D:
	var texture := get_texture(path_stem + ".png")
	if texture != null:
		return texture
	return get_texture(path_stem + ".svg")


## Drops every cached texture. Only for tests and for tooling that rewrites assets
## at runtime; the game itself never needs to.
static func clear() -> void:
	_cache.clear()
	_threaded_requests.clear()


static func cached_path_count() -> int:
	return _cache.size()
