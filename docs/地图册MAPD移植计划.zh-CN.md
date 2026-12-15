# 地图册 MAP_D 移植计划

> 状态：M1–M4 已完成（2026-12-14 建立并完成）；未 commit / push。
>
> 建立日期：2026-12-14
>
> 目标：把 LPC `adm/daemons/mapd.c` + `cmds/std/map.c` + `help/map_*` 的地图册系统完整移植到 EX，
> 保持零信息丢失。EX 可以多于 LPC，不可少于 LPC。

---

## 0. 结论摘要

LPC 地图册系统由三部分组成：

1. `MAP_D`（`adm/daemons/mapd.c`）：地点元数据、区域地图帮助文件映射、地图文本读取、地图标记、传闻记录、交通信息。
2. `map` 命令（`cmds/std/map.c`）：`here` 绘图、`list` 列表、`view` 本地地图、`all` 地区总览、`<地点>` 地区图、`<珍闻>` 事件记载、`rumor` 传闻目录。
3. `help/map_*` 地图数据：63 个被 `mapd.c` 引用的地图文件 + 10 个未直接引用但仍在 HELP_DIR 中的辅助/历史地图文件。

EX 当前只有：

- 裸 `map` → `zone-map/look`（EX 扩展的区域小地图）；
- `map <topic>` → `meta.env[:rumor][topic]` 的传闻详情（EVENT_D 阶段补齐）；
- 无 `mapd` 数据、无 `here/list/all/view/<地点>/rumor` 分支、无 `mark_map`、无地图源文件。

因此本轮按完整的 LPC 表面迁移，不做简化替代。

## 1. LPC 权威源审计

### 1.1 `adm/daemons/mapd.c`

| LPC 函数 | 语义 | EX 缺口 |
|---|---|---|
| `been_known/1` | `map_short[outdoors]` 是字符串 | EX 无 `MAP_D` 等价物 |
| `query_map_short/1` | 未知道具返回「不详地点」 | EX 无 |
| `query_all_map_zone/0` | 返回 `keys(map_short)`（LPC 插入序） | 无 |
| `query_maps/1` | 读 `HELP_DIR + map_to[zone]`，`color_filter` 去色；数组按序拼接；缺文件输出 `无法读取地图<file>。\n` | 无 |
| `get_map_line/3` | `@` 开头的两字符视为颜色控制，不计显示宽度 | 需移植 |
| `mark_map/2` | 在地图中横向/纵向标记地点短名，内部 `@B/@E`，成功后换 `@R/@N` | 需移植 |
| `marked_map/object` | 取当前房间 outdoors 对应地图并标记 `env->short()`；数组地图选第一张成功标记的，否则回退第一张；`@R`→`HIC`、`@N`→`NOR` | 无 |
| `record_rumor/3` | 只给 `out_family` 玩家记录；topic 去重；`meta.env[:rumor]`；文案固定 | EVENT_D 已落地，保留 |
| `query_trans_info/1` | 返回驿站表；无参返回全表 | 无 |
| `query_connect_info/0` | 返回交通连接三元组列表 | 无 |

关键数据：

- `map_short`：64 个 outdoors ID → 中文短名；`hengyang` 只出现一次。
- `map_to`：63 个 zone → 1..2 个 help 文件；重复键以后者覆盖前者（LPC mapping 语义）。
  - `dali` → `map_dl`, `map_dls`
  - `quanzhen` → `map_zn`, `map_cyg`
  - `hengyang` → `map_ss`, `map_hy`
  - `wudujiao` → `map_wdj`, `map_dls`
- `map_trans`：28 个交通点，键含 `yangzhou`、`yongdeng`、`yili`、`emei2` 等并非 zone ID。
- `connect_info`：71 条 `({from, to, cost})` 三元组，顺序敏感。

### 1.1 颜色链（必须按 LPC 顺序复刻）

1. 源地图文件含 `$HIY$` / `$NOR$` 等 LPC 颜色宏。
2. `color_filter/1` 去掉所有 `$...$` 宏，只剩可见字符与空行。
3. `mark_map/2` 用 `@B` / `@E` 临时标记命中的地名，失败时清除；成功时转 `@R` / `@N`。
4. `map <地点>`：`@R`→`WHT`，`@N`→`NOR`。
5. `map view` / `map here` 的 `marked_map`：`@R`→`HIC`，`@N`→`NOR`。

