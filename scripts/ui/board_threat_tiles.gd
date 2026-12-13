class_name BoardThreatTiles
extends RefCounted

const P = preload("res://scripts/ui/theme_palette.gd")
## Tags retain action classification for queries; every rendered attack is red.
const PRIORITY := ["charge", "pulse", "shot", "blight", "spring"]
const ACTION_STYLES := {
	"summer_dash": "charge", "thunder_pulse": "pulse", "sun_mark": "shot", "sun_pierce": "shot",
	"charged_strike": "charge", "sakura_shock": "charge", "basic_melee": "charge", "shadow_raid": "charge", "thorn_gore": "charge", "molt_lunge": "charge", "frost_reap": "charge", "harvest_cleave": "charge", "granary_seal": "charge", "frost_lance": "charge", "glacier_charge": "charge", "permafrost_judgment": "charge", "silent_ember_wave": "charge", "echo_sever": "charge",
	"ground_pulse": "pulse", "echo_bolt": "pulse", "rot_curse": "pulse", "thousand_gaze": "pulse", "root_spread": "pulse", "reversed_sun": "pulse", "root_seed": "pulse", "hollow_decoy": "pulse", "frost_dust": "pulse", "amber_toll": "pulse", "scale_verdict": "pulse", "crimson_gale": "pulse", "rime_lantern_burst": "pulse", "blizzard_hymn": "pulse", "whiteout_storm": "pulse", "season_weave": "pulse", "arbiter_decree": "pulse", "unending_spring_chorus": "pulse",
	"aimed_shot": "shot", "light_shot": "shot", "lock_on": "shot", "locked_shot": "shot", "gale_feather": "shot", "wither_herding": "shot", "snow_bolt": "shot", "frost_pounce": "shot",
	"blight_field": "blight", "spring_bloom": "spring",
	"mushroom_summon": "pulse", "mushroom_spore_erosion": "pulse", "mushroom_cap_slam": "charge",
	"mushroom_spore_burst": "blight", "mushroom_mycelium": "spring",
}


static func cells_for(controller, intent) -> Array[Vector2i]:
	if intent.target_mode == BattleIntent.TargetMode.ACTOR_LOCKED:
		var target = controller.get_actor(intent.target_actor_id)
		if target == null or not target.is_alive():
			return []
		return [target.cell]
	if intent.target_mode == BattleIntent.TargetMode.AREA_LOCKED:
		return intent.affected_cells.duplicate()
	return [intent.target_cell]


static func build(controller) -> Dictionary:
	var tiles: Dictionary = {}
	for intent in controller.intents:
		if intent.state != BattleIntent.IntentState.ACTIVE or not ACTION_STYLES.has(intent.action_id):
			continue
		var source = controller.get_actor(intent.source_actor_id)
		if source == null or not source.is_alive():
			continue
		var style: String = ACTION_STYLES[intent.action_id]
		for cell in cells_for(controller, intent):
			if not P.is_inside_board(cell, controller.grid_size):
				continue
			if not tiles.has(cell):
				tiles[cell] = []
			if not tiles[cell].has(style):
				tiles[cell].append(style)
	for cell in tiles:
		var ordered: Array[String] = []
		for style in PRIORITY:
			if tiles[cell].has(style):
				ordered.append(style)
		tiles[cell] = ordered
	return tiles


static func draw(canvas: CanvasItem, controller, _time: float) -> void:
	BoardOverlayRegion.draw(canvas, build(controller), BoardOverlayRegion.ATTACK_FILL, BoardOverlayRegion.ATTACK_LINE)
