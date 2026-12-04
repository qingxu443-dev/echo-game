class_name BattleBannerText
extends RefCounted

## 战斗状态栏文案的单一来源（P1 拆分第二刀：从 battle_view.gd 抽出）。
##
## 只读 controller / level / status_message，产出展示文案，不修改任何状态。
## 教学关的分步引导文案集中在此，避免编排器里塞满教学脚本。

const ControllerScript = preload("res://scripts/battle/battle_controller.gd")
const CharacterCatalogScript = preload("res://scripts/battle/character_catalog.gd")
const SpringRunScript = preload("res://scripts/spring/spring_run.gd")
const BoardThreatViewScript = preload("res://scripts/ui/board_threat_view.gd")
const VoiceBank = preload("res://assets/audio/tutorial/tutorial_voice.tres")
const LESSON_STEPS := {
	&"charge_dodge": "1/3", &"charge_counter": "2/3", &"charge_end": "3/3",
	&"lane_dodge": "1/2", &"lane_counter": "2/2",
}


## 当前角色的展示名。角色数据缺失时回落到主角或中文占位。
static func hero_name(controller) -> String:
	var hero = controller.get_active_character() if controller != null else null
	if hero != null and not hero.display_name_zh.is_empty():
		return hero.display_name_zh
	var sheet = CharacterCatalogScript.get_definition(String(SpringRunScript.HERO_CHARACTER_ID))
	return sheet.display_name_zh if sheet != null else "主角"


## 状态栏最终文案：部署阶段固定提示、教学关分步引导、其余回落到 status_message。
static func effective_message(controller, level, status_message: String) -> String:
	if controller.phase == ControllerScript.BattlePhase.DEPLOY:
		return "【部署阶段】点击南侧高亮格放置%s，确认后开战。部署不消耗行动点，也不计入回合。" % hero_name(controller)
	var line := lesson_line(controller, level)
	if line == &"": return status_message
	return "【引导 %s】%s" % [LESSON_STEPS[line], VoiceBank.caption(line)]


static func lesson_line(controller, level) -> StringName:
	if level == null or controller.phase != ControllerScript.BattlePhase.PLAYER or controller.turn_number != 1:
		return &""
	if level.level_id not in [&"lesson_charge", &"lesson_lane"]:
		return &""
	var hero = controller.get_active_character()
	if hero == null or not hero.is_alive():
		return &""

	var in_danger: bool = BoardThreatViewScript.is_cell_in_danger(controller, hero.cell)
	if level.level_id == &"lesson_lane":
		return &"lane_dodge" if in_danger else &"lane_counter"
	if in_danger: return &"charge_dodge"
	return &"charge_counter" if controller.damage_dealt <= 0 else &"charge_end"
