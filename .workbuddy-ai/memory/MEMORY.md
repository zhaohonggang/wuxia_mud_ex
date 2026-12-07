# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态（B3 1–55 + F4 收尾已提交；批 56 待授权提交）
- 最近提交：批54 `66b7f202`、55 `ac7b6888`、F4 `5eb8658b`；批56 research 公式7项已验证未提交。审计基线全0（dead_perform_grants 2 预期）。
- F4 perform 728/728 全覆盖；protected 728 条；复核 PASS 727/FAIL 1（beiming_shengong/suck `.c` 乱码例外）。Plan A283/B283/C88/E60 完成。详见 `docs/F4-protected-review.zh-CN.md`。
- 已全量实装：practice_check 514（余218跳过）、极意25、query_effect_dodge 8/8、query_neili_improve 72/72、query_effect_parry 12/12、query_dodge_msg 67/67、query_parry_msg 10/10、difficult_level 26/26、research 公式7项；hit_ob/5 首批8。
- 回归登记 #177–#185。`tmp/perf_out/` 574 骨架重复，待定去留。
- 挂起（授权/架构）：#1641 疗伤目标、#1642 taiji-quan/tu 多目标10层、#1647 多段 do_attack、#1688 曲目 do_effect、#1689 research.c 前置门/knowledge/query_scale、UG-12/#168 全量回归。

## 保真度审计/闭合项
- #1497 四项闭合（check_poison get/wear、killer、calc_level RNG、find_valid_room/1、NAME_D）；#1584/85/82 F_MASTER 299/299 可查，异常不自动修。

## 已知既有红（不修）
- inquiry_sect_masters/honghua_teaching_test：32位 BEAM eheap_alloc 债，单跑绿。
- sect_master_test：2 项 DamoGate min_int<35 失败（#997 vs 达摩 warning-only）。
- character 11–13 项失败（Equipment/Carry BadBooleanError、Vote/KaoFire 偶发），HEAD 基线同跑复现。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 要 no_min_shen=true。
- 乐器/技艺 LPC `query("jing")` 绝对阈值门必须建模；`query_temp("handing")`+`valid_as_*` 物件门可省略（留注释）。`practice_cost()==nil` → learn_command 禁练。
- 「极意」末式独立于 `@actions`（表长=LPC entries−1）；剥离色码；未给字段不补；`@impl true` 加 query_action/3。
- `hit_ob/5` 返回 `{追加创伤,文案,affects,extra}`；extra 仅 plain_damage/victim_neili/attacker_neili；`"busy"` 只给防守方；LPC `return 整数`→plain_damage。17 模块待架构（#1647）。
- dodge/parry 引擎实调（combatd.c:561/636）；parry 上下文带 weapon_name/weapon_skill_type/family_name；持械/非剑/非明教门返回 0。
- Skill 新回调必须同时进 `@optional_callbacks` 和 `defoverridable`，否则 use 宏默认值使实现不可达。LPC 真实换行写 Elixir 字符串须转 `\n`。
- `query_neili_improve`：`me->query("sex")` 是房事记录映射（`meta.env.sex`），非空即真；逐步整除 `div(div(lvl*lvl*a*b,100),200)`；3 处 id 笔误照抄。
- LPC && 拒绝 = OR 准入 → UCL any_min_skills；换行 {nl}；key 不许数字（`_secondary`）；CallOut.schedule 回调须 public。
- LPC random(n)=0..n-1；ex `:rand.uniform(n)`=1..n；`build_conn/1` 消耗 16 次随机生成 request_id，固定种子须在建 conn 之后；put_character 后读 meta.carrying 用 `conn.private.update_character || conn.character`，但 `Simple.run/4` 读 `conn.character`，调 exert 前须同步并清 `update_character`。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。
