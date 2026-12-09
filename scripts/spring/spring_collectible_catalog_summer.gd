extends RefCounted

## Summer-only collectible entries. Runtime behaviour is dispatched by the battle
## collectible event pipeline; region metadata keeps these out of Spring pools.
const RARITY_COMMON: String = "普通"
const RARITY_RARE: String = "稀有"
const RARITY_EPIC: String = "史诗"
const RARITY_LEGENDARY: String = "传说"

const ENTRIES := {
	# --- 稀有（12） ---
	"col_summer_sun_scythe": {
		"name": "逐日者的断镰", "desc": "成功移动至少 1 格后，本回合下一次直接伤害命中伤害 +12%；每回合最多 1 次，每场最多触发 3 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_mobility",
		"effect": {"kind": "battle_rule", "rule": "summer_sun_scythe"},
		"interaction": {"triggers": ["actor_moved", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_sun_scythe"], "stack_policy": "independent", "phase": 30, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_cicada_coin": {
		"name": "蝉鸣铜片", "desc": "每场首次有队员完全避开当前所有公开伤害意图后，获得 140 点护盾；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_defense",
		"effect": {"kind": "battle_rule", "rule": "summer_cicada_coin"},
		"interaction": {"triggers": ["enemy_action_resolved", "enemy_action_missed"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_cicada_coin"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_molt_charm": {
		"name": "蜕壳护符", "desc": "战斗开始时，全队获得 70 点护盾，持有者额外获得 90 点；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_defense",
		"effect": {"kind": "battle_rule", "rule": "summer_molt_charm"},
		"interaction": {"triggers": ["battle_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_molt_charm"], "stack_policy": "independent", "phase": 10, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_bee_mark": {
		"name": "蜂针印记", "desc": "每回合首次命中新目标后标记它；队伍对该目标的下一次直接伤害追加 80 点。每目标每场 1 次，最多同时标记 3 个目标。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_mark",
		"effect": {"kind": "battle_rule", "rule": "summer_bee_mark"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_bee_mark"], "stack_policy": "bounded_additive", "phase": 30, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_aftershock_shard": {
		"name": "余雷碎片", "desc": "一次攻击或技能命中至少 2 名敌人时，对其中生命比例最低的另一名敌人追加 65 点伤害；每回合 1 次，每场最多 3 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_aoe",
		"effect": {"kind": "battle_rule", "rule": "summer_aftershock_shard"},
		"interaction": {"triggers": ["damage_applied", "skill_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_aftershock_shard"], "stack_policy": "independent", "phase": 40, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_vine_finger": {
		"name": "青藤缠指", "desc": "每场首次成功打断敌方可打断意图，使该敌人下次移动距离 -1；若下次行动不移动，则其下一次直接攻击伤害 -8%。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_control",
		"effect": {"kind": "battle_rule", "rule": "summer_vine_finger"},
		"interaction": {"triggers": ["enemy_skill_interrupted", "enemy_action_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_vine_finger"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_ripe_pit": {
		"name": "熟透的果核", "desc": "每场胜利结算时，若持有者存活，恢复其最大生命值的 6%，单次最多 120 点。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_recovery",
		"effect": {"kind": "battle_rule", "rule": "summer_ripe_pit"},
		"interaction": {"triggers": ["battle_victory"], "emits": ["collectible_effect_resolved"], "writes": ["run.collectible.summer_ripe_pit"], "stack_policy": "independent", "phase": 50, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_rotleaf_pouch": {
		"name": "腐叶香囊", "desc": "每场首次受到精英或首领直接伤害时，该次伤害降低 12%，最多减免 180 点。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_defense",
		"effect": {"kind": "battle_rule", "rule": "summer_rotleaf_pouch"},
		"interaction": {"triggers": ["damage_preview", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_rotleaf_pouch"], "stack_policy": "independent", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_amber": {
		"name": "盛夏琥珀", "desc": "每场首次有队员生命降至最大生命的 35% 以下且仍存活时，全队存活队员获得 110 点护盾；每场 1 次。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_defense",
		"effect": {"kind": "battle_rule", "rule": "summer_amber"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_amber"], "stack_policy": "independent", "phase": 40, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_mantis_bone": {
		"name": "螳骑骨刃", "desc": "每次击败普通敌人后获得 1 层追猎；每层使下一次直接伤害命中伤害 +10%，最多 2 层，每次命中消耗 1 层。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_mobility",
		"effect": {"kind": "battle_rule", "rule": "summer_mantis_bone"},
		"interaction": {"triggers": ["actor_defeated", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_mantis_bone"], "stack_policy": "bounded_additive", "phase": 40, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_mycelium_vial": {
		"name": "菌丝小瓶", "desc": "玩家回合结束时，若持有者本回合未移动，获得 100 点护盾；每场最多触发 2 次，护盾上限 200。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_defense",
		"effect": {"kind": "battle_rule", "rule": "summer_mycelium_vial"},
		"interaction": {"triggers": ["turn_ended", "actor_moved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_mycelium_vial"], "stack_policy": "bounded_additive", "phase": 50, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_solar_leaf": {
		"name": "炽阳叶片", "desc": "战斗开始后的前 2 个玩家回合，持有者造成的直接伤害 +7%。",
		"rarity": RARITY_RARE, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_damage",
		"effect": {"kind": "battle_rule", "rule": "summer_solar_leaf"},
		"interaction": {"triggers": ["damage_preview", "player_turn_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_solar_leaf"], "stack_policy": "multiplicative", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 史诗（8） ---
	"col_summer_thunder_heart": {
		"name": "雷鸣之心", "desc": "持有者每回合首次技能造成伤害后，对最近的另一名合法敌人追加 120 点伤害；每场最多 3 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_aoe",
		"effect": {"kind": "battle_rule", "rule": "summer_thunder_heart"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_thunder_heart"], "stack_policy": "independent", "phase": 40, "max_triggers": 3, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_many_branch_crown": {
		"name": "百枝之冠", "desc": "玩家回合开始时，若至少 3 名存活队员彼此处于 2 格以内，全队获得 100 点护盾；每场最多 2 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_formation",
		"effect": {"kind": "battle_rule", "rule": "summer_many_branch_crown"},
		"interaction": {"triggers": ["player_turn_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_many_branch_crown"], "stack_policy": "bounded_additive", "phase": 30, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_reverse_molt_cocoon": {
		"name": "逆蜕之茧", "desc": "持有者每场首次生命降至最大生命的 30% 以下且仍存活时，恢复 12% 最大生命（最多 180）并获得 180 点护盾；每场 1 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_recovery",
		"effect": {"kind": "battle_rule", "rule": "summer_reverse_molt_cocoon"},
		"interaction": {"triggers": ["damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_reverse_molt_cocoon"], "stack_policy": "independent", "phase": 40, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_parasitic_seed": {
		"name": "寄生花种", "desc": "队伍第三次直接命中同一敌人时施加寄生标记，使其受到队伍直接伤害 +10%，持续至其下一次行动结束；每敌每场 1 次，最多同时标记 2 敌。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_mark",
		"effect": {"kind": "battle_rule", "rule": "summer_parasitic_seed"},
		"interaction": {"triggers": ["damage_applied", "enemy_action_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_parasitic_seed"], "stack_policy": "bounded_additive", "phase": 30, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_blooming_rotfruit": {
		"name": "盛放的腐果", "desc": "击败带有寄生或蜂针标记的敌人时，恢复最大生命的 5%（最多 100）并获得 90 点护盾；每场最多 2 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_recovery",
		"effect": {"kind": "battle_rule", "rule": "summer_blooming_rotfruit"},
		"interaction": {"triggers": ["actor_defeated"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_blooming_rotfruit"], "stack_policy": "bounded_additive", "phase": 50, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_mantis_shadow": {
		"name": "螳影连袭", "desc": "持有者在同一回合成功移动至少 2 格后，下一次直接伤害命中伤害 +22%；每场最多触发 2 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_mobility",
		"effect": {"kind": "battle_rule", "rule": "summer_mantis_shadow"},
		"interaction": {"triggers": ["actor_moved", "damage_applied"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_mantis_shadow"], "stack_policy": "independent", "phase": 30, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_thousand_thread_net": {
		"name": "万丝菌网", "desc": "每场首次成功打断精英或首领的可打断意图后，使其余存活敌人下一次直接攻击伤害 -10%。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_control",
		"effect": {"kind": "battle_rule", "rule": "summer_thousand_thread_net"},
		"interaction": {"triggers": ["enemy_skill_interrupted", "damage_preview"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_thousand_thread_net"], "stack_policy": "independent", "phase": 30, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_sunbee_hive": {
		"name": "逐日蜂巢", "desc": "一次技能实际命中至少 3 名敌人时，对所有命中敌人各追加 55 点伤害；每场最多 2 次。",
		"rarity": RARITY_EPIC, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_aoe",
		"effect": {"kind": "battle_rule", "rule": "summer_sunbee_hive"},
		"interaction": {"triggers": ["skill_resolved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_sunbee_hive"], "stack_policy": "bounded_additive", "phase": 40, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 传说（3） ---
	"col_summer_abundance_core": {
		"name": "万物繁盛之核", "desc": "战斗开始时全队获得 160 点护盾；同一玩家回合分别完成直接攻击、有效治疗和成功打断后，全队直接伤害 +15%，持续 2 个玩家回合；每场 1 次。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_formation",
		"effect": {"kind": "battle_rule", "rule": "summer_abundance_core"},
		"interaction": {"triggers": ["battle_started", "damage_applied", "healing_applied", "enemy_skill_interrupted"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_abundance_core"], "stack_policy": "independent", "phase": 20, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_reversed_sun": {
		"name": "逆生太阳", "desc": "每场首次在同一玩家回合内成功取消全部仍有效的敌方公开意图时，获得 +1 临时 AP，全队直接伤害 +18% 至回合结束。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_control",
		"effect": {"kind": "battle_rule", "rule": "summer_reversed_sun"},
		"interaction": {"triggers": ["enemy_skill_interrupted", "enemy_action_missed", "player_turn_started"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_reversed_sun"], "stack_policy": "independent", "phase": 40, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_thousand_gaze": {
		"name": "百目凝视", "desc": "每场首次在敌方执行前让全队成员离开所有当前公开伤害意图的受击格后，所有敌人受到的直接伤害 +15%，持续 1 个玩家回合。",
		"rarity": RARITY_LEGENDARY, "pool": "any", "region": "summer", "type": "passive", "branch": "summer_control",
		"effect": {"kind": "battle_rule", "rule": "summer_thousand_gaze"},
		"interaction": {"triggers": ["enemy_action_resolved", "enemy_action_missed"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_thousand_gaze"], "stack_policy": "independent", "phase": 40, "max_triggers": 1, "trigger_scope": "per_battle", "recursive": false},
	},
	# --- 特殊（2）：只由指定事件 / Boss 直接发放，不进入任何通用掉落池 ---
	"col_summer_mushroom_heart": {
		"name": "蘑林的心脏", "desc": "玩家回合结束时，若全队无人移动，所有存活队员各恢复最大生命的 4%（每人最多 90）并获得 80 点护盾；每场最多触发 2 次。",
		"rarity": RARITY_EPIC, "pool": "special", "source_only": "mushroom_secret_realm", "region": "summer", "type": "passive", "branch": "summer_special",
		"effect": {"kind": "battle_rule", "rule": "summer_mushroom_heart"},
		"interaction": {"triggers": ["turn_ended", "actor_moved"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_mushroom_heart"], "stack_policy": "bounded_additive", "phase": 50, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
	"col_summer_thousand_eye_fragment": {
		"name": "万目花冠的残片", "desc": "万目花冠正式阶段转换时，全队获得 140 点护盾，下一玩家回合直接伤害 +12%；每场最多触发 2 次。",
		"rarity": RARITY_LEGENDARY, "pool": "special", "source_only": "boss_thousand_eyes_crown", "region": "summer", "type": "passive", "branch": "summer_special",
		"effect": {"kind": "battle_rule", "rule": "summer_thousand_eye_fragment"},
		"interaction": {"triggers": ["boss_phase_changed"], "emits": ["collectible_effect_resolved"], "writes": ["battle.collectible.summer_thousand_eye_fragment"], "stack_policy": "bounded_additive", "phase": 50, "max_triggers": 2, "trigger_scope": "per_battle", "recursive": false},
	},
}
