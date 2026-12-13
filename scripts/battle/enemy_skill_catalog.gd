class_name EnemySkillCatalog
extends RefCounted

## 敌人全部招式的参数表。intent_planner 只读这里，不再自带数字。
##
## 为什么要有这张表：规划器原本在文件顶部摆了 24 个 const，倍率、射程、
## 地格比例混在一起，和「决策逻辑」和「几何形状」缠在同一个文件里。调一次
## 平衡要改代码 + 重跑全量 + 重新提交；现在改这里一行，行为和测试都跟着走。
##
## 表里没有的 action_id 会被 get() 拒绝并报错，而不是悄悄退化成默认近战——
## 一份 .tres 写了 `actions = ["sakura_shok"]` 这种错字，应该在第一次规划时
## 就炸，而不是让敌人站着不动。

const DefinitionScript = preload("res://scripts/battle/enemy_skill_definition.gd")

static var _skills: Dictionary = {}


static func get_skill(action_id: StringName):
	_ensure_loaded()
	var found = _skills.get(String(action_id))
	if found == null:
		push_error("EnemySkillCatalog: unknown action '%s' (known: %s)" % [String(action_id), ", ".join(_skills.keys())])
	return found


static func has(action_id: StringName) -> bool:
	_ensure_loaded()
	return _skills.has(String(action_id))


static func all_ids() -> Array:
	_ensure_loaded()
	return _skills.keys()


static func valid_source(action_id: StringName, archetype: String) -> bool:
	if not has(action_id): return false
	var spec = get_skill(action_id)
	return spec.required_archetype.is_empty() or spec.required_archetype == archetype


static func is_move(action_id: StringName) -> bool:
	var spec = get_skill(action_id)
	return spec != null and spec.payload == DefinitionScript.PAYLOAD_NONE and spec.move_steps > 0


