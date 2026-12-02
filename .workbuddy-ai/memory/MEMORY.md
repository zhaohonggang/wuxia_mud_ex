# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## 当前待办
- #992 洪七公 accept_object、#977/#978 五毒教 do_show、#1441 engage_rule、#1442 render_emote/item_resolve、#1297 字符转让：已完成，待 commit/push（需用户明确授权 + `character_metadata_backup.sql`）。
- UG-05 #908：已 commit `f78d5979` 并 push `kalevala`，第 158 批 `✅ 已实现 · ⏳ 待全量回归授权`。
- UG-05 #909：黄药师 no_teach 三条件解锁已完成（第 159 批），**未 commit**，待授权。
- UG-05 #911：桃花岛带路过阵/离岛/桃花迷阵已完成（第 160 批，91 定向 0 失败），**未 commit**，待授权。
- 下一：UG-05 #912（chen/mei 互救 kill_ob + accept_fight/accept_hit）、天龙寺 #915（鸠摩智静态放置 + 枯荣战动态生成）、#919（NPC 银两字段，注：计划日志称已随 #929 建模，需复核）。

## 已完成（不动）
- **UG-05 #911 桃花岛带路/离岛/迷阵**（第 160 批）：新建 `trap/taohua_maze.ex`（tao0 迷阵完整 valid_leave：弟子或奇门五行>=150 一步出阵，否则 30 步 + 每步 15 气伤/气创 + 花瓣广播；`{:vision,...}` 新副作用落 `trap_event.ex`）；新建 `inquiry_handlers/taohua_guide.ex`（feng ask_learn 校验 `can_learn/huang/count`、ask_me 四门，带人传送 damen + NPC 回 startroom）、`taohua_leave.ex`（huang 离岛：本门拒绝、他派送 haitan）；注册两个 kind。**关键数据修复**：删除 `taohua.ucl` 的 `characters "huangyaoshi"` 重复块（dating 大厅原有**两个黄药师**），统一到 `clone_lib` 的 `taohua_huang`（补 `meta.guarder` + no_teach 的 mark/learned）。feng 学艺/投师/拜师、huang 离岛 UCL 全部切换。定向 91/0。
- **UG-05 #909 黄药师 no_teach 三条件解锁**（第 159 批）：`clone_lib.ucl` 的 `taohua_huang.teach.no_teach` 三技能（bibo_shengong: bihai_chaosheng/chuixiao_jifa=119；tanzhi_shentong: qimen_wuxing/jingluo_xue/finger/throwing=119；count: mathematics=99），各带 mark/learned/locked。`sect_master.ex` 既有 `min_skills` 复合门（AND，严格大于）直接支撑，零 ex 代码改动。测试 `taohua_huang_no_teach_test.exs` 8 例。**坑**：`"huang"` 别名被 10 个角色共用（黄真/黄蓉/黄药师…），`Enum.find` 会取错，必须用唯一别名 `taohua_huang` 定位。
- #992 洪七公 accept_object 食物/情侣链（LPC hong.c:940-1050，12 门逐条对应，零简化）：新建 `lib/kantele/world/hongqigong_accept.ex`；`give_event.ex` rule_hit/dispatch + `result_character_object/2`（instance_id/can_learn_set/improve_skill_batch/message）+ `hongqigong_spouse_grant/2`；`give_command.ex` room/give 新增 from_* 字段；`events.ex` 注册 `hongqigong/spouse_grant`；`room.ex` GiveRequestEvent 透传 from_*；`clone_lib.ucl` gaibang_hong accept=`{kind="hongqigong"}`，8 食物项补 food_supply/level/by。`mix compile` 通过，`validate_ucl.py` 通过。
- #1441 `engage_rule.ex deny_msg/4`；#1442 `sect_master_grant.ex render_emote/2` + `item.ex missing_item/1`
- #977/#978 五毒教 do_show：完成，未 commit/未全量回归（第 156 批）
- #1297 字符作为可转让实体：commit 9e8cbd79 已推 kalevala，等全量回归授权
- #1398/#1405/#1406 门派指南：完成，第 2 节覆盖 36 门派（42 师父）；yaowang/pixie/song 无师父机制
- #1371 挑战缺口移植 G-1~G-8：12 测试全过
- #1411~#1415 掉落/书籍通道：完成（第 151~154 批）

