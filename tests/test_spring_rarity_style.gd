extends "res://tests/framework/test_case.gd"

## 稀有度的统一外观（藏品 §6.2）。
##
## 这套东西唯一会静默坏掉的方式是"两个档位撞色"——界面照常绘制，玩家只是
## 再也分不出史诗和传说。所以这里把颜色表钉死：四档必须齐、必须互不相同、
## 必须和"未知"的回退色不同；顺带保证目录里每一件藏品都落在四档之内。

const RarityScript = preload("res://scripts/spring/spring_rarity_style.gd")
const CollectibleCatalogScript = preload("res://scripts/spring/spring_collectible_catalog.gd")
const RelicCatalogScript = preload("res://scripts/spring/spring_relic_catalog.gd")


func _run() -> void:
	_test_every_rarity_has_its_own_colour()
	_test_the_order_is_low_to_high()
	_test_unknown_rarity_falls_back_quietly()
	_test_every_collectible_sits_in_a_known_rarity()
	_test_only_above_common_gets_a_border()


func _test_every_rarity_has_its_own_colour() -> void:
	_check(RarityScript.ORDER.size() == 4, "the catalogue defines four rarities", "got %d" % RarityScript.ORDER.size())
	var seen: Dictionary = {}
	for rarity in RarityScript.ORDER:
		_check(RarityScript.is_known(rarity), "%s has a colour" % rarity)
		var color: Color = RarityScript.color_of(rarity)
		_check(not seen.has(color), "%s does not share a colour with %s" % [rarity, seen.get(color, "")], str(color))
		seen[color] = rarity
	# 普通刻意做成低饱和的灰，好让另外三档的色相自己跳出来。用亮度衡量是错的
	# ——紫色的亮度本来就低于浅灰，但它一眼就能认出来，靠的是色相不是明度。
	var common := RarityScript.color_of(CollectibleCatalogScript.RARITY_COMMON)
	for rarity in RarityScript.ORDER:
		if rarity == CollectibleCatalogScript.RARITY_COMMON:
			continue
		_check(RarityScript.color_of(rarity).s > common.s,
			"%s is more saturated than 普通" % rarity, "%s vs %s" % [RarityScript.color_of(rarity).s, common.s])


func _test_the_order_is_low_to_high() -> void:
	_check(RarityScript.rank_of(CollectibleCatalogScript.RARITY_COMMON) == 0, "普通 is the lowest rank")
	_check(RarityScript.rank_of(CollectibleCatalogScript.RARITY_LEGENDARY) == RarityScript.ORDER.size() - 1,
		"传说 is the highest rank")
	var previous: int = -1
	for rarity in RarityScript.ORDER:
		var rank: int = RarityScript.rank_of(rarity)
		_check(rank == previous + 1, "ranks are contiguous at %s" % rarity)
		previous = rank


func _test_unknown_rarity_falls_back_quietly() -> void:
	## 遗物在图鉴里把"遗物"填在 rarity 字段上——那是分类不是档位，必须回退到
	## 中性色，而不是撞进某一档。
	_check(not RarityScript.is_known("遗物"), "the relic category is not a rarity")
	_check(not RarityScript.is_known(""), "an empty rarity is not a rarity")
	var fallback: Color = RarityScript.color_of("遗物")
	for rarity in RarityScript.ORDER:
		_check(fallback != RarityScript.color_of(rarity), "the fallback colour is not %s" % rarity)
	_check(RarityScript.rank_of("遗物") == -1, "an unknown rarity has no rank")


func _test_every_collectible_sits_in_a_known_rarity() -> void:
	var problems: Array[String] = []
	for collectible_id in CollectibleCatalogScript.all_ids():
		var rarity: String = CollectibleCatalogScript.rarity_of(StringName(collectible_id))
		if not RarityScript.is_known(rarity):
			problems.append("%s -> %s" % [collectible_id, rarity])
	_check(problems.is_empty(), "every collectible has a rarity the style knows", str(problems.slice(0, 4)))
	_check(not RelicCatalogScript.RELICS.is_empty(), "the relic catalogue is not empty")


func _test_only_above_common_gets_a_border() -> void:
	_check(RarityScript.border_of(CollectibleCatalogScript.RARITY_COMMON) == null,
		"普通 gets no border - every card shouting is the same as none shouting")
	for rarity in RarityScript.ORDER:
		if rarity == CollectibleCatalogScript.RARITY_COMMON:
			continue
		_check(RarityScript.border_of(rarity) != null, "%s gets a border" % rarity)
	_check(RarityScript.border_of("遗物") == null, "an unknown rarity gets no border")
