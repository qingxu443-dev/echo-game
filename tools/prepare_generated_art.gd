extends SceneTree

## Normalize generated transparent art without changing its painted content.
## Input directories are ignored by Godot; existing shipped originals are never
## passed through this command. Run after adding new sources, then --import.
const ACTOR_SOURCE := "res://assets/actors/raw/spring-generated"
const ITEM_SOURCE := "res://assets/items/raw"

func _initialize() -> void:
	for name in DirAccess.get_files_at(ACTOR_SOURCE):
		if not name.ends_with(".png"): continue
		var image := Image.load_from_file(ACTOR_SOURCE.path_join(name))
		if image == null or image.is_empty():
			push_error("Unreadable source: " + name); quit(1); return
		image.convert(Image.FORMAT_RGBA8)
		var used := image.get_used_rect()
		image = image.get_region(used)
		image.resize(maxi(1, roundi(image.get_width() * 256.0 / image.get_height())), 256, Image.INTERPOLATE_LANCZOS)
		if not _save_new(image, "res://assets/actors/" + name): return
		if not name.get_basename().split("_").has("back"):
			var side := mini(image.get_height(), maxi(roundi(image.get_height() * 0.52), roundi(image.get_width() * 0.78)))
			var crop := image.get_region(Rect2i(maxi(0, (image.get_width() - side) / 2), 0, mini(side, image.get_width()), side))
			var portrait := Image.create(side, side, false, Image.FORMAT_RGBA8)
			portrait.fill(Color("#1a1e26"))
			portrait.blend_rect(crop, Rect2i(Vector2i.ZERO, crop.get_size()), Vector2i((side - crop.get_width()) / 2, 0))
			portrait.resize(128, 128, Image.INTERPOLATE_LANCZOS)
			if not _save_new(portrait, "res://assets/actors/portraits/" + name): return
	for name in DirAccess.get_files_at(ITEM_SOURCE):
		if not name.ends_with(".png"): continue
		var source := Image.load_from_file(ITEM_SOURCE.path_join(name))
		if source == null or source.is_empty():
			push_error("Unreadable item source: " + name); quit(1); return
		source.convert(Image.FORMAT_RGBA8)
		var image := source.get_region(source.get_used_rect())
		var factor := 224.0 / maxi(image.get_width(), image.get_height())
		image.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
		var icon := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		icon.fill(Color.TRANSPARENT)
		icon.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (Vector2i(256, 256) - image.get_size()) / 2)
		if not _save_new(icon, "res://assets/items/" + name): return
	quit()

func _save_new(image: Image, path: String) -> bool:
	if FileAccess.file_exists(path):
		if OS.get_cmdline_user_args().has("--verify"):
			var current := Image.load_from_file(path)
			if current != null: current.convert(Image.FORMAT_RGBA8)
			if current == null or current.get_size() != image.get_size() or current.get_data() != image.get_data():
				push_error("Generated output differs: " + path); quit(1); return false
			print("VERIFIED ", path)
			return true
		print("KEEP existing: ", path)
		return true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if image.save_png(path) != OK:
		push_error("Cannot save " + path); quit(1); return false
	print("PREPARED ", path, " ", image.get_size())
	return true
