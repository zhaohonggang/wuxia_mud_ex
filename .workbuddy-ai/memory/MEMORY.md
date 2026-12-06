# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
- UG-05 批次 #161–#166 已 commit fc27f6a0 + push kalevala，HEAD == origin/kalevala。
- Task #1497 保真度审计：全部四项已闭合。
- mix compile：干净通过。
- B3 批次 1-6：已提交推送 a1148b47（143 files），HEAD == origin/kalevala。
- B3 批次 7-15：已 commit a7a2021b + push kalevala（620 files），HEAD == origin/kalevala。
- 审计：doc_skill_todo 424、doc_perform_todo 0、all_perform_modules_todo 0、missing_skills/performs/gate_order/npc_data_gaps 0、dead_perform_grants 2。
- doc_perform_todo 91→0：全部 86 项为文档假阳性（代码完整，仅 moduledoc `差异（TODO(migrate)）：`/`# TODO(migrate)` 标记，已改为 `核对说明：`）。all_perform_modules_todo 584→0。
- B3 批次 1-15：全部已提交推送。
- 回归登记：`docs/待全量回归清单.zh-CN.md` #177–#185。
- 挂起（等授权/架构）：#1641 疗伤目标选择架构（dian/sun-finger heal）；#1642 taiji-quan/tu 多目标/10层授予；#1647 多段 do_attack 桥接（honglian-dao/huo、biyan-dao/luo、baihua-cuoquan/yi、ningxue-shenzhao/ji、luoyan-jian/luo）。
- 下一：doc_skill_todo 424 项技能模块移植（动态招式、钩子、路由）。已清理 16 项（club、dagger、axe、hammer、begging、cuff、finger、hand、blade、array、huoyan_dao、lingbo_weibu、literate、staff、strike + zhuan/bingpo/chilian 等perform项）。剩余 ~596 技能文件仍有 TODO(migrate) 标记。优先处理 `inherit SKILL;` 基础武技（club/dagger/axe/hammer 模式已验证）。

## 保真度审计/闭合项
- Task #1497 四项已闭合（check_poison get/wear、killer 条件注册、calc_level RNG、find_valid_room/1、NAME_D 集成）。
- Task #1584/#1585/#1582 F_MASTER：299/299 位 LPC 师父已在文档可查（§2 195 条 2.1–2.195，§1.5 老师表），覆盖度闭合。产出：docs/新手拜师门派指南-FMASTER覆盖度缺口报告.zh-CN.md + tools/undocumented_masters.json。数据异常不自动修正（东方不败 set_name 色码、陆菲青 create_family 误植、天龙寺 bencan create_family）。

## 已知既有红（不修）
- inquiry_sect_masters_test.exs / honghua_teaching_test.exs：32位 BEAM eheap_alloc 环境债，单跑文件:行号必绿。
- sect_master_test.exs：2 项 DamoGate min_int<35 失败（#997 通用硬门 vs 达摩 warning-only 语义），非本批引入。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（lib/kantele/world/loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 需 no_min_shen=true。
- LPC && 拒绝 = OR 准入，映射 UCL any_min_skills，非 min_skills。
- UCL 字符串换行字面量 \n；Loader 不反转义；新文案用 {nl}。
- UCL key 不允许数字，如 min_skill_levels_2 → 用 _secondary 后缀。
- CallOut.schedule 回调必须 public（function_exported?/3 前置）。
- LPC random(n)=0..n-1；ex :rand.uniform(n)=1..n；base+random(sides) → base + :rand.uniform(sides) - 1。
- Enum.each 里 broadcast_vision 丢 conn，须 Enum.reduce。
- put_character 后 conn.character 是旧快照，读 meta.carrying 用 conn.private.update_character || conn.character。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl 实际加载；缺口查两处，补数据只补 zone 文件。
- 查 NPC 落位须用点号形式 { id = characters.<id>.id }，grep 引号会漏判。
