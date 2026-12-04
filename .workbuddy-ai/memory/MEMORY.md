# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 必须明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。

## 当前待办
- UG-05 批次 #161–#166 全部已 commit `fc27f6a0` 并 push `kalevala`，`HEAD == origin/kalevala`。
- **Task #1497 保真度审计 — 全部四项已闭合**：
  - `check_poison` get/wear 路径：43 tests 全绿（daub_command_test + item_command_test + wield_command_test）。
  - `killer` 条件注册：`Kantele.Character.Killer` daemon 已建，已注册到 `ConditionRegistry` `@daemons` + `@chinese_names`。
  - `calc_level` RNG：`lib/kantele/npc/ultra.ex:347` 已移除 `fn _ -> 1 end`，改用默认 `&:rand.uniform/1`。
  - `find_valid_room/1`：`lib/kantele/feature_damage.ex:650` 已用 `ZoneCache.get/1` 替换 no-op 占位。
  - `NAME_D` 集成：`lib/kantele/character/commands/changeuser_command.ex` 已接入 `NameD.remove_name/2`、`NameD.invalid_new_name/1`、`NameD.map_name/2`；`-f` 强制时跳过重复检查；moduledoc 已更新。
- `mix compile`：干净通过。
- 定向测试：changeuser_command_test (10/0)、feature_damage_test (10/0)、daub+item+wield (43/0) 全绿。
- 下一：继续 UG-05 待办队列中首个未实现项；全量回归（UG-12）仍待用户明确授权。

## 保真度审计（Task #1497）
- 已闭合：苗家 `min_shen`；古墓/红花会 directional 文案；少林剃度 E/F/G/H（#1045）；`check_poison` get/wear 路径；`killer` 条件注册；`calc_level` RNG；`find_valid_room/1`；`NAME_D` 集成。

## check_poison 实现（LPC daub.c/get.c/wear.c 对齐）
- `daub_command.ex`：`apply_poison_to_hand/6`、`apply_poison_to_equipment/8` 的 daub map 新增 `"who_id"` 和 `"type"`；新增公开 `check_poison/5`：自豁免（`who_id==character.id`）→跳过；`lvl = force + poison/2`；`lvl < 100 或 lvl < level`→`ConditionEvent.apply_poison_condition/3`+中毒文案；否则抵抗文案（按 `level>120` 和 `iknow` 分支）。返回 `{:skipped|:resisted|:poisoned, conn}`。
- `wield_command.ex`：`equip_armor/2` 装备成功后若 `armor_type != "hands"` 且 `item_instance.meta["daub"]` 存在，调用 `check_poison/5`（`iknow=false`）；`:poisoned` 时从 inventory 实例 meta 删除 `"daub"`。`armor_slot/1` 改用 `Kalevala.Meta.get(meta, "armor_type")`（meta 键可能为字符串）。
- `item_command.ex`：`get_item/4` 拾取后若 `item_instance.meta["daub"]` 存在，调用 `check_poison/5`（`iknow=false`）。`get_carried_character/3` 背起重角色/尸体后，若 entry 或角色快照带 daub，调用 `check_poison/5`（`iknow = 玩家名+"的尸体" == 尸体名`）。
- 测试：`daub_command_test.exs` 增加 `check_poison` 单元测试（已绿）；`item_command_test.exs`/`wield_command_test.exs` 增加 get/wear 中毒触发测试（部分失败，待修复）。
- 数据字段：`item_instance.meta["daub"]` = `%{"level","duration","remain","id","name","who_id","type"}`；护甲槽位 `~w(cloth head feet waist hands neck cloak finger)`，`hands` 跳过中毒检测（LPC wear.c:101）。

## 已知既有红（非本批引入，不修）
- `inquiry_sect_masters_test.exs`、`honghua_teaching_test.exs`：32 位 BEAM eheap_alloc 中止，环境债，单跑必过。
- `sect_master_test.exs`：2 项 DamoGate `min_int<35` 失败（通用 #997 `min_int` 硬门与达摩 warning-only 语义冲突），非本批引入；此前记「5 项」应更正为 2 项。

