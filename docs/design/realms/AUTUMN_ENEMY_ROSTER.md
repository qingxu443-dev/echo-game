# ECHO｜秋之境普通敌人名册与遭遇基线（Phase 1）

**文档版本：** 1.0  
**整理日期：** 2026-12-12  
**状态：** Phase 1 已定稿并接入代码与回归测试（数值为初版平衡基线，待人工整局校准）。

---

## 1. 四种秋季普通敌人原型

| 原型 ID | 名称 | 棋盘字标 | HP / ATK / DEF / MRES | 移动 | 动作列表 | 战术定位与反制 |
|---|---|---|---:|---:|---|---|
| `autumn_reaper` | 霜镰收割者 | 镰 | 1900 / 1080 / 260 / 200 | 2 | `frost_reap`, `basic_melee`, `pursuit` | 正交三格蓄势斩击（`1.25×` 物理，**可被打断**）；通过击退/流风打断蓄势或撤出三格红区反制 |
| `autumn_gale_owl` | 落风鸮 | 鸮 | 1650 / 960 / 210 / 240 | 2 | `gale_feather`, `light_shot`, `pursuit` | 远程 2–6 格直线风矢（`1.05×` 物理，命中目标格及其身后 1 格形成 2 格风道）；横向移出直线轴即可躲避 |
| `autumn_husk_warden` | 枯壳守卫 | 壳 | 2300 / 860 / 480 / 230 | 1 | `husk_aegis`, `basic_melee`, `pursuit` | 前排缓行护卫：优先为 2 格内最脆弱的无盾普通同伴套 `360` 护盾，无合适同伴时为自身套 `12%` 最大生命护盾 |
| `autumn_frost_moth` | 霜尘蛾 | 蛾 | 1750 / 920 / 220 / 380 | 2 | `frost_dust`, `echo_bolt`, `pursuit` | 远程 2–5 格法术三格散射（`0.85×` 法术），并在命中格留下持续 1 回合的**霜痕**地格（`0.20×` 法术） |

---

## 2. 九场秋季普通遭遇（`A001`–`A009`）

全部替换为纯秋之境普通敌人，不复用春/夏敌人，沿用 `RealmContent.AUTUMN_BANDS` 难度带（`简单` / `普通` / `较高`）：

| ID | 名称 | 难度 | 阵容 |
|---|---|---|---|
| `A001` | 初霜 | 简单 | `autumn_reaper`, `autumn_husk_warden` |
| `A002` | 霜叶行者 | 普通 | `autumn_reaper`, `autumn_reaper`, `autumn_gale_owl` |
| `A003` | 枯枝哨卫 | 普通 | `autumn_husk_warden`, `autumn_gale_owl`, `autumn_frost_moth` |
| `A004` | 落果之阵 | 普通 | `autumn_frost_moth`, `autumn_reaper`, `autumn_husk_warden` |
| `A005` | 晚照猎队 | 普通 | `autumn_gale_owl`, `autumn_gale_owl`, `autumn_reaper` |
| `A006` | 秋实守卫 | 较高 | `autumn_husk_warden`, `autumn_husk_warden`, `autumn_frost_moth` |
| `A007` | 霜刃巡行 | 较高 | `autumn_reaper`, `autumn_reaper`, `autumn_gale_owl`, `autumn_frost_moth` |
| `A008` | 霜尘低语 | 较高 | `autumn_frost_moth`, `autumn_frost_moth`, `autumn_husk_warden`, `autumn_gale_owl` |
| `A009` | 满山红叶 | 较高 | `autumn_reaper`, `autumn_gale_owl`, `autumn_husk_warden`, `autumn_frost_moth` |
