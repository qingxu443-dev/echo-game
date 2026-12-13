class_name CollectibleSynergyCatalog
extends RefCounted

## 藏品流派连携目录：将现有与新增藏品按 `branch` 标签归入六大流派，
## 并在 2 / 4 件时提供清晰的构筑阈值与结算收益。

const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")

const SYN_TEMPO: String = "syn_tempo"
const SYN_EMBER: String = "syn_ember"
const SYN_BASTION: String = "syn_bastion"
const SYN_CONTROL: String = "syn_control"
const SYN_SCALE: String = "syn_scale"
const SYN_ECHO: String = "syn_echo"

const FAMILIES := {
	SYN_TEMPO: {
		"name": "连携·瞬息",
		"branches": ["tempo", "mobility", "summer_mobility", "autumn_mobility", "winter_mobility", "formation", "summer_formation"],
		"tier2": "每场首次主动切人返还 1 AP",
		"tier4": "接力锐势下击再 +15%",
	},
	SYN_EMBER: {
		"name": "连携·焚锋",
		"branches": ["ember", "blade", "summer_aoe", "summer_damage", "autumn_reap", "winter_reap", "mark", "summer_mark"],
		"tier2": "直接战斗伤害 +8%",
		"tier4": "直接战斗伤害 +16%、暴击 +8%",
	},
	SYN_BASTION: {
		"name": "连携·磐守",
		"branches": ["survival", "oath", "healing", "summer_defense", "summer_recovery", "autumn_defense", "winter_defense", "harmony"],
		"tier2": "开战全队 +80 护盾",
		"tier4": "开战 +160 护盾、治疗效用 +12%",
	},
	SYN_CONTROL: {
		"name": "连携·镇律",
		"branches": ["control", "summer_control", "autumn_control", "winter_control"],
		"tier2": "每回合首次打断追加 100 魔法伤害",
		"tier4": "每回合首次打断再给全队 60 护盾",
	},
	SYN_SCALE: {
		"name": "连携·权衡",
		"branches": ["economy", "exploration", "autumn_scale", "winter_scale"],
		"tier2": "保住宝箱的花钿 +15%",
		"tier4": "宝箱花钿 +30%，胜利再得 15 花钿",
	},
	SYN_ECHO: {
		"name": "连携·深响",
		"branches": ["advanced", "summer_special", "finale_echo"],
		"tier2": "全直伤 +6%、开战 +40 护盾",
		"tier4": "全直伤 +12%、开战 +100 护盾",
	},
}


static func family_of(collectible_id: StringName) -> String:
	var entry: Dictionary = CollectibleCatalogScript.COLLECTIBLES.get(String(collectible_id), {})
	if entry.is_empty():
		return ""
	var branch := str(entry.get("branch", ""))
	if branch.is_empty():
		return ""
	for fam_id in FAMILIES:
		var branches: Array = FAMILIES[fam_id].get("branches", [])
		if branches.has(branch):
			return str(fam_id)
	return ""


static func family_name(family_id: String) -> String:
	return str(FAMILIES.get(family_id, {}).get("name", family_id))


static func counts_for(collectible_ids: Array) -> Dictionary:
	var counts: Dictionary = {}
	var seen: Dictionary = {}
	var has_convergence: bool = false
	for raw_id in collectible_ids:
		var cid := StringName(str(raw_id))
		if seen.has(cid):
			continue
		seen[cid] = true
		if cid == &"col_season_convergence":
			has_convergence = true
		var fam := family_of(cid)
		if not fam.is_empty():
			counts[fam] = int(counts.get(fam, 0)) + 1
	if has_convergence:
		# 「四时汇流」本身属于 syn_echo（advanced），此处为其他已有至少 1 件藏品的流派各 +1。
		for fam_id in counts.keys():
			if fam_id != SYN_ECHO and int(counts[fam_id]) >= 1:
				counts[fam_id] = int(counts[fam_id]) + 1
	return counts


