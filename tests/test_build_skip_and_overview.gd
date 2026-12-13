extends "res://tests/framework/test_case.gd"

const RulesScript = preload("res://scripts/spring/spring_run_collectible_rules.gd")
const OverlayViewScript = preload("res://scripts/spring/spring_collectible_overlay_view.gd")
const BuildOverviewScript = preload("res://scripts/spring/run_build_overview.gd")
const DropsScript = preload("res://scripts/spring/spring_battle_drops.gd")
const SynergyCatalogScript = preload("res://scripts/spring/collectible_synergy_catalog.gd")


class OverviewMapProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		set_process(false)


func _run() -> void:
	_test_skip_reward_for_resources_and_ashen_ticket_guard()
	_test_map_flow_skip_reward_button_and_queued_ticket()
	_test_build_overview_sections_and_toggle()
	_test_multi_choice_synergy_cohesion_is_deterministic()


func _test_skip_reward_for_resources_and_ashen_ticket_guard() -> void:
	var run := SpringRun.begin(4242)
	run.reward_choices.assign([&"col_warm_ash", &"col_scorched_seed", &"col_dried_pear"])
	run.collectible_state[SpringChestGuard.PENDING] = "common"
	_check(RulesScript.can_skip_reward(run), "ordinary collectible reward hand can be skipped")
	var coins_before := run.coins
	var pages_before := run.memory_pages
	var res := RulesScript.skip_reward_choice(run)
	_check(bool(res.get("ok", false)), "skip reward succeeds")
	_check(run.coins == coins_before + RulesScript.SKIP_REWARD_COINS, "skip grants 25 coins")
	_check(run.memory_pages == pages_before + RulesScript.SKIP_REWARD_PAGES, "skip grants 1 memory page")
	_check(not run.collectible_state.has(SpringChestGuard.PENDING), "skip clears chest guard pending flag")
	_check(run.reward_choices.is_empty() and not RulesScript.skip_reward_choice(run).ok, "the same hand cannot be skipped twice")
	run.reward_choices.assign([&"col_warm_ash"])
	run.add_memory_pages(run.effective_page_cap())
	var label := RulesScript.skip_label(run)
	var full := RulesScript.skip_reward_choice(run)
	_check(label.contains("已满") and not label.contains("+ 1") and full.pages == 0 and full.coins == 25, "skip quote reflects a full page wallet")

	# Ashen ticket resource choices cannot be skipped.
	var ticket_run := SpringRun.begin(4243)
	ticket_run.reward_choices.assign(SpringCollectibleCatalog.choice_ids())
	_check(not RulesScript.can_skip_reward(ticket_run), "ashen ticket choice hand is not skippable")
	_check(not bool(RulesScript.skip_reward_choice(ticket_run).get("ok", false)), "skip refuses ashen ticket hand")


func _test_map_flow_skip_reward_button_and_queued_ticket() -> void:
	var view := OverviewMapProbe.new()
	view.run = SpringRun.begin(4244)
	view.save_path = "user://skip_reward_test_%d.json" % OS.get_process_id()
	view.run.reward_choices.assign([&"col_warm_ash", &"col_scorched_seed"])
	view.run.collectible_state["ashen_ticket_offer_pending"] = true
	var coins_before := view.run.coins
	view.flow.handle_reward_tap(view, OverlayViewScript.SKIP_REWARD_BTN.get_center())
	_check(view.run.coins == coins_before + RulesScript.SKIP_REWARD_COINS, "tapping SKIP_REWARD_BTN pays skip coins")
	_check(view.run.reward_choices.size() == 2 and SpringCollectibleCatalog.is_choice(view.run.reward_choices[0]),
		"skipping a collectible hand still releases queued ashen ticket choices")
	view.free()


func _test_build_overview_sections_and_toggle() -> void:
	var view := OverviewMapProbe.new()
	view.run = SpringRun.begin(4245)
	view.run.grant_collectible(&"col_warm_ash")
	view.run.grant_collectible(&"col_scorched_seed")
	view.run.add_dew("spring", 1)
	var sections := BuildOverviewScript.summary_sections(view.run)
	_check(sections.size() == 5, "build overview summarizes all 5 growth systems", str(sections.size()))
	_check(str(sections[1].get("body", "")).contains("焚锋"), "overview shows active synergy family")
	_check(str(sections[2].get("body", "")).contains("春露"), "overview shows active dew blessing")

	view.collectible_open = true
	_check(not bool(view.get_meta("build_overview_mode", false)), "collectible modal starts in list mode")
	OverlayViewScript.handle_run_collectibles_tap(view, OverlayViewScript.OVERVIEW_TAB_BTN.get_center())
	_check(bool(view.get_meta("build_overview_mode", false)), "tapping overview button enters build overview mode")
	OverlayViewScript.handle_run_collectibles_tap(view, view.COLLECTIBLES_CLOSE.get_center())
	_check(not view.collectible_open and not bool(view.get_meta("build_overview_mode", false)), "closing modal resets overview mode")
	view.free()


func _test_multi_choice_synergy_cohesion_is_deterministic() -> void:
	var run := SpringRun.begin(4246)
	run.grant_collectible(&"col_relay_catalyst_bell")
	var hand_a := DropsScript.roll_reward_choices(run, "boss_epic", 3, 777)
	var hand_b := DropsScript.roll_reward_choices(run, "boss_epic", 3, 777)
	_check(hand_a == hand_b and hand_a.size() == 3, "cohesive multi-choice roll is deterministic and distinct")
	var found_match := false
	for seed_i in range(1, 20):
		var hand := DropsScript.roll_reward_choices(run, "boss_epic", 3, seed_i)
		if not hand.is_empty() and SynergyCatalogScript.family_of(hand[0]) == SynergyCatalogScript.SYN_TEMPO:
			found_match = true
			break
	_check(found_match, "weighted cohesion surfaces near-threshold synergy collectibles in multi-choice hands")
