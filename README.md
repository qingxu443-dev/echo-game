# ECHO

地块显示已统一：敌人攻击为不叠色红区，左侧按钮可显隐；移动范围默认隐藏，点击当前角色/头像显示；技能预览使用淡黄色与连续边界。源库更新和生命快照收尾见 [本批报告](docs/engineering/quality/BOARD_OVERLAYS_2026-11-28.md)。

当前战斗采用**单人上场、队伍轮换**：我方回合点击左下队友头像或按 Tab 消耗 1 AP 换人，保留各自状态；死亡后本局退场并自动顺位接替。规则、真实渲染和已知问题见 [单人轮换交付记录](docs/engineering/quality/SINGLE_ACTIVE_PARTY_2026-11-28.md)。

**护宝挑战**　每个区域各有一次奖励。在普通战中保住至少一个宝箱并取胜，即可挑一件普通藏品。在任意宝箱的上下左右一格结束过一次我方回合，或站在那里取胜，并保住全部宝箱，奖励升级为稀有。全部失守还能在下一场普通战重试。

**构筑选择**　如果本档护宝候选里有能凑齐两件或四件连携的藏品，至少会出现一件。卡片底部用青色标出拿到就生效的连携，其他卡片会显示距离下一档还差几件及其收益。也可以跳过这次选择，换取 25 花钿和 1 页记忆残页。残页已满时仅获得花钿。

**走位与战果**　点当前角色或头像，悬停绿色可达格，左侧会比较移动前后的直接受击预告，并另列地面伤害和条件追击。实际结算还会受后续行动影响。右侧短暂显示成功避开攻击、技能总伤害、打断、破甲和返还的 AP。敌方攻击范围内无人时，右栏显示基础威力。

**追击时机**　主动换人后留意右侧接力提示。打断蓄力时，敌人信息栏会标出破绽。趁本回合再次命中该目标可提高伤害，满足返还条件时还能获得 1 AP。

ECHO 是一款使用 **Godot 4.7.2 Standard** 与 **GDScript** 开发的 **2.5D 回合制战术 Roguelite** 游戏。

> **历史文档归档**：早期 Prototype 0.1 / 0.3 阶段的旧版 README 已完整归档于 [`docs/archive/README_LEGACY.md`](docs/archive/README_LEGACY.md)。

---

## 当前可玩内容

### 自定义关卡编辑器

- 标题页选择 **自定义关卡**。左侧选择角色、普通敌人、精英或 Boss，在棋盘上点击放置；同一角色再次放置会移动到新位置。
- 用 **选择 / 移动** 拖动单位，或选中单位后点击空地；用 **障碍石墙 / 遗迹宝箱 / 橡皮擦** 编辑地图，墙和橡皮支持拖动连续绘制，右键可快速擦除。支持 4–8 格的方形或矩形地图。
- 选中单位后，在右侧修改生命、攻击、防御、抗性、护盾等属性；敌人另可设置移动格数、招牌技伤害、充能和重甲。每个单位单独配置，不修改正式档案。左侧可调整每回合 AP。
- **开始试玩** 使用真实战斗规则；按 **F2** 或上方 **返回编辑** 继续调整，**重新试玩** 恢复本方案的初始布局与数值。编辑阶段移动不消耗 AP，试玩阶段遵循正常回合规则。
- 顶部 **保存 / 载入** 可管理多个 JSON 关卡，存放在游戏存档目录的 `custom_levels/`。开始试玩和返回标题时另存一份草稿；Ctrl+Z / Ctrl+Y 撤销或重做。
- 自定义试玩不消耗工坊补给、不发放持久残晶；暂停的 **保存并退出** 仍可保存当前试玩进度，并从标题页 **继续旅程** 恢复到正确的自定义关卡。

### 暂停、继续旅程与场景过渡