EX 侧保留原始 `data/map/*.txt`（LPC 帮助文件原样复制），运行时按上述链转换 to Kalevala `{color foreground="..."}` 标签，不改写源数据。

## 2. `cmds/std/map.c` 分支语义

| 分支 | LPC 行为 | EX 当前 |
|---|---|---|
| 无参 | `notify_fail("格式：map here | rumor | view | all | <地点> | <珍闻>。\n")` | 额外扩展：区域小地图 |
| `rumor` | 列出 `rumor` map 的 keys，用 `、` 连接，`sort_string(msg, 60)` 折行 | 未实现 |
| `list` | 检查 `out_family`；无 `map` 且无 `map_all` 提示未绘制；广播翻书 vision；列出每个 zone 的中文短名 + `(HIY key NOR)` + 已绘制地点，用 `|` 连接；`start_more` | 未实现 |
| `here` | 完整绘制流程（见下） | 未实现 |
| `view` | busy 校验；广播；不忙则 `start_busy(1)`；优先读 rumor；`view`/`map_all` 走 `marked_map(environment)`；否则查已绘制 zone | 未实现 |
| `all` | busy 校验；广播；不忙则 `start_busy(1)`；若 rumor 命中先返回；`view`/`map_all` 优先；然后查 mapped[arg]；最后列地区清单 | 未实现 |
| `<地点>` | 中文短名 → zone ID；`mapped[zone]` 存在时输出 `query_maps(zone)` + 对每个已绘制地点 `mark_map` + `@R→WHT/@N→NOR` + `start_more`；否则提示无该信息 | 未实现 |
| `<珍闻>` | 与 `map <topic>` 相同 | EVENT_D 已落地 |

### 2.1 `map here` 完整校验与奖励顺序

1. `out_family` 未设 → 「你现在还没有从师傅那里领到地图册。」
2. `env = environment(me)`；`name = env->short()`；`env->query("outdoors")` 非字符串 → 「只有在户外才有必要绘制地图。」
3. `name` 非字符串或 `clonep(env)` → 「这里是一处神秘的地方，你无法判断它的方位。」
4. `map_all` → 「你已经获得了地图全集，没有必要再绘制地图了。」
5. `is_busy()` → 「你现在正忙，没有时间绘制地图。」
6. `mapped = me->query("map/"+here)`（`[]` 缺省）；`name in mapped` → 「你已经绘制过这附近的地图了，没有必要再重复了。」
7. `!MAP_D->been_known(here)` → 「你觉得这里没什么好画的。」
8. `env->query("no_map")` 为真：字符串则原样输出，否则「你看了半天，也没有弄清楚附近的地形。」
9. `jing < 50` → 「你的精神不佳，无法集中全神贯注的绘制地图。」
10. 先扣 `jing = 20 + random(30)`。
11. `drawing = query_skill("drawing", 1) < 30` → 「你在纸上涂抹了一会儿，连自己都看不出是什么东西。」
12. 广播 vision（排除自己）：`<name>抬头看了看四周，埋头仔仔细细的绘制着什么。\n`
13. 私聊：`<name>附近的地形` 绘制成功文案。
14. `mapped += name`，写回 `map/<here>`。
15. 非 wizard `start_busy(1 + random(3))`。
16. 奖励系数：`lvl>200 → (lvl-200)/4+150`；`lvl>100 → (lvl-100)/2+100`；否则不变。
17. `exp = 20 + random(20)`；`pot = 10 + random((lvl-20)/2)`；`score = random(4)`；`improve_potential` 返回实际发放值。
18. 文案：`你获得了<中文数字(exp)>点经验` + 可选 `和<中文数字(pot)>点潜能` + 可选 `，通过体验，你累积了<中文数字(score)>点江湖阅历` + `。\n`，HIC 包裹。
19. `combat_exp += exp`，`score += score`；`potential` 已由 `improve_potential` 发放。

**注意：扣精发生在技能门槛校验之前**；失败也要落盘扣精。

