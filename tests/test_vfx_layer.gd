extends "res://tests/framework/test_case.gd"

## 精灵特效层的契约钉子。
##
## 四件事必须同时成立，否则「加了特效」等于埋了一个以后才炸的坑：
##   1. VfxPack 里每一条都指向一张真实存在的表，且表的像素尺寸正好是
##      `size × ceil(frames / 8)` —— 少一列或多一行都会静默错位。
##   2. 映射表里的每个特效 id 都真实存在；反过来，仓库里已实装的每个招式
##      都要有落点（明确映射，或明确静默），不能靠「恰好没触发」蒙混。
##   3. 事件到特效的转换按规则走：多段节流、暴击叠加、护盾吸收、死亡、
##      治疗、非伤害招式挂施法者。
##   4. 并发上限与 pivot 对齐是硬约束，不是观感偏好。

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const LevelCatalogScript = preload("res://scripts/battle/level_catalog.gd")
const VfxPlayerScript = preload("res://scripts/ui/vfx_player.gd")

var _vfx: VfxPlayer
var _controller
var _player
var _enemy


func _run() -> void:
	_build_scene()
	_test_pack_integrity()
	_test_mapping_targets_exist()
	_test_every_implemented_action_is_covered()
	_test_damage_event_plays_action_effect()
	_test_multisegment_is_throttled()
	_test_crit_and_death_stack()
	_test_guard_uses_block_effect()
	_test_healing_effect()
	_test_support_action_plays_on_caster()
	_test_silent_actions_stay_silent()
	_test_unknown_action_falls_back_by_type()
	_test_concurrency_cap()
	_test_pivot_alignment()
	_teardown()


func _build_scene() -> void:
	_vfx = VfxPlayerScript.new()
	root.add_child(_vfx)
	_controller = ControllerScript.new()
	root.add_child(_controller)
	var level: EncounterDefinition = LevelCatalogScript.create_prototype_levels()[0]
	var no_allies: Array[Vector2i] = []
	_controller.start_encounter(level.player_cell, level.enemy_cells, level.obstacles, level.enemy_archetypes, level.character_ids, no_allies, level.chest_items)
	_player = _controller.get_actor(_controller.active_character_id)
	for actor_id in _controller.actors:
		var actor = _controller.actors[actor_id]
		if actor.team == "enemy":
			_enemy = actor
			break


func _teardown() -> void:
	_vfx.clear()
	_controller.queue_free()
	_vfx.queue_free()


# --- 1. 数据表与资源对账 -----------------------------------------------------

func _test_pack_integrity() -> void:
	_check(VfxPack.ids().size() >= 30, "pack carries a usable subset", str(VfxPack.ids().size()))
	for effect_id in VfxPack.ids():
		var entry: Dictionary = VfxPack.entry(effect_id)
		var texture: Texture2D = load(String(entry["path"])) as Texture2D
		_check(texture != null, effect_id + " sheet exists and imports")
		if texture == null:
			continue
		var declared: Vector2i = entry["size"]
		_check(int(texture.get_width()) % declared.x == 0,
			effect_id + " sheet width is a whole number of cells")
		var columns: int = VfxPack.columns_for_width(effect_id, int(texture.get_width()))
		_check(columns >= 1 and columns <= VfxPack.COLUMNS,
			effect_id + " stays within the declared column ceiling", str(columns))
		var expected: Vector2i = VfxPack.sheet_size(effect_id, columns)
		_check(Vector2i(texture.get_size()) == expected,
			effect_id + " sheet size matches its real grid",
			"%s vs %s" % [str(texture.get_size()), str(expected)])
		var frames: int = int(entry["frames"])
		var rows: int = int(ceil(float(frames) / float(maxi(1, columns))))
		_check(frames > 0 and frames <= columns * rows, effect_id + " frame count fills whole cells")
		var pivot: Vector2i = entry["pivot"]
		_check(pivot.x >= 0 and pivot.x <= declared.x and pivot.y >= 0 and pivot.y <= declared.y,
			effect_id + " pivot lies inside its canvas", str(pivot))


# --- 2. 映射表完整性 ---------------------------------------------------------

func _test_mapping_targets_exist() -> void:
	for action_id in VfxBindings.ACTION_EFFECTS:
		var effect: String = String(VfxBindings.ACTION_EFFECTS[action_id])
		_check(VfxPack.has(effect), action_id + " maps to a packed effect", effect)
	for action_id in VfxBindings.SUPPORT_ACTIONS:
		var effect: String = String(VfxBindings.SUPPORT_ACTIONS[action_id])
		_check(VfxPack.has(effect), action_id + " support maps to a packed effect", effect)
	for fallback in [VfxBindings.FALLBACK_PHYSICAL, VfxBindings.FALLBACK_MAGICAL,
			VfxBindings.CRIT_EFFECT, VfxBindings.GUARD_EFFECT, VfxBindings.DEATH_EFFECT,
			VfxBindings.HEAL_EFFECT]:
		_check(VfxPack.has(String(fallback)), "shared effect exists: " + String(fallback))


