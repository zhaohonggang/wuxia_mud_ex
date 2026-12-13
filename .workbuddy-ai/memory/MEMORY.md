# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档，0 新增失败）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `a97d79e9`（feat(death-penalty/commands)）已推 origin/kalevala。该批 97 files：死亡惩罚 / 生死玄关 T1–T7、expell/invasion、P3 小命令、chblk/unchblk、年龄心跳、potential_limit、农历历法、脑白金，含 `character_metadata_backup.sql`。**此后新增二次审计文档与 5 份移植计划（工作区未提交，待用户授权）**。

任务队列：历史 #1835–#1865 已结；**本轮二次审计新建 5 项（#4–#8，本会话任务队列）**：执法精灵/叛师追杀、玩家店铺、黑森林 VRM、record、巫师命令。历史小命令状态：
- #1844 P3 小命令 —— **已全部落地**：`go`(#1849) / `apply`(#1850) / `findwp`(#1851) / `skip`(#1852) / `idle`(#1853) / `look2`(#1854) / `chblk`+`unchblk`(#1865) ✅。
  **审计纠错**：原判 `chblk`/`unchblk`「非缺口」是错的（EX 旧 `VoteCommand` 只是 EX 自创列表，`Vote.tally` 不落地效果，`chblk_on` 未建模，巫师直令缺失）。#1865 已按 LPC 全量补齐，详见 `docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md` §9.8 与 `docs/chblk-unchblk-投票封锁频道移植计划.zh-CN.md`。
- ✅ #1842 P2 `expell`、✅ #1843 P2 `invasion`、✅ #1846 potential_limit、✅ #1845 年龄心跳、✅ #1847 农历历法、✅ #1848 脑白金；详见 `docs/死亡惩罚与生死玄关移植计划.zh-CN.md` §七/§八、`docs/农历历法与脑白金移植计划.zh-CN.md`、`docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md` §9。

**T1–T7 已落地**（详见 `docs/死亡惩罚与生死玄关移植计划.zh-CN.md` §五）：
`DeathPenalty`（保护状态 + `penalize/2`）、`DieGuard` condition、`combat_event.ex` `die/3` 接线（`clear_all` → `grant("die_guard",6000)`）、`DeathCommand`（十门槛）、hp 两行显示、`Age`、`ChineseNumber`、`Calendar.real_localtime/1`、文庙/武庙 `pray` handler、忘情天书 `read`。定向 112 tests / 0 failures。

**P3 小命令批次已落地**（2026-12-13 深夜，#1844）：`go` / `apply` / `findwp` / `skip` / `idle` / `look2` 全部完成；
`look2` 详细查看 = 纯函数层 `Kantele.Character.Look2`（tough/heavy/description）+ 命令层
`Kantele.Character.Look2Command`（look_room/look_item/look_living/look_equiped/look_room_item
+ `of here|me|<人物>` 语法）+ `Kantele.Item.SpecialDesc`（ENCHASE_D 标签表 16 项）。
配套：`PlayerMeta.trim` +`:spouse/:brothers/:league`；`Records` family 序列化 +`generation`/`enter_time`。
`look2` **不是** `look` 的更详细版：`look.c` 40 档带色码、`look2.c` 6/8 档无色码（勿「修正」）。
47 tests / 0 failures；详见 `docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md` §9。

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

