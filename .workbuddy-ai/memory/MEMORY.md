# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## 当前待办
- UG-05 #908：已 commit `f78d5979` 并 push `kalevala`，第 158 批 `✅ 已实现 · ⏳ 待全量回归授权`。
- UG-05 #909 + #911：已 commit `22c7c5e4` + `21646b57` 并 push `kalevala`，第 159/160 批 `✅ 已实现 · ⏳ 待全量回归授权`。
- UG-05 #912：chen/mei 互救已完成（第 161 批，12 定向 + 165 共享回归 0 失败），**已 commit `fc27f6a0` 并 push `kalevala`**。
- UG-05 #915：枯荣战中动态生成鸠摩智已完成（第 162 批，4 定向 + 66 相邻回归 0 失败），**已 commit `fc27f6a0` 并 push**。
- UG-05 #1045：少林道果 follow + 清乐/道象门控保真已完成（第 163 批，21 定向 + 96 give_item 回归 0 失败），**已 commit `fc27f6a0` 并 push**。
- UG-05 #1492：少林木人实体 + 道果修理演出链已完成（第 164 批，13 定向 + 154 相邻回归 0 失败），**已 commit `fc27f6a0` 并 push**。
- **UG-05 血刀老祖 accept_object + unconcious**（第 165 批，7 定向 + 53 相邻回归 0 失败）：`laozu.c:817-837` 补齐。`unconcious="die"`（LPC `unconcious(){die;}`，#977 同款引擎承接）；`accept` 由 `kind="any"` 全收改为 `[{kind="xuedao_laozu"}]` 只收血刀（id=="xuedao"），`loader.ex` accept kind 白名单加 `"xuedao_laozu"`，新建 `xuedao_laozu_accept.ex` 处理拒收/嫡传分台词「不错/很好」+ destruct 等价。**顺修同路径潜在 `CaseClauseError`**：gaibang `rule_hit` 返回裸 `:gaibang_jian` 与内层 case 的元组 `{:gaibang_jian}` 不匹配，改为返回元组。**已 commit `fc27f6a0` 并 push**。
- #1041/#1042 已复核 **实际已实现**（`luohan_zhen.ex`/`luohan_zhen_coordinator.ex` + `shaolin_du_accept.ex` + UCL `kind="luohan_zhen"`/三老 accept），少林计划文档 §2 表格已同步标 `✅ 已实现`（§8 实现记录已补）；**已删除重复任务 #1307/#1322**（#1308/#1324 completed 已覆盖）。
- **第 166 批 accept 规则管线断链修复**（#992 洪七公 / #995 简长老 / #165 血刀老祖）：8 处断链已修——① loader accept 白名单补 `hongqigong`/`gaibang_jian` + 单 map 子句；② `room.ex` GiveRequestEvent 补透传 `from_family_beggarlvl`/`from_gongxian`/`from_temp_have_cloth`/`from_temp_newtitle`/`from_master_id`；③ `Item.Meta` 加 `food_supply`/`level`/`by` + loader 读取；④ 两 handler 改 `Item.fetch/1`+`meta` / `item_instance.item_id`；⑤ hongqigong Gate1-4 改 tagged+case（原 cond 返回值被丢弃→拒收后仍授艺）；⑥ `not food_supply`→`not in [true,1]`；⑦ `return_reject` 空值安全；⑧ UCL `gaibang_jian` accept 改列表。**顺修既有缺陷**：jiumozhi 计数 `1+:rand.uniform(6)`(2..7) 改 `:rand.uniform(6)`(1..6)；`result_character_object` 的 `x and not y` BadBooleanError；`missing_item` callback_module nil→`Kantele.World.Item`（未知物品 get/eat/drop 会崩）。验证：validate ✅ / compile 0 / 新 14/0 + 定向 85+52+61+83+49+47 全 0 失败。**已 commit `fc27f6a0` 并 push**。
- 下一：继续 UG-05 待办队列中首个未实现项（161-166 批已全部落库）；全量回归仍待用户明确指示（`docs/待全量回归清单.zh-CN.md` 第 158-166 批）。
- 历史遗留（旧批次未 commit，需与用户确认是否仍有效）：#992 洪七公 accept_object、#977/#978 五毒教 do_show、#1441 engage_rule、#1442 render_emote/item_resolve、#1297 字符转让。注：#992/#1297 的改动已在后续批次中陆续落地，勿重复实现。