static func active_tiers(collectible_ids: Array) -> Dictionary:
	var tiers: Dictionary = {}
	var counts := counts_for(collectible_ids)
	for fam_id in counts:
		var c := int(counts[fam_id])
		if c >= 4:
			tiers[fam_id] = 4
		elif c >= 2:
			tiers[fam_id] = 2
	return tiers


static func preview_tag_for(owned_ids: Array, candidate_id: StringName) -> String:
	return reward_preview(owned_ids, candidate_id).tag


## Count both inventories with the combat rules. A single convergence card
## can change several other families, even when its own tier stays unchanged.
static func upgrades_for(owned_ids: Array, candidate_id: StringName) -> Dictionary:
	return tier_changes(owned_ids, owned_ids + [candidate_id])


static func tier_changes(previous_ids: Array, current_ids: Array) -> Dictionary:
	var before := active_tiers(previous_ids)
	var after := active_tiers(current_ids)
	var upgrades := {}
	for fam in FAMILIES:
		if int(after.get(fam, 0)) > int(before.get(fam, 0)):
			upgrades[fam] = after[fam]
	return upgrades


static func reward_preview(owned_ids: Array, candidate_id: StringName) -> Dictionary:
	var changes := upgrades_for(owned_ids, candidate_id)
	if not changes.is_empty(): return bonus_preview(changes)
	var fam := family_of(candidate_id)
	var tag := ""
	var next_bonus := ""
	if not fam.is_empty():
		var after := int(counts_for(owned_ids + [candidate_id]).get(fam, 0))
		var threshold := 2 if after < 2 else 4
		var progress := "已满阶" if after >= 4 else "%d/%d  ·  再集 %d 件" % [after, threshold, threshold - after]
		if after < 4: next_bonus = FAMILIES[fam]["tier%d" % threshold]
		tag = "%s  ·  %s" % [family_name(fam), progress]
	return {"tag": tag, "bonus": next_bonus, "active": false}


static func bonus_preview(changes: Dictionary) -> Dictionary:
	if changes.size() > 1:
		var labels: Array[String] = []
		for fam in changes:
			labels.append("%s%d" % [family_name(fam).trim_prefix("连携·"), changes[fam]])
		return {"tag": "同时激活 %d 条连携" % changes.size(), "bonus": "  ".join(labels), "active": true}
	if changes.is_empty(): return {"tag": "", "bonus": "", "active": false}
	var family: String = changes.keys()[0]
	var tier: int = changes[family]
	var label := "%s  ·  激活 %d 件" % [family_name(family), tier]
	return {"tag": label, "bonus": FAMILIES[family]["tier%d" % tier], "active": true}


static func active_summary_lines(collectible_ids: Array, max_lines: int = 3) -> Array[String]:
	var lines: Array[String] = []
	var tiers := active_tiers(collectible_ids)
	var counts := counts_for(collectible_ids)
	for fam_id in FAMILIES:
		var tier := int(tiers.get(fam_id, 0))
		if tier >= 2:
			var desc := str(FAMILIES[fam_id].get("tier4" if tier >= 4 else "tier2", ""))
			lines.append("%s(%d件)：%s" % [family_name(fam_id), tier, desc])
			if lines.size() >= max_lines:
				return lines
	for fam_id in FAMILIES:
		if tiers.has(fam_id):
			continue
		var c := int(counts.get(fam_id, 0))
		if c == 1:
			lines.append("%s(1/2)" % family_name(fam_id))
			if lines.size() >= max_lines:
				return lines
	return lines


static func compact_badge_text(collectible_ids: Array) -> String:
	var tiers := active_tiers(collectible_ids)
	if tiers.is_empty():
		return ""
	var parts: Array[String] = []
	for fam_id in FAMILIES:
		var tier := int(tiers.get(fam_id, 0))
		if tier >= 2:
			var short_name := family_name(fam_id).trim_prefix("连携·")
			parts.append("%s%d" % [short_name, tier])
	return "连携：" + " · ".join(PackedStringArray(parts))
