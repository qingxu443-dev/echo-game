# ECHO｜冬之境普通敌人原型与遭遇基线

**文档版本：** 1.0  
**整理日期：** 2026-12-13  

---

## 1. 四种冬之境普通敌人

| 原型 ID | 中文名 | 生命 | 攻击 | 物防 | 魔抗 | 移动 | 核心技能 | 战术定位与反制 |
|---|---|---:|---:|---:|---:|---:|---|---|
| `winter_frost_lancer` | 霜枪哨兵 | 2100 | 1120 | 300 | 220 | 2 | `frost_lance`（凛枪突刺） | 正交直线 2 格突刺并留冰棱，蓄势可被击退/控制打断 |
| `winter_snow_owl` | 雪鸮猎手 | 1820 | 1060 | 230 | 290 | 2 | `snow_bolt`（寒羽狙射） | 远程视线两格寒矢点射，后排远程压制 |
| `winter_glacier_guard` | 冰川重卫 | 2550 | 900 | 520 | 280 | 1 | `glacier_bulwark`（冰壁守阵） | 优先为 2 格内无盾普通友军套 420 护盾，否则自套 14% 最大生命护盾 |
| `winter_rime_wisp` | 寒灯灵 | 1760 | 1020 | 210 | 420 | 1 | `rime_lantern_burst`（寒灯落霜） | 远程三格横带法术爆发并铺设 1 回合 `ice_shard`（冰棱） |

---

## 2. 冬之境常规遭遇池（`W001`–`W009`）

| 遭遇 ID | 名称 | 难度带 | 阵容编组 |
|---|---|---|---|
| `W001` | 初雪 | 简单 | `winter_frost_lancer`, `winter_glacier_guard` |
| `W002` | 冻土哨兵 | 普通 | `winter_glacier_guard`, `winter_frost_lancer`, `winter_snow_owl` |
| `W003` | 雪线伏击 | 普通 | `winter_snow_owl`, `winter_snow_owl`, `winter_frost_lancer` |
| `W004` | 寒刃突袭 | 普通 | `winter_frost_lancer`, `winter_frost_lancer`, `winter_rime_wisp` |
| `W005` | 长夜守望 | 较高 | `winter_glacier_guard`, `winter_rime_wisp`, `winter_snow_owl` |
| `W006` | 雪原寒影 | 较高 | `winter_frost_lancer`, `winter_glacier_guard`, `winter_rime_wisp` |
| `W007` | 霜夜围猎 | 较高 | `winter_frost_lancer`, `winter_frost_lancer`, `winter_snow_owl`, `winter_rime_wisp` |
| `W008` | 尽头之墙 | 较高 | `winter_glacier_guard`, `winter_glacier_guard`, `winter_rime_wisp`, `winter_snow_owl` |
| `W009` | 凛冬极夜 | 较高 | `winter_frost_lancer`, `winter_snow_owl`, `winter_glacier_guard`, `winter_rime_wisp` |