## 已知既有红（非本批引入，不修）
- `inquiry_sect_masters_test.exs`、`honghua_teaching_test.exs`：32 位 BEAM eheap_alloc 中止，环境债，单跑必过

## 易错项（勿"修正"）
- 黄药师唯一实体是 `clone_lib.ucl` 的 `taohua_huang`（含 teach/18 grant/离岛/apply/chat/guarder）；`taohua.ucl` 的 `huangyaoshi` 重复块已删，别再按 `characters.huangyaoshi.id` 引用。别名 `"huang"` 被 10+ 角色共用，测试定位用 `taohua_huang`。
- `Teleport.teleport/2` 经 `put_character` 暂存，读移动后房间要用 `conn.private.update_character || conn.character`。
- `Helpers.family_name/1` 只认 `meta.family` 为 **map**（`%{name: ...}`），字符串会被当 nil。
- LPC `command("hmm")` 在 emote 表无定义（`data/emoted.o` 查无），是 no-op，勿编造「哼了一声」。
- `trap.ex` 的 `{:vision,...}` 副作用由 `trap_event.ex` 执行，`$N`→`{npc}` 由 `broadcast_vision/4` 归一。
- LPC `random(n)`=0..n-1，`:rand.uniform(n)`=1..n。`1+random(5)`→`:rand.uniform(5)`；`10+random(10)`→`9+:rand.uniform(10)`。
- `Enum.each` 里 `broadcast_vision` 丢 conn，必须 `Enum.reduce`。
- `put_character` 后 `conn.character` 是旧快照，读 `meta.carrying` 用 `conn.private.update_character || conn.character`。
- 门控只在 NPC 进程读玩家快照；跨进程 meta 改须经 `give/result` 回执由玩家进程落地。
- LPC `improve_skill("martial-cognize",1500000)` 为批量加点，ex 直接 `Map.put(stats.skills,...,+1_500_000)`，不走 `LearnGate.improve_skill/2`。

## Task #992：hong.c accept_object 门序（12 门，逐条对应）
1. `!food_supply` → 拒收「你给我这个干啥？」
2. `!intp(level)||level<1||!stringp(by)` → 拒收「这东西看上去也没啥特别的，你自个留着吧。」
3. `lv<100` → 拒收「这东西你还是自个留着吧。」
4. `lv<120` → 拒收「味道不错，可还是稍微欠那么点儿火候。」
5. 赞美广播「尝了几口，直咂舌头，连声称赞。」（落地后继续）
6. `from_id!=by` → 收下「可惜不知道是谁做的，有空可得给我引见引见。」（不授）
7. `gender!="女性"` → 收下「想不到你一个大老爷们手艺也不错。难得，难得。」（不授）
8. `family_name==丐帮` → 收下「帮里有你这样的人真不错，以后就靠你多照顾了。」（不授）
9. `can_learn/hong/xiaoyaoyou>=1` → 收下「又给老叫花解搀来了？多谢，多谢。」（不授）
10. 授 xiaoyaoyou(can_learn=1)+improve_skill("martial-cognize",1500000) 给给予者
11. `lv>=200` 情侣链：couple/id 在线且配偶非丐帮 → 授 xianglong-zhang+improve_skill 给配偶
12. destruct(ob)，return 1

## 关键数据字段
- `item_instance.item.attrs`：UCL `meta`，存 food_supply/level/by
- `data.from_*`：`give_command.ex` room/give 字段，`room.ex` GiveRequestEvent 透传至 NPC 进程
- 玩家侧 meta：`SpouseSadness.couple_id/1`（env["couple/id"]或 spouse.id）、`SpouseSadness.gender/1`（env["gender"]）、`Helpers.family_name/1`（meta.family.family_name）