## 已完成（不动）
- **UG-05 #1492 少林木人实体 + 道果修理演出链**（第 164 批）：审计确认 **LPC 全库无 mu-ren 静态房间放置**（只 docs 示例/注释/xuan-ku 搬运），故只落 `clone_lib:shaolin_mu_ren` 原型，`damaged` 初值不写（LPC 未 set = 0）。新建 `daoguo_repair.ex` 五段回调 + do_back，全部 public；generation token 模拟 remove_call_out；`npc/daoguo_repair` 事件让木人进程清 damaged/归零 fight_times/恢复 eff_status_msg。`NonPlayerMeta` 补 leader/followers（修 #1045 NPC follow 落地 KeyError）；`taohua_guide.npc_step/2` 由 defp 改 def（修 #911 CallOut 静默跳过）。loader 新增 `temp:` 解析。定向 13/0，相邻回归 154/0。未 commit。
- **UG-05 #1045 少林道果 follow + 清乐/道象门控保真**（第 163 批）：`npc_reply.ex` 实现 dao-guo.c#ask_me 四步（少林门门 → say → 双向 follow/set-leader + follow/register → `我们走罢！` reply + temp 标记，旧 atom 标记并存）；`give_item.ex` 新增 `min_skill_levels_secondary`/`min_skill_deny_secondary`（清乐佛法 150 二次门）、`generation_skill_order`/`generation_skill_names`（达摩令 to_chinese 技能名）、`vision_actor="player"`（$N 留给 VisionView）；`clone_lib.ucl` 删达摩令非 LPC 的 guilty/min_int 门，道象金创药补逐字 bonze_drug_deny 与玩家视角广播。`{nl}` 由 `render_say_text/2` 还原；UCL key 禁数字，故用 `_secondary`。定向 21/0，give_item 回归 96/0。未 commit。
- **UG-05 #915 枯荣战中动态生成鸠摩智**（第 162 批）：#913 已有 `start_fight.spawn` 配置，但运行期两处静默失败——① `tianlongsi:jiumozhi` 是保留的 LPC 类路径，唯一实体在 clone_lib（`clone_lib:tianlongsi_jiumozhi`），`find_npc_definition/1` 精确 id/name 都落空；② `CharacterSupervisor.global_name/1` 返回 `{:global,name}`，旧代码传给 `:global.whereis_name/1` 恒 nil。修复：`find_npc_definition/1` 增加 zone+短名 alias 回退（只读 `meta.aliases`，不造静态重复实体）；`spawn_start_fight_npc/3` 改 `GenServer.whereis/1`。新测试 `tianlongsi_jiumozhi_spawn_test.exs` 4 例，覆盖无静态放置、路径解析、命中/未命中 50% 真进程生成。**坑**：枯荣 `chat` 的 `Message.generate_id/0` 先消耗 8 次 `:rand.uniform`，定向种子要按第 9 次骰子选。
- **UG-05 #912 陈玄风/梅超风互救**（第 161 批）：LPC 有两条**独立**路径，勿合并——① chen.c/mei.c `kill_ob` 覆写：`present()` 同房间 + `!guard->is_fighting()` → 广播 help_msg（`$N` = 帮手）+ `guard->kill_ob(ob)`，**没有 yun powerup、不跨房追击**；② `feature/coagent.c#start_help`（由 `feature/guarder.c:135` 调用）：`yun powerup` + 冷笑 / 异地扑出 + `random(2)` 应声。ex 用 `coagents[].help_msg` 是否非空区分两路：`loader.normalize_coagent/1` 落三键；`combat_event.notify_coagents/3` 只在非空时下传 help_msg；`coagent_event.help/2` 分流。rude 由房间侧 `Helpers.rude/1` 预计算随 ref 下传（帮手进程无完整快照）。测试 `taohua_chen_mei_coagent_test.exs` 12 例。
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
- UCL 字符串换行是**字面量 `\n`**（`scripts/lpc_converter.py:_escape_set_string`），Loader 不反转义；测试断言同样写字面 `\\n`，与 `beijing.ucl` 等既有 vision_text 一致。#1045 新文案改用 `{nl}`，由 `give_item.ex:render_say_text/2` 和 `npc_reply.ex:reply/1` 还原为真实换行；两套写法不可混用在同一个 handler 之外。
- UCL 的 Elias key **不允许数字**：`min_skill_levels_2` 报 `elias-unlexable key`，一律用 `_secondary` 等后缀。
- Loader 对 UCL map 可能产出 atom/string 混合键（`bonze_drug`、`not_living` 甚至为 `"true"` 字符串），门控代码统一 `Map.get/2` 双形态兼容，测试按实际形状断言。
- `CallOut.schedule` 的回调必须 **public**：`CallOutEvent` 先 `function_exported?/3` 再 `apply/3`，`defp` 会静默跳过（#911 冯默风回程即因此从未执行，第 164 批修复）。
- 房间快照判同体**不要用 pid 单独判等**：测试夹具/克隆可能让多个对象共用一个 pid；用 `id` 或「名字 + 别名」。
- LPC `random(n)`=0..n-1：`base+random(sides)` 在 ex 是 `base + :rand.uniform(sides) - 1`；`random(2)==0` 是 `:rand.uniform(2)==1`。`:rand.seed(:exsss, {a,b,c})` 才是 OTP25 写法。
- `coagent/help` 的 `help_msg` 表示 LPC `kill_ob` 覆写路径（同房间、不运功、不追击）；无 help_msg 才走 `coagent.c#start_help`（运功、冷笑、异地追击）。勿把两路混为一谈。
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
