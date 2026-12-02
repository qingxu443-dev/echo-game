class_name SpringCollectibleExploration
extends RefCounted

const EncounterCatalogScript = preload("res://scripts/spring/spring_encounter_catalog.gd")
const EventCatalogScript = preload("res://scripts/spring/spring_event_catalog.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const SpringShopScript = preload("res://scripts/spring/spring_shop.gd")


## One non-spoiler information item on the first newly entered node of each
## layer. Only the category-level fact is returned; no specific reward is named.
static func reverse_compass_info(run, place: SpringPlace) -> String:
	if run == null or place == null or not run.has_collectible(&"col_reverse_compass"):
		return ""
	var key: String = "reverse_compass_%s_layer_%d" % [String(run.region_id), place.layer]
	if bool(run.collectible_state.get(key, false)):
		return ""
	var info: String = ""
	match place.kind:
		SpringPlace.Kind.BATTLE, SpringPlace.Kind.ELITE, SpringPlace.Kind.BOSS:
			var roster: Array[String] = EncounterCatalogScript.roster_of(place.payload)
			if not roster.is_empty():
				info = "敌人数 %d" % roster.size()
		SpringPlace.Kind.EVENT, SpringPlace.Kind.HIDDEN:
			var risk: String = EventCatalogScript.risk_of(place.payload)
			if not risk.is_empty():
				info = "事件风险类别：%s" % risk
		SpringPlace.Kind.SHOP:
			var shop = run.enter_shop()
			for entry in shop.stock:
				if str(entry.get("category", "")) == SpringShopScript.CATEGORY_COLLECTIBLE:
					var rarity: String = CollectibleCatalogScript.rarity_of(StringName(str(entry.get("id", ""))))
					if not rarity.is_empty():
						info = "藏品稀有度：%s" % rarity
					break
		SpringPlace.Kind.REST:
			info = "休整内容：恢复生命或换取补给"
	if info.is_empty():
		return ""
	run.collectible_state[key] = true
	return "逆针罗盘：" + info