## 已实装的招式必须各有归宿：要么有专属特效，要么被显式列为静默。
## 这条断言会在新增敌人招式时变红，提醒把视觉补上，而不是静默降级。
func _test_every_implemented_action_is_covered() -> void:
	var uncovered: Array[String] = []
	for action_id in EnemySkillCatalog.all_ids():
		var key: String = String(action_id)
		if VfxBindings.is_silent(key):
			continue
		if VfxBindings.effect_for_action(key).is_empty() and VfxBindings.effect_for_support(key).is_empty():
			uncovered.append(key)
	_check(uncovered.is_empty(), "every implemented enemy action has a visual",
		", ".join(uncovered))

	var uncovered_skills: Array[String] = []
	for character_id in ["sakura", "dest_lee", "sevrin"]:
		for skill in SkillRegistry.active_skills_for_character(character_id):
			var skill_id: String = String(skill.skill_id)
			if VfxBindings.is_silent(skill_id):
				continue
			if VfxBindings.effect_for_action(skill_id).is_empty() and VfxBindings.effect_for_support(skill_id).is_empty():
				uncovered_skills.append(skill_id)
	_check(uncovered_skills.is_empty(), "every player skill has a visual", ", ".join(uncovered_skills))


# --- 3. 事件转换 -------------------------------------------------------------

func _test_damage_event_plays_action_effect() -> void:
	_vfx.clear()
	var before: int = _vfx.played_total
	var shown: bool = _vfx.on_battle_event("damage_applied", _damage_event("sakura_pierce_blossom", "physical"), _controller)
	_check(shown, "damage event reports that it drew something")
	_check(_vfx.played_total == before + 1, "one hit plays exactly one sprite", str(_vfx.played_total - before))
	var sprite: AnimatedSprite2D = _vfx.last_sprite
	_check(sprite.sprite_frames != null, "played sprite carries frames")
	_check(sprite.sprite_frames.get_frame_count(&"play") == VfxPack.frame_count("melee/quickdraw-slash"),
		"frame count comes from the pack, not the sheet width")
	_check(not sprite.sprite_frames.get_animation_loop(&"play"), "every sprite plays once, even loop sources")


func _test_multisegment_is_throttled() -> void:
	_vfx.clear()
	_vfx.throttle_enabled = true
	var before: int = _vfx.played_total
	# 落英三段在同一个目标上结算，三帧内到达。
	for _i in range(3):
		_vfx.on_battle_event("damage_applied", _damage_event("sakura_falling_petals", "physical"), _controller)
	_check(_vfx.played_total == before + 1, "three segments of one action collapse into one sprite",
		str(_vfx.played_total - before))

	_vfx.clear()
	_vfx.throttle_enabled = false
	before = _vfx.played_total
	for _i in range(3):
		_vfx.on_battle_event("damage_applied", _damage_event("sakura_falling_petals", "physical"), _controller)
	_check(_vfx.played_total == before + 3, "with throttling off each segment is visible", str(_vfx.played_total - before))
	_vfx.throttle_enabled = true


func _test_crit_and_death_stack() -> void:
	_vfx.clear()
	var crit := _damage_event("basic_melee", "physical")
	crit["critical"] = true
	crit["health"] = 0
	var before: int = _vfx.played_total
	_vfx.on_battle_event("damage_applied", crit, _controller)
	# 招式 + 暴击 + 死亡，三个不同的特效。
	_check(_vfx.played_total == before + 3, "crit and death stack on top of the hit",
		str(_vfx.played_total - before))


func _test_guard_uses_block_effect() -> void:
	_vfx.clear()
	var event := _damage_event("basic_melee", "physical")
	event["absorbed"] = 120
	event["applied"] = 0
	_vfx.on_battle_event("damage_applied", event, _controller)
	# 护盾吸收与招式各一张：被挡下不等于画面静默。
	_check(_vfx.played_total >= 2, "a fully absorbed hit still shows the guard and the strike",
		str(_vfx.played_total))
	_check(not VfxBindings.is_silent("basic_melee"), "guard itself is not a silent action")


func _test_healing_effect() -> void:
	_vfx.clear()
	var before: int = _vfx.played_total
	var shown: bool = _vfx.on_battle_event("healing_applied", {
		"actor_id": _player.actor_id, "target_id": _player.actor_id, "applied": 60,
	}, _controller)
	_check(shown, "healing event draws something")
	_check(_vfx.played_total == before + 1, "one heal plays one sprite")


