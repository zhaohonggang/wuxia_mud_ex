# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08 UG-12 完成，0 新增失败），不再新增待回归项。定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `1596c58f`（feat: complete surge_force/force_roar want_kill/fight_ob/kill_ob; fix zhugu is_killing?; update moduledocs）已推送 origin/kalevala。
工作目录干净（git status 无未提交修改）。
Phase 4 want_kill/kill_ob/fight_ob 迁移全部落地：
- 25 个 perform（beiming_shengong/suck、chousui_zhang/tao、hamagong/tan、huanyin_zhi/huanyin、jiuyin_baiguzhao/zhua、sanku_shengong/roar、force/roar、qianzhu_wandushou/zhugu、jiuyin_shengong/roar、force/shot、huagong_dafa/hua、never_defeated/lei、xixing_dafa/suck、mantian_xing/xing、bluesea_force/mie、jinwu_goufa/duo、jiuyin_shengong/shou、jiuyin_shengong/zhua、kuihua_mogong/qiong、zhuihun_jian/zhu、shedao_qigong/chang3、shedu_qiqiao/da、tonggui_jian/fen、zhengliangyi_jian/sui、zhengliangyi_jian/wu）moduledoc "未建模" 标记已移除；
- 2 个 exert（surge_force/roar want_kill+fight_ob/kill_ob；skills/force_roar fight_ob/add_enemy）；
- qianzhu_wandushou/zhugu.ex 两分支 kill_ob 已补 Combat.is_killing?/2 检查，与 LPC `if (! target->is_killing(me)) target->kill_ob(me)` 对齐；
- force/roar.ex、never_defeated/lei.ex、surge_force.ex moduledoc "未建模"说明已移除；
- docs/engine-want_kill-kill_ob-移植计划.zh-CN.md 已建立。
huagong_dafa/hua.ex、never_defeated/lei.ex、xixing_dafa/suck.ex、force/shot.ex 为前序已完成项。
已全部落地：F4 perform 728/728；hit_ob 77/77；skill_improved batch 1705（dugu-jiujian 3×martial-cognize + jue.ex 自定义 improve_skill/3 均已迁移）；xuanyuan_arrow/baibu；五项挂起均已闭合（#1641 heal 目标显式指定 `42c668e4`；#1642 taiji-quan/tu eff_status_msg 10 阶 qi 表 `8cdb8afb`；#1647 多段 do_attack 6 技能 `ab683da0`；#1688 曲目 do_effect 13/13 `d1e8c333`；#1689 research.c 资格门/knowledge/query_scale/query_action 4 组 `d1e8c333`）；引擎增强 ahinfo+want_kill/kill_ob（4 阶段完毕）；want_kill/kill_ob 迁移 25 个 perform（beiming_shengong/suck、chousui_zhang/tao、hamagong/tan、huanyin_zhi/huanyin、jiuyin_baiguzhao/zhua、sanku_shengong/roar、force/roar、qianzhu_wandushou/zhugu、jiuyin_shengong/roar、force/shot、huagong_dafa/hua、never_defeated/lei、xixing_dafa/suck、mantian_xing/xing、bluesea_force/mie、jinwu_goufa/duo、jiuyin_shengong/shou、jiuyin_shengong/zhua、kuihua_mogong/qiong、zhuihun_jian/zhu、shedao_qigong/chang3、shedu_qiqiao/da、tonggui_jian/fen、zhengliangyi_jian/sui、zhengliangyi_jian/wu，moduledoc "未建模" 标记已移除，docs/engine-want_kill-kill_ob-移植计划.zh-CN.md 已建立）。qianzhu_wandushou/zhugu.ex 两分支 kill_ob 已补 Combat.is_killing?/2 检查，与 LPC `if (! target->is_killing(me)) target->kill_ob(me)` 对齐。额外补齐：surge_force/roar（want_kill+fight_ob/kill_ob）、skills/force_roar（fight_ob/add_enemy）、force/roar.ex 与 never_defeated/lei.ex moduledoc "未建模"说明已移除。

## 保真度审计/闭合项
- #1497 四项闭合；#1584/85/82 F_MASTER 299/299 可查，异常不自动修。

## 已完成（2026-12-11）

