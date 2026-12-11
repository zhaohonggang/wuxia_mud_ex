# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08 UG-12 完成，0 新增失败），不再新增待回归项。定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `eeb581e6`（fix: batch 1705 — dugu-jiujian martial-cognize/jue improve 迁移至 SkillUpgrade.improve/3）已推送 origin/kalevala。
工作目录有未提交修改（Phase 4 want_kill/kill_ob 迁移）：bluesea_force/mie.ex、jinwu_goufa/duo.ex、jiuyin_shengong/shou.ex、jiuyin_shengong/zhua.ex、kuihua_mogong/qiong.ex、zhuihun_jian/zhu.ex（6 个，want_kill 仅，已编译通过）；shedao_qigong/chang3.ex、shedu_qiqiao/da.ex、tonggui_jian/fen.ex、zhengliangyi_jian/sui.ex、zhengliangyi_jian/wu.ex（5 个，want_kill+kill_ob，已编译通过）。huagong_dafa/hua.ex、never_defeated/lei.ex、xixing_dafa/suck.ex、force/shot.ex 为前序已完成项。
已全部落地：F4 perform 728/728；hit_ob 77/77；skill_improved batch 1705（dugu-jiujian 3×martial-cognize + jue.ex 自定义 improve_skill/3 均已迁移）；xuanyuan_arrow/baibu；五项挂起均已闭合（#1641 heal 目标显式指定 `42c668e4`；#1642 taiji-quan/tu eff_status_msg 10 阶 qi 表 `8cdb8afb`；#1647 多段 do_attack 6 技能 `ab683da0`；#1688 曲目 do_effect 13/13 `d1e8c333`；#1689 research.c 资格门/knowledge/query_scale/query_action 4 组 `d1e8c333`）；引擎增强 ahinfo+want_kill/kill_ob（4 阶段完毕）；want_kill/kill_ob 迁移 25 个 perform（beiming_shengong/suck、chousui_zhang/tao、hamagong/tan、huanyin_zhi/huanyin、jiuyin_baiguzhao/zhua、sanku_shengong/roar、force/roar、qianzhu_wandushou/zhugu、jiuyin_shengong/roar、force/shot、huagong_dafa/hua、never_defeated/lei、xixing_dafa/suck、mantian_xing/xing、bluesea_force/mie、jinwu_goufa/duo、jiuyin_shengong/shou、jiuyin_shengong/zhua、kuihua_mogong/qiong、zhuihun_jian/zhu、shedao_qigong/chang3、shedu_qiqiao/da、tonggui_jian/fen、zhengliangyi_jian/sui、zhengliangyi_jian/wu，moduledoc "未建模" 标记已移除，docs/engine-want_kill-kill_ob-移植计划.zh-CN.md 已建立）。qianzhu_wandushou/zhugu.ex 两分支 kill_ob 已补 Combat.is_killing?/2 检查，与 LPC `if (! target->is_killing(me)) target->kill_ob(me)` 对齐。额外补齐：surge_force/roar（want_kill+fight_ob/kill_ob）、skills/force_roar（fight_ob/add_enemy）、force/roar.ex 与 never_defeated/lei.ex moduledoc "未建模"说明已移除。

## 保真度审计/闭合项
- #1497 四项闭合；#1584/85/82 F_MASTER 299/299 可查，异常不自动修。

## 已知既有红（不修，定向测试排除）
判据：全量回归以 0 新增失败为准；以上均为 pre-existing，不计入新增失败。
- equipment_test 6 / carry_character_command_test 5：BadBooleanError（wear/remove 文案、female_only、armor_type 槽位；给昏迷 NPC 物品等）。
- inquiry_sect_masters_test 15–19 / honghua_teaching OOM：UCL 数据回填，32 位 BEAM eheap_alloc 债，单跑绿但全量 OOM。
- sect_master_test 2：DamoGate min_int<35（warning-only #997）。
- cross_zone_npc 1 / mingjiao_teaching 1 / lpc_condition 1 / ouyang_teaching 1 / veto_effectiveness 2 / wudu_teaching 1：各自已知原因，不修。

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