## 3. EX 移植设计

### 3.1 新增模块

| 模块 | 职责 |
|---|---|
| `Kantele.World.MapData` | MAP_D 全量静态数据 + 纯函数：`been_known/1`、`query_map_short/1`、`query_all_map_zone/0`、`query_maps/2`、`get_map_line/3`、`mark_map/2`、`marked_map/2`、`query_trans_info/1`、`query_connect_info/0`、`room_outdoors/1`、`no_map/1`、颜色转换。 |
| `Kantele.Character.MapCommand`（重写） | 全命令分支、状态写入、奖励、busy、广播、消息文本。 |

`MapData` 不设 GenServer；静态数据编译期从 `data/map/` 读取，测试数据可通过 `conn.private` 注入：`map_files`、`map_outdoors`、`map_no_map`、`map_rng`、`map_broadcast`。

### 3.2 数据文件

- `data/map/*.txt`：从 LPC `help/map_*` 原样复制 73 个文件，另复制 `help/mapall` 与 `help/maps`，共 75 个；UTF-8 原样保留 `$...$` 颜色宏与行尾空格。
- `data/map/outdoors_by_room.json`：从 LPC `d/**/*.c` 的 `set("outdoors", "...")` 提取 `zone:key → outdoors id`（EX 转换器当前只保留了 `outdoors` 布尔 flag，丢了具体 ID，必须补）。
- `data/map/no_map_by_room.json`：从 LPC `d/**/*.c` 的 `set("no_map", "...")` 提取 6 个房间的拒绝文案。
- `data/help/map.help`：把 LPC `cmds/std/map.c::help/1` 文本加入 EX help 系统。

### 3.3 状态存储

沿用现有 LPC→EX 约定，存于 `character.meta.env`：

| LPC | EX |
|---|---|
| `me->query("out_family")` | `env[:out_family]` / `env["out_family"]` / `PlayerMeta.mark` |
| `me->query("map_all")` | `env[:map_all]` / `env["map_all"]` |
| `me->query("map/<zone>")` | `env[:map][zone]`（list of short names） |
| `me->query("rumor")` | `env[:rumor]`（topic → detail 文本，EVENT_D 已落地） |
| `me->query("score")` | `stats.score` |
| `me->query("combat_exp")` | `stats.combat_exp` |
| `me->query_skill("drawing", 1)` | `Stats.skill(stats, "drawing")` |

`map here` 结尾必须调用 `put_character/2` 并 `Records.save/1`；`put_character/2` 不会改 `conn.character`，全部计算基于本地 character 变量。

### 3.4 与既有 EX 行为的兼容

- 裸 `map` 保留 EX 扩展的 `zone-map/look`，因为它是 EX 已发布行为且 LPC 无参仅报错，属于「EX 多于 LPC」。
- 未知参数按 LPC 返回「你的地图册中并没有有关 X 的信息啊！」，不再回落区域小地图；EVENT_D 阶段新增的 `map <传闻>` 测试要同步调整。
- `start_more/1` 在 EX 无命令级 pager 宿主；本轮输出完整文本（信息不丢失），分页交互另记为增强项，不算 LPC 功能缺失。
- `map view` 的 `marked_map` 用当前房间 `room_id` 查 `outdoors_by_room.json`；未命中时按 zone ID 兜底。

## 4. 验证计划（只跑定向测试）

新增测试文件：

1. `test/kantele/world/map_data_test.exs`
   - map_short / map_to / map_trans / connect_info 关键条目与顺序。
   - `get_map_line/3` 跳过 `@X` 控制字符、`-1` 取余串。
   - `mark_map/2` 横向、纵向、失败清理、`@R/@N` 替换。
   - `query_maps/2` 字符串与数组映射、缺文件、颜色链。
   - `room_outdoors/1`、`no_map/1`。

2. `test/kantele/character/map_command_full_test.exs`
   - `map rumor` 空/非空 + 60 列折行。
   - `map list` 未出门/无地图/正常列表。
   - `map all` 地区列表。
   - `map <中文地名>` → 标记地图输出。
   - `map <未知>` 提示。
   - `map here` 每一步失败分支与成功分支（注入 rng/outdoors/no_map/broadcast）。
   - 成功写入 `map/<zone>`、扣精、奖励、busy、wizard 免 busy。
   - 保留 `map <传闻>` 与裸 `map` 行为。