func _test_support_action_plays_on_caster() -> void:
	_vfx.clear()
	var before: int = _vfx.played_total
	var shown: bool = _vfx.on_battle_event("enemy_action_resolved", {
		"actor_id": _enemy.actor_id, "target_id": "", "detail": "shell_guard",
	}, _controller)
	_check(shown, "a shield action plays on its caster")
	_check(_vfx.played_total == before + 1, "support action does not double up")

	# 玩家技能走 skill_resolved，action_id 藏在 detail 里。
	_vfx.clear()
	before = _vfx.played_total
	_vfx.on_battle_event("skill_resolved", {
		"actor_id": _player.actor_id, "detail": "skill=oath_shield targets=1",
	}, _controller)
	_check(_vfx.played_total == before + 1, "player support skill resolves from the detail string")


func _test_silent_actions_stay_silent() -> void:
	_vfx.clear()
	var before: int = _vfx.played_total
	for action_id in ["pursuit", "wait", "hazard_blight", "dest_lee_ignition_dot"]:
		var event := _damage_event(action_id, "physical")
		var shown: bool = _vfx.on_battle_event("damage_applied", event, _controller)
		_check(not shown, action_id + " stays silent")
	_check(_vfx.played_total - before == 0, "non-lethal silent actions draw nothing", str(_vfx.played_total - before))

	# DOT / 危险地格仍不画普通命中特效；若其击杀目标，死亡反馈不能被静默规则吞掉。
	var lethal := _damage_event("dest_lee_ignition_dot", "physical")
	lethal["health"] = 0
	var lethal_before: int = _vfx.played_total
	var death_shown: bool = _vfx.on_battle_event("damage_applied", lethal, _controller)
	_check(death_shown, "silent lethal damage still shows the death effect")
	_check(_vfx.played_total == lethal_before + 1, "silent lethal damage shows death only", str(_vfx.played_total - lethal_before))
	_check(_vfx.last_sprite.sprite_frames.get_frame_count(&"play") == VfxPack.frame_count(VfxBindings.DEATH_EFFECT),
		"silent lethal damage uses the shared death effect")


func _test_unknown_action_falls_back_by_type() -> void:
	_vfx.clear()
	var before: int = _vfx.played_total
	_vfx.on_battle_event("damage_applied", _damage_event("some_unmapped_action", "magical"), _controller)
	_check(_vfx.played_total - before == 1, "unmapped action still gets one feedback sprite",
		str(_vfx.played_total - before))
	_vfx.clear()
	before = _vfx.played_total
	_vfx.on_battle_event("damage_applied", _damage_event("another_unmapped", "physical"), _controller)
	_check(_vfx.played_total - before == 1, "physical fallback fires too", str(_vfx.played_total - before))


# --- 4. 硬约束 ---------------------------------------------------------------

func _test_concurrency_cap() -> void:
	_vfx.clear()
	# play() 本身不做节流，这里直接压上限。
	for i in range(VfxPlayer.MAX_LIVE + 10):
		_vfx.play("impacts/hit-spark", Vector2(float(i) * 4.0, 0.0))
	_check(_vfx.live_count() == VfxPlayer.MAX_LIVE, "live sprites stop at the cap",
		str(_vfx.live_count()))
	_check(_vfx.dropped_total == 10, "the oldest sprites are the ones dropped", str(_vfx.dropped_total))


func _test_pivot_alignment() -> void:
	_vfx.clear()
	var effect := "holy/holy-heal"
	var entry: Dictionary = VfxPack.entry(effect)
	var size: Vector2i = entry["size"]
	var pivot: Vector2i = entry["pivot"]
	var sprite: AnimatedSprite2D = _vfx.play(effect, Vector2(100.0, 100.0))
	var expected := Vector2(float(size.x) * 0.5 - float(pivot.x), float(size.y) * 0.5 - float(pivot.y))
	_check(sprite.offset == expected, "sprite offset aligns the pack pivot, not the canvas centre",
		"%s vs %s" % [str(sprite.offset), str(expected)])
	_check(sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel art stays nearest-neighbour")
	_check(sprite.position == Vector2(100.0, 100.0), "sprite sits on the requested cell centre")


# --- helpers -----------------------------------------------------------------

func _damage_event(action_id: String, damage_type: String) -> Dictionary:
	return {
		"type": "damage_applied",
		"actor_id": _player.actor_id,
		"target_id": _enemy.actor_id,
		"action_id": action_id,
		"damage_type": damage_type,
		"applied": 50,
		"absorbed": 0,
		"critical": false,
		"health": 500,
	}
