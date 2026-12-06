# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；未提交批次登记 `docs/待全量回归清单.zh-CN.md`；定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态（B3 批次 1–55 已提交推送，HEAD == origin/kalevala）
- 最近提交：批 54 `66b7f202`、55 `ac7b6888`。审计基线全 0（dead_perform_grants 2 为预期）。
- **F4 perform 迁移已全量收尾（2026-12-06）**：ex 侧 728 个 perform 文件 = c 侧 728 视图，一一对应零孤儿；`protected_performs.txt` 728 条 = 全部，已无未保护项；受保护复核 PASS 727 / FAIL 1（唯一 FAIL = beiming_shengong/suck 的 `.c` 乱码字节例外）。Plan A 283 / B 283 / C 88 / E 60 全完成，Plan D 无条目。详见 `docs/F4-protected-review.zh-CN.md`。
- F4 验收关键操作细节：`build_c_map()` 键带 `.ex` 后缀，`check_one` 两侧都要 `.ex`（只传裸 rel 会静默 `NO_LPC` 误判）；`mix format --check-formatted` 必须对 `git cat-file blob HEAD:` 的纯 LF 内容跑（工作区 CRLF 会假阳性）；`mix format` 不动中文文案与 LPC 注释块，可安全批量；`<>` 在两个纯字面量间会链式合并成一条（Counter 判据下变 MISSING），须用 `Enum.join([...], "")`。

- 已全量实装：`practice_check/1` 514（余 218 跳过）、「极意」25、`query_effect_dodge/1` 8/8、`query_neili_improve/2` 72/72、`query_effect_parry/1` 12/12、`query_dodge_msg/1` 67/67、`query_parry_msg/1` 10/10、`difficult_level` 26/26；`hit_ob/5` 首批 8。清单见日志与 git log。
- 回归登记 `docs/待全量回归清单.zh-CN.md` #177–#185。`tmp/perf_out/` 574 个骨架与 lib 重复，待定去留。
- 挂起（等授权/架构）：#1641 疗伤目标选择；#1642 taiji-quan/tu 多目标10层；#1647 多段 do_attack 桥接；#1687 research 研修公式 7 项（计划 `docs/research-研修速度移植计划.zh-CN.md`）；UG-12/#168 全量回归待授权。

## 保真度审计/闭合项
- Task #1497 四项闭合（check_poison get/wear、killer 条件、calc_level RNG、find_valid_room/1、NAME_D）。
- Task #1584/#1585/#1582 F_MASTER：299/299 师父文档可查；异常不自动修。

## 已知既有红（不修）
- inquiry_sect_masters/honghua_teaching_test：32位 BEAM eheap_alloc 债，单跑文件:行号必绿。
- sect_master_test.exs：2 项 DamoGate min_int<35 失败（#997 通用硬门 vs 达摩 warning-only），非本批引入。
- character 目录 11–13 项失败（Equipment/Carry BadBooleanError、Vote/KaoFire 偶发）；HEAD 基线同跑复现，非本批引入。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 要 no_min_shen=true。
- 乐器/技艺 LPC `query("jing")` 绝对阈值门必须建模；`query_temp("handing")`+`valid_as_*` 物件门可省略（留注释）。`practice_cost()==nil` → learn_command 禁练。
- 「极意」末式独立于 `@actions`（表长 = LPC entries − 1）；剥离 RED/NOR 色码；LPC 未给字段不得补全；`@impl true` 加 query_action/3 而非 ultimate/0。
- `hit_ob/5` 返回 `{追加创伤, 文案, affects, extra}`；extra 仅 plain_damage/victim_neili/attacker_neili；`"busy"` 只给防守方；LPC `return 整数` → plain_damage。契约缺攻击方自伤/busy、对方 prepared、性别、condition/temp、房间武器；17 模块待架构（#1647）。
- dodge/parry 钩子引擎实调（combatd.c:561/636），覆盖 8/8、12/12；parry 上下文带 weapon_name/weapon_skill_type/family_name（Fighter 增 family_name），持械/非剑/非明教门均须返回 0。
- Skill 新增回调必须同时进 `@optional_callbacks` 和 `defoverridable`，否则 use 宏的 catch-all 默认值让所有实现成为不可达子句。LPC 源真实换行写 Elixir 字符串须转 `\n`，否则 Windows 写盘变 CRLF 字面量。
- `query_neili_improve`：`me->query("sex")` 是房事记录映射（`meta.env.sex`），非空即真，非性别/婚姻；逐步整除 `div(div(lvl*lvl*a*b,100),200)`；3 处技能 id 笔误照抄。
- LPC && 拒绝 = OR 准入 → UCL any_min_skills；换行 {nl}；key 不许数字（`_secondary`）；CallOut.schedule 回调须 public。
- LPC random(n)=0..n-1；ex `:rand.uniform(n)`=1..n；Enum.each 里 broadcast_vision 须 Enum.reduce；put_character 后读 meta.carrying 用 `conn.private.update_character || conn.character`。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。
