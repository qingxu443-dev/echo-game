# ECHO｜冬之境分阶段更新规划与设计基线

**文档版本：** 1.0  
**整理日期：** 2026-12-13  
**适用范围：** 冬之境（`winter`）内容更新、冰棱地形与冬凛律令、四时花露终章准入及零冲突兼容门槛。

---

## 1. 目标与边界

### 1.1 核心目标
- **【已确认】** 冬之境是承接秋之境的第四季节区域，采用 8 层紧凑分层节点骨架（1 商店、2 休整、1–2 精英、1 最终首领，隐藏层 `[1, 3, 4]`），是四季里最短、单战压迫最强的一程。
- **【已确认】** 核心主题为 **「凛冬守望、冰棱碎护与长夜余温」**：强调护盾存续、冰棱双刃地形互动、打断反制与进终焉之境前的最终整备。
- **【已确认】** 击败冬之境首领后依据四时花露（春露、夏辉、秋实、冬霜）分流双结局：
  - 未集齐四露：以 `"winter_cleared"`（**结局一 · 止步冬末**）收束，不进入终焉之境。
  - 集齐四露：解锁并直接踏入第五区域 **「终焉之境」**（`finale`）。

### 1.2 零冲突硬约束
- **不改春/夏/秋内容与种子**：`SpringEncounterCatalog`、`SpringEventData`、`SummerEventData`、`AutumnEventData` 及春/夏/秋藏品池保持只读。
- **藏品按区域隔离**：冬季藏品统一声明 `"region": "winter"`，不混入春/夏/秋掉落与商店池。
- **旧档向后兼容**：保留 `"cleared"`、`"summer_cleared"`、`"autumn_cleared"` 收尾兼容路径。
- **占位美术合规**：新增敌人与藏品均配备满足 `test_art_assets.gd` 透明裁切与分级体量规范的独立矢量 `.svg`。

---

## 2. 实施模块构成

| 模块 | 内容 |
|---|---|
| **战场律令与地形** | `HazardField.KIND_ICE_SHARD`（`ice_shard` 冰棱双刃碎冰互动）与 `RealmBattleRules` `冬凛律`（持盾过回合下次直伤 +12%，碎冰获 60 护盾） |
| **普通敌人与遭遇** | `winter_frost_lancer` / `winter_snow_owl` / `winter_glacier_guard` / `winter_rime_wisp` 与 `W001`–`W009` 9 场独立遭遇 |
| **事件与专属藏品** | `winter_event_data.gd`（8 常规 + 2 保底特色事件 + 跨区终段回响）与 9 件冬境专属藏品 |
| **精英与三候首领** | `E-W001`–`E-W006` 6 场精英遭遇与 `boss_winter_glacier_warden` / `boss_winter_white_eclipse` / `boss_winter_silent_hearth` 三候三阶段首领 |