## 2026-12-13 新一轮缺口审计（命令层 + 死亡结算）
换维度审计（历史审计聚焦 UCL/F4，未覆盖命令层与死亡结算）：
- **P0 真缺口：死亡惩罚 + 生死玄关子系统完整缺失**。`combatd.c:1937-2010` 的死亡惩罚（shen/weiwang/combat_exp/score/potential/experience 扣减 + 掉技能）在 EX 玩家死亡流程中完全未实现；`skill_death_penalty`（`combat/skills.ex:840`）是零调用死代码；`death` 命令缺失；`die_guard` 条件只检查不施加；`skybook/guard/death` 死亡保护丹未建模；`hp` 未显示保护状态。
- P2：`expell`（师父逐出徒弟）缺失（EX 只有 detach 叛师）；`invasion` 查询命令缺失（数据在）。
- P3 小命令：apply/look2/findwp/idle/skip/go/chblk/unchblk。
- 非缺口：attack（LPC 自禁）、cmds/chat/*（协议）、team dismiss/form/kick/with（team 子命令覆盖）、makelove（内容政策）、mobile/qrcode/mudlist（架构/永久不做）。
- 区覆盖完整：73 LPC = 71 EX 对应 + 2 minimal_world（永久不做）。
- 产出：`docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md`、`docs/死亡惩罚与生死玄关移植计划.zh-CN.md`；Task #1835-#1844（T1-T7 + expell + invasion + 小命令）。

## 2026-12-13 晚 T7 暴露的 4 个底层缺口（审计 §六）
1. **P1 年龄成长**：`mud_age`/`age` 只在 setup/reborn 写死 0/14，从不累积 → 文庙生日分支不可达。`Kantele.Character.Age` 纯换算已备好。
2. **P1 `potential_limit`**：EX `learned_points+100`，LPC `learned_points+int*100+20000(+丹药)` → `improve_potential` 单次最多发 100 点。
3. **P2 农历历法**：`to_lunar`/`CalConv` 未建模；武庙九条农历节日表已原样保留在 `Wumiao2.Pray.@lunar_day`。
4. **P3 `naobaijin`**：UCL 无定义。

**易错项（本批新增，勿再踩）**：
- `put_character/2` 只写 `private.update_character`，**不改 `conn.character`**；先 put 再读 `conn.character` 会拿到旧角色。
- `1 + :rand.uniform(5)` = 2..6（LPC `1+random(5)` = 1..5）；要 1..5 直接 `:rand.uniform(5)`。
- Elixir map 里 `%{atom: v, "str" => v}` 语法错；关键字形式必须最后。
- `chinese_number` 的 `c_num` 须含 11 项（index 10 = 十）。
- LPC `age_month()`：`mud_age` 超 12 月后恒返回 1（原样保留，勿「修正」）。
- 玩家自投递 tick 必须注册在 `Kantele.Character.Events`（`CommandController.event/2`），注册到 `NonPlayerEvents` 永远不触发；加路由级断言测试。
- LPC `GetLeap()` 返回 1/0 作数组下标，不能用布尔代替；`LunarCalendar.leap_index/1` 才是原式。
- LPC `lunar()` 的 Gan/Zhi 是**日干支**（2024-02-10 甲辰日），不是年干支，勿「修正」。
- `Helpers.render_to_player/2` 返回新 conn；倍率叠加中忘记接住会丢提示（武庙农历分支已踩）。
- `render(CommandView,"text",…)` / `text/2` 返回**新 conn**（输出写进 `conn.output`）；忘记 `conn = text(conn, str)` 会整段丢输出（`look2` 的 `look_living_body` 已踩）。
- 命令路由**按注册顺序先到先得**，且 `parse("look", :run_bare)` 只匹配字面量「look」**不查词边界** → 新增同前缀命令（如 `look2`）必须注册在**前面**，否则被吃掉。
- `Attributes.per/2` 的 opts 形状是**刻意**的：`{:tattoo, "per"}` / `{:reborn, "per"}` **元组键** + `:apply` 下**字符串**键；照抄 `who3` 的 opts 会让纹身/临时加成静默失效。
- `Age.int_env` / `PlayerMeta.env` 只认 **atom 键**（`:mud_age` / `:born`），不是字符串键。
- Elixir map 字面量里 keyword 项必须排在 tuple 键项**之前**（`%{a: 1, {:b,2} => 3}` 语法错）→ 用 `Map.put/3` 链。
- 同一函数内 `if` 里 `str = pro <> … <> str` 会 **shadow** 外层 str → 前缀丢失；写成 `str = if … do … else str end`。

## 2026-12-13 夜 二次缺口审计（特殊类型 + 未覆盖命令目录）

- **P1 执法精灵/叛师追杀**：`punishd.c` + `punisher.c` + 20 门派惩罚者 + 侠客岛张三/李四 + 捕快 + `combat/need_punish`（2/8 次阈值）全缺；EX 只有 betrayer/killer/Prison。Task #4，`docs/执法精灵与叛师追杀移植计划.zh-CN.md`。
- **P1 玩家店铺**：`shopd.c`（1273 行）+ `waiter.c` + `shop.c`；15 城市店铺 owner/goods/invite/ban/balance/vendor_score/1% 税/离线结账。EX 只有静态 `*_shop`、NPC goods、baitan 摊位。Task #5，`docs/玩家店铺系统移植计划.zh-CN.md`。
- **P1 黑森林 VRM**：`vrm.c` 940 行 10×10 迷宫，`death/heisenlin.c` 接 `jimiesi`↔`baihuxue`；EX death.ucl 无 heisenlin，两端断链；gaochang 12 房 `maze` 标记丢失，recall/rideto 无 maze 门。Task #6，`docs/黑森林虚拟迷宫VRM移植计划.zh-CN.md`。
- **P3 record**：`cmds/usr/record.c`；EX 无命令，`state/fish|hunt|zhenjiu|sleep|go|beg|pk|pk_win|puzzle`、`over_quest/liandan_quest`、`mark/job_transit1/2`、`mark/job_mine2` 等计数器未建模。Task #7，`docs/record-游戏记录移植计划.zh-CN.md`。
- **P3 巫师/管理命令**：`cmds/{adm,arch,imm,wiz,test}` 121 个，EX 37 个，缺 84 个；A 类可移植、B 类 LPC VFS 归架构差异、C 类 IP/隐私默认不做、D 类启动/调试按需。Task #8，`docs/巫师管理命令补齐计划.zh-CN.md`。
- **非缺口**：`buildroom`（随 build 永久不做）、`producing`（无使用者）、`chklog/dump/linux/loadall`（LPC VFS）、`ipname/sameip/ip`（无 IP 访问器）。
- 建议顺序：#6 VRM → #4 执法精灵 → #5 店铺 → #7 record → #8 巫师命令。未跑全量回归。

## 详细笔记索引
- `traps.md`：易错项（勿「修正」）—— hit_ob / skill_improved / 多段 do_attack / RNG / loader gate / 存档 / craze 等硬约束与提交哈希。
- `.workbuddy-ai/memory/<日期>.md`：逐日工作日志（append-only）。
