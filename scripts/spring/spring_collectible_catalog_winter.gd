extends RefCounted

## Winter-only collectible entries. Runtime behaviour is dispatched by
## WinterCollectibleBattleRuntime; explicit `region: "winter"` keeps these out
## of Spring, Summer, and Autumn reward/shop pools.

const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
const RARITY_LEGENDARY: String = "传说"

const ENTRIES := {
	# --- 稀有（4） ---
	"col_winter_ice_buckle": {
		"name": "冰扣护符", "desc": "战斗开始时，全队获得 110 点护盾；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_defense",
		"effect": {"kind": "battle_rule", "rule": "winter_ice_buckle"},
		"interaction": {"triggers": ["battle_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_ice_buckle"], "stack_policy": "independent", "phase": 10, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_snow_boot": {
		"name": "踏雪靴", "desc": "持有者移动后，同回合首次受到的直接伤害减免 18%（最多减免 180 点）；每场最多触发 2 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_mobility",
		"effect": {"kind": "battle_rule", "rule": "winter_snow_boot"},
		"interaction": {"triggers": ["actor_moved", "damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_snow_boot"], "stack_policy": "independent", "phase": 20, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_hearth_coal": {
		"name": "余烬炭块", "desc": "我方回合结束时若当前角色持有护盾，恢复 6% 最大生命（最多 130 点）；每场最多触发 2 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_defense",
		"effect": {"kind": "battle_rule", "rule": "winter_hearth_coal"},
		"interaction": {"triggers": ["turn_ended"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_hearth_coal"], "stack_policy": "independent", "phase": 40, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_frost_needle": {
		"name": "寒针", "desc": "攻击处于降防状态或站在地面危害上的敌人时，直接伤害 +15%；每场最多触发 3 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_reap",
		"effect": {"kind": "battle_rule", "rule": "winter_frost_needle"},
		"interaction": {"triggers": ["damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_frost_needle"], "stack_policy": "independent", "phase": 30, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 史诗（3） ---
	"col_winter_glacier_mirror": {
		"name": "玄冰镜", "desc": "我方受击后若仍持有护盾或刚消耗护盾，对攻击者反弹 110 点魔法伤害；每场最多触发 3 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_defense",
		"effect": {"kind": "battle_rule", "rule": "winter_glacier_mirror"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_glacier_mirror"], "stack_policy": "independent", "phase": 45, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_bell_clapper": {
		"name": "寒钟舌", "desc": "每场首次成功打断敌方可打断意图后，全队获得 130 点护盾且当前角色 +1 终结能量；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_control",
		"effect": {"kind": "battle_rule", "rule": "winter_bell_clapper"},
		"interaction": {"triggers": ["enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_bell_clapper"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_long_night_cloak": {
		"name": "长夜披风", "desc": "每场首次有我方角色受击后生命低于 40% 时，立即获得 220 点护盾；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_scale",
		"effect": {"kind": "battle_rule", "rule": "winter_long_night_cloak"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_long_night_cloak"], "stack_policy": "independent", "phase": 40, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 传说（2） ---
	"col_winter_permafrost_seal": {
		"name": "永冻印玺", "desc": "战斗开始时全队获得 160 点护盾；持有护盾的我方角色造成直接伤害 +14%。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_defense",
		"effect": {"kind": "battle_rule", "rule": "winter_permafrost_seal"},
		"interaction": {"triggers": ["battle_started", "damage_preview"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_permafrost_seal"], "stack_policy": "multiplicative", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_winter_solstice_lantern": {
		"name": "冬至提灯", "desc": "每场前 2 次施放角色主动技能后，当前角色获得 90 点护盾且本回合直接伤害 +12%。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "winter", "type": "passive", "branch": "winter_control",
		"effect": {"kind": "battle_rule", "rule": "winter_solstice_lantern"},
		"interaction": {"triggers": ["skill_resolved", "damage_preview"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.winter_solstice_lantern"], "stack_policy": "independent", "phase": 30, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
}
