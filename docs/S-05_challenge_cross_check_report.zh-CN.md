# S-05 `challenge.c` 跨核对报告（挑战者摆擂）

> 依据：`docs/剧情守护进程移植计划.zh-CN.md` §3 S-05、§2 矩阵第 14 行
> LPC 源：`C:\files\git\mud\adm\daemons/story/challenge.c`（385 行）
> 相关 LPC：`adm/daemons/npcd.c`、`adm/daemons/natured.c`、`adm/daemons/rankd.c`、
> `kungfu/class/generate/{japanese,indian,european,english}.c`
> ex 实现：`lib/kantele/world/story/challenge.ex` + `lib/kantele/world/story/challenger.ex`
> 状态：**复核完成并修复**；S-05 从「占位骨架」提升为 LPC 文案/判定顺序逐项对齐版本。

---

## 1. 最终对照矩阵

| 维度 | LPC | ex（修复后） | 结论 |
|---|---|---|---|
| 叙事框架 | `story[]` 7 步 + `continue_story/1` | `Story.Behaviour` 7 步 + `Challenger` 状态机 | ✅ 对齐 |
| 开场时间 | `game_time()` + 中文数字 | `GameTime` + `ChineseNumber`，格式 `X年X季X月X日X时` | ✅ 对齐 |
| 挑战者生成 | `NPC_D->create_challenger()`，日本 3/10 权重 | 同权重国籍表；`challenge()`/`opinion/msg` 按国籍逐字移植 | ✅ 文案/概率对齐；姓名生成见残余差异 |
| 出现房间 | `/d/city/guangchang` + 入场 vision + rumor | `liuxi:guangchang` + 同文案 vision + rumor | ✅ 对齐 |
| 大宗师点评 | 4 位 ultra master，前 3 位念 `opinion/msg[n-1]` | `黄裳/独孤求败/葵花太监/霍山`，候选池逐次移除，文案逐字 | ✅ 对齐 |
| 第 4 位筛选 | `find_respond`：1/2～3× exp，`too_cheap` 计数 | 同区间、同计数、同顺序 | ✅ 对齐 |
| 无人应战 | `NO_USER_CAN_RESPOND` / 日本被劈 / `TOO_CHEAP` 三分支 | 三分支阈值、顺序、文案逐字；状态写回 `Challenger` | ✅ 对齐 |
| `query_self` | `RANK_D->query_self(ob)` | 按 `rankd.c:923-992` 纯函数实现 | ✅ 对齐 |
| 应战校验 | `cannot_accept/1` 6 门 | 6 门同顺序、同文案 | ✅ 对齐 |
| 应战流程 | 门派前缀 rumor + chat + 异房移动 + vision + `competition_with` | 同文案；移动走 `PlayerEffect`，战斗改 `combat/attack "duel"` | ✅ 语义对齐（通道差异见下） |
| 等待喊话 | `n=1/3/5/7/9/10/11`，含原文 `”` 笔误 | 同索引、同随机两分支、同笔误 | ✅ 对齐 |
| 战斗中 taunt | `random(3)` 2/3 静默；按性别取 fenco/menco；`$N`/`$C` 替换 | 同概率、同性别池、`Helpers.respect/1` 代 `$C` | ✅ 对齐 |
| 临阵脱逃 | `-weiwang/10` + `lost()` + rumor + 狂笑 | `TrapEvent` 新增 `:weiwang`/`:duel_lost` 效果，同文案 | ✅ 对齐 |
| 收摊 | `remove()` 告别 vision + destruct | `despawn/1` 告别 vision + stop NPC；劈杀走静默 `despawn_silent/1` | ✅ 对齐 |

---

## 2. LPC 文案落位清单（逐字）

- `show_time()` 两种前缀 + `natured.c:316-334` 的 `%s年%s%s月%s日%s时`。
- `create_challenger()`：`结果迷路了…`、`大摇大摆的走了过来，当街一立！`、
  `听说从<nation>来了一个名叫<name>的人。`
- `master_opinion/1~4`：日/天竺/英吉利/法兰西/西班牙/葡萄牙/比利时/荷兰八国对应的
  `opinion/msg[0..2]` 两组随机文案与 `challenge()` 全部变体。
- 第 4 位大宗师：`可惜啊可惜…`、`哼！哪里来的日本鬼子？吃<self>一招！`、
  `哈哈！中原能收拾你的人多了！…滚吧！`、`江湖能收拾此人的固然不少…`、
  `这人来找死！能摆平它的人大有人在！`、`你何不出手应战(accept)？扬我中华武林威风！`。
- `too_cheap_msg` 3 条、等待 7 组（含 `一副不屑的样子。”`）、退出 rumor、
  战斗 `fenco`/`fenmsg`/`menco`/`menmsg` 全部原文。

---

## 3. 残余差异（明确记录，不静默简化）

1. **姓名生成**：LPC `generate_{jp,in,e,cn}_name()` 的姓名池未移植；ex 挑战者仍叫
   「神秘挑战者」。国籍权重、国籍台词、大宗师点评与日本分支均已落地，故分支判定不受影响。
   后续若要逐字姓名，应作为独立数据批次移植 `include/npc/*.c` 的姓名表。
2. **频道映射**：LPC `force_me("chat ...")` → ex "general" 频道（无 chat 频道）；
   LPC `message("vision", ..., u)` → `PlayerEffect` 文本 + 房间通道 announcement。
   文案逐字保留，仅承载通道不同。
3. **`competition_with`**：ex 走 `combat/attack "duel"` 建立双方 competitor；
   LPC 各 generate 类（japanese/indian/european/english）的 `competition_with`
   专属台词、`unconcious()`、失者奖励与赠礼/掉落、胜者 `weiwang` 惩罚已通过
   `lib/kantele/world/story/challenge_combat.ex` 逐项移植（见批次 #188）；
   属 generate 类文件，不在 `challenge.c` 385 行范围内，故不计入本报告主矩阵。
   姓名生成：`lib/kantele/world/story/challenge_name_generator.ex` 已按
   `include/npc/{japanese,indian,european}.c` 逐国籍移植 `generate_jp_name` /
   `generate_in_name` / `generate_e_name`（英吉利及法兰西/西班牙/葡萄牙/
   比利时/荷兰共用欧洲表），`challenge.ex::create_challenger/0` 在 spawn 时
   生成实际姓名替换「神秘挑战者」默认值（见批次 #188 子项）。
4. **全量回归**：本批按 `AGENTS.md` §0.4 登记 `docs/待全量回归清单.zh-CN.md` #187，
   等待用户授权。

---

## 4. 验证

- `mix compile` ✅（仅既有基线告警）。
- 定向测试：剧情 14 个测试文件 + `accept_command_test` + `trap_event_test`
  = **121 tests / 0 failures**。
- `mix format --check-formatted` ✅；改动文件 CRLF=0。
- 未运行全量回归（遵守 §0.4）。
