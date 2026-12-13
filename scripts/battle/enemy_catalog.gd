class_name EnemyCatalog
extends RefCounted

## Loads the enemy profiles from data/enemies/.
##
## The roster is an explicit list rather than a directory scan, for the same
## reason the character and level rosters are: which enemies exist is a decision
## worth reviewing, and a stray .tres should not join a fight because it was
## dropped in a folder.
##
## Adding an archetype is therefore one .tres plus one line here. What it *does*
## is its own `actions` list in the data; writing a new behaviour - a new kind of
## action - is the only thing that still needs a branch, in IntentPlanner.

const VANGUARD_DEFINITION = preload("res://data/enemies/vanguard.tres")
const MARKSMAN_DEFINITION = preload("res://data/enemies/marksman.tres")
const AREA_CONTROLLER_DEFINITION = preload("res://data/enemies/area_controller.tres")

## 春之境 (§13). Five ordinary archetypes. §13 fixes their names and rosters but
## the property table it points at ("见第二章") does not exist in the document, so
## these numbers are DRAFT: they sit in the same band as the prototype trio and
## are replaced the moment the author publishes the table. Only the roster and
## the action of each one are design decisions.
const PETAL_WARRIOR_DEFINITION = preload("res://data/enemies/petal_warrior.tres")
const PETAL_ARCHER_DEFINITION = preload("res://data/enemies/petal_archer.tres")
const WITHERED_GUARD_DEFINITION = preload("res://data/enemies/withered_guard.tres")
const WIND_RANGER_DEFINITION = preload("res://data/enemies/wind_ranger.tres")
const SPRING_BLIGHT_DEFINITION = preload("res://data/enemies/spring_blight.tres")

## 精英 (§14). Health / attack / defence / magic resistance are the document's
## post-30%-nerf final values, not drafts.
const CRIMSON_SWORD_GUARD_DEFINITION = preload("res://data/enemies/crimson_sword_guard.tres")
const HUNDRED_BLOOM_SNIPER_DEFINITION = preload("res://data/enemies/hundred_bloom_sniper.tres")
const ANCIENT_BULWARK_DEFINITION = preload("res://data/enemies/ancient_bulwark.tres")
const GALE_BLADE_DEFINITION = preload("res://data/enemies/gale_blade.tres")
const ROTTEN_BLOSSOM_WITCH_DEFINITION = preload("res://data/enemies/rotten_blossom_witch.tres")
const SAKURA_BEAST_DEFINITION = preload("res://data/enemies/sakura_beast.tres")

## Boss (§15). Same: the document's final values. Their signature skills are not
## implemented - the battle layer has no area-telegraph or battlefield-zone
## mechanism yet - so each one currently fights with its normal attack only.
const BOSS_PETALFALL_DEFINITION = preload("res://data/enemies/boss_petalfall.tres")
const BOSS_THOUSAND_BOUGHS_DEFINITION = preload("res://data/enemies/boss_thousand_boughs.tres")
const BOSS_SPRING_ECHO_DEFINITION = preload("res://data/enemies/boss_spring_echo.tres")
const MUSHROOM_BOSS_DEFINITION = preload("res://data/enemies/mushroom_boss.tres")
const MUSHROOM_SPORE_DEFINITION = preload("res://data/enemies/mushroom_spore.tres")
const SUMMER_BRANCH_KING_DEFINITION = preload("res://data/enemies/summer_elite_branch_king.tres")
const SUMMER_ROTBLOOM_MATRIARCH_DEFINITION = preload("res://data/enemies/summer_elite_rotbloom_matriarch.tres")
const SUMMER_HOLLOW_MOLT_DEFINITION = preload("res://data/enemies/summer_elite_hollow_molt.tres")
const SUMMER_THOUSAND_EYES_DEFINITION = preload("res://data/enemies/boss_thousand_eyes_crown.tres")
const SUMMER_RETURN_TO_ROOT_DEFINITION = preload("res://data/enemies/boss_return_to_root.tres")
const SUMMER_REVERSED_SUN_DEFINITION = preload("res://data/enemies/boss_reversed_sun.tres")

const DEFAULT_ARCHETYPE: String = "vanguard"

