extends "res://tests/framework/test_case.gd"

## Batch 1 regression suite: enemy turn playback speed (1x / 2x / skip),
## hitstop / screen-shake / boss-phase banner & tiered popups in BattleFxState,
## SPEED_BTN HUD non-overlap, and PlaytestLog battle/reward/run telemetry rows.

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const BattleFxStateScript = preload("res://scripts/ui/battle_fx_state.gd")
const PaletteScript = preload("res://scripts/ui/theme_palette.gd")
const LevelCatalogScript = preload("res://scripts/battle/level_catalog.gd")

const DIRECTORY := "user://playtests"


func _run() -> void:
	if OS.get_cmdline_user_args().has("--batch1-telemetry-fixture"):
		_run_telemetry_fixture()
		return
	_test_playback_speed_modes_and_skip()
	_test_hitstop_shake_popups_and_phase_banner()
	_test_hud_speed_button_geometry_non_overlapping()
	_test_enriched_playtest_telemetry_trace()


func _fresh_controller() -> BattleController:
	var controller: BattleController = ControllerScript.new()
	root.add_child(controller)
	var level: EncounterDefinition = LevelCatalogScript.create_prototype_levels()[0]
	controller.start_encounter(
		level.player_cell, level.enemy_cells, level.obstacles,
		level.enemy_archetypes, level.character_ids, [], level.chest_items
	)
	return controller


func _test_playback_speed_modes_and_skip() -> void:
	var fx := BattleFxStateScript.new()
	_check(fx.enemy_playback_speed == BattleFxStateScript.PLAYBACK_1X and fx.playback_speed_label() == "1×",
		"playback speed defaults to 1×")
	fx.cycle_playback_speed()
	_check(fx.enemy_playback_speed == BattleFxStateScript.PLAYBACK_2X and fx.playback_speed_label() == "2×",
		"first cycle switches to 2×")
	fx.cycle_playback_speed()
	_check(fx.enemy_playback_speed == BattleFxStateScript.PLAYBACK_SKIP and fx.playback_speed_label() == "跳过",
		"second cycle switches to skip")
	fx.cycle_playback_speed()
	_check(fx.enemy_playback_speed == BattleFxStateScript.PLAYBACK_1X and fx.playback_speed_label() == "1×",
		"third cycle wraps cleanly back to 1×")

	# 2x mode completes enemy steps twice as fast as 1x.
	var c2x := _fresh_controller()
	var fx2x := BattleFxStateScript.new()
	fx2x.reset_for_encounter(c2x)
	fx2x.enemy_playback_speed = BattleFxStateScript.PLAYBACK_2X
	c2x.start_enemy_phase_stepped()
	fx2x.prepare_enemy_step()
	fx2x.step_enemy_phase(0.15, c2x)
	_check(not fx2x.acting_enemy_id.is_empty() and is_equal_approx(fx2x.enemy_step_timer, 0.56),
		"2x mode drains initial 0.25s delay in 0.15s real time and advances to the first enemy intent", str(fx2x.enemy_step_timer))
	c2x.queue_free()

	# Skip mode resolves all enemy intents and returns to PLAYER phase in a single step_enemy_phase call.
	var cskip := _fresh_controller()
	var fxskip := BattleFxStateScript.new()
	fxskip.reset_for_encounter(cskip)
	fxskip.enemy_playback_speed = BattleFxStateScript.PLAYBACK_SKIP
	cskip.start_enemy_phase_stepped()
	fxskip.prepare_enemy_step()
	var msg: String = fxskip.step_enemy_phase(0.016, cskip)
	_check(cskip.phase == ControllerScript.BattlePhase.PLAYER, "skip mode completes entire enemy phase in one step", str(cskip.phase))
	_check(msg.contains("轮到你的回合"), "skip mode still emits turn-ready banner message", msg)
	cskip.queue_free()


