# 秋之境精英与首领规格（Phase 3）

本文档定义秋之境 3 种精英（`tier = 1`）与 3 种首领（`tier = 2`）的定位、招牌招式、反制窗口与遭遇编组。所有实体独立建档于 `data/enemies/` 与 `assets/actors/`，不复用或覆盖春/夏精英与首领。

## 一、秋之境精英（3 种，`tier = 1`）

| 原型 ID | 显示名 | 棋盘字 | 血/攻/防/魔抗 | 招牌招式 | 反制窗口 |
|---|---|---|---|---|---|
| `autumn_elite_frost_harvester` | 霜降收割长 | `镰` | 3650 / 940 / 360 / 280 | `harvest_cleave`（霜降横刈：可前行 2 格后三格横刈并留霜痕，可打断） | 蓄势阶段可控制/击退打断；侧移避开横刈带与霜痕 |
| `autumn_elite_amber_bell` | 琥珀丧钟 | `钟` | 3400 / 880 / 320 / 400 | `amber_toll`（琥珀晚钟：远程 5 格十字法术爆发并留霜痕）+ `husk_aegis` | 十字空档位于对角格；先压本体可阻断护盾节奏 |
| `autumn_elite_wither_shepherd` | 凋牧行者 | `牧` | 3550 / 910 / 380 / 320 | `wither_herding`（枯野驱风：3 格直线风道贯射并在结算后获得 10% 护盾）+ `gale_feather` | 避开直线走廊并优先破盾 |

## 二、秋之境精英遭遇（`E-A001`–`E-A006`）

- `E-A001` 霜降巡猎：`autumn_elite_frost_harvester` + `autumn_gale_owl` + `autumn_frost_moth`
- `E-A002` 琥珀钟阵：`autumn_elite_amber_bell` + `autumn_husk_warden` + `autumn_reaper`
- `E-A003` 枯野牧群：`autumn_elite_wither_shepherd` + `autumn_reaper` + `autumn_gale_owl`
- `E-A004` 霜镰合围：`autumn_elite_frost_harvester` + `autumn_husk_warden` + `autumn_frost_moth`
- `E-A005` 晚钟霜雾：`autumn_elite_amber_bell` + `autumn_frost_moth` + `autumn_gale_owl`
- `E-A006` 落风重盾：`autumn_elite_wither_shepherd` + `autumn_husk_warden` + `autumn_reaper`

## 三、秋之境首领（3 种，`tier = 2`，`3x3` 占地）

| 原型 ID | 显示名 | 棋盘字 | 血/攻/防/魔抗 | 招牌招式与三阶段机制 |
|---|---|---|---|---|
| `boss_autumn_reaping_scale` | 秋秤裁决者 | `秤` | 6500 / 1080 / 440 / 480 | `scale_verdict`（双盘裁决：以目标为中心的正交十字长轴扫击并留霜痕，可打断；70%/35% 血量转阶段获阶段护盾并扩大轴长） |
| `boss_autumn_crimson_canopy` | 赤枫穹冠 | `枫` | 6300 / 1040 / 410 / 520 | `crimson_gale`（赤枫乱流：一阶段 5 格菱形、二阶段起 3x3 整片风暴并留霜痕；转阶段触发 `autumn_boss_phase_changed`） |
| `boss_autumn_hollow_granary` | 空仓守墓 | `仓` | 6800 / 1020 / 480 / 460 | `granary_seal`（霜仓封镇：斜向交叉 + 中心霜印打击，二阶段扩展为 7 格）+ `ward_stance` + 2 个结界节点（`ward_nodes = 2`） |

## 四、零冲突与存档安全

- 秋之境首领转阶段状态写入 `BattleLedger.collectible_flags`（键 `autumn_boss_phase:<actor_id>`），天然随暂停/恢复存档序列化，无需改动旧档格式。
- 全部 18 张立绘与肖像采用 `256x256` 透明底矢量占位 SVG，后续可直接替换为正式美术。
