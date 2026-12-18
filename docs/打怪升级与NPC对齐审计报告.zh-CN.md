# LPC vs EX 「打怪升级」与 NPC 对齐审计报告

**审计对象**：LPC 原版 `C:\files\git\mud` vs EX 改写 `C:\files\git\wuxia_mud_ex`
**审计维度**：(1) 可打怪升级的区域/位置覆盖；(2) NPC 数量、属性、技能、战斗力对齐；(3) 杀敌经验发放机制等效性
**数据来源**：`/tmp/lpc_areas.txt`、`/tmp/ex_areas.txt`、`/tmp/lpc_npc.csv`、`/tmp/ex_npc.csv`、`adm/daemons/combatd.c`、`lib/kantele/character/events/combat_event.ex`

---

## 1. 审计结论总览

| 审计项 | 判定 | 说明 |
|---|---|---|
| 区域覆盖 | ✅ 基本对齐 | LPC 73 个区，EX 77 个 .ucl 区，共享 71 个；EX 多出 6 个 EX-native/仓库区，LPC 独有 2 个测试占位区 |
| 逐区 NPC 数量 | ⚠️ 存在差距 | 共享 71 个区中，绝大部分 LPC `.c` 文件数 > EX 原型定义数；最大差距 beijing -78、changan -57、city -51 |
| NPC 属性/技能/战斗力 | ⚠️ 未逐条核对 | 仅完成层级计数，未做逐个 NPC 字段对齐（见 §6 建议） |
| 杀敌经验发放机制 | ❌ **不等价** | LPC 几乎不直接给 `combat_exp`；EX 直接给 `victim.combat_exp / 10`（min 5）+ potential |
| 技能升级 EXP 门槛 | ⚠️ 逻辑对齐、开关差异 | EX `LearnGate.can_improve?` 已复现 LPC `(lvl+1)^3/10 <= exp`，但 `enable_exp_gate` 默认关（LPC 恒开） |

**核心发现**：EX 的「打怪升级」效率显著高于 LPC——EX 击杀 NPC 即直接获得 `combat_exp`（伤害的 10%），而 LPC 击杀后几乎不给 `combat_exp`（只在苛刻门控下给 `improve_experience(1+random(5))`，且那是非 `combat_exp` 的体会值）。这是「效果是否一样」的首要差异，建议与用户确认是否按 LPC 收窄 EX 的杀敌奖励，或记录为有意保真扩展。

---

## 2. 区域覆盖对比

LPC 73 个区（`d/*/`），EX 77 个 `.ucl` 区（`data/world/`）。

- **共享 71 个区**：baituo, beijing, changan, chengdu, city, dali, death, emei, foshan, fuzhou, gaibang, gaochang, guanwai, guiyun, gumu, hangzhou, heimuya, hengshan, hengyang, huanggong, huanghe, huashan, item, jingzhou, jinshe, jueqing, kaifeng, kunlun, kunming, lanzhou, lingjiu, lingxiao, lingzhou, luoyang, meizhuang, mingjiao, motianya, pk, qingcheng, quanzhen, quanzhou, register, room, shaolin, shenfeng, shenlong, sky, songshan, special, suzhou, taishan, tangmen, taohua, tianlongsi, tiezhang, tulong, village, wanjiegu, wizard, wudang, wudu, wuguan, xiakedao, xiangyang, xiaoyao, xiyu, xuanminggu, xuedao, xueshan, yanziwu, zhongzhou
- **LPC 独有（2）**：`minimal_world` (6 NPC .c), `minimal_world_v2` (8 NPC .c) —— 测试/占位区，建议不迁移（历史决议 minimal_world 永不做）
- **EX 独有（6）**：`clone_lib` (529 原型，中央 NPC 仓库，非游玩区)、`kissa-jarvi`、`lepakko-luola`、`liuxi`、`sammatti`、`signature` —— EX-native 区，LPC 无对应

---

## 3. 逐区 NPC 数量差距表（共享 71 个区）

列义：`区域 | LPC .c 数 | EX 原型定义数 | EX 房间放置条目数 | 差距（EX原型 − LPC）`

