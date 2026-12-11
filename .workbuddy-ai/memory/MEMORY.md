# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08，UG-12 全量回归完成，0 新增失败），不再新增待回归项。定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态（B3 1–60 + F4 收尾已提交；批 61 hit_ob 收尾已提交 `958ccb17`；baibu 已完成 2026-12-10；skill_improved 5 项 batch 1705 已完成 2026-12-10；HEAD `cf52a2ba` 已推送 origin/kalevala）
- 最近提交：批54 `66b7f202`、55 `ac7b6888`、批56 `8b7045e4`、F4 `5eb8658b`、#1642 `8cdb8afb`（taiji-quan/tu eff_status_msg）、`f6e0dcbf`（hufei 姓名门 reject_name_groups + da_mo no_teach shaolin-jiuyang）、`d7916007`（文档 §7.3 行37 + §2.x 胡斐 note GAP 标记闭合）、`432111c6`（文档 §2.43 百胜刀法 inquiry 已落地标记）、`116a7521`（文档 王重九 apprentice 已补齐 + §9.7 少林表格 GAP 标记闭合）、`df350275`（feat: 实现 shaolin_jiuyang/pixie-jian 替代学习路径，33 tests 0 failures）、`docs/新手拜师门派指南.zh-CN.md`（第2022/2095行 ❌→✅ 标记 shaolin_jiuyang/pixie-jian 替代路径已实现）。审计基线全0（dead_perform_grants 2 预期）。
- F4 perform 728/728 全覆盖；protected 728 条；复核 PASS 727/FAIL 1（beiming_shengong/suck `.c` 乱码例外）。Plan A283/B283/C88/E60 完成。详见 `docs/F4-protected-review.zh-CN.md`。
- 已全量实装：practice_check 514（余218跳过）、极意25、query_effect_dodge 8/8、query_neili_improve 72/72、query_effect_parry 12/12、query_dodge_msg 67/67、query_parry_msg 10/10、difficult_level 26/26、research 公式7项；hit_ob **77/77 活跃项全覆盖**（旧 79 口径含 2 个注释块死代码 jiechen-dao/qufannao-zhi；批57 +4、58 +4、59 +3、60 +7 多段 do_attack + Round.extra_attacks、61 +4 自伤/怒气/私有文案通道）。
- 回归登记 #177–#185。`tmp/perf_out/` 574 骨架已全部与 `lib/` 重复且为 gitignored scratch，用户已删除，不保留。
- 五项挂起均已按 LPC 完成并推送 `origin/kalevala`：#1641（heal 目标显式指定，`42c668e4`）、#1642（taiji-quan/tu eff_status_msg 10 阶 qi 表，`8cdb8afb`）、#1647（多段 do_attack：baihua_cuoquan/yi、honglian_dao/huo、biyan_dao/luo、ningxue_shenzhao/ji、luoyan_jian/luo、damo_jian/sanjue，`ab683da0` 等）、#1688（曲目 do_effect 13/13 全部实现，bihai-chaosheng/xiaoao-jianghu/chinese-anthem/jian-jia/wushe-qu/xiyu-tiezheng/guangling-san/qingxin-pushan/qiuyue-lai/qixian-wuxingjian/taohua-yuan/tieqin-yin/xiaoxiang-yeyu）、#1689（research.c 前置门/knowledge/query_scale/query_action 4 组全部闭合，`d1e8c333`）。（UG-12/#168 全量回归已于 2026-12-08 完成，0 新增失败，详见 docs/archived/待全量回归清单.zh-CN.md.archived）
- **引擎增强 ahinfo + want_kill/kill_ob（未提交，待用户授权 commit/push）**：
  - Phase 1 已完成：`lib/kantele/character/combat.ex` 新增 `ahinfo`/`wants_to_kill` 字段 + `clear_ahinfo/1`/`query_ahinfo/1`/`put_ahinfo/2`/`want_kill/2`/`kill_ob/2`/`is_killing?/2`；`lib/kantele/combat/broadcast.ex` `publish/3` 自动拼接+清空 ahinfo（已修复 `Conn.character(conn)` 读取路径，避免 `conn.character` 未同步 `put_character` 更新的问题；已修复 `ahinfo and ahinfo != ""` 的 BadBooleanError，改为 `ahinfo != ""`）；`test/kantele/character/combat_wantkill_test.exs` 5 tests 0 failures（已放宽 `want_kill/is_killing?` Guard，接受字符串 target_id）。
  - Phase 2 已完成：`lib/kantele/combat/skills/performs/bingpo_shenzhen/bing.ex` `hit_vital` 通过 `Combat.put_ahinfo/2` 写入 hit_ob 特殊文案，moduledoc 移除“未建模”；`lib/kantele/combat/skills/performs/mantian_xing/xing.ex` `run` 中 `Combat.want_kill/2` 标记敌意，`hit_vital`/`light_wound` 通过 `Combat.kill_ob/2` 建立目标对攻击方敌对关系 + `Combat.clear_ahinfo/1`/`put_ahinfo/2` 写入 hit_ob 文案，moduledoc 移除“未建模”。
  - 测试：`skills_bingpo_shenzhen_test` + `skills_mantian_xing_test` + `combat_wantkill_test` 19 tests 0 failures；`test/kantele/combat/` 2840 tests 22 failures（均 pre-existing，无新增）；`test/kantele/character/` 2786 tests 12 failures（均 pre-existing，无新增）。