static func _ensure_loaded() -> void:
	if not _skills.is_empty():
		return
	# 通用招式：任何会用这些 action 的档案共享同一套参数。
	_register(&"charged_strike", "蓄力横扫", DefinitionScript.PAYLOAD_DAMAGE, 1.5, "physical", 1, 2, true, 0)
	_register(&"basic_melee", "近战斩击", DefinitionScript.PAYLOAD_DAMAGE, 0.8, "physical", 1, 1, false, 1)
	_register(&"pursuit", "追击", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 1, false, 2)
	_register(&"aimed_shot", "贯通狙击", DefinitionScript.PAYLOAD_DAMAGE, 1.35, "physical", 2, 6, true, 2).reposition_min_range = 3
	_register(&"light_shot", "点射", DefinitionScript.PAYLOAD_DAMAGE, 0.75, "physical", 2, 6, false, 2)
	_register(&"ground_pulse", "裂地脉冲", DefinitionScript.PAYLOAD_DAMAGE, 1.15, "magical", 2, 4, true, 1)
	_register(&"echo_bolt", "回声弹", DefinitionScript.PAYLOAD_DAMAGE, 0.7, "magical", 2, 4, false, 1)
	_register(&"wait", "待机观察", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 0, false, 99)

	# 精英专属（§14）。
	_register(&"ward_ally", "古木壁垒", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 2, true, 0)
	_register(&"ward_stance", "结界守护", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 0, true, 0)
	_register(&"lock_on", "锁命", DefinitionScript.PAYLOAD_MARK, 0.0, "physical", 2, 6, true, 0)
	_register(&"locked_shot", "锁命箭", DefinitionScript.PAYLOAD_DAMAGE, 1.15, "physical", 1, 6, false, 0)
	_register(&"shadow_raid", "逐影突袭", DefinitionScript.PAYLOAD_DAMAGE, 1.05, "physical", 2, 4, true, 0).move_steps = 3
	_register(&"rot_curse", "腐樱诅咒", DefinitionScript.PAYLOAD_DEFENCE_CUT, 0.0, "magical", 1, 4, true, 0)

	# Boss 招牌（§15）。三条都是「范围 3 个相邻地格」，差别只在站位与地格。
	var blight = _register(&"blight_field", "樱落领域", DefinitionScript.PAYLOAD_DAMAGE, 1.0, "physical", 1, 2, true, 0)
	blight.hazard_kind = "blight"
	blight.hazard_multiplier = 0.25
	blight.hazard_duration_turns = 2
	var bloom = _register(&"spring_bloom", "春痕绽放", DefinitionScript.PAYLOAD_DAMAGE, 0.75, "magical", 2, 5, true, 1)
	bloom.hazard_kind = "lingering_spring"
	bloom.hazard_multiplier = 0.2
	bloom.hazard_duration_turns = 2
	_register(&"sakura_shock", "樱庭震荡", DefinitionScript.PAYLOAD_DAMAGE, 0.75, "physical", 1, 2, true, 0)

	# 夏之境专属招式：突袭、雷击余烬与蜕甲防守。
	_register(&"summer_dash", "逐日突袭", DefinitionScript.PAYLOAD_DAMAGE, 0.88, "physical", 2, 4, true, 0).move_steps = 2
	var thunder = _register(&"thunder_pulse", "雷鸣脉冲", DefinitionScript.PAYLOAD_DAMAGE, 0.92, "magical", 2, 5, true, 1)
	thunder.hazard_kind = "aftershock"
	thunder.hazard_multiplier = 0.2
	thunder.hazard_duration_turns = 1
	_register(&"shell_guard", "蜕甲守势", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 0, true, 0)
	_register(&"sun_mark", "日灼标记", DefinitionScript.PAYLOAD_MARK, 0.0, "physical", 2, 6, true, 0)
	_register(&"sun_pierce", "炽阳追射", DefinitionScript.PAYLOAD_DAMAGE, 1.05, "physical", 1, 6, false, 0)
	# Summer elite signature actions.
	_register(&"root_seed", "根种", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 2, 5, true, 0)
	_register(&"thorn_gore", "荆棘冲撞", DefinitionScript.PAYLOAD_DAMAGE, 0.85, "physical", 2, 4, true, 0).move_steps = 2
	_register(&"crown_ward", "花冠庇护", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 2, true, 0)
	_register(&"mycelium_link", "菌丝缠连", DefinitionScript.PAYLOAD_MARK, 0.0, "magical", 2, 5, true, 0)
	_register(&"rotbloom_mend", "腐殖回春", DefinitionScript.PAYLOAD_NONE, 0.0, "magical", 0, 5, true, 1)
	_register(&"hollow_decoy", "蜕壳诱饵", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 1, 3, true, 0)
	_register(&"molt_lunge", "破壳突袭", DefinitionScript.PAYLOAD_DAMAGE, 0.9, "physical", 0, 6, true, 0).move_steps = 3

	# Summer boss signature actions.
	_register(&"thousand_gaze", "百目凝视", DefinitionScript.PAYLOAD_DAMAGE, 0.75, "magical", 2, 5, true, 0)
	var roots = _register(&"root_spread", "根系蔓延", DefinitionScript.PAYLOAD_DAMAGE, 0.8, "physical", 1, 4, true, 0)
	roots.hazard_kind = "summer_root_rot"
	roots.hazard_multiplier = 0.25
	roots.hazard_duration_turns = 1
	_register(&"reversed_sun", "逆生日蚀", DefinitionScript.PAYLOAD_DAMAGE, 0.8, "magical", 2, 5, true, 0)

	# 秋之境普通敌人专属招式：霜镰收割、落羽风矢、枯壳护佑、霜尘落印。
	_register(&"frost_reap", "霜镰收割", DefinitionScript.PAYLOAD_DAMAGE, 1.25, "physical", 1, 2, true, 0)
	_register(&"gale_feather", "落羽风矢", DefinitionScript.PAYLOAD_DAMAGE, 1.05, "physical", 2, 6, true, 2).reposition_min_range = 3
	_register(&"husk_aegis", "枯壳护佑", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 2, true, 0)
	var frost_dust = _register(&"frost_dust", "霜尘落印", DefinitionScript.PAYLOAD_DAMAGE, 0.85, "magical", 2, 5, true, 1)
	frost_dust.hazard_kind = "frost_rime"
	frost_dust.hazard_multiplier = 0.2
	frost_dust.hazard_duration_turns = 1

	# 秋之境精英与首领专属招式。
	var harvest_cleave = _register(&"harvest_cleave", "霜降横刈", DefinitionScript.PAYLOAD_DAMAGE, 1.22, "physical", 1, 3, true, 0)
	harvest_cleave.move_steps = 2
	harvest_cleave.hazard_kind = "frost_rime"
	harvest_cleave.hazard_multiplier = 0.22
	harvest_cleave.hazard_duration_turns = 1
	var amber_toll = _register(&"amber_toll", "琥珀晚钟", DefinitionScript.PAYLOAD_DAMAGE, 0.95, "magical", 2, 5, true, 1)
	amber_toll.hazard_kind = "frost_rime"
	amber_toll.hazard_multiplier = 0.2
	amber_toll.hazard_duration_turns = 1
	_register(&"wither_herding", "枯野驱风", DefinitionScript.PAYLOAD_DAMAGE, 0.95, "physical", 2, 5, true, 1)
	var scale_verdict = _register(&"scale_verdict", "双盘裁决", DefinitionScript.PAYLOAD_DAMAGE, 0.95, "magical", 1, 6, true, 0)
	scale_verdict.hazard_kind = "frost_rime"
	scale_verdict.hazard_multiplier = 0.22
	scale_verdict.hazard_duration_turns = 1
	var crimson_gale = _register(&"crimson_gale", "赤枫乱流", DefinitionScript.PAYLOAD_DAMAGE, 0.90, "magical", 1, 6, true, 0)
	crimson_gale.hazard_kind = "frost_rime"
	crimson_gale.hazard_multiplier = 0.22
	crimson_gale.hazard_duration_turns = 1
	var granary_seal = _register(&"granary_seal", "霜仓封镇", DefinitionScript.PAYLOAD_DAMAGE, 1.00, "physical", 1, 5, true, 0)
	granary_seal.hazard_kind = "frost_rime"
	granary_seal.hazard_multiplier = 0.24
	granary_seal.hazard_duration_turns = 1

	# 冬之境普通敌人专属招式：凛枪突刺、寒羽狙射、冰壁守阵、寒灯落霜。
	var frost_lance = _register(&"frost_lance", "凛枪突刺", DefinitionScript.PAYLOAD_DAMAGE, 1.22, "physical", 1, 2, true, 0)
	frost_lance.hazard_kind = "ice_shard"
	frost_lance.hazard_multiplier = 0.20
	frost_lance.hazard_duration_turns = 1
	_register(&"snow_bolt", "寒羽狙射", DefinitionScript.PAYLOAD_DAMAGE, 1.04, "physical", 2, 6, true, 2).reposition_min_range = 3
	_register(&"glacier_bulwark", "冰壁守阵", DefinitionScript.PAYLOAD_SHIELD, 0.0, "physical", 0, 2, true, 0)
	var rime_lantern = _register(&"rime_lantern_burst", "寒灯落霜", DefinitionScript.PAYLOAD_DAMAGE, 0.86, "magical", 2, 5, true, 1)
	rime_lantern.hazard_kind = "ice_shard"
	rime_lantern.hazard_multiplier = 0.20
	rime_lantern.hazard_duration_turns = 1

	# 冬之境精英与三候首领专属招式。
	var glacier_charge = _register(&"glacier_charge", "冰枪破阵", DefinitionScript.PAYLOAD_DAMAGE, 1.24, "physical", 1, 3, true, 0)
	glacier_charge.move_steps = 2
	glacier_charge.hazard_kind = "ice_shard"
	glacier_charge.hazard_multiplier = 0.22
	glacier_charge.hazard_duration_turns = 1
	var blizzard_hymn = _register(&"blizzard_hymn", "暴雪圣咏", DefinitionScript.PAYLOAD_DAMAGE, 0.94, "magical", 2, 5, true, 1)
	blizzard_hymn.hazard_kind = "ice_shard"
	blizzard_hymn.hazard_multiplier = 0.20
	blizzard_hymn.hazard_duration_turns = 1
	var frost_pounce = _register(&"frost_pounce", "霜脊扑猎", DefinitionScript.PAYLOAD_DAMAGE, 1.02, "physical", 1, 4, true, 0)
	frost_pounce.move_steps = 2
	var permafrost_judgment = _register(&"permafrost_judgment", "永冻裁断", DefinitionScript.PAYLOAD_DAMAGE, 0.96, "physical", 1, 6, true, 0)
	permafrost_judgment.hazard_kind = "ice_shard"
	permafrost_judgment.hazard_multiplier = 0.22
	permafrost_judgment.hazard_duration_turns = 1
	var whiteout_storm = _register(&"whiteout_storm", "白蚀风暴", DefinitionScript.PAYLOAD_DAMAGE, 0.92, "magical", 1, 6, true, 0)
	whiteout_storm.hazard_kind = "ice_shard"
	whiteout_storm.hazard_multiplier = 0.22
	whiteout_storm.hazard_duration_turns = 1
	var silent_ember_wave = _register(&"silent_ember_wave", "寂炉寒焰", DefinitionScript.PAYLOAD_DAMAGE, 1.00, "magical", 1, 5, true, 0)
	silent_ember_wave.hazard_kind = "ice_shard"
	silent_ember_wave.hazard_multiplier = 0.24
	silent_ember_wave.hazard_duration_turns = 1

	# 终焉之境普通、精英与最终首领专属招式。
	var echo_sever = _register(&"echo_sever", "回响裂斩", DefinitionScript.PAYLOAD_DAMAGE, 1.24, "physical", 1, 2, true, 0)
	echo_sever.hazard_kind = "lingering_spring"
	echo_sever.hazard_multiplier = 0.20
	echo_sever.hazard_duration_turns = 1
	var season_weave = _register(&"season_weave", "四时织印", DefinitionScript.PAYLOAD_DAMAGE, 0.88, "magical", 2, 5, true, 1)
	season_weave.hazard_kind = "lingering_spring"
	season_weave.hazard_multiplier = 0.20
	season_weave.hazard_duration_turns = 1
	var arbiter_decree = _register(&"arbiter_decree", "四时裁断", DefinitionScript.PAYLOAD_DAMAGE, 0.98, "magical", 1, 5, true, 0)
	arbiter_decree.hazard_kind = "ice_shard"
	arbiter_decree.hazard_multiplier = 0.22
	arbiter_decree.hazard_duration_turns = 1
	var unending_chorus = _register(&"unending_spring_chorus", "未尽回响", DefinitionScript.PAYLOAD_DAMAGE, 1.00, "magical", 1, 6, true, 0)
	unending_chorus.hazard_kind = "lingering_spring"
	unending_chorus.hazard_multiplier = 0.24
	unending_chorus.hazard_duration_turns = 1

	# Scripted stages produce these directly, without an entry in an enemy's
	# ordinary action rotation. They still travel through saves, taunts and HUD.
	_register(&"mushroom_summon", "召唤孢子", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 0, false, 10).required_archetype = "mushroom_boss"
	_register(&"mushroom_spore_erosion", "孢子侵蚀", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 0, false, -20).required_archetype = "mushroom_spore"
	_register(&"mushroom_cap_slam", "菌盖重击", DefinitionScript.PAYLOAD_DAMAGE, 1.0, "physical", 0, 0, false, 0).required_archetype = "mushroom_boss"
	_register(&"mushroom_spore_burst", "暴怒喷发", DefinitionScript.PAYLOAD_DAMAGE, 0.65, "physical", 0, 0, false, 0).required_archetype = "mushroom_boss"
	_register(&"mushroom_mycelium", "菌丝蔓延", DefinitionScript.PAYLOAD_DAMAGE, 0.45, "physical", 0, 0, false, 0).required_archetype = "mushroom_boss"
	_register(&"root_consume", "吞噬残骸", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 0, false, 0).required_archetype = "boss_return_to_root"
	_register(&"reversed_molt", "逆生蜕变", DefinitionScript.PAYLOAD_NONE, 0.0, "physical", 0, 0, false, 0).required_archetype = "boss_reversed_sun"

	for action_id in _skills:
		var spec = _skills[action_id]
		if not spec.is_valid():
			push_error("EnemySkillCatalog: invalid definition for '%s'" % action_id)


static func _register(
	action_id: StringName,
	label_zh: String,
	payload: String,
	multiplier: float,
	damage_type: String,
	min_range: int,
	max_range: int,
	requires_charge: bool,
	priority: int
):
	var spec = DefinitionScript.new()
	spec.action_id = action_id
	spec.label_zh = label_zh
	spec.payload = payload
	spec.damage_multiplier = multiplier
	spec.damage_type = damage_type
	spec.min_range = min_range
	spec.max_range = max_range
	spec.requires_full_charge = requires_charge
	spec.execution_priority = priority
	_skills[String(action_id)] = spec
	return spec
