class_name EnemyIntentText
extends RefCounted


static func mushroom_phase(battle) -> Array[String]:
	var state: Dictionary = battle.mushroom_boss_state
	var boss = battle.get_actor(str(state.get("boss_id", "")))
	if boss == null or not boss.is_alive(): return []
	var title := "%s  %d/%d  ·  防 %d" % [boss.display_name_zh, boss.health, boss.max_health, boss.defense]
	var count := "召唤 %d/%d  ·  已结算 %d  ·  击破 %d" % [state.spawned, MushroomBossRuntime.MAX_SPORES, state.resolved, state.defeated]
	if state.stage >= 2:
		return [title, count, "最终阶段  ·  攻 %d  ·  法抗 %d" % [boss.attack, boss.magic_resistance]]
	var stats := MushroomBossRuntime.final_stats_from_defense(boss.defense)
	return [title, count, "按当前防御转阶段  ·  攻 %d  防 %d" % [stats.attack, stats.defense]]


static func describe(battle, intent) -> String:
	if intent.action_id == "mushroom_spore_erosion":
		var target = battle.get_actor(intent.target_actor_id)
		var spore = battle.get_actor(intent.source_actor_id)
		if target != null and spore != null:
			var costs := MushroomBossRuntime.spore_costs(battle, spore, target)
			var trade := "菌王防御 +%d" % costs.growth if costs.growth > 0 else "菌王不加防"
			var heal := "菌王当前可回复 +%d 生命" % costs.healing if costs.healing > 0 else "菌王当前无回复"
			return "击破可阻止侵蚀，%s。\n放任则本场生命上限 -%d，%s。" % [trade, costs.loss, heal]
	return action_description(intent.action_id)


