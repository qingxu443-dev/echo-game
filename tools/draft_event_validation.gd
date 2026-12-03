extends RefCounted

const C = preload("res://scripts/spring/spring_event_catalog.gd")


static func describe_error(entry: Variant) -> String:
	if not entry is Dictionary: return "Event JSON must be an object."
	if not _text(entry.get("title")) or not _text(entry.get("text")): return "Event title and text are required."
	if entry.get("risk") not in [C.RISK_SAFE, C.RISK_DANGER, C.RISK_UNKNOWN, C.RISK_HIGH]:
		return "Unknown event risk label."
	var options: Variant = entry.get("options")
	if not options is Array or options.is_empty() or options.size() > 8: return "Expected one to eight options."
	for index in options.size():
		var option: Variant = options[index]
		var where := "options[%d]" % index
		if not option is Dictionary or not _text(option.get("label")) or not option.get("hint", "") is String:
			return where + ": invalid label or hint."
		var requirements: Variant = option.get("requires", {})
		if not requirements is Dictionary: return where + ": requirements must be an object."
		for key in requirements:
			if key not in [C.EFFECT_COINS, C.EFFECT_SUPPLIES, C.EFFECT_COLLECTIBLE] or not _integer(requirements[key], 0, 10000):
				return where + ": invalid resource requirement " + str(key)
		var error := _effects_error(option.get("effects"), 0)
		if not error.is_empty(): return where + "." + error
	return ""


static func _effects_error(effects: Variant, depth: int) -> String:
	if not effects is Array or effects.size() > 16 or depth > 4: return "effects: invalid shape or nesting."
	for index in effects.size():
		var effect: Variant = effects[index]
		var error := _effect_error(effect, depth)
		if not error.is_empty(): return "effects[%d]: %s" % [index, error]
	return ""


static func _effect_error(effect: Variant, depth: int) -> String:
	if not effect is Dictionary or not _text(effect.get("kind")): return "missing effect kind."
	match effect.kind:
		C.EFFECT_COINS, C.EFFECT_SUPPLIES, C.EFFECT_PAGES:
			if not _integer(effect.get("amount"), -10000, 10000): return "expected integer amount."
		C.EFFECT_HEALTH:
			if effect.has("fraction"):
				if not _number(effect.fraction, 0.0, 1.0): return "invalid heal fraction."
			elif not _integer(effect.get("amount"), -10000, 10000): return "expected integer health amount."
		C.EFFECT_DEW:
			if effect.get("dew_kind", "spring") not in ["spring", "summer", "autumn", "winter"]:
				return "unknown dew kind."
			if not _integer(effect.get("amount"), 1, 4): return "invalid dew amount."
		C.EFFECT_BATTLE:
			if not effect.get("encounter") is String or not SpringEncounterCatalog.has_encounter(StringName(effect.encounter)):
				return "unknown encounter."
		C.EFFECT_ITEM:
			var id: Variant = effect.get("item_id", "")
			if not id is String or (not id.is_empty() and not SpringItemCatalog.has_item(StringName(id))):
				return "unknown item_id."
		C.EFFECT_SHOP_PRICE:
			if not _number(effect.get("multiplier"), 0.01, 10.0): return "invalid price multiplier."
		C.EFFECT_COLLECTIBLE:
			if not _integer(effect.get("count", 1), 1, 8) or not effect.get("consume_one", false) is bool:
				return "invalid collectible count or consume flag."
		C.EFFECT_RISK:
			if not _number(effect.get("chance"), 0.0, 1.0): return "invalid risk probability."
			return _effects_error(effect.get("effects"), depth + 1)
		C.EFFECT_REVEAL_HIDDEN:
			if not _number(effect.get("chance", 1.0), 0.0, 1.0): return "invalid reveal probability."
		C.EFFECT_STAT_COLLECTIBLE:
			var random: Variant = effect.get("random", false)
			var id: Variant = effect.get("relic_id", "")
			if not random is bool or not id is String:
				return "invalid stat collectible."
			if not random and not SpringCollectibleCatalog.is_stat(StringName(id)):
				return "expected an existing stat collectible or random=true."
		C.EFFECT_NOTHING:
			pass
		_:
			return "unsupported draft effect: " + str(effect.kind)
	return ""


static func _text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _number(value: Variant, min_value: float, max_value: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= min_value and value <= max_value


static func _integer(value: Variant, min_value: int, max_value: int) -> bool:
	return _number(value, min_value, max_value) and float(value) == floorf(float(value))