## 易错项（勿"修正"）
- Loader `gate_order` 有白名单（`lib/kantele/world/loader.ex:~2238`）：新增值必须加入，否则静默回落 `permit_first`（桑三娘 `lpc_riyue_sang` 曾踩坑）。
- 阴面门派 apprentice 必须 `no_min_shen=true`，否则缺省 `min_shen=0` 拒绝所有负侠义玩家（桑三娘原缺此字段）。
- LPC `&&` 拒绝条件（两技能都低才拒）= OR 准入门，应映射 UCL `any_min_skills`（任一≥阈值即过），不要用 `min_skills`（AND）。
- UCL 字符串换行是字面量 `\n`；Loader 不反转义；#1045 新文案用 `{nl}`，由 `give_item.ex:render_say_text/2`、`npc_reply.ex:reply/1` 还原。
- UCL Elias key 不允许数字：`min_skill_levels_2` 报错，用 `_secondary` 后缀。
- Loader 对 UCL map 可能产出 atom/string 混合键，门控代码 `Map.get/2` 双形态兼容。
- `CallOut.schedule` 回调必须 public：`CallOutEvent` 先 `function_exported?/3` 再 `apply/3`，`defp` 会静默跳过。
- 房间快照判同体用 `id` 或「名字 + 别名」，不要单独用 pid。
- LPC `random(n)`=0..n-1；ex `:rand.uniform(n)`=1..n；`base+random(sides)` → `base + :rand.uniform(sides) - 1`；`:rand.seed(:exsss, {a,b,c})` 是 OTP25 写法。
- `coagent/help` 的 `help_msg` 表示 LPC `kill_ob` 覆写路径（同房间、不运功、不追击）；无 help_msg 才走 `coagent.c#start_help`。
- 黄药师唯一实体是 `clone_lib.ucl` 的 `taohua_huang`；别名 `"huang"` 被 10+ 角色共用，测试定位用 `taohua_huang`。
- `Teleport.teleport/2` 读移动后房间用 `conn.private.update_character || conn.character`。
- `Helpers.family_name/1` 只认 `meta.family` 为 map，字符串当 nil。
- `Enum.each` 里 `broadcast_vision` 丢 conn，必须 `Enum.reduce`。
- `put_character` 后 `conn.character` 是旧快照，读 `meta.carrying` 用 `conn.private.update_character || conn.character`。
- 门控只在 NPC 进程读玩家快照；跨进程 meta 改须经 `give/result` 回执由玩家进程落地。
- LPC `improve_skill("martial-cognize",1500000)` 为批量加点，ex 直接 `Map.put(stats.skills,...,+1_500_000)`，不走 `LearnGate.improve_skill/2`。
- UCL `apprentice.class` 是**收徒后职业继承**；`require_class` 才是**准入门**。二者不可互换（宝象/胜谛曾用错）。
- `npc_shop_event.ex` 中 `deny_all=true` 先于 `teach.family` 处理：只写 `teach.family` 而无 `apprentice` 的 NPC 会被误收徒（洪安通/慕容龙城曾踩坑）。
- LPC `wuyazi.c:143-180` 珍珑 `pass_zhenlong` 分支在 `command("recruit")` 后直接 `return`，**不调用 permit_recruit**，也不检查 force/dodge/int/exp；ex `family_event.ex` 已改为直接 `accept/5`，勿再送回 `recruit_gate?/3`。
- LPC `ding.c:168-199` 丁春秋是两步收徒：数字门后先落 `pending/flatter`；`flatter` 必须同时含「星宿老仙」与「德配天地/威震寰宇/古今无比」之一才 recruit。
- LPC 非 bonze 分支不一定只是拒绝：血刀老祖/善勇/宝象/胜谛会先 `set_temp("pending/join_bonze", 1)` 再拒；UCL 用 `class_deny_pending` 显式开启，`SectMaster` 返回 `{:error_with_temp,...}` 由 FamilyEvent 落 temp。
- LPC 宝象/胜谛 `shen > 0` 是 `say` 后 `kill_ob`，不是普通 `max_shen` 拒绝；UCL `max_shen_kill=true`，FamilyEvent 借 `family/result` 回执的 `master_pid` 调 `NpcAttack.kill_ob/2`。
- 血刀老祖/金轮法王 LPC 门序是 `class → exp → shen → 技能`；缺省 `permit_first` 把 `max_shen` 提前，必须用 `gate_order="lpc_xuedao_exp_first"` 并加入 Loader 白名单。
- `family_event.ex` 的 `PlayerMeta` 必须 alias `Kantele.Character.PlayerMeta`；旧 `alias Kantele.Character` 指向不存在模块，`put_temp/3`、`put_mark/3` 运行时必崩。
- `mix format` 单个大文件可能重排大量无关代码（`sect_master.ex` 曾产生 50+ 行格式噪声）；改共享大文件时只格式化改动片段或先 `git checkout` 后最小重贴，避免污染 diff。
