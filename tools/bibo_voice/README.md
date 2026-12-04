# ECHO Bibo Voice — 完整使用手册（面向协作者 & AI Agent）

`tools/bibo_voice/` 是《Echo》仓库内的独立角色拟声语音工具：
- **零外部依赖**：纯 Python 3 标准库，免安装，跨平台（Windows / macOS / Linux），位于 `tools/`（`.gdignore`）不介入游戏运行时。
- **Web 与 CLI 100% 能力对等**：人类协作者可用 `studio.py` 浏览器工坊试听并**上下左右二维拖拽**圆球调音高与时间位置；**任何 AI Agent 无需打开界面，通过 `cli.py` 即可调用全部功能**（查声线、增删改声线、规划声线谱、单字音高与时间微调、`-` 时间休止格、倍速、单句/批量出音、导出短切片包、确定性自检）。
- **声学原理与致谢**：DSP 链路（PolyBLEP 锯齿波 + 双 SVF 带通滤波器 + 字哈希选音高口型 + 标点语气规则 + `tanh` 软限幅）参考并适配自 [hakihakii/bibibobo](https://github.com/hakihakii/bibibobo)（MIT License）。固定输出 **44.1 kHz / 16-bit PCM / Mono WAV**，字节级确定性可复现。上游 MIT 许可全文与版权声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## 一、AI Agent 快速决策表

| 任务场景 | 推荐命令 |
|---|---|
| 1. 查看现有声线、情绪、5 种口型 | `python tools/bibo_voice/cli.py list-voices --json` |
| 2. 查看某声线全部参数 | `python tools/bibo_voice/cli.py show-voice --voice guide` |
| 3. **预览逐字声线谱与时间轴**（不写 WAV） | `python tools/bibo_voice/cli.py plan --voice guide --text "点击--移动一格！" --json` |
| 4. 生成单句 WAV（+ 时间轴声线谱 JSON） | `python tools/bibo_voice/cli.py speak --voice guide --mood encourage --speed 1.1 --text "台词" --out out.wav --score-out out.score.json --json` |
| 5. **批量生成整套教学/剧情台词** | `python tools/bibo_voice/cli.py batch --input script.json --out-dir out_dir --with-scores --json` |
| 6. **创建/更新可复用角色声线** | `python tools/bibo_voice/cli.py save-voice --voice new_id --from guide --name "角色名" --tag "特点" --scale "64,67,69,71,74" --formant 1.05 --chirp 0.8 --json` |
| 7. 删除自定义声线 | `python tools/bibo_voice/cli.py delete-voice --voice new_id --json` |
| 8. 导出 5 个短口型 WAV 切片（实时打字机） | `python tools/bibo_voice/cli.py export-bank --voice guide --out-dir bank_dir --json` |
| 9. 提交前完整自检 | `python tools/bibo_voice/cli.py verify` |
| 10. 人类试听与二维拖拽声线谱工坊 | `python tools/bibo_voice/studio.py` |

> **Windows / Shell 防坑提示**：台词或 `--overrides` 含引号/长中文时，优先用 `--text-file <utf8.txt>`、`--overrides <file.json>` 或 `batch --input <script.json>`。临时试听产物输出到 `.godot/` 或系统临时目录。

---

## 二、文本解析、`-` 时间分隔符与语气规则

1. **发声单位**：
   - 每个汉字（`\u4e00-\u9fff`）发 **1 声**；连续英文/数字串（`[A-Za-z_/.0-9]+`）合并发 **1 声**。
   - 同一字/词通过确定性哈希固定映射到同一 MIDI 音阶位和同一口型（`v0..v4`）。
2. **`-` 时间分隔符（精准拍子休止格）**：
   - 每个 `-`（或全角 `－`）代表 **空 1 格时间（`= step`，随 `--speed` 倍速等比缩放）**，在声线谱中对应一个 `kind: "rest"` 格子。
   - 例如：`你---好` 在「你」和「好」之间精准间隔 3 格；`1---11--- -- 11` 可精确打出节拍或朗诵顿挫；单个空格提供半格（`0.5 * step`）轻呼吸。
3. **标点自动切句与驱动语气**：
   - 切句标点：`？ ? ！ ! 。 . ， , 、 ； ; … \n`，句间插入 `gap / speed` 秒停顿。
   - `？`/`?` 结尾：尾字延长 `+0.1/speed` 秒并上滑 `+5` 半音；
   - 含 `！`/`!`：整句抬高 `+3` 半音，尾字延长 `+0.1/speed` 秒；
   - `……`/`...`/`…` 结尾：整句压低 `-3` 半音，尾字延长 `+0.1/speed` 秒并下滑 `-4` 半音；
   - 陈述句：尾字按角色 `fall` 自然下落。

---

## 三、全量参数手册（Web 与 CLI 100% 对应）

| JSON 字段 | CLI 参数 | 范围 / 类型 | 默认示例 | 听感作用 |
|---|---|---|---|---|
| `scale` | `--scale` | MIDI 数组 (`36..96`) | `[71,74,76,79,81]` | 音阶池（决定音域与调式气质） |
| `midi_shift` | `--midi-shift` | `-12 .. +12` | `0.0` | 整体移调半音数（`save-voice` 自动折入 `scale`） |
| `formant` | `--formant` | `0.70 .. 1.55` | `1.16` | 共振峰倍率（>1.15 清亮软萌，0.8~0.95 低沉醇厚） |
| `chirp` | `--chirp` | `0.0 .. 3.5` | `1.1` | 字头 33ms 指数小滑音（半音，越大越“哔啵”） |
| `fall` | `--fall` | `-5.0 .. +3.0` | `-0.8` | 陈述句尾字滑音（半音） |
| `step` | `--step` | `0.08 .. 0.24` (s) | `0.135` | 基础每字/每 `-` 格时长秒数 |
| `max_dur` | `--max-dur` | `0.07 .. 0.26` (s) | `0.14` | 单音节最长时长秒数 |
| `hold` | `--hold` | `0.30 .. 1.00` | `0.80` | 音节占 `step` 比例（低=颗粒感，高=圆润连贯） |
| `gap` | `--gap` | `0.08 .. 0.45` (s) | `0.22` | 标点切句间换气停顿秒数 |
| `gain` | `--gain` | `0.08 .. 0.30` | `0.16` | 限幅前音量增益 |
| `q1` / `q2` | `--q1` / `--q2` | `1.5 .. 8.0` | `4.0` / `5.0` | 双 SVF 带通滤波器 Q 值 |
| `vibrato_depth` | `--vibrato-depth` | `0.0 .. 0.04` | `0.012` | 颤音幅度比例 |
| `vibrato_hz` | `--vibrato-hz` | `2.0 .. 10.0` | `6.0` | 颤音速率 (Hz) |
| `drive` | `--drive` | `1.2 .. 3.6` | `2.4` | `tanh` 软限幅饱和度 |
| *(运行)* | `--speed` | `0.40 .. 2.50` | `1.0` | **倍速**（等比缩放 `step` / `max_dur` / `gap` / `-` 格，不变调） |
| *(运行)* | `--mood` | 枚举 | `neutral` | `neutral` / `encourage` / `happy` / `serious` / `sad` |
| *(运行)* | `--seed` | 整数 | `0` | 可选哈希偏移 |

### 5 种内建口型（`vowel: 0..4`）
`0`: a 开口 (800/1200Hz) · `1`: e/i 清亮 (400/2200Hz) · `2`: o/u 圆润 (350/800Hz) · `3`: e 中亮 (600/1700Hz) · `4`: i 尖亮 (300/2600Hz)

---

## 四、给「没有耳朵的 AI」的捏声线参考表

| 角色气质 | 推荐 `scale` (MIDI) | `formant` | `chirp` | `fall` | `step` |
|---|---|---|---|---|---|
| 温柔教学向导 (`guide`) | `[71, 74, 76, 79, 81]` | `1.16` | `1.1` | `-0.8` | `0.135` |
| 活泼少女 / 樱 (`sakura`) | `[76, 79, 81, 83, 84]` | `1.24` | `1.45` | `0.0` | `0.13` |
| 元气吉祥物 / 精灵 (`echo_sprite`) | `[79, 81, 83, 86, 88]` | `1.32` | `1.8` | `+0.5` | `0.115` |
| 沉稳男声 / 瑟弗林 (`sevrin`) | `[62, 64, 67, 69]` | `0.90` | `0.0` | `-2.0` | `0.16` |
| 冷冽干脆 / 戴斯特·李 (`dest_lee`) | `[64, 67, 69, 71, 74]` | `0.98` | `0.45` | `-1.5` | `0.135` |
| 厚重长者 / 遗迹守卫 | `[52, 55, 57, 59, 62]` | `0.78` | `0.0` | `-2.5` | `0.18` |
| 神秘 Boss / 诡谲回声 | `[58, 61, 63, 66, 68]` | `0.88` | `0.2` | `-3.0` | `0.17` |

---

## 五、JSON 数据结构契约

### 1. 单字音高与时间微调 `--overrides`
先用 `plan --json` 查看每个字的 `index` 和默认 `start_ms` / `midi`，再按需覆盖：
```json
{
  "0": {"midi": 81, "vowel": 0, "glide": 1.5, "dur": 0.16, "start_ms": 20.0},
  "5": {"midi": 86, "offset_ms": 120.0}
}
```
支持字段（均可选）：`midi` (`36..96`)、`vowel` (`0..4`)、`glide` (`-12..+12`)、`dur` (`0.04..0.6` 秒)、`start_ms`（绝对发声时刻毫秒）、`offset_ms`（相对默认时刻偏移毫秒）。

### 2. 批量台词脚本（`batch --input <file.json>`）
见 [examples/tutorial_lines.json](examples/tutorial_lines.json)。运行 `batch --with-scores` 会产出 `<id>.wav`、`<id>.score.json` 与总索引 `manifest.json`。

## 游戏内教学拟声

正式教学使用 [tutorial_lines.json](tutorial_lines.json) 的五句。运行 `python tools/bibo_voice/export_tutorial.py`，复用 `batch` 渲染并更新 `assets/audio/tutorial/` 中的 WAV 与 Godot 语音库。每条记录保留稳定 ID、声线和字幕，字幕直接来自生成音频所用的文本。战斗教学依据当前步骤播放，动作推进时替换上一句。暂停页的「教学拟声音量」可独立静音，F1 隐藏或回听当前引导。