const PROTOTYPE_DEFINITIONS: Array = [
	VANGUARD_DEFINITION, MARKSMAN_DEFINITION, AREA_CONTROLLER_DEFINITION,
]
const SPRING_COMMON_DEFINITIONS: Array = [
	PETAL_WARRIOR_DEFINITION, PETAL_ARCHER_DEFINITION, WITHERED_GUARD_DEFINITION,
	WIND_RANGER_DEFINITION, SPRING_BLIGHT_DEFINITION,
]
const SUMMER_COMMON_DEFINITIONS: Array = [
	preload("res://data/enemies/summer_mantis.tres"),
	preload("res://data/enemies/summer_cicada.tres"),
	preload("res://data/enemies/summer_shellback.tres"),
	preload("res://data/enemies/summer_sunbee.tres"),
]
const AUTUMN_COMMON_DEFINITIONS: Array = [
	preload("res://data/enemies/autumn_reaper.tres"),
	preload("res://data/enemies/autumn_gale_owl.tres"),
	preload("res://data/enemies/autumn_husk_warden.tres"),
	preload("res://data/enemies/autumn_frost_moth.tres"),
]
const WINTER_COMMON_DEFINITIONS: Array = [
	preload("res://data/enemies/winter_frost_lancer.tres"),
	preload("res://data/enemies/winter_snow_owl.tres"),
	preload("res://data/enemies/winter_glacier_guard.tres"),
	preload("res://data/enemies/winter_rime_wisp.tres"),
]
const SPRING_ELITE_DEFINITIONS: Array = [
	CRIMSON_SWORD_GUARD_DEFINITION, HUNDRED_BLOOM_SNIPER_DEFINITION, ANCIENT_BULWARK_DEFINITION,
	GALE_BLADE_DEFINITION, ROTTEN_BLOSSOM_WITCH_DEFINITION, SAKURA_BEAST_DEFINITION,
]
const SPRING_BOSS_DEFINITIONS: Array = [
	BOSS_PETALFALL_DEFINITION, BOSS_THOUSAND_BOUGHS_DEFINITION, BOSS_SPRING_ECHO_DEFINITION,
]
const SUMMER_ELITE_DEFINITIONS: Array = [
	SUMMER_BRANCH_KING_DEFINITION, SUMMER_ROTBLOOM_MATRIARCH_DEFINITION, SUMMER_HOLLOW_MOLT_DEFINITION,
]
const SUMMER_BOSS_DEFINITIONS: Array = [
	SUMMER_THOUSAND_EYES_DEFINITION, SUMMER_RETURN_TO_ROOT_DEFINITION, SUMMER_REVERSED_SUN_DEFINITION,
]
const AUTUMN_ELITE_DEFINITIONS: Array = [
	preload("res://data/enemies/autumn_elite_frost_harvester.tres"),
	preload("res://data/enemies/autumn_elite_amber_bell.tres"),
	preload("res://data/enemies/autumn_elite_wither_shepherd.tres"),
]
const AUTUMN_BOSS_DEFINITIONS: Array = [
	preload("res://data/enemies/boss_autumn_reaping_scale.tres"),
	preload("res://data/enemies/boss_autumn_crimson_canopy.tres"),
	preload("res://data/enemies/boss_autumn_hollow_granary.tres"),
]
const WINTER_ELITE_DEFINITIONS: Array = [
	preload("res://data/enemies/winter_elite_glacier_knight.tres"),
	preload("res://data/enemies/winter_elite_blizzard_cantor.tres"),
	preload("res://data/enemies/winter_elite_frost_hound.tres"),
]
const WINTER_BOSS_DEFINITIONS: Array = [
	preload("res://data/enemies/boss_winter_glacier_warden.tres"),
	preload("res://data/enemies/boss_winter_white_eclipse.tres"),
	preload("res://data/enemies/boss_winter_silent_hearth.tres"),
]
const FINALE_COMMON_DEFINITIONS: Array = [
	preload("res://data/enemies/finale_echo_sentinel.tres"),
	preload("res://data/enemies/finale_chronicle_weaver.tres"),
]
const FINALE_ELITE_DEFINITIONS: Array = [
	preload("res://data/enemies/finale_elite_season_arbiter.tres"),
]
const FINALE_BOSS_DEFINITIONS: Array = [
	preload("res://data/enemies/boss_finale_unending_spring.tres"),
]
const MUSHROOM_DEFINITIONS: Array = [MUSHROOM_BOSS_DEFINITION, MUSHROOM_SPORE_DEFINITION]


static func definitions() -> Array:
	var all: Array = []
	all.append_array(PROTOTYPE_DEFINITIONS)
	all.append_array(SPRING_COMMON_DEFINITIONS)
	all.append_array(SUMMER_COMMON_DEFINITIONS)
	all.append_array(AUTUMN_COMMON_DEFINITIONS)
	all.append_array(WINTER_COMMON_DEFINITIONS)
	all.append_array(SPRING_ELITE_DEFINITIONS)
	all.append_array(SPRING_BOSS_DEFINITIONS)
	all.append_array(SUMMER_ELITE_DEFINITIONS)
	all.append_array(SUMMER_BOSS_DEFINITIONS)
	all.append_array(AUTUMN_ELITE_DEFINITIONS)
	all.append_array(AUTUMN_BOSS_DEFINITIONS)
	all.append_array(WINTER_ELITE_DEFINITIONS)
	all.append_array(WINTER_BOSS_DEFINITIONS)
	all.append_array(FINALE_COMMON_DEFINITIONS)
	all.append_array(FINALE_ELITE_DEFINITIONS)
	all.append_array(FINALE_BOSS_DEFINITIONS)
	return all


## Special-event profiles are addressable by ID but intentionally omitted from
## the general custom-level enemy palette and random encounter roster.
static func special_definitions() -> Array:
	return MUSHROOM_DEFINITIONS.duplicate()


static func all_definitions() -> Array:
	var all: Array = definitions()
	all.append_array(MUSHROOM_DEFINITIONS)
	return all


static func get_definition(archetype_id: String) -> EnemyDefinition:
	for definition in all_definitions():
		if String(definition.archetype_id) == archetype_id:
			return definition
	return null


static func has_definition(archetype_id: String) -> bool:
	return get_definition(archetype_id) != null


static func known_archetype_ids() -> Array[String]:
	var ids: Array[String] = []
	for definition in all_definitions():
		ids.append(String(definition.archetype_id))
	return ids
