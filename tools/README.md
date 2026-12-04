# 工具环境与复现

## 内容草稿工具

导入工程后可运行 `Godot --headless --path . --script res://tools/content_draft_workbench.gd -- template-encounter` 输出当前自定义关卡格式的示例。将输出的 JSON 保存为草稿，再用 `check-encounter <文件>` 校验。移除 `--headless` 并使用 `play-encounter <文件>` 直接进入现有自定义战斗，使用独立的暂停和草稿路径。

`template-event [目录 ID]` 输出已登记的通用事件示例，默认是受困的商队。用 `check-event <文件>` 检查结构、条件、效果和目录 ID，或用 `probe-event <文件> <选项下标> <种子> [事件 ID]` 在内存中的旅程预演。提供计划登记的事件 ID 可复现该 ID 下的随机结果。预演使用实际事件结算，输出效果日志和资源变化。

用 `check-directory <目录>` 批量检查该目录下的 `*.encounter.json` 和 `*.event.json`，错误会标出文件及事件选项。草稿需要通过项目的内容注册流程才会进入正式池。登记后的目录和素材由全量套件继续检查。

## 新手引导和构筑回顾

遗迹教学和春之境地图支持 F1 隐藏或重新显示当前引导。在春之境首回合有可用替补时提示主动轮换，完成真实换人后切换到下一步。残片中心的推荐会比较当前与推荐的残片属性，按所选方向的实际评分贡献排序。立即显示的战后界面列出队员生命伤害与主要藏品触发，暂停恢复会保留本场数据。

## 本地试玩记录与固定种子

使用 `Godot --path . -- --echo-playtest --echo-build=<提交或构建编号>` 启动后，试玩记录会写入 Godot 用户目录的 `playtests/`。不加 `--echo-playtest` 时默认关闭。每进程一个 JSONL 文件，数据留在本机。命令行可加 `--echo-seed=20261203`，它只影响由游戏正常流程发起的新探索。需要从空档开始比较时，请使用独立测试用户目录。

加上 `--echo-performance` 后，同一份记录会附带显示设置、按场景与遭遇分组的帧间隔、通过场景切换接口进入场景的加载耗时，以及 Godot 报告的静态内存样本。用同一个 `summarize_playtest.py` 输出中位值、P95、最大值和样本量。请在要验收的 Windows 设备上正常打开窗口，依次经过教学、地图、Boss 和持续长局。报告中的 `backend` 可区分无界面测试，静态内存仅代表引擎报告的样本，进程内存仍以系统工具记录为准。

`python tools/summarize_playtest.py <记录.jsonl> [其他记录.jsonl]` 输出 AP 支出、轮换、倒地、藏品触发、分层时间和资源变动。AP 是实际扣除总量，包含后来可能返还的支出。资源变动是相邻成功检查点之间的净差。时间以本进程观察段计，包含停留时间，暂停或重启恢复后按新观察段记录。种子以字符串保存以保留完整整数精度。

导入资源后可执行 `Godot --headless --path . --script res://tools/inspect_run_seed.gd -- 20261203 spring` 检查节点、连线和内容分配。该工具不写游戏存档。相同地图与内容版本下可比较同一种子的地图，本工具不重放战斗或玩家动作。

`Godot --headless --path . --script res://tools/seed_challenge.gd -- export 20261204 hard sakura,sevrin` 导出春之境挑战码。难度可选 `normal` 或 `hard`，省略队伍则使用当前有效编队。挑战码按队伍顺序记录已装备残片的尺寸与属性组合，不携带本地残片实例 ID。

`Godot --headless --path . --script res://tools/seed_challenge.gd -- preview <挑战码>` 校验格式、目录 ID、槽位容量和版本，并输出开局地图的节点、槽位、内容、连线和队伍构筑。当前开局重建结果还须与码内指纹一致。这是只读工程入口，正式游戏挑战仍待数值封版及进度隔离接入。

Windows 工程包使用 `python tools/fetch_windows_template.py` 获取经版本与 SHA-256 核对的官方 release 模板，再执行 `./tools/build_windows.ps1 -Godot <Godot-console.exe>`。构建器包含全量回归、导出、实际 PCK 内容与 exe 启动检查，生成附日志和校验值的 ZIP；完整复现与人工验收边界见 [WINDOWS_DELIVERY](../docs/delivery/WINDOWS_DELIVERY.md)。构建工具不依赖素材处理的第三方 Python 包。

游戏运行不依赖 Python。Godot 使用仓库标注的 4.7.2 Standard，正式玩法参数来自 `data/*.tres` 与类型化技能目录；技能栏完整说明直接读取 SkillDefinition，短提示由射程、形状和段数生成，不再维护第二份招式数字表。修改自然语言说明仍须与所属目录字段一同审阅。

素材处理环境验证于 Windows / CPython 3.14.4。三个直接依赖精确固定在 `requirements.txt`；OpenCV 只使用无 GUI 的 headless 包，与 [官方 PyPI 包说明](https://pypi.org/project/opencv-python-headless/) 一致。

```powershell
python -m venv .godot/sprite-venv
.godot/sprite-venv/Scripts/python.exe -m pip install --only-binary=:all: -r tools/requirements.txt
.godot/sprite-venv/Scripts/python.exe tools/verify_sprite_pipeline.py
```

验证器将现有瑟弗林原图复制到项目缓存中的独立目录，调用真实命令行两次，检查立绘透明通道、归一高度、头像尺寸及两次 PNG SHA-256 相等；不会覆写已入库素材。退出时只清理本次创建并核对过的缓存子目录。

处理新素材可显式指定输入输出；不提供参数时保留原有批处理行为：

```powershell
.godot/sprite-venv/Scripts/python.exe tools/process_sprites.py --input .godot/my-raw --output .godot/my-processed
```

`generate_pause_audio.py` 使用 Python 标准库生成现有音效，不需要额外第三方包。角色拟声语音与声线谱工具见 [tools/bibo_voice/README.md](bibo_voice/README.md)（AI 协作者速查见 [tools/bibo_voice/SKILL.md](bibo_voice/SKILL.md)；纯标准库，CLI 100% 开放声线管理、声线谱规划、单句/批量出音、倍速与切片导出，另附浏览器声线谱工坊，运行 `python tools/bibo_voice/cli.py verify` 自检）。检查、构建工具的日志和生成物放入 `.godot` 或 `build`，不混入源码提交。

Godot 在 Windows 上生成的 `.import` 元数据同样使用 LF，仓库以 `.gitattributes` 显式固定，避免新检出在导入后因 CRLF/LF 转换产生假脏文件。该规则只统一行尾，不改导入参数或素材内容。

本批透明图片不经过去白底流程。`prepare_generated_art.gd` 用 Godot 自带 Image 保留原 alpha，处理 `assets/actors/raw/spring-generated/` 与 `assets/items/raw/`，生成棋盘立绘、对应头像和物品图标；已存在目标默认保留。运行 `godot --headless --path . --script res://tools/prepare_generated_art.gd -- --verify` 会从源图重新计算并逐像素比对已有输出，不覆写文件。素材清单、风格参照和剩余视觉工作见 [素材补齐记录](../docs/design/art/ASSET_COMPLETION_2026-11-29.md)。
