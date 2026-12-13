# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档，0 新增失败）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `c72a4a51`（feat(tell/whisper/invasion)：完成私聊机制移植与入侵守护进程崩溃修复）已推 origin/kalevala；工作区干净。全库待办清零（1610/1610 completed，0 pending / 0 in_progress）；唯一「确认不做」= `build`（`WizArch.not_modeled` 占位）。area Task #1805 已关；显示层 Task #1806/1807 已关。

本批新增落地（2026-12-12，commit c72a4a51）：
- tell/whisper 私聊机制移植计划 `docs/tell-whisper-私聊机制移植计划.zh-CN.md` 全部落地：#1-#11 ✅、#14-#16 ✅；#12（离线回落）、#13（whisper scheme 扣精）、#17（跨 MUD tell）已列入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`，标记 ❌ 永不做，不再作为待办。
- `Kantele.World.Invasion` `{:npc_idle, number}` `FunctionClauseError` 崩溃已修复（`handle_info` 委派 `handle_cast` + 提取 `handle_npc_idle/2` + `final_state` 消除 `new_state` shadowing）。
- `vendor/kalevala/lib/kalevala/character/presence.ex` 新增 `handle_call({:force_insert, character}, ...)`，支持 net_dead 测试模拟已死亡 pid 追踪。
- 玩家对玩家双向确认机制 `room.ex` `fight_player_confirm/4` 已落地（LPC `accept_fight` 对等），5 tests 全绿。
- `test/kantele/character/tell_command_test.exs` 8/0、`tell_whisper_test.exs` 10/0、`reply_command_test.exs` 3/0、`invasion_record_test.exs` 4/0，共 25 tests 全绿。

已落地（此前）：F4 728/728、hit_ob 77/77、skill_improved 1705、曲目 13/13、craze/jianu；#1641/42/47/88/89、#1497、F_MASTER 299；显示层 RANK_D `respect/1`/`rude/1`、`gender_pronoun/1`/`gender_self/1`/`self/1`/`self_rude/1`/`short/1`；area A1–A6；`chatter.c short()` 风格显示名；`Messages.interpolate/2` `:p` 代词绑定；`message_sort.ex` 旁观者 `$p` 性别代词。

8 项已研究：除 `build` 外 7 项对齐（sex/skybook/婚姻存款/balance/转世/flee/call_out-do_back），不得自动作待办；shanzheng 归 UG-10。

审计：inquiry 0（11 键/5 NPC）；lpc-port-gaps 44→0、dangling 9→0、valid_learn 2→0；保真度 §5 接受；#974 `22377a88` 已落。

**UG-12 全量回归**：已归档。因环境 OOM 且 `AGENTS.md §0.4` 禁止 AI 自行全量回归，仅通过定向测试验证（25 tests 全绿）；`erl_crash.dump`（Dec 8）为历史遗留，非本会话生成。

## 已知既有红（不计新增失败）
equipment 6 / carry_character 5 / inquiry_sect_masters 15–19 / honghua OOM / sect_master 2 / cross_zone_npc 1 / mingjiao 1 / lpc_condition 1 / ouyang 1 / veto 2 / wudu 1；`test/kantele/combat/` 基线 25 failures/2845 tests。判据：前后同数即 0 新增。

## 2026-12-13 决策记录（本轮会话）
- minimal_world 区（含 NPC 张铁生等商品）已列入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md` 第 5 项，❌ 永不做，不再作为待办。
- NPC 商品迁移（vendor_goods → goods）：10 个 UCL 区已迁移，添加 20 条跨区商品引用，0 个跨区悬空；2 个 NPC（戚长发/花农）LPC 与 EX 皆为空 goods，一致，无需操作；李白/游方道人均已在 EX 中完整迁移，无缺口。

## 详细笔记索引
- `traps.md`：易错项（勿「修正」）—— hit_ob / skill_improved / 多段 do_attack / RNG / loader gate / 存档 / craze 等硬约束与提交哈希。
- `.workbuddy-ai/memory/<日期>.md`：逐日工作日志（append-only）。
