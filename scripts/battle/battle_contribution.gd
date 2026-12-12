class_name BattleContribution
extends RefCounted

static func collectible_id(event: Dictionary) -> String:
	var token := str(event.get("detail", "")).get_slice(" ", 0)
	if not token.begins_with("collectible="): return ""
	var id := token.trim_prefix("collectible=")
	return id if SpringCollectibleCatalog.has_collectible(StringName(id)) else ""


static func observe_damage(ledger: BattleLedger, source, target, applied: int) -> void:
	if applied <= 0: return
	if source != null and source.team == "player" and target.team == "enemy":
		_increment(ledger.party_damage_dealt, source.actor_id, applied)
	if target.team == "player":
		_increment(ledger.party_damage_taken, target.actor_id, applied)


static func observe_collectible(ledger: BattleLedger, event: Dictionary) -> void:
	var id := collectible_id(event)
	if id.is_empty():
		return
	_increment(ledger.collectible_contributions, id, 1)
	var numeric: int = maxi(0, int(event.get("amount", event.get("applied", 0))))
	if numeric > 0:
		var amounts: Dictionary = ledger.collectible_flags.get("contrib_amounts", {})
		_increment(amounts, id, numeric)
		ledger.collectible_flags["contrib_amounts"] = amounts


static func top_summary_lines(ledger: BattleLedger, max_lines: int = 3) -> Array[String]:
	var lines: Array[String] = []
	if ledger == null or ledger.collectible_contributions.is_empty():
		return lines
	var amounts: Dictionary = ledger.collectible_flags.get("contrib_amounts", {})
	var rows: Array[Dictionary] = []
	for raw_id in ledger.collectible_contributions:
		var id := String(raw_id)
		var count: int = int(ledger.collectible_contributions[raw_id])
		if count <= 0:
			continue
		rows.append({"id": id, "count": count, "amount": int(amounts.get(id, 0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["amount"]) != int(b["amount"]):
			return int(a["amount"]) > int(b["amount"])
		return int(a["count"]) > int(b["count"])
	)
	for i in range(mini(max_lines, rows.size())):
		var row: Dictionary = rows[i]
		var title := SpringCollectibleCatalog.name_of(StringName(str(row["id"])))
		var amt: int = int(row["amount"])
		var suffix := "（累计 %d）" % amt if amt > 0 else ""
		lines.append("%s ×%d%s" % [title, int(row["count"]), suffix])
	return lines


static func _increment(counts: Dictionary, id: String, amount: int) -> void:
	var current := int(counts.get(id, 0))
	counts[id] = current + mini(amount, 9223372036854775807 - current)


static func valid_snapshot(ledger: Dictionary) -> bool:
	for field in ["party_damage_dealt", "party_damage_taken", "collectible_contributions"]:
		for id in ledger.get(field, {}):
			var amount: Variant = ledger[field][id]
			if not id is String or id.is_empty() or not amount is int or amount < 0:
				return false
	return true