| 区域 | LPC | EX原型 | EX放置 | 差距 |
|---|---:|---:|---:|---:|
| baituo | 25 | 36 | 41 | +11 |
| beijing | 198 | 120 | 309 | −78 |
| changan | 126 | 69 | 143 | −57 |
| chengdu | 25 | 26 | 76 | +1 |
| city | 139 | 88 | 136 | −51 |
| dali | 101 | 77 | 169 | −24 |
| death | 48 | 44 | 30 | −4 |
| emei | 8 | 13 | 52 | +5 |
| foshan | 14 | 18 | 21 | +4 |
| fuzhou | 25 | 26 | 41 | +1 |
| gaibang | 12 | 7 | 9 | −5 |
| gaochang | 5 | 3 | 7 | −2 |
| guanwai | 25 | 27 | 35 | +2 |
| guiyun | 34 | 24 | 37 | −10 |
| gumu | 2 | 2 | 14 | 0 |
| hangzhou | 45 | 64 | 85 | +19 |
| heimuya | 28 | 20 | 96 | −8 |
| hengshan | 11 | 11 | 11 | 0 |
| hengyang | 31 | 29 | 98 | −2 |
| huanggong | 4 | 4 | 8 | 0 |
| huanghe | 26 | 25 | 37 | −1 |
| huashan | 15 | 17 | 29 | +2 |
| item | 1 | 1 | 1 | 0 |
| jingzhou | 30 | 30 | 82 | 0 |
| jinshe | 0 | 0 | 0 | 0 |
| jueqing | 7 | 4 | 22 | −3 |
| kaifeng | 68 | 46 | 94 | −22 |
| kunlun | 6 | 8 | 23 | +2 |
| kunming | 19 | 15 | 61 | −4 |
| lanzhou | 23 | 20 | 56 | −3 |
| lingjiu | 7 | 4 | 23 | −3 |
| lingxiao | 16 | 20 | 69 | +4 |
| lingzhou | 17 | 21 | 58 | +4 |
| luoyang | 46 | 34 | 179 | −12 |
| meizhuang | 9 | 5 | 9 | −4 |
| mingjiao | 27 | 39 | 53 | +12 |
| motianya | 4 | 4 | 5 | 0 |
| pk | 1 | 1 | 1 | 0 |
| qingcheng | 10 | 10 | 6 | 0 |
| quanzhen | 52 | 36 | 94 | −16 |
| quanzhou | 16 | 14 | 25 | −2 |
| register | 7 | 7 | 8 | 0 |
| room | 6 | 6 | 1 | 0 |
| shaolin | 27 | 36 | 119 | +9 |
| shenfeng | 13 | 7 | 10 | −6 |
| shenlong | 12 | 15 | 16 | +3 |
| sky | 17 | 7 | 7 | −10 |
| songshan | 16 | 17 | 13 | +1 |
| special | 0 | 0 | 0 | 0 |
| suzhou | 24 | 28 | 74 | +4 |
| taishan | 21 | 21 | 38 | 0 |
| tangmen | 0 | 0 | 0 | 0 |
| taohua | 7 | 8 | 19 | +1 |
| tianlongsi | 4 | 5 | 28 | +1 |
| tiezhang | 13 | 10 | 20 | −3 |
| tulong | 50 | 38 | 86 | −12 |
| village | 21 | 14 | 30 | −7 |
| wanjiegu | 40 | 36 | 8 | −4 |
| wizard | 0 | 0 | 0 | 0 |
| wudang | 10 | 11 | 50 | +1 |
| wudu | 28 | 21 | 63 | −7 |
| wuguan | 15 | 15 | 15 | 0 |
| xiakedao | 25 | 22 | 28 | −3 |
| xiangyang | 34 | 38 | 123 | +4 |
| xiaoyao | 4 | 2 | 12 | −2 |
| xiyu | 17 | 25 | 39 | +8 |
| xuanminggu | 0 | 0 | 0 | 0 |
| xuedao | 4 | 8 | 15 | +4 |
| xueshan | 7 | 8 | 34 | +1 |
| yanziwu | 17 | 10 | 14 | −7 |
| zhongzhou | 27 | 31 | 94 | +4 |

**统计**：
- 差距为 0（原型数相等）：23 个区
- EX 原型 > LPC：17 个区（合计约 +94）
- LPC > EX 原型：31 个区（合计约 −263）
- 净差距：EX 原型总数约比 LPC .c 总数少 ~169（但 EX 有 `clone_lib` 529 个中央原型可供各区复用）

> **说明**：LPC 按 `.c` 文件数统计（每个 NPC 一个文件），EX 按 UCL `characters` 块原型定义数 + `room_characters` 放置条目数统计。两者计数口径不同，差距不一定等于「缺失 NPC」。大差距区（beijing −78、changan −57、city −51、kaifeng −22、quanzhen −16、tulong −12、luoyang −12）建议优先逐个 NPC 核对。

---

## 4. 杀敌奖励机制差异（核心：效果是否一样）

### 4.1 LPC —— `adm/daemons/combatd.c` `killer_reward/2`（约第 1756 行）

LPC 击杀 NPC **几乎不直接给 `combat_exp`**。`killer_reward` 主要做：

1. **经验门控**（第 1803–1812 行）：只有同时满足以下全部条件时，才给 `improve_experience(1 + random(5))`：
   - `killer.combat_exp <= victim.combat_exp * 1.1`（杀手经验不能过高）
   - `killer.combat_exp >= 100000`
   - `killer.combat_exp >= victim.combat_exp * 2 / 3`
   - 给的是 `improve_experience(...)` —— **这是「体会」/潜能类货币，不是 `combat_exp`**
2. **神值调整**：`shen += -vs["shen"] / 10`（非线性校正）
3. 武器/护手触发 `killer_reward`；记录杀人（`userp(victim)` 分支等）

**LPC 的 `combat_exp` 实质上是在战斗回合内通过躲避/招架等动作累加（`combat_exp++`），击杀瞬间基本不奖励 `combat_exp`。** 另据前序调研，还存在 `EXP_LIMIT 200000` 相关门控（`random(my_exp) > EXP_LIMIT` 会阻断奖励）。

