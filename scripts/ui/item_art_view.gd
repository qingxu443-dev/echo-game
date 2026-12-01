class_name ItemArtView
extends RefCounted

const DIRECTORY := "res://assets/items/"
static var _known_ids: Dictionary = {}

## #178 moved the consumables out of the collectible catalogue into the item bar, so
## their ids no longer match the icon files that were generated for them. The mapping
## is explicit here rather than renaming the art: the provenance manifest
## (docs/design/art/GENERATED_ASSETS_2026-11-29.json) records the original filenames.
const ALIASES := {
	"supply_bundle": "col_dried_ration",
	"item_field_ration": "col_field_ration",
	"item_medicinal_pouch": "col_medicinal_pouch",
	"item_silk_bandage": "col_silk_bandage",
	# 春水煎 / 旅人茶 还没有专属美术，先借同题材的图标；换图时只改这两行。
	"item_spring_draught": "col_spring_vial",
	"item_traveler_tea": "col_herb_bundle",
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
	var texture := TextureCache.get_texture(DIRECTORY + art_id + ".png")
	if texture != null:
		return texture
	# A few newer one-off collectibles are authored as vector cutouts. Keep the
	# established PNGs first, but let those assets use the same inventory path.
	return TextureCache.get_texture(DIRECTORY + art_id + ".svg")

static func draw(canvas: CanvasItem, item_id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var texture := texture_for(item_id)
	if texture == null: return
	var scale := minf(rect.size.x / texture.get_width(), rect.size.y / texture.get_height())
	var size := texture.get_size() * scale
	canvas.draw_texture_rect(texture, Rect2(rect.position + (rect.size - size) * 0.5, size), false, tint)
