extends "res://tests/framework/test_case.gd"

## Regression suite for Audit Batch 4: UI null-safety, Esc modal routing,
## behind-hero standee hitboxes, QOA BGM loop length, communications picker
## dynamic quantity, wrapped text newlines/ellipsis bounds, and render/process
## caching optimizations.

const BattleOverlayInputScript = preload("res://scripts/ui/battle_overlay_input.gd")
const BattleViewScene = preload("res://scenes/main/main.tscn")
const CommunicationsScene = preload("res://scenes/lobby/communications_terminal.tscn")
const SpringThemeScene = preload("res://scenes/spring/spring_theme.tscn")
const LobbyRosterNavScript = preload("res://scripts/ui/lobby_roster_nav.gd")
const SceneTransitionScript = preload("res://scripts/ui/scene_transition.gd")
const PaletteScript = preload("res://scripts/ui/theme_palette.gd")

class MapEscProbe extends "res://scripts/spring/spring_map_view.gd":
	func _ready() -> void:
		run = SpringRun.begin(7)
		set_process(false)
	func _save() -> bool:
		return true


func _run() -> void:
	await _test_battle_view_null_controller_and_phase_gates()
	await _test_esc_routing_and_map_confirm_end_guards()
	await _test_behind_hero_standee_click_pass_through()
	_test_game_audio_qoa_bgm_loop_end()
	await _test_communications_picker_quantity_and_escape()
	await _test_roster_nav_escape_signals_and_glossary()
	_test_wrapped_text_newlines_and_ellipsis_width()
	await _test_scene_transition_and_frame_caches()


func _test_battle_view_null_controller_and_phase_gates() -> void:
	SpringBattleBridge.clear_pending()
	var battle: Node = BattleViewScene.instantiate()
	root.add_child(battle)
	await process_frame

	# UI-M2: dock-clipped hover, phase-gated switch/rotate, pause visibility
	var off_dock := InputEventMouseMotion.new()
	off_dock.position = Vector2(5.0, 5.0)
	battle._input(off_dock)
	_check(battle.hovered_skill == -1, "mouse motion outside skill dock clears hovered_skill")

	battle.inventory_open = true
	var motion_on_board := InputEventMouseMotion.new()
	motion_on_board.position = PaletteScript.cell_center(Vector2i(2, 2))
	battle._input(motion_on_board)
	_check(battle.hover_cell == Vector2i(-1, -1) and battle.hovered_skill == -1, "open inventory clears board and skill hover")
	battle.inventory_open = false

	var cam_before: String = PaletteScript.camera_label()
	battle.controller.phase = BattleController.BattlePhase.FINISHED
	_check(not GameplayHudLayout.pause_visible(battle), "global pause button hides on finished battle settlement")
	var rot_key := InputEventKey.new()
	rot_key.keycode = KEY_Q
	rot_key.pressed = true
	battle._input(rot_key)
	_check(PaletteScript.camera_label() == cam_before, "camera rotation is ignored on finished battle")

	# UI-H1: null controller does not crash _process, _draw, _input or pause check
	var old_ctrl = battle.controller
	battle.controller = null
	_check(not GameplayHudLayout.pause_visible(battle), "pause visibility safely returns false when controller is null")
	battle._process(0.016)
	battle._input(motion_on_board)
	battle.queue_redraw()
	await process_frame
	_check(true, "BattleView safely handles null controller across _process, _input, and _draw")
	battle.controller = old_ctrl
	battle.queue_free()
	await process_frame