### skill-do_effect-移植计划.zh-CN.md —— 13 个曲目 do_effect 全部落地
- 13 个 LPC `do_effect` 实现，EX 13 个（全部有 do_effect/2，xiaoao-jianghu 额外有 do_effect/3），无空操作。
- 架构阻塞 7 项已全部通过现有机制覆盖（Room.characters_for_conn、Room.flag?、put_character+Vitals、Broadcast.publish n2、play.ex do_effect/3 传 jifa、Process.send_after+Combat.Buff、Engine.attack_round）。
- 4 个伤害型曲目补齐 `want_kill`/`fight_ob`/`kill_ob`：
  - bihai_chaosheng.ex、tieqin_yin.ex、xiyu_tiezheng.ex、qixian_wuxingjian.ex
  - 各在 do_effect reduce 循环中补齐 `Combat.want_kill`/`Combat.add_enemy`/`Combat.kill_ob` + `defp ref/1`
- 验证：`mix compile` 通过（0 error）；`mix test` 83 tests（4 曲目测试 + 2 play 测试），0 failures。
- 文档已更新：docs/skill-do_effect-移植计划.zh-CN.md 从"未开始"改为"全部落地"。

## 8 项已研究（2026-12-11）

按 LPC 逐项核对：**除 `build` 命令外，其余 7 项均已与 LPC 对齐**（含「已完成」与「经核对确认无需改动」两类，均无信息丢失）。`build` 命令是唯一「确认不做」项。如需恢复可重新评估，不得自动作为待办任务推进。

| # | 项 | LPC 现状 | EX 现状 | 处置 | 理由 |
|---|----|---------|--------|------|------|
| 1 | sex 经历 | `me->query("sex")` 仅作为 gender 记录（非空即真），用于 `query_neili_improve` | `meta.env[:sex]` 已跟踪，在 `reborn.ex` `@clear_env_keys` 中随转世清空 | **已对齐 LPC** | 无专门的"sex 经历"系统，LPC 中仅为 gender 字段，EX 已完整对齐，无信息丢失 |
| 2 | skybook 丹药 | `skybook` 作为房间标志（room flag），被 4 个伤害型曲目技能检查作为屏蔽门 | 同 LPC，`Map.get(room, :skybook, false)` 已在 bihai_chaosheng/tieqin_yin/xiyu_tiezheng/qixian_wuxingjian 的 do_effect 中作为门检查 | **已对齐 LPC** | 无"skybook 丹药"道具/系统，仅房间标志，EX 已完整对齐，无信息丢失 |
| 3 | 婚姻存款 | LPC 婚姻系统有 engage/divorce，但无联名婚姻储蓄账户 | `meta.spouse` + engage_command + divorce_command + spouse_sadness 均已实现；仅有个人 `bank_coins`（钱庄存款） | **已对齐 LPC** | 无联名婚姻储蓄账户概念，EX 婚姻系统与钱庄存款已分别完整对齐，无信息丢失 |
| 4 | balance 存款 | LPC `feature/banker.c` do_deposit/do_withdraw/do_check | `bank_command.ex` + `banker.ex` 完全实现 deposit/withdraw/transfer/convert，`bank_coins` 字段在 `character_metadata` schema 中 | **已对齐 LPC** | EX 与 LPC 逐行对齐，`mix compile` + 测试通过 |
| 5 | 转世境界全套 | LPC zhuan_player/update.c:447-745（4 前置门：HellZhenPass, DiZangPass, SkyPass, 大宗师 ultrap）、animaout.c（元婴出世）、breakup.c（打通任督二脉）、death 处理、ultra.h 大宗师评价 | `reborn.ex`（zhuan_player/1，4 前置门全部落地；`ultrap?/1` = `opinion/ultra` 忠实语义）、`animaout_command.ex`、`breakup_command.ex`、combat events death、`npc/ultra.ex` + `character/ultra_event.ex`（四位大宗师评价，四类全「宗师」→ opinion/ultra=1） | **已对齐 LPC** | opinion 子系统本已落地；本次将 `ultrap?/1` 从 combat_exp≥800M 占位代理改为 `opinion/ultra` 真值，并让 closed/daojian_guizhen/nuoyi 三处 ultrap 消费者回归真值；转世时按 `"opinion/"`/`"opinions/"` 前缀清评价记录（LPC delete("opinion")） |
| 6 | build 命令 (W3 arch) | LPC `cmds/arch/build.c` 巫师建造命令 | `build_command.ex` 返回 `WizArch.not_modeled(conn, "build")` | **确认不做（唯一）** | 用户确认不做，代码保留 `not_modeled` 占位符，永不再实现 |
| 7 | flee 命令 | LPC `cmds/std/go.c` do_flee() — 战斗中随机出口逃跑 | `flee_command.ex` 完全实现：room/flee → RandomExitEvent → FleeEvent → request_movement | **已对齐 LPC** | EX 与 LPC 逐行对齐 |
| 8 | call_out/do_back exact timing | LPC `call_out()` 延迟回调；NPC `do_back`（ouyangke/dao-guo/shanzheng/xuan-ku/xuan-nan）+ 房间 `back` 密道（ma_chufang/qingyanggong） | `call_out_event.ex` + `NpcActions.CallOut`；do_back：`OuyangkeAccept`、`DaoguoRepair`、`LuohanZhen`（xuan-ku/xuan-nan cleanup）、`RoomActions.BackPassage`（ma_chufang→wudu:midao5、qingyanggong→emei:midao5）+ `RoomItemInit` 进房触发 | **已对齐 LPC** | do_back 全部 NPC/房间站点已覆盖并与 LPC 对齐；仅 `shanzheng.c`（单正）整体 NPC 未移植，已按 UG-10「NPC 本体未移植 · 随角色移植批次处理」登记归档（`docs/移植缺口统一执行计划.zh-CN.md:70` 状态 ✅ 已检查归档；`docs/lpc-port-gaps.zh-CN.md:1021`），属独立 NPC/任务缺口，不在本 do_back 项范围内，不得重复计为未登记待办 |

