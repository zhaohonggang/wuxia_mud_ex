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

## 新手拜师指南 Stage B / B3 进度（2026-12-04）
- Stage A（中文标注）+ B0/B1（结构审计）+ B2（行为缺口）已完成；B3 批次 1/2/3 已完成，均未提交。
- B3 批次 3（Task #1639）：太极剑 `taiji_jian.ex` 招式表核实；`chan`/`sui`/`zhuan` 清 TODO 措辞；`jia`/`zhenwu` 完成门槛、消耗、忙乱、目标侧结算与文案保真迁移。
- B3 批次 4（Task #1640）：`taiji-quan/{zhen,yin,ji,zhan}` 四门字诀完成空手/准备/目标门、分支内力/忙乱回执、命中与伤害；`dian` 转 #1641（疗伤目标选择架构），`tu` 转 #1642（多目标/10 层授予/eff_msg）。
- B3 批次 5（Task #1643）：`chongyang-shenzhang/lian`、`jifeng-cixuefa/cang` 复核清 TODO；`lansha-shou/po` 补 `sha_poison`（按条件名落槽，`jiali` 经事件传入）。
- B3 批次 6（Task #1644）：`wai-bagua/zhen` 忙乱 rng；`baisheng-quan/kai` 与 `bazhen-zhang/yin` 补目标名广播/副手门；`shangjia-dao/juan`、`bagua-dao/{mang,sha}` 补目标死亡门；`jinbiao-jue/huan` 转 #1645。
- 当前审计：`doc_skill_todo 424`、`doc_perform_todo 107`、`missing_skills 0`、`missing_performs 0`、`npc_data_gaps 0`、`gate_order_gaps 0`、`dead_perform_grants 2`。
- 回归状态：批次 6 定向 7/0；战斗目录 2320/0；登记 `docs/待全量回归清单.zh-CN.md` #176。
- 下一：继续指南顺序的下一个 perform（当前最前为 `jinbiao-jue/huan` 之外的 `bazhen-zhang/yin` 后续条目；#1641 疗伤架构、#1642 太极图、#1645 金镖诀暗器仍挂起）；全量回归与 commit/push 仍待用户明确授权。

## 保真度审计（Task #1497）
- 已闭合：苗家 `min_shen`；古墓/红花会 directional 文案；少林剃度 E/F/G/H（#1045）；`check_poison` get/wear 路径；`killer` 条件注册；`calc_level` RNG；`find_valid_room/1`；`NAME_D` 集成。

## F_MASTER 师父缺口审计（Task #1584 / #1585 / #1582） — 2026-12-03
- LPC `kungfu/class/` 共 299 个 `inherit F_MASTER` NPC（45 个门派）；文档 §2（2.1–2.43）+ §1.5 已收录 67 位，**未收录 228 位**（约 78%）。
- 缺口最大：少林 47、全真 14、峨嵋 14、日月 13、丐帮 11、段氏皇族 11、红花会 10、大轮寺 6、明教 6、神龙 5、华山 9（已补写 §2.113–2.119 Task #1594、§2.153–2.154 Task #1608）、逍遥 7、梅庄 4（已补写 §2.127–2.130）、衡山 4（已补写 §2.131–2.134，Task #1597）、铁掌帮 2（已补写 §2.135–2.136，Task #1598）、玄冥谷 2（已补写 §2.137–2.138，Task #1599）、云龙门 2（已补写 §2.139–2.140，Task #1600）、八卦门 3（已补写 §2.141–2.143，Task #1601）、桃花岛 1（已补写 §2.144，Task #1602）、灵鹫宫 3（已补写 §2.145–2.147，Task #1603）、金钱帮 1（已补写 §2.148，Task #1604）、黄河帮 1（已补写 §2.149，Task #1605）、慕容世家 2（已补写 §2.150–2.151，Task #1606）、密宗 1（已补写 §2.152，Task #1607）、商家堡 1（已补写 §2.155，Task #1609）、欧阳世家 1（已补写 §2.156 Task #1610，余下未统计）、昆仑 4（已补写 §2.157–2.160 Task #1611）、凌霄城 10（已补写 §2.161–2.170 Task #1612）、五毒教 6（已补写 §2.171–2.176 Task #1613）、大理段家 1（枯荣大师，已补写 §2.177 Task #1614）、武当派 8（§2.178–2.185 Task #1623）、嵩山派 3 + 古墓派 2 + 星宿派 1 + ultra 4（§2.186–2.195 Task #1626）。
- **F_MASTER 覆盖度已闭合**：299/299 位 LPC F_MASTER 全部在文档中可查（§2 详细条目或 §1.5 老师表）。文档 §2 现有 **195 条（2.1–2.195）**，`## 3. 门派原型列表 (sects.ex)` 位于 docs 第 **13425** 行。
- 剩余待办（保真缺口）：**无**。Task #1624 / #1625 / #1627 经复核均为误判（只查了 `clone_lib.ucl` 角色模板或只按引号 grep，未查 zone 文件）：武当 guxu/shan/xi/yin 的 `apprentice` 块在 `data/world/wudang.ucl`、独孤求败实体在 `data/world/huashan.ucl`、莫声谷落位在 `data/world/wudang.ucl` `nanyanfeng`，均已存在。回归测试 `inquiry_sect_masters_test.exs:1531` 锁死 loader 门控归一，`:1576` 按「名字 + room_id」锁定 8 位武当落位。
- 产出：`docs/新手拜师门派指南-FMASTER覆盖度缺口报告.zh-CN.md` + `tools/undocumented_masters.json`。
- 数据异常（不自动修正）：`riyue/dongfang/dongfang.c` 东方不败 `set_name(HIR...) ` 带色码；`honghua/lu.c` 陆菲青 `create_family("武当派")` 源数据误植（实属红花会）；`tianlongsi/bencan...c` create_family="大理段家" 但文档收录于天龙寺（已按全名视为收录，仅枯荣大师缺）；`lingjiu/zhuo.c`（一字慧剑门）/`lingjiu/zuo.c`（无量剑派）已在 §1.5 收录。
- 下一步：文档侧无待办。剩余动作均需用户明确授权 —— 全量回归（UG-12，挂在 `docs/待全量回归清单.zh-CN.md` #168）、git commit/push（随带 `character_metadata_backup.sql`）。
- 落位核查（全部已落位，勿再误判）：武当 8 位在 `data/world/wudang.ucl` 的 `room_characters` 均以 `{ id = characters.<id>.id }` 引用——谷虚/宋远桥 `sanqingdian`、莫声谷 `nanyanfeng`（含「本派禁地」`valid_leave`）、张翠山 `jiejianyan`、张松溪 `donglang1`、俞岱岩 `gaotai`、殷梨亭 `caolianfang`；陆菲青在 `kaifeng.ucl` `road4`。
- 全量回归（UG-12）仍待用户明确授权，挂在 `docs/待全量回归清单.zh-CN.md` #168。