static func action_description(action_id: String) -> String:
	match action_id:
		"charged_strike":
			return "锁定面前 3×2（6 格）大范围横扫重击！必须撤出红区，或举起「誓盾庇护」硬扛。"
		"basic_melee":
			return "锁定相邻 1 格重斩！走离该格，或用「誓刃」击退先锋即可让其挥空。"
		"pursuit":
			return "本回合向你逼近占位，下一回合将展开攻击。趁机抢占先手或保持距离。"
		"aimed_shot":
			return "【满充能技】沿正交或对角直线穿透 3 格重狙！走出射界，或击退偏移其瞄准线。"
		"light_shot":
			return "沿直线或对角线点射一格，走离标记格即可躲避。"
		"ground_pulse":
			return "【满充能技】十字范围爆破，撤出红区即可躲避。"
		"echo_bolt":
			return "锁定单格释放回声弹，走离标记格即可躲避。"
		"ward_ally":
			return "为 2 格内一名普通同伴套上 500 护盾。先拆掉被保护的对象，或让它与守卫拉开距离。"
		"ward_stance":
			return "【满充能技】为自己升起护盾，每个存活结界节点都会让它更厚。先拆节点，再决战。"
		"blight_field":
			return "【满充能技】三格樱落斩；被斩过的地格化为凋零，站上去或走进去都会持续受伤两回合。"
		"spring_bloom":
			return "【满充能技】三格春痕爆发，并在原地留下残春；残春不挡路，但每一回合都会咬人。"
		"sakura_shock":
			return "【满充能技】预告相邻三格震荡；离开这三格就不会被震到。"
		"lock_on":
			return "【满充能技】在目标身上留下锁命印记；下一敌方阶段才射出强化箭。跑出 6 格或断开视线即可取消。"
		"locked_shot":
			return "锁命箭已上弦：追踪被标记的目标，走出射程或借障碍断线才会落空。"
		"shadow_raid":
			return "沿白色路径突进。远离落点，别站在路径上，否则会被截击。"
		"summer_dash":
			return "突进后攻击相邻的目标。站上白色路径阻断突进，或远离落点。"
		"thunder_pulse":
			return "雷击后留下余雷。先离开红区，下回合再留意地面。"
		"sun_mark":
			return "标记目标，准备追射。侧移断开射线或借障碍物遮挡。"
		"sun_pierce":
			return "追射已标记的角色。沿射线后退仍可能中箭，试试侧移或绕到掩体后。"
		"thorn_gore":
			return "沿白色路径冲撞。避开落点周围标红的地格。"
		"molt_lunge":
			return "向诱饵突进并攻击红区。提前击破对应诱饵可以取消这一击。"
		"thousand_gaze":
			return "留意折射光束。不同区域威力不同，悬停地格可比较预计伤害。"
		"root_spread":
			return "根系攻击红区。留意蔓延后地上残留的根蚀。"
		"reversed_sun":
			return "日蚀的范围会随阶段变化。沿红区边缘寻找退路。"
		"root_seed", "hollow_decoy":
			return "将在标记格生成可击破的装置。上方数值是装置生命。"
		"shell_guard", "crown_ward":
			return "即将施加护盾。可在护盾生效前抢攻，或转火其他敌人。"
		"rot_curse":
			return "【满充能技】剥离目标 100 防御，持续到下一敌方阶段结束；不叠加，只会刷新时长。"
		"wait":
			return "当前无合法目标，原地待机。"
		"mushroom_summon":
			return "召唤孢子。击破能阻止侵蚀，但会给菌王加防，转阶段时部分防御转为攻击。"
		"mushroom_spore_erosion":
			return "侵蚀会削减本场生命上限并治疗菌王。击破召唤孢子会让菌王加防，初始孢子除外。"
		"mushroom_cap_slam":
			return "锁定角色的物理重击，移动后仍会追踪。用护盾抵挡，或换上能扛住这一击的队友。"
		"mushroom_spore_burst":
			return "锁定 3×3 区域造成物理伤害。撤出红区，或用护盾抵挡。"
		"mushroom_mycelium":
			return "菌王周围一圈造成物理伤害。被击中后下回合最多移动 1 格，尽早转移站位。"
		"root_consume":
			return "吞噬标记处的残骸，回复最大生命的 5%。本次没有直接攻击。"
		"reversed_molt":
			return "即将蜕变。击破蜕变核心可削弱下一次攻击。"
		"frost_reap":
			return "【满充能技】蓄势横斩前方三格！可借击退或控制打断蓄势，或撤出红区规避。"
		"gale_feather":
			return "【满充能技】沿直线扫出两格落羽风矢，横向移出直线轴即可躲避。"
		"husk_aegis":
			return "【满充能技】优先为 2 格内最脆弱的无盾普通同伴套上护盾，无合适同伴时保护自己。"
		"frost_dust":
			return "【满充能技】三格法术霜尘爆发，并在命中格留下一回合「霜痕」地格。"
		"harvest_cleave":
			return "【精英满充能技】可突进靠近后三格横刈并留下「霜痕」；蓄势可被控制或击退打断。"
		"amber_toll":
			return "【精英满充能技】远程五格十字法术爆发并铺开「霜痕」；斜向对角格为十字空档。"
		"wither_herding":
			return "【精英满充能技】沿直线贯射三格风道，结算后自身获得护盾。"
		"scale_verdict":
			return "【首领满充能技】以目标为中心的正交双盘裁决轴并留「霜痕」，可被打断；转阶段会拉长轴线。"
		"crimson_gale":
			return "【首领满充能技】一阶段五格菱形风暴、二阶段起扩张为 3×3 落叶风暴并留「霜痕」。"
		"granary_seal":
			return "【首领满充能技】斜向交叉霜印封镇并留「霜痕」，二阶段扩展南北封镇格。"
		"frost_lance":
			return "【满充能技】沿正交直线突刺两格并留「冰棱」；蓄势可借击退或控制打断。"
		"snow_bolt":
			return "【满充能技】沿清晰视线贯射两格寒羽冰矢，命中附加短期降防。"
		"glacier_bulwark":
			return "【满充能技】优先为 2 格内最脆弱的无盾普通同伴套上护盾，否则自套护盾。"
		"rime_lantern_burst":
			return "【满充能技】远程三格法术爆发，并在命中格留下一回合「冰棱」地格。"
		"glacier_charge":
			return "【精英满充能技】突进靠近后三格横扫并留「冰棱」；蓄势可被打断。"
		"blizzard_hymn":
			return "【精英满充能技】五格十字暴雪爆发并留「冰棱」，结算后自身获得护盾。"
		"frost_pounce":
			return "【精英满充能技】机动追猎并贯射三格霜风走廊。"
		"permafrost_judgment":
			return "【首领满充能技】正交十字冰柱裁断并留「冰棱」，可被打断；转阶段拉长臂长。"
		"whiteout_storm":
			return "【首领满充能技】一阶段五格十字寒潮，二阶段起扩张为 3×3 暴雪冰棱领域。"
		"silent_ember_wave":
			return "【首领满充能技】对角寒焰交叉封锁并留「冰棱」，可被打断；转阶段追加正交封锁格。"
		"echo_sever":
			return "【满充能技】正交三格回响裂斩并留「残春」；蓄势可被击退或控制打断。"
		"season_weave":
			return "【满充能技】远程三格法术爆发，按回合轮转留下残春、霜痕或冰棱。"
		"arbiter_decree":
			return "【精英满充能技】五格十字时序裁决并留「冰棱」，可被打断；结算后自身获得护盾。"
		"unending_spring_chorus":
			return "【终章首领技】三阶段依次拉长回响轴并演化残春、霜痕与冰棱地格，蓄势可被打断！"
		_:
			return "敌方正在准备行动。"