- 教学战斗、春之境战斗与地图探索均可按 **Esc** 或点击右上角 **暂停**。暂停期间冻结回合结算、动画与困难路线自动行进。
- 暂停菜单可继续、保存并退出、返回标题、开关声音、调整音量或查看项目信息。直接返回标题只保留已有存档。关闭程序请使用标题页的「退出游戏」。
- **保存并退出**保存当前部署、玩家/敌方回合、AP、生命、状态、装备、待执行意图与地图进度，然后返回标题，可立即选择 **继续旅程**。保存失败会留在暂停界面。成功恢复后消费该断点，避免重复结算奖励；既有春之境自动存档继续保留。
- 音乐与音效可独立开关。在「声音设置」中可分别选 0%、25%、50%、75%、100%，或恢复默认混音。选项即时保存。项目原创的循环氛围音乐、界面提示和战斗音效可用 `python tools/generate_pause_audio.py` 重新生成。
- 前两场战斗教学有拟声和对应字幕。暂停菜单可独立调整教学拟声音量，F1 可隐藏或回听当前引导。
- 「快捷键」可为战斗技能、视角、背包、轮换和结束回合选择字母或数字键。修改会即时保存，战斗界面会显示新键位。Esc 保留给暂停与返回，F1 保留给引导。
- 「显示设置」可切换战术提示的标准或大字字号，也可选 100%、125%、150% 的桌面窗口比例。窗口会按当前屏幕可用区域等比适配。悬停地块时，图例用文字说明可移动、敌方攻击和可选技能目标，重叠含义一起显示。
- 游戏启动、进入大厅/地图/战斗及教学切关使用金色回声纹样与暗色淡入淡出。过渡期间拦截操作，避免连点重复进入场景。

使用 Godot 4.7.2 Standard 打开 `project.godot` 按 `F5` 即可直接实机试玩完整闭环：

### 1. 黄昏工坊大厅与「黄昏补给商行」
* **黄昏工坊大厅**：开局进入黄昏工坊场景，支持点击右侧路线图选择模式（**教学遗迹** / **未尽之春**，以及后续章节占位）。
* **黄昏补给商行（局外道具系统）**：战斗胜利与战败保底均会产出**工坊残晶**（持久化于 `user://atelier_stash.json`）。出发前可在补给商行不限量购入 6 种战术补给带入局内，出征前支持随时全额退还：
  * **黄昏疗伤药**（回复 1000 生命）、**回声沙漏**（本回合 +1 AP 且不涨敌方充能）、**誓约护符**（+650 护盾与 +1 能量）；
  * **破甲爆弹**（全敌 -1 层重甲并造成 350 真伤）、**镇定香囊**（清空全场敌方近战容忍度并降低 1 格技能充能）、**瞬影樱符**（+2 剑意或能量并获得 450 护盾）。

### 2. 「未尽之春」赛季模式（四季与终焉之境）
* **5×5 地图探索**：3 套固定结构模板，每套 11 个地点（4 场普通战、1 场精英、1 名 Boss、3 个固定事件、1 个随机事件、1 家春日行商）及 0–1 个隐藏地点；探索消耗 **10 点体力**（按曼哈顿距离扣除）。
* **20 个敌方遭遇定义**：包含 12 场普通战、5 场精英战与 3 名 Boss（**凋樱剑主** / **千枝神将** / **春痕回响**）。三套地图的主路线共引用其中 18 个，默认领队为**樱**，也可使用营地所选最多三人编队。
* **事件、行商与本局存档**：10 个可交互事件与隐秘之地、春日行商三页交易与刷新、战败续行机制；本局进度持久化于 `user://spring_run.json`，恢复不重抽。
* **行商重铸**　进入「服务」页可查看最多三组以旧换新的方案。每店限重铸一次，点对应行的「重铸」即按标价成交。橙色提醒已有连携或属性的损失。候选会优先尝试升阶，若后续同档选项能在保住原连携的同时激活新档位，会尽量提供这样的选择。疗养另计。
* **首领与双结局**　依次击败春、夏、秋的首领并确认结算，携带队伍和构筑前往下一季。击败冬之境首领时，若未集齐四时花露，本局止于冬末。集齐四味则进入终焉之境，击败最终首领后达成第二个结局。

### 3. 教学遗迹（3 关快速上手）
* 由主控角色**瑟弗林**引导完成三课教学（`蓄力规避` → `射线走位` → `多敌混编`），用于快速掌握移动、位移击退、视线与敌方充能节奏。

---

## 核心战斗与视觉系统

### 1. 2.5D 等距战场与清晰预告体系
* **四对角旋转视角**：8×8 立体石板棋盘，按 **`Q / E`** 90° 旋转 4 个机位，点击坐标、立绘 4 向朝向与攻击预告同步旋转。
* **高辨识度分色预告**：
  * **翡翠绿**＝可移动提示（安全格绿边、危险格绿点）；**银白虚线箭头**＝敌方移动/冲锋路径；
  * **正红**＝近战/蓄力/突袭区；**宝蓝**＝远程狙击/锁命区；**品紫**＝法术脉冲区。
