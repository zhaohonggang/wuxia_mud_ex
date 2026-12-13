# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档，0 新增失败）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `0f3ca4fb`（Task #1807 RANK_D 显示层补齐：query_rank/query_close/query_self_close + rank_info override + mudren 特殊处理，74 tests 全绿）已推 origin/kalevala；工作区干净。全库待办清零（1610/1610 completed，0 pending / 0 in_progress）；唯一「确认不做」= `build`（`WizArch.not_modeled` 占位）。area Task #1805 已关；显示层 Task #1806/1807 已关。

已落地：F4 728/728、hit_ob 77/77、skill_improved 1705、曲目 13/13、craze/jianu；#1641/42/47/88/89、#1497、F_MASTER 299 均已关闭（TaskList 1610/1610 completed）。细节见 `docs/*移植计划*.md` 与逐日日志。

8 项已研究：除 `build` 外 7 项对齐（sex/skybook/婚姻存款/balance/转世/flee/call_out-do_back），不得自动作待办；shanzheng 归 UG-10。

审计：inquiry 0（11 键/5 NPC）；lpc-port-gaps 44→0、dangling 9→0、valid_learn 2→0；保真度 §5 接受；#974 `22377a88` 已落；显示层 RANK_D `respect/1`/`rude/1` 已落地（`helpers.ex`），`gender_pronoun/1`/`gender_self/1`/`self/1`/`self_rude/1`/`short/1` 已落地（同模块），`chatter.c short()` 风格显示名已实现；`Messages.interpolate/2` 的 `:p` 代词绑定已启用；`message_sort.ex` 旁观者视角 `$p` 已改用性别代词。

## area 子系统（全批落地；计划 `docs/area-子系统移植计划.zh-CN.md`）
A1–A6 已落地；真缺口 0。A6 验证完成后关 Task #1805。
- A1 数据：Area/Cell、Zone/World.areas、loader `parse_zone`/`split_out_areas`、`city.ucl` 三地图 + mudren enter (75,69)。validate_ucl ✅ / area_test 12/0 / 定向 65/0。
- A2 移动：按需格 Room `area:<id>:<x>:<y>`（look/get 按格，等价 LPC present）；area_info 存 `meta.env[:area_info]`（Meta.trim 保留）；loader 恢复 mudren enter；valid_leave 门/预启动、MoveEvent/Teleport 同步。area_test 21/0 / 定向 70/0 / 移动回归 76/0。
- A3 广播：`Area.tell_area/3-5` 对齐 `simul_efun/area.c:193-199`，复用格 Room 频道 `rooms:area:<...>` + `Room.tell_room/3`；exclude 支持 pid/角色/列表，越界 `:ok`。area_test 24/0 / 定向 52/0。
- A4 消费点：审计 LPC 45 处 `is_area()`；多数因「格=普通 Room」天然等价。真补：`virtual_room` detail→`item_desc`+`long`、`Area.flags_for_room/1`+`World.room_flags/1` 让 no_fight 三读法生效；修 gift.ex 两 bug（via 元组、get_in Room.Private）。area_test 28/0 / 定向 141/0。
- A5 命令：`area`（UCL `map_ansi` 全图）、`sa`（格数据读写/ZoneCache 同步/Room 刷新）；goto 收 area room_id，recall/summon 拒绝，clone no_get 落格。`sa` 缺词边界曾吞 `say`，已加 lookahead_not 修。area_test 34/0 / 定向 194/0→200/0。
- A6：30 pattern → `data/area_patterns.json` + `AreaPattern`；`Area.show_area/5` 即时地图接 LookEvent；`map_ansi_save/map_html_save` → `data/area_map`；`AreaStore.save_zone/3` → `data/area_data/<zone>.ucl` overlay + loader；`sa save/save_ansi/save_html/pattern` 全实装。validate_ucl.py area overlay 窄豁免 + fixture 49（23/23）。area_test 41/0（5 seeds）/ 定向 200/0。
- 剧情守护进程 §6 四条全闭合（前三条陈旧虚报 9/9、10/10、效果主体；第四条 area A1–A6）。

## 已知既有红（不计新增失败）
equipment 6 / carry_character 5 / inquiry_sect_masters 15–19 / honghua OOM / sect_master 2 / cross_zone_npc 1 / mingjiao 1 / lpc_condition 1 / ouyang 1 / veto 2 / wudu 1；`test/kantele/combat/` 基线 25 failures/2845 tests。判据：前后同数即 0 新增。

## 详细笔记索引
- `traps.md`：易错项（勿「修正」）—— hit_ob / skill_improved / 多段 do_attack / RNG / loader gate / 存档 / craze 等硬约束与提交哈希。
- `.workbuddy-ai/memory/<日期>.md`：逐日工作日志（append-only）。
