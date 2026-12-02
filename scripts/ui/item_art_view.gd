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
	# The first Spring collectible expansion uses the closest existing, normalized
	# cutout art until dedicated 256x256 illustrations are commissioned.
	"col_spring_coin_knot": "col_petal_purse",
	"col_wayfarer_map_scrap": "col_old_map",
	"col_dried_pear": "col_herb_bundle",
	"col_clean_water_skin": "col_dried_ration",
	"col_mossy_compass": "col_old_map",
	"col_warm_ash": "col_spring_vial",
	"col_blunt_training_ring": "relic_sakura_wand",
	"col_guard_thread": "relic_fallen_petal_sachet",
	"col_scorched_seed": "col_spring_vial",
	"col_broken_arrowhead": "relic_sakura_wand",
	"col_silk_step": "col_silk_bandage",
	"col_stone_button": "relic_spring_charm",
	"col_petal_ink": "col_ink_stone",
	"col_cinder_glove": "relic_battle_wrist",
	"col_oath_scrap": "item_vow_talisman",
	"col_dull_bell": "relic_homeward_bell",
	"col_medicinal_sachet": "col_medicinal_pouch",
	"col_rain_thread": "col_traveler_coin",
	"col_enemy_notebook": "col_old_map",
	"col_bamboo_token": "col_dried_ration",
	"col_faded_ribbon": "relic_spring_charm",
	"col_sakura_seed": "relic_sakura_wand",
	"col_black_salt": "col_spring_vial",
	"col_guardian_chalk": "col_keeper_seal",
	"col_empty_vial": "col_spring_vial",
	"col_stopped_watch": "item_echo_hourglass",
	"col_pierced_coin": "col_traveler_coin",
	"col_shared_cup": "col_medicinal_pouch",
	"col_moon_bandage": "col_silk_bandage",
	"col_undying_stoneheart": "col_keeper_seal",
	"col_cracked_porcelain": "col_medicinal_pouch",
	"col_rootbound_stone": "col_keeper_seal",
	"col_key_of_forgetting": "col_old_map",
	"col_route_ledger": "col_old_map",
	"col_memory_lens": "col_ink_stone",
	"col_four_season_thread": "col_spring_vial",
	"col_blood_contract": "col_keeper_seal",
	"col_reverse_compass": "col_old_map",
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