* **悬停聚焦 & 零遮挡受击明细**：
  * 每格保留一个主填色与边框，重叠攻击用彩色短角标表示；悬停敌人或危险格时显示对应瞄准连线，无关危险格仍可见；
  * 数值标签仅显示在当前角色脚下和悬停格，**左下角主角血条正上方**展开受击汇总与逐条招式明细（含 `[致死!]` 提示）；危险格上的绿点仍表示可移动，金色短角表示技能选区；
  * 敌人头顶标出出手顺序 `①②③`，敌方回合逐怪高亮并飘出招式名。

### 2. 紧迫 `3 AP` 博弈与战术机制
* **AP 联动敌方技能充能**：每回合 `3 AP`；玩家每消耗 `1 AP`，存活敌人的技能充能条实时 `+1`，满 `3/3` 释放招牌技。
* **高交互敌方 AI 与阵型**：支持远程 8 向风筝与掩体探头、近战协同防卡位与拦路截击，多怪自动组成 **雁行护射阵 / 鹤翼合围阵 / 天罗火网阵**。
* **强敌深度博弈机制**：
  * **近战容忍反击**：精英与 Boss 同一回合连续承受 `2` 次近战攻击会立刻触发反击（远程不累计、回合结束清空），`1/2` 时头顶与瞄准均高亮预警；
  * **Boss 重甲、破甲与二阶段**：Boss 拥有 2 层重甲（重击/大招/拆毁结界/破甲爆弹可碎甲并进入易伤）、50% 血量进入狂暴并召唤护卫、第 2 回合起具备双动连击；击杀敌方单位返还 `+1 AP`（每回合最多 2 次）；
  * **可击破春之结界**：千枝神将两侧的结界节点可直接被攻击技能选中与击破，每拆毁 1 座永久降低 Boss 80 防御并碎 1 层重甲。

### 3. 双角色与遗迹宝箱肉鸽循环
* **樱（未尽之春主控）**：`穿花` / `流风`（直线 2 格突进打断蓄势） / `落英`（3×2 三段扇面） / `无尽芳华`（十字四段斩），通过被动「花信」积攒剑意触发「极意」强化与残香追击。
* **瑟弗林（教学遗迹主控）**：`誓刃`（击退 1 格并平移敌方攻击区、撞墙/撞怪附加真伤） / `裁决印记`（1–4 格直线/斜线易伤） / `誓盾庇护`（护盾 + 守誓层数） / `绝对裁决`（八方向重击击退）。
* **德斯特·李**：黑焰射击、黑雨、焚城指令与白昼终焉，通过引燃和死亡余烬触发连锁；营地可查看技能并编入春之境队伍。
* **编队与章节**：保存三套最多三人的编队；春之境章节页提供只读藏品/遗物/敌人图鉴与剧情回顾。教学保持固定阵容，永久发现、解锁与正式成长仍待实现。
* **对称遗迹宝箱与装备背包（`[B]`）**：宝箱保护至通关自动收入背包；若被怪拆毁，怪物会直接穿戴或使用其中物品（击败后仅掉落武器/护甲）。宝箱按当前上阵角色自动过滤专属技能铭文，不会开出其他角色的技能，也不会重复掉落同一铭文。

---

## 快速开始与桌面操作

