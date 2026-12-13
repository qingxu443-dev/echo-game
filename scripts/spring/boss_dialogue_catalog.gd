class_name BossDialogueCatalog
extends RefCounted

## 首领遭遇开场白、阶段转换高光台词与战败收尾对白（覆盖春、夏、秋全部 9 位首领）。

const DIALOGUES := {
	"boss_petalfall": {
		"intro": "落樱剑主：「若连风里的花瓣都斩不断，便别想越过这座春门。」",
		"phase2": "落樱剑主剑势骤烈：「春风未歇——接下这阵落樱急斩！」",
		"outro": "落樱剑主收剑垂首：「风止花落……你已有资格听见下一季的回声。」",
	},
	"boss_thousand_boughs": {
		"intro": "千枝古木：「根系之下，四座结界皆为我骨。先折枝，再言胜负。」",
		"phase2": "千枝古木枝干轰鸣：「旧根盘结，护卫随我守住最后的树冠！」",
		"outro": "千枝古木发出低沉的木鸣：「腐朽与守望并存……前方的夏热正等着你。」",
	},
	"boss_spring_echo": {
		"intro": "春之回响：「一切被记住的归途，都会在这里重新拷问你一次。」",
		"phase2": "春之回响声纹共振：「回忆开始重叠，你的步伐还能保持清明吗？」",
		"outro": "回响散作满地微光：「记忆尚未归位，但这条路确实由你亲手走通。」",
	},
	"boss_thousand_eyes_crown": {
		"intro": "万目花冠：「千瞳齐睁之刻，任何迟疑都将无所遁形。」",
		"phase2": "万目花冠炽光怒放：「睁眼吧——烈日之下无处可藏！」",
		"phase3": "万目花冠尽数聚焦：「终末之瞳已开，直视这片白昼！」",
		"outro": "万目花冠碎作炽白飞絮：「夏辉已照进裂隙，往秋霜里去吧。」",
	},
	"boss_return_to_root": {
		"intro": "归根朽冠：「所有盛放的枝叶，终究要回到最深的那一寸焦土。」",
		"phase2": "归根朽冠深根翻涌：「把你的力气归还给大地吧！」",
		"phase3": "归根朽冠焦壳尽裂：「最后一次盛放，便在灰烬之中！」",
		"outro": "归根朽冠停止了脉动：「枯荣相续，秋实之门已为你敞开。」",
	},
	"boss_reversed_sun": {
		"intro": "逆日之影：「日晷倒悬于此，越是拖延，灼热便越接近燃点。」",
		"phase2": "逆日之影倒转日影：「烈晷加速，时间不再站在你那边！」",
		"phase3": "逆日之影焚尽残影：「正午已逆，迎来最后的炽潮！」",
		"outro": "逆日之影退入暮色：「连烈日也未能阻你，快去收拢那滴秋露。」",
	},
	"boss_autumn_reaping_scale": {
		"intro": "秋秤裁决者：「欲取秋实，必先用自己的刃与血上秤称重。」",
		"phase2": "秋秤裁决者砝码重落：「秤梁已斜——这一击将称出你的成色！」",
		"phase3": "秋秤裁决者高举双盘：「终秤既定，容不得半分侥幸！」",
		"outro": "黄铜古秤归于平衡：「分量已足……你比旧季更有决断。」",
	},
	"boss_autumn_crimson_canopy": {
		"intro": "绯叶穹主：「霜风起时，每一片落叶都将为你记下破绽。」",
		"phase2": "绯叶穹主卷起红枫风暴：「落叶蔽空，霜痕将封死你的退路！」",
		"phase3": "绯叶穹主霜羽尽展：「满林绯红皆为我刃！」",
		"outro": "绯叶穹主化作漫天红枫散去：「若寒冬来敲门，别忘了今日所学。」",
	},
	"boss_autumn_hollow_granary": {
		"intro": "空仓守望者：「空谷无粮，唯余霜痕与未偿的旧诺守在门前。」",
		"phase2": "空仓守望者敲响空门：「霜锁既开，谁也别想空手走出这扇门！」",
		"phase3": "空仓守望者寒气大盛：「最后的欠账，在此一并清算！」",
		"outro": "空仓沉门缓缓开启：「旧誓既已清点完毕，请继续向前吧。」",
	},
	"boss_winter_glacier_warden": {
		"intro": "永冻守门人：「四时未齐者止步冰关；持四露者，先过我双壁寒枪。」",
		"phase2": "永冻守门人震碎冰阶：「冰穹裂震——寒柱将贯穿整座关隘！」",
		"phase3": "永冻守门人寒甲轰鸣：「永冻绝壁既立，让我称量你最后的决心！」",
		"outro": "冰门巨锁轰然崩解：「四季的旅人……门后的终焉，终究向你敞开了。」",
	},
	"boss_winter_white_eclipse": {
		"intro": "白蚀雪主：「极夜无声，一切未竟的春天都将被白雪温柔掩埋。」",
		"phase2": "白蚀雪主遮蔽天光：「白昼寒蚀——暴雪之下再无落脚之地！」",
		"phase3": "白蚀雪主卷起极夜狂飙：「在纯白的寂静里停下脚步吧！」",
		"outro": "漫天雪幕化作清冽微光：「连极夜也盖不住你的足迹……去往四时的尽头吧。」",
	},
	"boss_winter_silent_hearth": {
		"intro": "寂炉守夜人：「炉火熄了太久，唯有冷灰还在替故乡守着最后一夜。」",
		"phase2": "寂炉守夜人拨动寒灰：「寒焰复燃——接下这漫长冬夜的余威！」",
		"phase3": "寂炉守夜人燃尽残烬：「天亮之前的最后一击，绝不退让！」",
		"outro": "古炉余烬化作一点暖星：「长夜终于走完了……去见见那未尽之春的真相吧。」",
	},
	"boss_finale_unending_spring": {
		"intro": "时停之核：「若花永不凋落，离别便永远不会发生……你为何还要向前？」",
		"phase2": "时停之核四时逆转：「春夏秋冬皆在此重叠——你真愿承受时间重流的代价吗！」",
		"phase3": "时停之核回响震彻：「未尽之春的最后一道涟漪，在此与你做个了断！」",
		"outro": "停滞的落樱缓缓飘向地面：「原来被记住的四季，从来不需要永远停在原地……」",
	},
}


static func intro_line(encounter_id: StringName) -> String:
	return str(DIALOGUES.get(String(encounter_id), {}).get("intro", ""))


static func phase_line(boss_id: StringName, phase: int = 2) -> String:
	var entry: Dictionary = DIALOGUES.get(String(boss_id), {})
	if entry.is_empty():
		return ""
	var key := "phase%d" % phase
	if entry.has(key):
		return str(entry[key])
	return str(entry.get("phase2", ""))


static func outro_line(encounter_id: StringName) -> String:
	return str(DIALOGUES.get(String(encounter_id), {}).get("outro", ""))