## 保真度审计/闭合项
- #1497 四项闭合（check_poison get/wear、killer、calc_level RNG、find_valid_room/1、NAME_D）；#1584/85/82 F_MASTER 299/299 可查，异常不自动修。

## 已知既有红（不修）—— 全量回归 pre-existing 基线失败（2026-12-08 UG-12 确认，以后定向测试排除）

### Pre-existing 基线失败测试文件（不再跑，归档）
以下测试文件在 2026-12-08 UG-12 全量回归中失败，全部为 pre-existing 基线问题（与本次未修改代码区域相关，**不修**），以后定向测试时排除：

| 测试文件 | 失败数 | 失败模块 | 原因 |
|---|---|---|---|
| `test/kantele/character/equipment_test.exs` | 6 | `Kantele.Character.EquipmentTest` | BadBooleanError（wear/remove 文案、female_only 限制、armor_type 落槽位） |
| `test/kantele/character/carry_character_command_test.exs` | 5 | `Kantele.Character.CarryCharacterCommandTest` | BadBooleanError（给昏迷 NPC 物品、背起昏迷女子、自给自） |
| `test/kantele/world/inquiry_sect_masters_test.exs` | 15–19 | `Kantele.World.InquirySectMastersTest` | UCL 数据回填（段氏/梅庄/逍遥/昆仑/峨眉/铁掌/桃花/雪山/侠客岛/玄冥/镇远/商老太/无尘/何足道等），OOM 导致无法完整运行 |
| `test/kantele/world/sect_master_test.exs` | 2 | `Kantele.SectMasterDamoGateTest` | DamoGate min_int<35（warning-only，#997 vs 达摩） |
| `test/kantele/world/cross_zone_npc_test.exs` | 1 | `Kantele.World.CrossZoneNpcTest` | 同名定义优先逻辑 |
| `test/kantele/world/mingjiao_teaching_test.exs` | 1 | `Kantele.World.MingjiaoTeachingTest` | 引擎门序联验（lpc_masterd 授艺） |
| `test/kantele/world/lpc_condition_test.exs` | 1 | `Kantele.World.LpcConditionTest` | valid_leave 条件搬迁 |
| `test/kantele/world/ouyang_teaching_test.exs` | 1 | `Kantele.World.OuyangTeachingTest` | coagents 指向欧阳锋 |
| `test/kantele/world/veto_effectiveness_test.exs` | 2 | `Kantele.World.VetoEffectivenessTest` | loader room_items/characters warn、总账拦人比例 |
| `test/kantele/world/wudu_teaching_test.exs` | 1 | `Kantele.World.WuduTeachingTest` | shen_ladder 两档负侠义阶梯 |
| `test/kantele/world/honghua_teaching_test.exs` | OOM | `Kantele.World.HonghuaTeachingTest` | 32位 BEAM eheap_alloc 债（已知，单跑绿但 OOM） |

### 之前已记录的既有红（保留）
- `inquiry_sect_masters/honghua_teaching_test`：32位 BEAM eheap_alloc 债，单跑绿。（同上表 OOM 条目）
- `sect_master_test`：2 项 DamoGate min_int<35 失败（#997 vs 达摩 warning-only）。（同上表 sect_master_test 条目）
- `character` 11–13 项失败（Equipment/Carry BadBooleanError、Vote/KaoFire 偶发），HEAD 基线同跑复现。（同上表 equipment_test / carry_character_command_test 条目）

