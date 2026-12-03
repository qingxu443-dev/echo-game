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
	if not id.is_empty(): _increment(ledger.collectible_contributions, id, 1)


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