## check_poison 实现（LPC daub.c/get.c/wear.c 对齐）
- `daub_command.ex`：`apply_poison_to_hand/6`、`apply_poison_to_equipment/8` 的 daub map 新增 `"who_id"` 和 `"type"`；新增公开 `check_poison/5`：自豁免（`who_id==character.id`）→跳过；`lvl = force + poison/2`；`lvl < 100 或 lvl < level`→`ConditionEvent.apply_poison_condition/3`+中毒文案；否则抵抗文案（按 `level>120` 和 `iknow` 分支）。返回 `{:skipped|:resisted|:poisoned, conn}`。
- `wield_command.ex`：`equip_armor/2` 装备成功后若 `armor_type != "hands"` 且 `item_instance.meta["daub"]` 存在，调用 `check_poison/5`（`iknow=false`）；`:poisoned` 时从 inventory 实例 meta 删除 `"daub"`。`armor_slot/1` 改用 `Kalevala.Meta.get(meta, "armor_type")`（meta 键可能为字符串）。
- `item_command.ex`：`get_item/4` 拾取后若 `item_instance.meta["daub"]` 存在，调用 `check_poison/5`（`iknow=false`）。`get_carried_character/3` 背起重角色/尸体后，若 entry 或角色快照带 daub，调用 `check_poison/5`（`iknow = 玩家名+"的尸体" == 尸体名`）。
- 测试：`daub_command_test.exs` 增加 `check_poison` 单元测试（已绿）；`item_command_test.exs`/`wield_command_test.exs` 增加 get/wear 中毒触发测试（部分失败，待修复）。
- 数据字段：`item_instance.meta["daub"]` = `%{"level","duration","remain","id","name","who_id","type"}`；护甲槽位 `~w(cloth head feet waist hands neck cloak finger)`，`hands` 跳过中毒检测（LPC wear.c:101）。

## 已知既有红（非本批引入，不修）
- `inquiry_sect_masters_test.exs`、`honghua_teaching_test.exs`：32 位 BEAM eheap_alloc 中止，环境债。`inquiry_sect_masters_test.exs` 整文件跑还命中 18 项既有红（stale GAP 占位断言等）；按 `文件:行号` 单跑相关用例必绿。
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
- **NPC 数据有双源**：`data/world/clone_lib.ucl` 是角色模板库，`data/world/<zone>.ucl`（如 `wudang.ucl`/`huashan.ucl`/`songshan.ucl`）是 zone 文件、`room_characters` 实际加载源。查缺口必须两处都查，只看 clone_lib 会误判「LPC 有、UCL 无」（Task #1624/#1625 踩坑）；补数据也只补 zone 文件，clone_lib 不重复写，否则双份真相易分叉。
- **查「NPC 是否落位」必须用点号形式**：`room_characters` 里的引用是 `{ id = characters.<id>.id }`，不是带引号的 `"<id>"`。只 grep `"wudang_mo"` 会漏判为「未落位」（Task #1627 踩坑，实际 `wudang.ucl` room `nanyanfeng` 早已落位）。
- `wudang.ucl` 张翠山 `apprentice` 块含 `class = "taoist"`，但 LPC `shan.c` 收徒后不 `set("class")` —— 既有数据多余应用，未擅改（会影响既有存档职业）。
