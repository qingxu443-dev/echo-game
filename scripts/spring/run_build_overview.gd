class_name RunBuildOverview
extends RefCounted

## 本局构筑总览（只读汇总）：把编队、藏品连携、四时花露祈福、战利品装备/铭文与
## 局外残片五套成长信息汇总到同一视角，帮助玩家快速评估当前构筑强弱。

const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")
const DewRulesScript = preload("res://scripts/spring/spring_run_dew.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const FragmentStoreScript = preload("res://scripts/fragments/fragment_store.gd")


static func summary_sections(run) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	if run == null:
		return sections

	# 1. 编队与生命
	var names: Array[String] = []
	for raw_cid in run.party_character_ids:
		var sheet = CharacterCatalogScript.get_definition(str(raw_cid))
		names.append(str(sheet.display_name_zh) if sheet != null else str(raw_cid))
	if names.is_empty():
		names.append(run.hero_character_id)
	var hp_line := "队伍：%s  ·  生命 %d / %d（额外上限 +%d）" % [
		" / ".join(PackedStringArray(names)),
		run.hero_health,
		run.effective_max_health(),
		run.bonus_max_health,
	]
	sections.append({"title": "编队与生命", "body": hp_line})

	# 2. 流派连携
	var syn_lines := SynergyCatalogScript.active_summary_lines(run.collectibles, 3)
	var syn_body := "  ·  ".join(PackedStringArray(syn_lines)) if not syn_lines.is_empty() else "暂无激活连携（凑齐 2 / 4 件同流派藏品激活）"
	sections.append({"title": "藏品连携（持有 %d 件）" % run.collectibles.size(), "body": syn_body})

	# 3. 四时花露与祈福
	var dew_blessing := DewRulesScript.blessing_summary(run)
	var dew_body := "已收 %d / %d 滴" % [run.dew_total(), run.effective_dew_cap()]
	if not dew_blessing.is_empty():
		dew_body += "  ·  " + dew_blessing
	else:
		dew_body += "  ·  尚未获得花露祈福"
	sections.append({"title": "四时花露", "body": dew_body})

	# 4. 战斗携带（武器 / 护甲 / 铭文 / 背包）
	var carry: Dictionary = run.battle_carry if run.battle_carry is Dictionary else {}
	var weapon_name := str((carry.get("equipped_weapon", {}) as Dictionary).get("name", "无武器"))
	var armor_name := str((carry.get("equipped_armor", {}) as Dictionary).get("name", "无护甲"))
	var mods_count: int = (carry.get("mods", []) as Array).size()
	var bag_count: int = (carry.get("backpack", []) as Array).size()
	sections.append({
		"title": "战利品与铭文",
		"body": "武器：%s  ·  护甲：%s  ·  铭文 %d  ·  背包 %d 件" % [weapon_name, armor_name, mods_count, bag_count],
	})

	# 5. 局外残片
	var frag_body := "未装配残片"
	var store = FragmentStoreScript.load_store()
	if store != null:
		var lead_id := str(run.hero_character_id)
		var hp_pct: float = store.total_bonus(lead_id, "health")
		var atk_pct: float = store.total_bonus(lead_id, "attack")
		var def_pct: float = store.total_bonus(lead_id, "defense")
		var crit_pct: float = store.total_bonus(lead_id, "crit_rate")
		if hp_pct > 0.0 or atk_pct > 0.0 or def_pct > 0.0 or crit_pct > 0.0:
			frag_body = "领队加成：生命 +%.0f%% · 攻击 +%.0f%% · 防御 +%.0f%% · 暴击 +%.0f%%" % [hp_pct, atk_pct, def_pct, crit_pct]
	sections.append({"title": "局外残片", "body": frag_body})

	return sections