## 狂怒体系 craze/jianu 已建模（2026-12-11）

审计 `docs/combat-system.zh-CN.md:92`「毒、狂怒值、团队/仇杀未移植」时发现：毒与团队/仇杀
其实早已建模（该行是过时快照），**狂怒值是真缺口**，已全部落地。

- `lib/kantele/combat/craze.ex`：`max_craze/1`（5000/4000/6000/0，唯一真源）、`current/1`、
  `put_current/2`、`improve/2`、`cost/2`、`most?/1`、`jianu/1`、`put_jianu/2`、
  `delete_jianu/1`、`pique_max/1`、`wrath?/1`。
- 存储：`craze` → `meta.damage.craze`（LPC `nosave int craze`，不落盘）；
  `jianu` → `meta.env[:jianu]`（LPC dbase 键，**落盘**，兼容 atom/string 两形）。
- `engine.ex`：`Fighter` 增 `:craze`/`:jianu`；`damage_calc` 在 `force_bonus/2` **之前**调
  `apply_jianu/3`（LPC 顺序 query_str → jianu → force%）；RNG 同序
  `random(jianu+200)` → `random(2)` → `random(300)`；`Round.attacker_craze_cost`
  与 `attacker_craze`（improve 方向）**分列**。
- `pique_command` 逐行对齐 `cmds/skill/pique.c`（`max<1` 人格门、`pts<0` 文案、`/100`|`/70`、
  `chinese_number`）；`baihua_cuoquan.hit_ob` 补 `craze>2000 && jianu` 加伤；`hp` 增愤怒行。
- 计划文档：`docs/combat-jianu-craze-移植计划.zh-CN.md`。
- 顺带更正过时表述：`combat-system.zh-CN.md:92`、`clone_lib.ucl`(10 处)/`baituo.ucl`(8 处)
  蛇毒注释、`lpc-objects-placement-issues.zh-CN.md`（snake_poison/power/掉落已落地）。

## 剩余任务（待推进）