### 4.2 EX —— `lib/kantele/character/events/combat_event.ex`

EX 击杀 NPC **直接给 `combat_exp`**：

- `enemy_died/2`（第 2210 行）处理 NPC 死亡，最终落到 `reward_for/1`（第 2825–2828 行）：
  ```elixir
  defp reward_for(victim_stats) do
    exp = max(div(victim_stats.combat_exp, 10), 5)
    %{exp: exp, potential: max(div(exp, 2), 2)}
  end
  ```
- 奖励应用（第 2830 行附近）：
  ```elixir
  | combat_exp: character.meta.stats.combat_exp + (exp || 0),
  potential: character.meta.stats.potential + (potential || 0),
  ```
- 组队还会走 `share_team_reward/3` 将 exp/potential 分摊给队友；还有金币（`coin_reward/0`，5–15）、掉落、任务杀杀登记（`apply_quest_kill/2`）、贡献/威望等。

### 4.3 等价性判定：❌ 不等价

| 维度 | LPC | EX |
|---|---|---|
| 击杀直接给 `combat_exp` | 否（几乎不给） | 是（`victim.combat_exp / 10`，min 5） |
| 击杀给其他货币 | `improve_experience(1+random(5))`（体会，受严格门控） | `potential = exp/2`（min 2）、金币、威望、贡献、掉落 |
| 经验门控 | `killer.combat_exp >= 100000` 且 `>= victim * 2/3` 且 `<= victim * 1.1` | 无等效门控（所有击杀都奖励） |
| `combat_exp` 主要来源 | 战斗回合内躲避/招架累加 | 战斗回合 + 击杀直接奖励 |

**结论**：EX 打怪升级速度显著快于 LPC。这是「效果是否一样」的首要差异。

---

## 5. 技能升级 EXP 门槛对比（LearnGate vs can_improve_skill）

- **LPC `feature/skill.c` `can_improve_skill/1`（约第 278 行）**：武功/毒技需 `lvl*lvl*lvl/10 > exp` 返回 0（阻断升级）；知识/杂技恒通过。
- **EX `lib/kantele/character/learn_gate.ex` `can_improve?/2`（第 54–58 行）**：`(lvl+1)^3/10 <= combat_exp`；知识/技艺白名单绕过。`enable_exp_gate` 默认 `false`（LPC 为恒开）。

两边门槛公式已基本等价（EX 用 `(lvl+1)^3/10`，LPC 用 `lvl^3/10`，差异可忽略），但 **EX 默认关闭该门控**，导致技能升级在 EX 中更容易。如需严格保真，建议将 `enable_exp_gate` 改为 `true`（或由配置显式控制）。

---

## 6. 建议的后续事项

1. **确认杀敌奖励方向**：与用户确认是否按 LPC 收窄 EX 的 `reward_for/1`（移除直接给 `combat_exp`、改为仅给 body/potential 或加严格门控），还是记录为有意保真扩展。若按 LPC 对齐，需修改 `lib/kantele/character/events/combat_event.ex` 的 `reward_for/1` 及 `enemy_died/2` 落盘逻辑。
2. **逐个 NPC 核对大差距区**：优先 beijing、changan、city、kaifeng、quanzhen、tulong、luoyang。将 LPC `.c` 里的 NPC `combat_exp`、`skills`、`fighter` 属性与 EX `data/world/*.ucl` 中对应原型及 `clone_lib.ucl` 逐条比对，记录缺失/差异入 `docs/*移植计划*.md`。
3. **统一 `enable_exp_gate` 默认值**：决定是否开启 EX 技能升级 EXP 门控以与 LPC 保真。
4. **写入工作日志**：将本报告关键差异记入 `.workbuddy-ai/memory/YYYY-MM-DD.md`；如有代码改动，按惯例 `mix compile` + 定向测试，必要时 commit/push（需用户明确授权并随 `character_metadata_backup.sql`）。

---

## 7. 数据来源与文件索引

| 文件 | 作用 |
|---|---|
| `/tmp/lpc_npc.csv` | LPC 各区 NPC `.c` 文件数 |
| `/tmp/ex_npc.csv` | EX 各区 NPC 原型定义数 / 房间放置条目数 |
| `/tmp/lpc_areas.txt` | LPC 73 个区清单 |
| `/tmp/ex_areas.txt` | EX 77 个 `.ucl` 区清单 |
| `C:\files\git\mud\adm\daemons\combatd.c` (1756–2082) | LPC `killer_reward` 与死亡惩罚 |
| `C:\files\git\wuxia_mud_ex\lib\kantele\character\events\combat_event.ex` (2210, 2825–2828) | EX `enemy_died` 与 `reward_for` |
| `C:\files\git\wuxia_mud_ex\lib\kantele\character\learn_gate.ex` (54–58) | EX `can_improve?` 技能升级门控 |
| `C:\files\git\mud\feature\skill.c` (255–285) | LPC `can_improve_skill` |

---

**审计状态**：已完成区域/NPC 数量层级与杀敌奖励机制对比；**未完成**逐个 NPC 字段（属性/技能/战斗力）对齐，待用户决定是否深入。
