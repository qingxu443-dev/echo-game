class_name ItemArtView
extends RefCounted

const DIRECTORY := "res://assets/items/"
static var _known_ids: Dictionary = {}

## These are alternate IDs for the same physical items, not missing-art fallbacks.
## CONTRACT: _test_dedicated_spring_icons
## Expanded Spring collectibles use their own ID so an unrelated illustration can
## no longer silently stand in for a newly added collectible.
const ALIASES := {
	"supply_bundle": "col_dried_ration",
	"item_field_ration": "col_field_ration",
	"item_medicinal_pouch": "col_medicinal_pouch",
	"item_silk_bandage": "col_silk_bandage",
}

static func texture_for(item_id: String) -> Texture2D:
	# Old/custom items can have unknown IDs. Keep their text usable, and never
	# turn an item id into an arbitrary resource path.
	var art_id: String = str(ALIASES.get(item_id, item_id))
	if _known_ids.is_empty():
		for id in LootCatalog.all_ids(): _known_ids[String(id)] = true
		for recipe in AtelierStash.RECIPES: _known_ids[str(recipe.id)] = true
		for id in SpringCollectibleCatalog.all_ids(): _known_ids[id] = true
		for id in SpringItemCatalog.all_ids(): _known_ids[id] = true
		# Alias targets are constants above, so this cannot admit an arbitrary path.
		for target in ALIASES.values(): _known_ids[str(target)] = true
	if not _known_ids.has(art_id): return null
	return TextureCache.get_illustration(DIRECTORY + art_id)

static func draw(canvas: CanvasItem, item_id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var texture := texture_for(item_id)
	if texture == null: return
	var scale := minf(rect.size.x / texture.get_width(), rect.size.y / texture.get_height())
	var size := texture.get_size() * scale
	canvas.draw_texture_rect(texture, Rect2(rect.position + (rect.size - size) * 0.5, size), false, tint)