func _test_esc_routing_and_map_confirm_end_guards() -> void:
	var shell := root.get_node("GameShell")
	var map := MapEscProbe.new()
	root.add_child(map)
	current_scene = map
	await process_frame

	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true

	# items_open & rest_open & pending_item_pickup are dismissible by Esc
	map.items_open = true
	_check(shell._scene_has_dismissible_overlay(map), "GameShell treats items_open as a dismissible overlay")
	map._unhandled_key_input(esc)
	_check(not map.items_open and not map.confirm_end, "Esc closes items_open without arming confirm_end")

	map.rest_open = true
	_check(shell._scene_has_dismissible_overlay(map), "GameShell treats rest_open as a dismissible overlay")
	map._unhandled_key_input(esc)
	_check(not map.rest_open and not map.confirm_end, "Esc closes rest_open without arming confirm_end")

	map.run.pending_item_pickup = &"item_field_ration"
	_check(shell._scene_has_dismissible_overlay(map), "GameShell treats pending_item_pickup as a dismissible overlay")
	map._unhandled_key_input(esc)
	_check(map.run.pending_item_pickup == &"" and not map.confirm_end, "Esc dismisses pending_item_pickup without arming confirm_end")

	# Unresolved event_open is NOT dismissible and must NOT arm confirm_end
	map.event_open = true
	map.event_result = {}
	_check(not shell._scene_has_dismissible_overlay(map), "GameShell does not treat unresolved event_open as dismissible")
	map._unhandled_key_input(esc)
	_check(not map.confirm_end and map.event_open, "Esc behind an unresolved event does not arm confirm_end")

	# Resolved event_open IS dismissible
	map.event_result = {"message": "事件完成"}
	_check(shell._scene_has_dismissible_overlay(map), "GameShell treats resolved event_open as dismissible")
	map.event_open = false
	map.event_result = {}

	# reward_choices and revive_prompt must also block arming confirm_end
	map.run.reward_choices = [&"col_dew_flask"]
	map._unhandled_key_input(esc)
	_check(not map.confirm_end, "Esc while reward_choices are active does not arm confirm_end")
	map.run.reward_choices.clear()

	map.run.revive_prompt = true
	map._unhandled_key_input(esc)
	_check(not map.confirm_end, "Esc while revive_prompt is active does not arm confirm_end")
	map.run.revive_prompt = false

	map.queue_free()
	await process_frame


func _test_behind_hero_standee_click_pass_through() -> void:
	SpringBattleBridge.clear_pending()
	var battle: Node = BattleViewScene.instantiate()
	root.add_child(battle)
	await process_frame
	var hero = battle.controller.get_active_character()
	var foot: Vector2 = battle.fx.actor_visual_pos.get(hero.actor_id, PaletteScript.cell_center(hero.cell))
	var head_pos: Vector2 = foot + Vector2(0.0, -56.0)
	_check(PaletteScript.cell_at(head_pos) != hero.cell, "standee upper body overlaps a tile behind the hero")

	battle.fx.move_actor_id = ""
	_check(BattleOverlayInputScript.handle(battle, head_pos), "clicking hero standee opens movement range when not yet selected")
	_check(battle.fx.move_actor_id == hero.actor_id, "movement range activates on standee click")
	_check(not BattleOverlayInputScript.handle(battle, head_pos), "once movement range is open, clicks on behind-hero tiles pass through the standee hitbox")
	_check(BattleOverlayInputScript.handle(battle, PaletteScript.cell_center(hero.cell)), "clicking hero's own tile still handles normally")

	battle.queue_free()
	await process_frame


func _test_game_audio_qoa_bgm_loop_end() -> void:
	var shell := root.get_node("GameShell")
	var stream: AudioStreamWAV = shell.audio.music.stream as AudioStreamWAV
	_check(stream != null, "GameAudio loads dusk_ambient as AudioStreamWAV")
	if stream == null:
		return
	var expected_frames: int = roundi(stream.get_length() * float(stream.mix_rate))
	_check(expected_frames > stream.data.size() / 2, "QOA-compressed BGM has more sample frames than raw_bytes / 2")
	_check(stream.loop_end == expected_frames, "BGM loop_end matches full track length in sample frames", "got=%d expected=%d" % [stream.loop_end, expected_frames])