### 运行项目（Windows / macOS / Linux）
1. 安装 **Godot 4.7.2 Standard**（无需 `.NET` 版本）。
2. 克隆仓库或[下载 `main` 分支 ZIP](https://github.com/qingxu443-dev/echo-game/archive/refs/heads/main.zip) 并解压。
3. 在 Godot 项目管理器导入 `project.godot`，等待首次资源扫描完成后按 **`F5`** 运行。

### 战斗快捷键
| 操作 | 输入方式 |
| :--- | :--- |
| **移动** | 左键点击高亮绿色格子（单次最多 2 格） |
| **施放技能** | 点击底部技能槽或按数字键 `1–4`，再点击合法目标；樱的落英可点空地 |
| **旋转镜头** | `Q`（逆时针） / `E`（顺时针） |
| **装备与背包** | `B` 键开关（随时穿卸装备、激活铭文或使用补给道具） |
| **取消选择 / 暂停** | 鼠标右键取消选择；`Esc` 打开暂停菜单 |
| **结束回合** | 点击右下角「结束回合」、`Enter` 或 `Space` |

---

## 打包 Windows 试玩包

仓库已内置 Windows Desktop 导出预设（单文件内嵌资源 exe，排除测试、素材源图、工具与文档）。Windows 工程交接使用以下入口，自动导入、全量回归、导出、包体检查与 exe 无界面启动：

```powershell
python tools/fetch_windows_template.py
./tools/build_windows.ps1 -Godot 'C:/Godot/Godot_v4.7.2-stable_win64_console.exe'
```

产物在 `build/windows/`，含 ZIP、exe、来源提交/校验值、资源清单、日志和测试者说明。构建复现与待人工验收表见 [Windows 交接](docs/delivery/WINDOWS_DELIVERY.md)，初次运行见 [测试说明](docs/delivery/TESTER_WINDOWS_0.1.md)。Windows 实机验收交由人工，Android 暂缓。`build/` 为本地产物目录，不入库。

---

## 自动化测试与工程守卫

关卡法则的可运行工程样板见 `scenes/examples/anomaly_demo.tscn`（编辑器 F6）：单场覆写 K/AP，普通教学路线不变。支持范围与尚未实现的预告语义见 [关卡法则覆写](docs/engineering/decisions/ENCOUNTER_LAW_OVERRIDES.md)。

基线是**覆盖下限**，由 [`tests/framework/baseline.json`](tests/framework/baseline.json) 单独声明；当前套件数与断言数以运行输出为准，逐套件明细见 [`docs/engineering/quality/BASELINE.md`](docs/engineering/quality/BASELINE.md)。新增测试不需要改任何共享文档。

```bash
# macOS / Linux / Git Bash
tests/run_all.sh

# Windows（cmd 或 PowerShell）
tests\run_all.bat
.\tests\run_all.ps1 -Godot "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
```

入口会把引擎的 `user://` 指到临时目录再启动：套件假设配置是空的，直接读你机器上的存档（残片、编队、未完成旅程）会让几十条数值断言偏移——本地红、CI 绿，红得像是自己刚改坏了。

模块行数变动时可用 `--fix` 原地同步 `docs/engineering/architecture/ARCHITECTURE.md`：

```bash
tests/run_all.sh --fix      # PowerShell: .\tests\run_all.ps1 -Fix
```

正常通过示例（退出码 `0`）：

```text
suites=<实际套件数> assertions=<实际断言数> failures=0 broken=0
doc-numbers: ok (floor <下限>)
doc-suites: ok (floor <下限>)
count-copies: ok (pointers only)
module-sizes: ok (no copied line counts; module-lines enforces the limit)
module-lines: ok (limit 600)
table-shape: ok
field-readers: ok
contracts: ok
doc-links: ok
doc-index: ok
```

---

## 文档导航

实机缺陷定位与回归结果见 [实机修复记录](docs/engineering/quality/PLAYTEST_FIXES_2026-11-27.md)。

`docs/` 按用途分为 `design/`（世界观 / 规则 / 角色 / 内容 / 美术）、`engineering/`（架构 / 质量 / 决策）、`planning/`（状态 / 任务）、`delivery/`（验收）与 `archive/`（只读历史）。完整目录说明与逐篇摘要见 [`docs/README.md`](docs/README.md)。

| 分组 | 文档 |
| :--- | :--- |
| **世界观与美术** | [`ECHO_WORLD_OVERVIEW_1.0`](docs/design/world/ECHO_WORLD_OVERVIEW_1.0_zh-CN.md)、[`ECHO_OPENING_PROLOGUE_1.0`](docs/design/world/ECHO_OPENING_PROLOGUE_1.0_zh-CN.md)、[`ECHO_VISUAL_ART_DIRECTION_1.1`](docs/design/art/ECHO_VISUAL_ART_DIRECTION_1.1_zh-CN.md) |
| **机制与法则** | [`ECHO_SYSTEM_LAWS_v1.0`](docs/design/systems/ECHO_SYSTEM_LAWS_v1.0_zh-CN.md)、[`CORE_COMBAT_RULES_v0.1`](docs/design/systems/CORE_COMBAT_RULES_v0.1_zh-CN.md)、[`BATTLE_EVENT_TIMELINE_v0.1`](docs/design/systems/BATTLE_EVENT_TIMELINE_v0.1_zh-CN.md)、[`ENEMY_AI_AND_TELEGRAPH_v0.1`](docs/design/systems/ENEMY_AI_AND_TELEGRAPH_v0.1_zh-CN.md)、[`残片系统与通讯终端`](docs/design/systems/FRAGMENT_SYSTEM_AND_COMMUNICATIONS_TERMINAL_v0.1_zh-CN.md)、[`藏品数值基准`](docs/design/echo-collectible-numerical-balance-v1.md) |
| **角色与数值** | [`OATHKEEPER_V2_DESIGN_SPEC_v1.0`](docs/design/characters/OATHKEEPER_V2_DESIGN_SPEC_v1.0_zh-CN.md)、[`数值基准（历史 v0.3.2）`](docs/design/systems/ECHO_COMBAT_SYSTEM_AND_CHARACTER_NUMERICAL_PLAN_v0.3.2_zh-CN.md)、[`skill_design_principles`](docs/design/systems/skill_design_principles_zh-CN.md)、[`battle_status_system`](docs/design/systems/battle_status_system_zh-CN.md) |
| **赛季内容** | [`未尽之春设计汇总`](docs/design/content/ECHO_SPRING_THAT_NEVER_FINISHED_DESIGN_SUMMARY_2026-11-26.md)、[`四季藏品扩充规划`](docs/design/echo-world-collectible-expansion.md)、[`春之境 100 件藏品清单`](docs/design/spring-100-collectibles.md)、[`夏之境完整更新预案`](docs/design/realms/SUMMER_REALM_PLAN.md)、[`夏之境普通敌人设计`](docs/design/realms/SUMMER_ENEMY_ROSTER.md)、[`夏之境普通遭遇战术审查`](docs/design/realms/SUMMER_ENCOUNTER_REVIEW.md)、[`夏之境精英与 Boss 完整规格`](docs/design/realms/SUMMER_ELITE_BOSS_SPEC.md) |
| **工程与基线** | [`ARCHITECTURE`](docs/engineering/architecture/ARCHITECTURE.md)、[`COLLECTIBLE_COMPATIBILITY_QA`](docs/engineering/architecture/COLLECTIBLE_COMPATIBILITY_QA.md)、[`BASELINE`](docs/engineering/quality/BASELINE.md)、[`DECISIONS_AND_OPEN_QUESTIONS`](docs/engineering/decisions/DECISIONS_AND_OPEN_QUESTIONS.md) |
| **计划与交付** | [`PROJECT_STATUS`](docs/planning/PROJECT_STATUS.md)、[`TASK_PLAN`](docs/planning/TASK_PLAN.md)、[`TESTER_WINDOWS_0.1`](docs/delivery/TESTER_WINDOWS_0.1.md)、[`WINDOWS_DELIVERY`](docs/delivery/WINDOWS_DELIVERY.md) |
| **历史归档** | [`README_LEGACY`](docs/archive/README_LEGACY.md)、[`sevrin_skill_kit`](docs/archive/sevrin_skill_kit_zh-CN.md)、[`GODOT_ENGINE_VALIDATION`](docs/archive/GODOT_ENGINE_VALIDATION_zh-CN.md) |

## 仓库结构

[春之境通关收尾](docs/engineering/quality/SPRING_OUTRO_2026-11-29.md)记录了早期单季版本的过场与存档问题。当前主线开放范围见上方赛季模式说明。

最近界面修复：[HUD 控件遮挡与缩放命中检查](docs/engineering/quality/HUD_LAYOUT_2026-11-29.md)，含藏品/暂停分栏、侧栏/弹层占位与原生截图。

最近存档专项：[2026-11-29 存档审计与暂停保存修复](docs/engineering/quality/SAVE_AUDIT_2026-11-29.md)，含持久化关系、邮箱旧快照编辑与配置原子保存的跟进、回归与尚存边界。测试规模以 [工程基线](docs/engineering/quality/BASELINE.md) 和机器下限为准。

```text
├── assets/              # 2.5D 角色与怪物立绘、大头头像、大厅背景与 UI 图标
├── data/
│   ├── characters/      # 可玩角色档案（sevrin / sakura）
│   ├── enemies/         # 敌人与 Boss 档案（.tres）
│   ├── levels/          # 教学关卡配置（.tres）
│   └── loot/            # 武器、护甲、道具与角色铭文配置（.tres）
├── docs/                # design / engineering / planning / delivery / archive
├── scenes/              # 主菜单、工坊大厅、春之境地图与战斗场景
├── scripts/
│   ├── actors/          # 战斗单位与状态模型
│   ├── battle/          # 战斗规则、技能、AI 意图、战术博弈与掉落系统
│   ├── meta/            # 黄昏补给商行残晶存档与局外配置
│   ├── spring/          # 未尽之春地图、事件、行商、遭遇与本局存档
│   └── ui/              # 2.5D 棋盘视图、预告层、HUD、商店与大厅界面
└── tests/               # 自动化测试套件与文档/规范守卫
```
