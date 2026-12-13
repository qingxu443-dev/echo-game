class_name VfxBindings
extends RefCounted

## 战斗事件到特效的映射规则，纯函数、无副作用，方便测试直接对账。
##
## 选型原则：特效跟「招式」走，不跟「伤害类型」走。同一个 action_id 在三个
## 角色身上不会重名，所以一张表就能覆盖全部已实装内容；伤害类型只在没有任何
## 映射时兜底，避免新招式因为漏登记而完全没有反馈。
##
## 未登记的动作不是错误：`effect_for_action()` 返回空串，调用方退回兜底特效。
## 这样新增敌人时最坏情况是「反馈普通」，而不是「战斗画面静默」。

## 招式 → 特效。键是 BattleIntent / SkillDefinition 里的 action_id。
const ACTION_EFFECTS: Dictionary = {
	# —— 樱：剑意与花瓣，全部物理单体/扇形/十字 ——
	"sakura_pierce_blossom": "melee/quickdraw-slash",
	"sakura_flowing_wind": "wind/petal-gust",
	"sakura_falling_petals": "melee/spin-slash",
	"sakura_endless_fragrance": "melee/greatsword-sweep",

	# —— 德斯特·李：黑焰、引爆与四轮轰炸，全部法术 ——
	"dest_lee_blackflame_shot": "fire/fireball-impact",
	"dest_lee_black_rain": "fire/ground-flames",
	"dest_lee_city_burn": "explosions/big-explosion",
	"dest_lee_daybreak_ends": "fire/meteor-strike",

	# —— 瑟弗林：誓刃、印记与神圣爆发 ——
	"oathblade": "melee/sword-combo",
	"oathkeeper_judgment_mark": "holy/holy-smite",
	"oath_shield": "holy/shield-bubble",
	"absolute_guard": "holy/holy-nova",

	# —— 敌人通用近战与蓄力 ——
	"basic_melee": "melee/dagger-slash",
	"charged_strike": "melee/axe-smear",

	# —— 远程与法术弹 ——
	"aimed_shot": "projectiles/arrow-impact",
	"light_shot": "projectiles/arrow-impact",
	"locked_shot": "projectiles/arrow-impact",
	"sun_pierce": "projectiles/arrow-impact",
	"echo_bolt": "projectiles/arcane-bolt-impact",
	"ground_pulse": "nature/earth-spike",
	"thunder_pulse": "lightning/lightning-strike",

	# —— 精英与 Boss 招牌 ——
	"shadow_raid": "shadow/shadow-step",
	"blight_field": "nature/poison-cloud",
	"spring_bloom": "nature/sprout-burst",
	"sakura_shock": "impacts/shockwave-ring",
	"thousand_gaze": "telegraphs/laser-sightline",
	"root_spread": "nature/vine-snare",
	"reversed_sun": "shadow/void-implosion",
	"rot_curse": "shadow/curse",
	"rotbloom_mend": "nature/bloom-heal",
	"mycelium_link": "nature/vine-snare",
	"thorn_gore": "nature/thorn-wall",
	"root_seed": "nature/sprout-burst",
	"hollow_decoy": "smoke/smoke-bomb",
	"molt_lunge": "movement/air-dash-burst",
	"summer_dash": "movement/air-dash-burst",
	"mushroom_cap_slam": "impacts/shockwave-ring",
	"mushroom_spore_burst": "nature/poison-cloud",
	"mushroom_mycelium": "nature/vine-snare",
	# 生成与侵蚀没有普通伤害事件，分别跟随实际生成的孢子和受侵蚀者。
	"mushroom_summon": "nature/sprout-burst",
	"mushroom_spore_erosion": "shadow/curse",

	# —— 秋之境普通、精英与首领 ——
	"frost_reap": "melee/greatsword-sweep",
	"gale_feather": "wind/petal-gust",
	"frost_dust": "impacts/magic-hit",
	"harvest_cleave": "melee/greatsword-sweep",
	"amber_toll": "impacts/shockwave-ring",
	"wither_herding": "wind/petal-gust",
	"scale_verdict": "holy/holy-smite",
	"crimson_gale": "wind/petal-gust",
	"granary_seal": "nature/earth-spike",

	# —— 冬之境普通、精英与首领 ——
	"frost_lance": "melee/quickdraw-slash",
	"snow_bolt": "projectiles/arrow-impact",
	"rime_lantern_burst": "impacts/magic-hit",
	"glacier_charge": "melee/greatsword-sweep",
	"blizzard_hymn": "impacts/shockwave-ring",
	"frost_pounce": "movement/air-dash-burst",
	"permafrost_judgment": "holy/holy-smite",
	"whiteout_storm": "wind/petal-gust",
	"silent_ember_wave": "fire/ground-flames",

	# —— 终焉之境普通、精英与最终首领 ——
	"echo_sever": "melee/spin-slash",
	"season_weave": "impacts/magic-hit",
	"arbiter_decree": "holy/holy-smite",
	"unending_spring_chorus": "holy/holy-nova",
}

## 挂在施法者身上的招式。首领专属阶段由各自的结算事件驱动。
## 伤害型招式不在这里——它们的视觉由 damage_applied 按命中目标落点触发。
const SUPPORT_ACTIONS: Dictionary = {
	"root_consume": "nature/bloom-heal",
	"reversed_molt": "shadow/void-implosion",
	"ward_ally": "holy/barrier-block",
	"ward_stance": "holy/barrier-block",
	"shell_guard": "holy/barrier-block",
	"crown_ward": "holy/barrier-block",
	"husk_aegis": "holy/barrier-block",
	"glacier_bulwark": "holy/barrier-block",
	"lock_on": "telegraphs/lock-on-reticle",
	"sun_mark": "telegraphs/lock-on-reticle",
	"oath_shield": "holy/shield-bubble",
}

const FALLBACK_PHYSICAL := "impacts/hit-spark"
const FALLBACK_MAGICAL := "impacts/magic-hit"
const CRIT_EFFECT := "impacts/crit-hit"
const GUARD_EFFECT := "impacts/block-guard"
const DEATH_EFFECT := "impacts/death-poof"
const HEAL_EFFECT := "holy/holy-heal"

## 位移类动作没有命中点，也不该在原地放一个爆炸。
## 引燃跳伤每个敌方回合会按层数反复触发，地格伤害每个踩上去的单位各触发一次，
## 两者都已有自己的视觉（地火格、飘字），再叠一层命中特效只会糊住棋盘。
const SILENT_ACTIONS: Array = [
	"pursuit", "wait",
	"dest_lee_ignition", "dest_lee_ignition_dot",
]
const SILENT_PREFIXES: Array = ["hazard_"]


static func effect_for_action(action_id: String) -> String:
	return String(ACTION_EFFECTS.get(action_id, ""))


static func effect_for_support(action_id: String) -> String:
	return String(SUPPORT_ACTIONS.get(action_id, ""))


static func effect_for_damage_type(damage_type: String) -> String:
	if damage_type == "magical" or damage_type == "true":
		return FALLBACK_MAGICAL
	return FALLBACK_PHYSICAL


static func is_silent(action_id: String) -> bool:
	if SILENT_ACTIONS.has(action_id):
		return true
	for prefix in SILENT_PREFIXES:
		if action_id.begins_with(String(prefix)):
			return true
	return false