func _test_communications_picker_quantity_and_escape() -> void:
	var term: Node = CommunicationsScene.instantiate()
	root.add_child(term)
	await process_frame
	term.size = Vector2(1280, 720)
	# Inject a custom mail with an ordinary_large attachment of quantity 3
	term.mailbox = {
		"mails": [{
			"id": "mail_custom_qty",
			"title": "三件自选测试",
			"type": "reward",
			"archived": false,
			"read": false,
			"received_at": 1,
			"attachments": [{
				"id": "att_3",
				"name": "普通大型模块×3",
				"kind": "ordinary_large",
				"quantity": 3,
				"claimed": false,
			}],
		}],
		"claim_ledger": {},
	}
	term.category = "inbox"
	term.selected_mail_id = "mail_custom_qty"
	term._handle_click(term._claim_rect(0).get_center())
	_check(term.main_picker_open and term.pending_main_stats.size() == 3, "main picker sizes to attachment quantity (3) instead of hardcoded 10")
	for _i in range(3):
		term._handle_click(term._main_option_rect(0).get_center())
	_check(term.main_picker_complete, "picker completes after choosing 3 main stats")
	term._handle_click(term._main_previous_rect().get_center())
	_check(not term.main_picker_complete and term.main_picker_index == 2, "previous steps back to last dynamic index (2), not 9")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	term._unhandled_key_input(esc)
	_check(not term.main_picker_open and term.pending_main_stats.is_empty(), "Escape closes main picker cleanly")
	term.queue_free()
	await process_frame


func _test_roster_nav_escape_signals_and_glossary() -> void:
	var host := Control.new()
	root.add_child(host)
	var nav := LobbyRosterNavScript.new()
	nav.install(host)
	await process_frame

	var flags := {"warehouse_closed": false, "overlay_closed": false}
	nav.warehouse.close_requested.connect(func(): flags["warehouse_closed"] = true)
	nav.overlay.close_requested.connect(func(): flags["overlay_closed"] = true)

	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true

	nav.warehouse.visible = true
	_check(nav.handle_key(esc), "Esc handled when warehouse is visible")
	_check(not nav.warehouse.visible and flags["warehouse_closed"], "Esc hides warehouse and emits close_requested")

	nav.overlay.visible = true
	nav.overlay.glossary_popup.visible = true
	_check(nav.handle_key(esc), "first Esc closes open glossary popup")
	_check(not nav.overlay.glossary_popup.visible and nav.overlay.visible and not flags["overlay_closed"], "first Esc dismisses glossary without closing roster overlay")
	_check(nav.handle_key(esc), "second Esc closes roster overlay")
	_check(not nav.overlay.visible and flags["overlay_closed"], "second Esc hides roster overlay and emits close_requested")

	host.queue_free()
	await process_frame


func _test_wrapped_text_newlines_and_ellipsis_width() -> void:
	var font: Font = ThemeDB.fallback_font
	var para_lines := WrappedText.split(font, "第一行\n第二行", 400.0, 14, 5)
	_check(para_lines.size() == 2 and para_lines[0] == "第一行" and para_lines[1] == "第二行", "explicit newline starts a new line")
	var max_w := 90.0
	var trunc := WrappedText.split(font, "裁决印记消耗一点行动点，对直线上的敌人造成防御力伤害并挂上易伤印记", max_w, 14, 2, true)
	_check(trunc.size() == 2 and trunc[1].ends_with("…"), "truncated text appends ellipsis")
	var last_w: float = font.get_string_size(trunc[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_check(last_w <= max_w, "truncated ellipsis line stays within max_width", "width=%.1f max=%.1f" % [last_w, max_w])


func _test_scene_transition_and_frame_caches() -> void:
	var shell := root.get_node("GameShell")
	_check(not shell.transition.visible and not shell.transition.is_processing(), "hidden SceneTransition does not run _process every frame")
	var trans := SceneTransitionScript.new()
	root.add_child(trans)
	await process_frame
	trans.hide()
	_check(not trans.is_processing(), "hiding SceneTransition pauses _process")
	trans.show()
	_check(trans.is_processing(), "showing SceneTransition resumes _process")
	trans.queue_free()
	await process_frame

	var theme: Node = SpringThemeScene.instantiate()
	root.add_child(theme)
	await process_frame
	var a1: Array = theme.filtered_collectibles()
	var a2: Array = theme.filtered_collectibles()
	_check(a1.size() == a2.size() and a1.size() > 0, "filtered_collectibles returns populated cache")
	theme.collectible_filter = "稀有"
	var rare: Array = theme.filtered_collectibles()
	_check(rare.size() < a1.size(), "changing collectible_filter returns the matching filtered list")
	theme.queue_free()
	await process_frame
