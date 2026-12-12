extends RefCounted

## Autumn-only collectible entries. Runtime behaviour is dispatched by
## AutumnCollectibleBattleRuntime; explicit `region: "autumn"` keeps these out
## of Spring and Summer reward/shop pools.

const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
const RARITY_LEGENDARY: String = "传说"

const ENTRIES := {
	# --- 稀有（4） ---
	"col_autumn_frost_sickle": {
		"name": "霜镰残刃", "desc": "每回合首次命中生命比例低于 60% 的敌人时，该次直接伤害 +14%；每场最多触发 3 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_reap",
		"effect": {"kind": "battle_rule", "rule": "autumn_frost_sickle"},
		"interaction": {"triggers": ["damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_frost_sickle"], "stack_policy": "independent", "phase": 30, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_gale_plume": {
		"name": "落风尾羽", "desc": "持有者移动后同回合首次造成直接伤害时，对目标追加 75 点伤害；每场最多触发 2 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_mobility",
		"effect": {"kind": "battle_rule", "rule": "autumn_gale_plume"},
		"interaction": {"triggers": ["actor_moved", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_gale_plume"], "stack_policy": "independent", "phase": 40, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_husk_plate": {
		"name": "枯壳护片", "desc": "每场首次受到单次直接伤害时，减免该次伤害的 15%（最多减免 160 点）；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_defense",
		"effect": {"kind": "battle_rule", "rule": "autumn_husk_plate"},
		"interaction": {"triggers": ["damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_husk_plate"], "stack_policy": "independent", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_rime_lantern": {
		"name": "霜痕提灯", "desc": "战斗开始时，全队获得 90 点护盾；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_defense",
		"effect": {"kind": "battle_rule", "rule": "autumn_rime_lantern"},
		"interaction": {"triggers": ["battle_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_rime_lantern"], "stack_policy": "independent", "phase": 10, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 史诗（3） ---
	"col_autumn_reaping_bell": {
		"name": "秋收铜铃", "desc": "每场首次击败敌人后，我方获得 +1 临时 AP 且当前角色恢复 6% 最大生命（最多 120 点）；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_reap",
		"effect": {"kind": "battle_rule", "rule": "autumn_reaping_bell"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_reaping_bell"], "stack_policy": "independent", "phase": 50, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_amber_scale": {
		"name": "琥珀平衡秤", "desc": "持有者攻击带有护盾或满充能的敌人时，直接伤害 +15%；每场最多触发 3 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_scale",
		"effect": {"kind": "battle_rule", "rule": "autumn_amber_scale"},
		"interaction": {"triggers": ["damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_amber_scale"], "stack_policy": "independent", "phase": 30, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_crimson_bough": {
		"name": "红叶枯枝", "desc": "每场首次成功打断敌方可打断意图后，全队获得 120 点护盾且本回合直接伤害 +12%；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_control",
		"effect": {"kind": "battle_rule", "rule": "autumn_crimson_bough"},
		"interaction": {"triggers": ["enemy_skill_interrupted", "damage_preview"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_crimson_bough"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 传说（2） ---
	"col_autumn_harvest_crown": {
		"name": "秋实王冠", "desc": "战斗开始时全队获得 140 点护盾；前 3 个玩家回合全队直接伤害 +10%，胜利时存活角色恢复 8% 最大生命（最多 160 点）。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_scale",
		"effect": {"kind": "battle_rule", "rule": "autumn_harvest_crown"},
		"interaction": {"triggers": ["battle_started", "damage_preview", "battle_victory"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_harvest_crown"], "stack_policy": "multiplicative", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_autumn_echo_balance": {
		"name": "回声天平", "desc": "每场首次敌方阶段结束且我方该阶段未受血量损失时，下一玩家回合全队直接伤害 +18% 并获得 100 点护盾；每场 1 次。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "autumn", "type": "passive", "branch": "autumn_scale",
		"effect": {"kind": "battle_rule", "rule": "autumn_echo_balance"},
		"interaction": {"triggers": ["damage_applied", "player_turn_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.autumn_echo_balance"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
}