func _test_hitstop_shake_popups_and_phase_banner() -> void:
	var controller := _fresh_controller()
	var fx := BattleFxStateScript.new()
	fx.reset_for_encounter(controller)
	var enemy_id := ""
	for aid in controller.actors:
		if controller.actors[aid].team == "enemy":
			enemy_id = String(aid)
			break
	var status: Array = []
	var selected: Array = []
	# Critical heavy hit triggers crit tier popup, hitstop, and screen shake.
	fx.on_event("damage_applied", {
		"actor_id": controller.active_character_id,
		"target_id": enemy_id,
		"applied": 380,
		"absorbed": 0,
		"critical": true,
	}, controller, status, selected)
	_check(fx.hitstop_left > 0.0 and fx.shake_strength > 4.0, "critical damage triggers hitstop and camera shake")
	_check(fx.floating_popups.size() == 1 and str(fx.floating_popups[0].get("tier", "")) == "crit", "critical damage spawns crit-tier popup")
	_check(str(fx.floating_popups[0].get("text", "")).begins_with("暴击 "), "critical popup carries crit prefix")

	# Advancing time decays shake and hitstop completely back to zero.
	for _i in range(20):
		fx.advance(0.05, controller)
	_check(is_zero_approx(fx.hitstop_left) and fx.shake_offset == Vector2.ZERO,
		"hitstop and screen shake decay cleanly back to neutral", str(fx.shake_offset))

	# Boss phase change populates banner text and snapshot exposes new additive fields.
	fx.on_event("autumn_boss_phase_changed", {
		"actor_id": enemy_id,
		"phase": 2,
		"phase_name": "双盘失衡",
	}, controller, status, selected)
	_check(fx.phase_banner_left > 1.0 and fx.phase_banner_text.contains("双盘失衡"),
		"boss phase change triggers dramatic phase banner", fx.phase_banner_text)
	var snap: Dictionary = fx.snapshot(Vector2i.ZERO)
	for key in ["shake_offset", "phase_banner_text", "phase_banner_left", "playback_speed_label"]:
		_check(snap.has(key), "fx snapshot includes additive key %s" % key)
	controller.queue_free()


func _test_hud_speed_button_geometry_non_overlapping() -> void:
	_check(not PaletteScript.SPEED_BTN.intersects(PaletteScript.TOP_LEFT_RECT), "SPEED_BTN stays below TOP_LEFT_RECT")
	_check(not PaletteScript.SPEED_BTN.intersects(PaletteScript.CAM_RIGHT_BTN), "SPEED_BTN stays clear of CAM_RIGHT_BTN")
	_check(not PaletteScript.SPEED_BTN.intersects(PaletteScript.BAG_BTN), "SPEED_BTN stays above BAG_BTN")


func _test_enriched_playtest_telemetry_trace() -> void:
	var before: PackedStringArray = DirAccess.get_files_at(DIRECTORY) if DirAccess.dir_exists_absolute(DIRECTORY) else PackedStringArray()
	var output: Array = []
	var args := ["--headless", "--path", ".", "--script", get_script().resource_path, "--", "--batch1-telemetry-fixture", "--echo-playtest"]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	_check(code == 0, "telemetry fixture process exits cleanly", str(code))
	var after: PackedStringArray = DirAccess.get_files_at(DIRECTORY) if DirAccess.dir_exists_absolute(DIRECTORY) else PackedStringArray()
	var generated: Array[String] = []
	for f in after:
		if not before.has(f):
			generated.append(f)
	_check(generated.size() == 1, "fixture writes exactly one JSONL log", str(generated.size()))
	if generated.size() != 1:
		return
	var path := DIRECTORY.path_join(generated[0])
	var rows: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			rows.append(parsed)
	DirAccess.remove_absolute(path)
	_check(rows.any(func(r): return r.get("kind") == "battle_summary" and r.get("encounter") == "B001" and int(r.get("turns", 0)) >= 1),
		"telemetry captures structured battle_summary")
	_check(rows.any(func(r): return r.get("kind") == "reward_choice" and r.get("picked") == "col_traveler_coin"),
		"telemetry captures offered/picked collectible choice")
	_check(rows.any(func(r): return r.get("kind") == "run_summary" and r.get("finish_reason") == "cleared"),
		"telemetry captures end-of-run summary")


func _run_telemetry_fixture() -> void:
	var run := SpringRun.begin(20261213)
	PlaytestLog.new_run(run)
	var controller := _fresh_controller()
	var bid := PlaytestLog.begin_battle("B001", true, false, ["sevrin"])
	PlaytestLog.attach_battle(controller, bid)
	controller.turn_number = 3
	controller.damage_dealt = 1420
	controller.damage_taken = 210
	PlaytestLog.battle_finished_summary(controller, "victory", "B001", "spring")
	PlaytestLog.reward_choice(run, [&"col_traveler_coin", &"col_dried_ration"], "col_traveler_coin")
	run.finish_run("cleared")
	controller.free()
