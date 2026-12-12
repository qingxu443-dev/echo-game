class_name BossDialogueCatalog
extends RefCounted

## 首领遭遇开场白与战败收尾对白（覆盖春、夏、秋全部 9 位首领）。

const DIALOGUES := {
	"boss_petalfall": {
		"intro": "落樱剑主：「若连风里的花瓣都斩不断，便别想越过这座春门。」",
		"outro": "落樱剑主收剑垂首：「风止花落……你已有资格听见下一季的回声。」",
	},
	"boss_thousand_boughs": {
		"intro": "千枝古木：「根系之下，四座结界皆为我骨。先折枝，再言胜负。」",
		"outro": "千枝古木发出低沉的木鸣：「腐朽与守望并存……前方的夏热正等着你。」",
	},
	"boss_spring_echo": {
		"intro": "春之回响：「一切被记住的归途，都会在这里重新拷问你一次。」",
		"outro": "回响散作满地微光：「记忆尚未归位，但这条路确实由你亲手走通。」",
	},
	"boss_thousand_eyes_crown": {
		"intro": "万目花冠：「千瞳齐睁之刻，任何迟疑都将无所遁形。」",
		"outro": "万目花冠碎作炽白飞絮：「夏辉已照进裂隙，往秋霜里去吧。」",
	},
	"boss_return_to_root": {
		"intro": "归根朽冠：「所有盛放的枝叶，终究要回到最深的那一寸焦土。」",
		"outro": "归根朽冠停止了脉动：「枯荣相续，秋实之门已为你敞开。」",
	},
	"boss_reversed_sun": {
		"intro": "逆日之影：「日晷倒悬于此，越是拖延，灼热便越接近燃点。」",
		"outro": "逆日之影退入暮色：「连烈日也未能阻你，快去收拢那滴秋露。」",
	},
	"boss_autumn_reaping_scale": {
		"intro": "秋秤裁决者：「欲取秋实，必先用自己的刃与血上秤称重。」",
		"outro": "黄铜古秤归于平衡：「分量已足……你比旧季更有决断。」",
	},
	"boss_autumn_crimson_canopy": {
		"intro": "绯叶穹主：「霜风起时，每一片落叶都将为你记下破绽。」",
		"outro": "绯叶穹主化作漫天红枫散去：「若寒冬来敲门，别忘了今日所学。」",
	},
	"boss_autumn_hollow_granary": {
		"intro": "空仓守望者：「空谷无粮，唯余霜痕与未偿的旧诺守在门前。」",
		"outro": "空仓沉门缓缓开启：「旧誓既已清点完毕，请继续向前吧。」",
	},
}


static func intro_line(encounter_id: StringName) -> String:
	return str(DIALOGUES.get(String(encounter_id), {}).get("intro", ""))


static func outro_line(encounter_id: StringName) -> String:
	return str(DIALOGUES.get(String(encounter_id), {}).get("outro", ""))
