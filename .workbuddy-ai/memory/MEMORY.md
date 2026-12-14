# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `6b602155` 已推 origin/kalevala。**Task #6 黑森林 VRM 已落地但未提交**（等用户授权）：新增 `virtual_maze.ex`、`backfill_gaochang_maze_flag.py`、`virtual_maze_test.exs`，改 7 文件 + 2 UCL。`mix compile` 0 新增警告；测试全绿。

任务队列：历史 #1835–#1865 已结。**待办**：#4 执法精灵/叛师追杀、#5 玩家店铺、#7 record 游戏记录、#8 巫师/管理命令。**#6 落地时新发现 → #9 outdoors 回填（P1）、#10 death/sky/register 长描述回填（P2）、#11 recall/rideto 残余门槛（P2）**。建议顺序：#6 commit → #9 → #10 → #11 → #4 → #5 → #7 → #8。

## 新缺口详情（#9–#11）
- **#9 N1**：`outdoors` 几乎全缺（LPC 2596 vs EX 1 房）。影响 `look_view` 天空、`season_event` 正午发病、`recall` `!outdoors` 门、`rideto` `outdoors=="gaochang"` 门。**回填前绝不可加 recall `!outdoors` 门**（会全服禁 recall）。
- **#10 N4**：104 房长描述丢失。`death.ucl` 67/76、`register` 6/7、`sky` 6/6。成因 `set("long", NOR + WHT @LONG` 后空行被转换器丢。
- **#11 N2/N3**：recall 缺 `!outdoors`/`no_recall`；rideto 缺 `outdoors=="gaochang"`/`killer`/密函/坐牢/`home·family·npc` 目标。

## 4 个底层缺口（T7 暴露，审计 §六）
1. 年龄成长：`mud_age`/`age` 只写死 0/14，不累积 → 文庙生日分支不可达。
2. `potential_limit`：EX `learned_points+100`，LPC `+int*100+20000(+丹药)` → 单次最多发 100 点。
3. 农历历法：`to_lunar`/`CalConv` 未建模；武庙 9 节日表在 `Wumiao2.Pray.@lunar_day`。
4. `naobaijin`：UCL 无定义。

## 易错项（勿再踩）
- `put_character/2` 只写 `private.update_character`，**不改 `conn.character`**。
- `1 + :rand.uniform(5)` = 2..6；要 1..5 直接 `:rand.uniform(5)`。
- `%{atom: v, "str" => v}` 语法错；关键字必须最后。
- `chinese_number` `c_num` 须含 11 项（index 10 = 十）。
- 玩家自投递 tick 必须注册在 `Kantele.Character.Events`；`NonPlayerEvents` 不触发。
- LPC `lunar()` Gan/Zhi 是**日干支**，不是年干支。
- `render(CommandView,"text",…)` 返回新 conn；忘记接住会丢输出。
- 命令路由先到先得；`parse("look", :run_bare)` 不查词边界 → 同前缀命令（如 `look2`）必须注册在**前面**。
- `Attributes.per/2` opts：`{:tattoo, "per"}`/`{:reborn, "per"}` 元组键 + `:apply` 下字符串键。
- `Age.int_env`/`PlayerMeta.env` 只认 atom 键（`:mud_age`/`:born`）。
- map 字面量里 keyword 项须在 tuple 键项**之前** → 用 `Map.put/3` 链。
- `if` 内 `str = ... <> str` 会 shadow 外层 str → 前缀丢失；写成 `str = if … do … else str end`。

## Task #6 VRM 落地记录（未提交）
- 架构：照抄 A2 `Kantele.World.Area` 按需启动，`zone.virtual_mazes` + `ZoneCache`，无新增进程。
- 房间 id `maze:<zone>:<key>:{entry|exit|<x>-<y>}`；`Loader.dereference/3` `maze:` 前缀原样返回。
- `parse_virtual_mazes` 必须在 `zone_rooms_to_list` **之前**。
- 坐标 `north`=`y+1`、`south`=`y-1`；入口/出口格「朝外」bit，先按 bitmask 设出口再覆盖。
- 已知差异：无 `clean_up` 回收、不写 `.map`、`set_maze_npcs` 只解析不生成（LPC 本就注释）。
- 测试：`virtual_maze_test.exs` 32/0；定向回归 120/0；顺带修红 `cross_zone_wiring_test.exs`。

## 已知既有红（不计新增失败）
equipment 6 / carry_character 5 / inquiry_sect_masters 15–19 / honghua OOM / sect_master 2 / cross_zone_npc 1 / mingjiao 1 / lpc_condition 1 / ouyang 1 / veto 2 / wudu 1；`test/kantele/combat/` 基线 25 failures/2845 tests。判据：前后同数即 0 新增。

## 决策与已完结（历史）
- minimal_world 区 ❌ 永不做；NPC 商品迁移 vendor_goods→goods 已完（10 UCL 区、20 跨区引用、0 悬空）。
- 告白/私聊/双向确认/入侵修复等已落地；私聊离线回落等标记永不做。
- 8 项已研究（build 除外 7 项对齐），不得自动作待办；shanzheng 归 UG-10。
- chblk/unchblk 已按 LPC 全量补齐（#1865）。
