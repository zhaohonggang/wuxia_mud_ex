# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态（B3 批次 1–50 已提交推送，HEAD == origin/kalevala；批 51 待提交）
- 最近提交：批 49 `a8c65948`、批 50 `8354a0b9`。审计基线：missing_skills/performs、doc_*_todo、npc_data_gaps、gate_order_gaps、all_*_modules_todo 全 0；dead_perform_grants 2（预期：tiexian-quan/jia、tie-zhang/ying）。
- 已全量实装：`practice_check/1` 514（余 218 跳过）、「极意」25、`query_effect_dodge/1` 8/8、`query_neili_improve/2` 72/72；`hit_ob/5` 首批 8。清单见日志与 git log。
- 回归登记 `docs/待全量回归清单.zh-CN.md` #177–#185。`tmp/perf_out/` 574 个骨架与 lib 重复，待定去留。
- 挂起（等授权/架构）：#1641 疗伤目标选择；#1642 taiji-quan/tu 多目标10层；#1647 多段 do_attack 桥接；UG-12/#168 全量回归待授权。

## 保真度审计/闭合项
- Task #1497 四项闭合（check_poison get/wear、killer 条件、calc_level RNG、find_valid_room/1、NAME_D）。
- Task #1584/#1585/#1582 F_MASTER：299/299 位 LPC 师父文档可查；数据异常不自动修。

## 已知既有红（不修）
- inquiry_sect_masters_test.exs / honghua_teaching_test.exs：32位 BEAM eheap_alloc 环境债，单跑文件:行号必绿。
- sect_master_test.exs：2 项 DamoGate min_int<35 失败（#997 通用硬门 vs 达摩 warning-only），非本批引入。
- character 目录 11–13 项失败（Equipment/Carry 的 `if cloth_snap and ...` BadBooleanError、Vote/KaoFire 偶发）；HEAD 基线同跑复现，非本批引入。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（lib/kantele/world/loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 要 no_min_shen=true。
- 乐器/技艺类 LPC `query("jing")` 绝对阈值门必须建模；`query_temp("handing")`+`valid_as_*` 物件门可省略（留注释）。`practice_cost() == nil` → learn_command 禁练，有真实消耗不得为 nil。
- 「极意」末式是 `@actions` 之外的独立 map（表长 = LPC entries − 1）；剥离 RED/NOR 色码；LPC 未给字段不得补全；`@impl true` 加在 query_action/3 而非 ultimate/0。
- `hit_ob/5` 返回 `{追加创伤, 文案, affects, extra}`；extra 仅 plain_damage/victim_neili/attacker_neili；`"busy"` 只给防守方；LPC `return 整数` → plain_damage。契约拿不到攻击方自伤/自身 busy、对方 prepared、性别、query_condition/temp、房间武器对象；17 模块待架构（多段 do_attack 属 #1647）。
- `query_effect_dodge/1` 引擎实调，LPC 8 个全部实装（批 50 补 7 个），覆盖 8/8；`query_effect_parry/1` 无调用点。
- Skill 新增回调必须同时进 `@optional_callbacks` 和 `defoverridable`，否则 use 宏的 catch-all 默认值让所有实现成为不可达子句。
- `query_neili_improve`：LPC `me->query("sex")` 是房事记录映射（`meta.env.sex`），非空即真，**不是性别/婚姻**；公式逐步整除，照抄 `div(div(lvl*lvl*a*b,100),200)`；3 处技能 id 笔误（fushang/xiyang/yunv）照抄。
- LPC && 拒绝 = OR 准入 → UCL any_min_skills；换行 {nl}；key 不许数字（`_secondary`）；CallOut.schedule 回调须 public。
- LPC random(n)=0..n-1；ex `:rand.uniform(n)`=1..n。Enum.each 里 broadcast_vision 丢 conn，须 Enum.reduce；put_character 后读 meta.carrying 用 `conn.private.update_character || conn.character`。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。
