extends RefCounted

## Finale-only collectible entries (`region: "finale"`), isolated from Spring/Summer/Autumn/Winter pools.

const RARITY_EPIC: String = "史诗"
const RARITY_LEGENDARY: String = "传说"

const ENTRIES := {
	"col_finale_four_season_chalice": {
		"name": "四时圣爵", "desc": "战斗开始时，全队获得 140 点护盾并恢复 6% 最大生命（最多 140 点）；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "finale", "type": "passive", "branch": "finale_echo",
		"effect": {"kind": "battle_rule", "rule": "finale_four_season_chalice"},
		"interaction": {"triggers": ["battle_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.finale_four_season_chalice"], "stack_policy": "independent", "phase": 15, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_finale_chronicle_pendulum": {
		"name": "纪年钟摆", "desc": "每场首次施放角色主动技能后，返还 1 点临时 AP 且施放者获得 100 点护盾；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "finale", "type": "passive", "branch": "finale_echo",
		"effect": {"kind": "battle_rule", "rule": "finale_chronicle_pendulum"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.finale_chronicle_pendulum"], "stack_policy": "independent", "phase": 35, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_finale_unending_petal": {
		"name": "未尽花瓣", "desc": "我方直接攻击伤害 +16%；每场首次击败敌人后当前角色获得 +1 终结能量。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "finale", "type": "passive", "branch": "finale_echo",
		"effect": {"kind": "battle_rule", "rule": "finale_unending_petal"},
		"interaction": {"triggers": ["damage_preview", "actor_defeated"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.finale_unending_petal"], "stack_policy": "multiplicative", "phase": 25, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_finale_dawn_crown": {
		"name": "破晓花冠", "desc": "战斗开始时全队获得 180 点护盾与 +1 终结能量；打断敌方意图时全队恢复 6% 最大生命（最多 130 点，每场最多 2 次）。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "finale", "type": "passive", "branch": "finale_echo",
		"effect": {"kind": "battle_rule", "rule": "finale_dawn_crown"},
		"interaction": {"triggers": ["battle_started", "enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.finale_dawn_crown"], "stack_policy": "independent", "phase": 20, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
}
