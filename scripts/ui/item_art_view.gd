class_name ItemArtView
extends RefCounted

const DIRECTORY := "res://assets/items/"
static var _known_ids: Dictionary = {}

static func texture_for(item_id: String) -> Texture2D:
	# Old/custom items can have unknown IDs. Keep their text usable, and never
	# turn an item id into an arbitrary resource path.
	if item_id == "supply_bundle": item_id = "col_dried_ration"
	if _known_ids.is_empty():
		for id in LootCatalog.all_ids(): _known_ids[String(id)] = true
		for recipe in AtelierStash.RECIPES: _known_ids[str(recipe.id)] = true
		for id in SpringCollectibleCatalog.all_ids(): _known_ids[id] = true
		for id in SpringRelicCatalog.all_ids(): _known_ids[id] = true
	if not _known_ids.has(item_id): return null
	return TextureCache.get_texture(DIRECTORY + item_id + ".png")

static func draw(canvas: CanvasItem, item_id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var texture := texture_for(item_id)
	if texture == null: return
	var scale := minf(rect.size.x / texture.get_width(), rect.size.y / texture.get_height())
	var size := texture.get_size() * scale
	canvas.draw_texture_rect(texture, Rect2(rect.position + (rect.size - size) * 0.5, size), false, tint)