相邻测试：

- `test/kantele/character/map_command_test.exs`
- `test/kantele/character/landscape_reward_test.exs`
- `test/kantele/character/reborn_test.exs`

先 `mix compile`，再定向 `mix test`。不跑全量回归。不 commit / push。

## 5. 明确不做

- 不把 75 个地图文件改写为 EX `{color ...}` 标签；源数据保持 LPC 原样，显示时转换。
- 不实现 LPC `clonep(env)` 的真正“克隆房”概念（EX 世界为 UCL 静态数据，无运行时克隆房间）；Room 数据若显式标记 `clone: true` 则按 LPC 拒绝文案处理。
- 不实现 `xuxiake.c` / `beichou.c` / `inherit/room/trans.c` 对 MAP_D 的二次消费，它们属于各自子系统；本轮只保证 MAP_D 查询接口可被这些系统调用。
- 不做 `map` 命令级 pager 宿主增强。

## 6. 验收标准

- 63 个 `map_to` 引用文件全部存在且原样复制；73 个 `map_*` + `mapall` + `maps` 共 75 个文件可见。
- LPC `map.c` 的每个分支都有对应 EX 测试。
- `map here` 的 11 个校验顺序、扣精先于技能判定、奖励公式与文案逐字一致。
- `mark_map` 横向/纵向匹配与失败清理行为有单测覆盖。
- `mix compile` 0 error；新增与相邻定向测试 0 failure。
- 更新本文档状态、工作日志、项目记忆；未授权不 commit / push。

## 7. 完成记录

### 7.1 落地文件

- `lib/kantele/world/map_data.ex`：MAP_D 全量静态数据（61 个 zone 短名/地图映射、27 条驿站、71 条交通连接）+ `get_map_line/3`、`mark_map/2`、`query_maps/2`、`marked_map/2`、房间元数据查询、颜色链。
- `lib/kantele/character/commands/map_command.ex`：完整命令分支、here 绘图、奖励、busy、广播与状态落盘。
- `data/map/*.txt`：75 个 LPC 地图正文原样复制（73 个 `map_*` + `mapall` + `maps`）。
- `data/map/outdoors_by_room.json`：2596 条 LPC `set("outdoors", "...")` 回填（EX 转换器原先只保留布尔 flag）。
- `data/map/no_map_by_room.json`：6 条 LPC `no_map` 拒绝文案回填。
- `data/help/map.help`：EX help 系统新增 `map` 主题。
- `test/kantele/world/map_data_test.exs`：14 tests。
- `test/kantele/character/map_command_full_test.exs`：18 tests。
- `test/kantele/character/map_command_test.exs`：未知 topic 断言改为 LPC 原文案。

### 7.2 验证

- `mix compile`：0 error / 0 warning。
- 地图系统定向测试：`56 tests, 0 failures`（含相邻 `map_command_test`、`landscape_reward_test`、`reborn_test`）。
- seed 矩阵 `0/1/2`：`35 tests, 0 failures`。
- `help_command_test`：`5 tests, 0 failures`（新 `data/help/map.help` 已可加载）。
- 未跑全量回归；未 commit / push。

### 7.3 已确认的 LPC 细节

- `mapd.c` 的 `hengyang` 同名键在 `map_short` / `map_to` 中均出现两次，LPC mapping 后者覆盖前者；EX 保留最后一次赋值（`衡山` + `map_ss/map_hy`）。
- `map all` 的 LPC 实现先拼「你现在身处…」再被下一句覆盖，属原版死代码；EX 同样不输出该行。
- `mark_map` 在 LPC 按字节/GBK 宽度运算；EX 用显示宽度（中文 2 列、ASCII 1 列）保持终端视觉坐标一致。
- `map here` 扣精先于 drawing<30 判定；失败分支也落盘。
- wizard 免 busy；非 wizard `view`/`<地点>` 累加 `start_busy(1)+start_busy(2)`，与 LPC 一致。