**判据**：全量回归以 **0 新增失败** 为准。以上列表内的失败均为 pre-existing，不计入新增失败。

## 易错项（勿“修正”）
- Loader gate_order 有白名单（loader.ex:~2238），新增值须加入，否则回落 permit_first。
- 阴面门派 apprentice 要 no_min_shen=true。
- 乐器/技艺 LPC `query("jing")` 绝对阈值门必须建模；`query_temp("handing")`+`valid_as_*` 物件门可省略（留注释）。`practice_cost()==nil` → learn_command 禁练。
- 「极意」末式独立于 `@actions`（表长=LPC entries−1）；剥离色码；未给字段不补；`@impl true` 加 query_action/3。
- `hit_ob/5` 返回 `{追加创伤,文案,affects,extra}`；extra 含 plain_damage/victim_neili/attacker_neili/attacker_busy/attacker_wound/attacker_heal/attacker_craze/attacker_msg/victim_jing_wound/victim_disarm/extra_attacks；`"busy"` affect 只给防守方；LPC `return 整数`→plain_damage。活跃 hit_ob 77/77 已全覆盖（§2.10 口径纠正：79 是含注释死代码的旧数）；§2.7 action_flag/double_attack/guarding（AttackPlan）、§2.8 interrupt_me 与 kuihua-mogong force 路径多段（批 62）均已落地，`docs/skill-hit_ob-移植计划.zh-CN.md` 无遗留项。
- LPC 里有 `hit_ob` 字样不等于活跃实现：`jiechen-dao`/`qufannao-zhi`/`jinshe-jian` arity-3 版本都在 `/* … */` 内。统计必须**先剥 C 注释再扫**。NPC 快照的 vitals 是精简 map，`Vitals.wound/3` 要求完整 struct，跨进程落地自伤时须分 struct/map 两路。
- 多段 do_attack：`extra[:extra_attacks]` = `%{count, attack, damage, busy, neili, victim_busy}`（或列表），`CombatEvent` 逐轮重放；`is_attacking` 防递归。`action_flag` 由 `AttackPlan` 只在 `fight()` 第二击置 1、结算后回 0；14 个技能 `double_attack/0` 返回 true，其余默认 false——不要图省事把它当恒真，会放大实战强度。
- `AttackPlan` 的 `query_skill_prepare()` 只读 `Stats.prepared/1` 的六种空手 usage，D4 预备绝招键（如 `"sword"`）必须过滤；持械时武器 skill_type 优先且组合双持不成立。第二击的 `action_flag` 经 `combat/attacker-cost` 的 `temp_updates` 跨进程回写。
- LPC `hit_ob` 里先算文案再过门的技能（kuihua-mogong 的 `finger_name[random(6)]`），随机必须在门判定**之前**掷；空手/持械掷数不同，直接影响 RNG 序列。`attack_time=min(lvl/40,9)`，自耗 `attack_time*30` 内力走 `attacker_neili`，多段走 `extra_attacks`；`hit_msg` 这种 temp 去重标记 LPC 全库无写入点，按恒展示处理。
- `query_skill_name(level)` 共用 `Skill.skill_name_from/2`（倒序按 lvl 选 `skill_name`）；16 个技能把「极意」放 `@ultimate`，其中 15 个查名需 `actions() ++ [@ultimate]`，`kongming-quan` 因 LPC `action[i-1]` 越界跳过末式不加；`tanzhi-shentong`/`jinshe-jian`/`lingshe-zhangfa`/`sanhua-zhang` 用随机表变体 `skill_name_random/1`。详见 `docs/skill-query_skill_name-移植计划.zh-CN.md`（Task #1696/#1697 已闭合：批 63 +61、批 64 +17 真实缺口；10 个 LPC 表只有 `name` 的模块返回 nil；65 个 LPC 无数据函数保持 nil；24 个 LPC 无函数但 EX 导出者为登记的保守增强）。longxing-jian 末式 lvl=0，低/高等级均命中「狄青降龙」，照抄 LPC。
- `skill_improved/1`：LPC `feature/skill.c:342` 任意升级都调；38 个 LPC 定义中 19 空函数、19 非空（EX 已实现 baihua-cuoquan）。批 65 用 `Stats.delete_skill/2` 补齐 7 个 `sub_skills` 清理族；批 66 新增 `Kantele.Character.SkillUpgrade.improve/2` 统一所有使用返回值的升级入口。批 70 已迁移 6 项仅涉 Stats 效果与文案；批 1705 已迁移 5 项需 character 上下文（dugu-jiujian、longxiang-gong、qiankun-danuoyi、wudoumi-shengong、xixing-dafa），`skill_improved(Stats.t(), term())` 文案/状态回调（优先 `/2`，回落 `/1`），`Stats` 增非持久化 `skill_notices` 并经 `take_notices/2` 取走，learn_command/study_command/skills_event 已接通文案渲染；qianzhumiji/yinzhen/wudu_liandu 的 `improve_skill` 返回值未写回属既有 bug，已登记 batch 1706 `73a24949` 修复。详见 `docs/skill-skill_improved-移植计划.zh-CN.md`（Task #1698/#1699，batch 1705 已闭合）。
- 战斗测试 #1693：LPC 只在 `damage > 0` 时 `interrupt_me` 清忙；`wounded > 0` 但 `damage == 0` 的「创伤回合」不应清忙。定向 fixture 给靶子高护甲把 `wound_split` 压成 0，避免用 qi 下降误判命中。
- `valid_combine/1`：LPC 实际有 91 个活跃定义 / 103 条有向关系（EX 旧注释误称不存在）。`Kantele.Combat.SkillCombos` 已全量回填，按 LPC 方向语义不补反向；`pili-quan -> feihua-zhang` 与 `feihua-zhang -> piaofeng-quan` 的不对称照抄。详见 `docs/skill-valid_combine-移植计划.zh-CN.md`（Task #1700）。
- `query_menu/1`：LPC 仅 `chuancai-jiyi.c` 定义，12 道正式菜名 -> 别名表；EX 已在 `Skill` 加 optional callback，`CookCommand` 由 `Skills.get/1` 动态探测，按 LPC 门序「先查菜料 → 别名/正式名解析 → 技能<50 → 扣 1 份 → 建 dish（aliases 追加 `dish`）」。空菜单无参数文案是「你不会利用<菜艺>做任何菜肴。」。批 69 已复刻 `sort_string(msg,64)` 中文宽度折行与未知菜名 `HIG/NOR` 色码（`\e[1;32m`/`\e[0m`）。详见 `docs/skill-query_menu-移植计划.zh-CN.md`（Task #1701/#1702 闭合）。
- `Fighter.skills` 是**有效等级**（usage 键叠 enable 特技）；LPC `query_skill("sword"/"dodge")` 读基本技能原始等级，必须用 `Skill.raw_skill_of/2` + `Fighter.raw_skills`。`resolve_incoming` 顶层返回 conn，重放 helper 返回 `{conn, character}`，别把元组直接往上传。
- dodge/parry 引擎实调（combatd.c:561/636）；parry 上下文带 weapon_name/weapon_skill_type/family_name；持械/非剑/非明教门返回 0。
- Skill 新回调必须同时进 `@optional_callbacks` 和 `defoverridable`，否则 use 宏默认值使实现不可达。LPC 真实换行写 Elixir 字符串须转 `\n`。
- `query_neili_improve`：`me->query("sex")` 是房事记录映射（`meta.env.sex`），非空即真；逐步整除 `div(div(lvl*lvl*a*b,100),200)`；3 处 id 笔误照抄。
- LPC && 拒绝 = OR 准入 → UCL any_min_skills；换行 {nl}；key 不许数字（`_secondary`）；CallOut.schedule 回调须 public。
- 直接构造 `%Fighter{}` 未赋值的字段是 `nil`，Elixir 中 `nil > 0` 为真 → 数值读取一律 `(Map.get(x, :k) || 0)`；同理 `nil < 1` 为假。
- LPC random(n)=0..n-1；ex `:rand.uniform(n)`=1..n；`build_conn/1` 消耗 16 次随机生成 request_id，固定种子须在建 conn 之后；put_character 后读 meta.carrying 用 `conn.private.update_character || conn.character`，但 `Simple.run/4` 读 `conn.character`，调 exert 前须同步并清 `update_character`。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。
