extends RefCounted

## 连携扩充藏品：4 件围绕「打断、地形、切人、多流派融合」的新机制藏品，
## 全部不锁区域（pool: "any"），并在所有区域均可获取。

const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
const RARITY_LEGENDARY: String = "传说"

const ENTRIES := {
	"col_echo_breaker_seal": {
		"name": "破律印章", "desc": "成功打断敌方蓄力意图时，额外对其造成 120 点魔法伤害，并使当前参战角色获得 1 点终结能量（每回合最多 1 次）。",
		"rarity": RARITY_EPIC, "pool": "any", "type": "passive", "branch": "control",
		"effect": {"kind": "battle_rule", "rule": "echo_breaker_seal"},
		"interaction": {"triggers": ["enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.echo_breaker_seal"], "stack_policy": "independent", "phase": 30,
			"max_triggers": 1, "trigger_scope": "per_turn", "recursive": false},
	},
	"col_hazard_walker_boots": {
		"name": "踏霜长靴", "desc": "我方踩中霜冰/地形伤害格时免疫该次地形伤害，并获得下一次直接攻击伤害 +15%（上限 150）；每场战斗最多触发 2 次。",
		"rarity": RARITY_EPIC, "pool": "any", "type": "passive", "branch": "mobility",
		"effect": {"kind": "battle_rule", "rule": "hazard_walker_boots"},
		"interaction": {"triggers": ["damage_preview"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.hazard_walker_boots"], "stack_policy": "independent", "phase": 20,
			"max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_relay_catalyst_bell": {
		"name": "换手铃铎", "desc": "每场战斗首次主动换人（切出替补）返还 1 AP；与「连携·瞬息」同持时，后者顺延至下一次主动换人，单次换人至多返还 1 AP。",
		"rarity": RARITY_EPIC, "pool": "any", "type": "passive", "branch": "tempo",
		"effect": {"kind": "battle_rule", "rule": "relay_catalyst_bell"},
		"interaction": {"triggers": ["battle_started"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.relay_catalyst_bell"], "stack_policy": "independent", "phase": 25,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_season_convergence": {
		"name": "四时汇流", "desc": "每条已有至少 1 件藏品的连携流派额外计入 +1 连携计数；每激活 1 个连携阶层（2/4 件），全队直接伤害额外 +6%。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "type": "passive", "branch": "advanced",
		"effect": {"kind": "battle_rule", "rule": "season_convergence"},
		"interaction": {"triggers": ["battle_started", "damage_preview"], "emits": ["collectible_effect_resolved"],
			"writes": ["battle.collectible.season_convergence"], "stack_policy": "independent", "phase": 35,
			"max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
}