### UG-12 全量回归（已归档，不自行执行）
`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08 UG-12 完成，0 新增失败）。定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。

## 已知既有红（不修，定向测试排除）
判据：全量回归以 0 新增失败为准；以上均为 pre-existing，不计入新增失败。
- equipment_test 6 / carry_character_command_test 5：BadBooleanError（wear/remove 文案、female_only、armor_type 槽位；给昏迷 NPC 物品等）。
- inquiry_sect_masters_test 15–19 / honghua_teaching OOM：UCL 数据回填，32 位 BEAM eheap_alloc 债，单跑绿但全量 OOM。
- sect_master_test 2：DamoGate min_int<35（warning-only #997）。
- cross_zone_npc 1 / mingjiao_teaching 1 / lpc_condition 1 / ouyang_teaching 1 / veto_effectiveness 2 / wudu_teaching 1：各自已知原因，不修。
- **`test/kantele/combat/` 基线 25 failures（2026-12-11 复核）**：多为「失手/目标侧结算」类
  断言 `conn.private.update_character == nil` 失败（`fenglei_zifa`/`furong_jinzhen`/`huashan_jian`/
  `dagou_bang`/`force_hostile`/`duanjia_jian`/`boyun_suowu`/`chousui_zhang`/`riyue_bian`/
  `skills_b3_priority_batch3|4`/`sougu_muyeyingyang`/`t1_tail`/`t2_self_buffs`/`promoter_env`）。
  **判据**：改动前后同集合同数量即视为 0 新增（已用 `git stash` 基线实测：2845 tests/25 failures）。

## 易错项（勿“修正”）
- Loader gate_order 白名单（loader.ex:~2238），新增值须加入，否则回落 permit_first；阴面门派 apprentice 要 no_min_shen=true。
- LPC `query("jing")` 绝对阈值门必须建模；`practice_cost()==nil` → learn_command 禁练。
- 「极意」末式独立于 `@actions`（表长=entries−1）；剥离色码；未给字段不补；`@impl true` 加 query_action/3。
- `hit_ob/5` 返回 `{追加创伤,文案,affects,extra}`；extra 含 plain_damage/…/extra_attacks；`"busy"` affect 只给防守方；LPC `return 整数`→plain_damage。活跃 hit_ob 77/77 已全覆盖。
- LPC 里 `hit_ob` 字样 ≠ 活跃实现：jiechen-dao/qufannao-zhi/jinshe-jian arity-3 都在 `/* … */` 内，统计须先剥 C 注释。
- 多段 do_attack：extra[:extra_attacks]；CombatEvent 逐轮重放；is_attacking 防递归；action_flag 只在 fight() 第二击置 1、结算后回 0；14 个技能 double_attack/0 为 true，其余 false。
- AttackPlan.query_skill_prepare() 只读 Stats.prepared/1 六种空手 usage，D4 预备绝招键须过滤；持械武器 skill_type 优先，双持不成立。
- LPC hit_ob 先算文案再过门：随机须在门判定前掷；空手/持械掷数不同影响 RNG 序列；attack_time=min(lvl/40,9)，自耗 attack_time*30 走 attacker_neili，多段走 extra_attacks。
- query_skill_name(level) 用 Skill.skill_name_from/2 倒序选 skill_name；16 技能「极意」放 @ultimate，15 个查名需 actions()++[@ultimate]，kongming-quan 跳过末式；tanzhi-shentong/jinshe-jian/lingshe-zhangfa/sanhua-zhang 用 skill_name_random/1。
- skill_improved/1：LPC 任意升级都调；38 定义 19 空 19 非空；改动须更新 Stats.sub_skills / improve/2 / skill_notices/take_notices/2；qianzhumiji/yinzhen/wudu_liandu improve_skill 返回值未写回 bug（batch 1706）已修复（commit 92e94b2b），三项均改用 SkillUpgrade.improve/3 走统一入口，触发 skill_improved 回调 + skill_notices 侧载。
- 战斗测试：LPC 只在 damage>0 时 interrupt_me 清忙；wounded>0 但 damage==0 的创伤回合不应清忙。
- valid_combine/1：LPC 91 活跃定义 / 103 有向关系，按 LPC 方向语义不补反向。
- Fighter.skills 是有效等级；LPC query_skill("sword"/"dodge") 读原始等级，须用 Skill.raw_skill_of/2 + Fighter.raw_skills。
- Skill 新回调须同时进 @optional_callbacks 和 defoverridable。
- query_neili_improve：me->query("sex") 为房事记录映射，非空即真；逐步整除 div(div(lvl*lvl*a*b,100),200)。
- LPC random(n)=0..n-1；ex :rand.uniform(n)=1..n；put_character 后读 meta.carrying 用 conn.private.update_character || conn.character；Simple.run/4 读 conn.character，exert 前须同步并清 update_character。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 { id = characters.<id>.id }。
