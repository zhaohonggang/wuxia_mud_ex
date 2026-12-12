# Workspace Memory — wuxia_mud_ex

## 宪章/铁律
- LPC `C:\files\git\mud` → Kantele 完整移植，零信息丢失；缺项→报告+Task+`docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08 UG-12 完成，0 新增失败），不再新增待回归项。定向测试必跑。commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过。UTF-8。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。

## 当前状态
HEAD `fae1f9f6`（docs+tooling：全库待办终审）已推送 origin/kalevala；工作目录有 12 个未提交文档更改（8 个归档声明新增 + 4 个之前修正），待与 character_metadata_backup.sql 一并提交。
**全库待办清零**（`docs/待办对照代码核查.zh-CN.md` 2026-11-12 定稿）；唯一「确认不做」项 = `build` 命令（W3 arch，`build_command.ex` 保留 `WizArch.not_modeled` 占位，永不实现）。

已全部落地的迁移批次（细节见 `docs/*移植计划*.md` 与 `.workbuddy-ai/memory/<日期>.md`）：
- F4 perform 728/728；hit_ob 77/77；skill_improved batch 1705；xuanyuan_arrow/baibu。
- want_kill/kill_ob/fight_ob：25 个 perform + 2 个 exert（surge_force/roar、skills/force_roar）全部迁移，moduledoc「未建模」标记已移除；`docs/engine-want_kill-kill_ob-移植计划.zh-CN.md`。
- 曲目 do_effect 13/13（`docs/skill-do_effect-移植计划.zh-CN.md`），4 个伤害型曲目补齐 want_kill/fight_ob/kill_ob。
- 狂怒体系 craze/jianu 全量建模（`docs/combat-jianu-craze-移植计划.zh-CN.md`）。
- 五项挂起全闭合：#1641 heal 目标 `42c668e4`；#1642 taiji-quan/tu qi 表 `8cdb8afb`；#1647 多段 do_attack 6 技能 `ab683da0`；#1688/#1689 `d1e8c333`。
- 保真度审计：#1497 四项闭合；#1584/85/82 F_MASTER 299/299 可查，异常不自动修。

## 8 项已研究（2026-12-11 定稿）
**除 `build` 外其余 7 项均与 LPC 对齐**（含「已完成」与「经核对确认无需改动」，均无信息丢失）。如需恢复可重新评估，**不得自动作为待办推进**。

| # | 项 | 处置 | 要点 |
|---|----|------|------|
| 1 | sex 经历 | 已对齐 | LPC 仅作 gender 记录（非空即真）供 `query_neili_improve`；`meta.env[:sex]` 已跟踪并随转世清空。无独立系统。 |
| 2 | skybook 丹药 | 已对齐 | 仅为 room flag（4 个伤害型曲目的屏蔽门），无道具/系统；`Map.get(room, :skybook, false)` 已落位。 |
| 3 | 婚姻存款 | 已对齐 | LPC 无联名储蓄账户；`meta.spouse`+engage/divorce+spouse_sadness 与个人 `bank_coins` 各自完整。 |
| 4 | balance 存款 | 已对齐 | `bank_command.ex`+`banker.ex` 完整实现 deposit/withdraw/transfer/convert。 |
| 5 | 转世境界全套 | 已对齐 | 4 前置门（HellZhenPass/DiZangPass/SkyPass/ultrap）全落地；`ultrap?/1` 改为 `opinion/ultra` 真值（原 combat_exp≥800M 代理）；closed/daojian_guizhen/nuoyi 三消费者回归真值；转世按 `"opinion/"`/`"opinions/"` 前缀清评价。 |
| 6 | build 命令 | **确认不做（唯一）** | 用户定案，保留 `not_modeled` 占位。 |
| 7 | flee 命令 | 已对齐 | room/flee → RandomExitEvent → FleeEvent → request_movement，逐行对齐 `go.c do_flee()`。 |
| 8 | call_out/do_back | 已对齐 | `call_out_event.ex`+`NpcActions.CallOut`；do_back 站点 OuyangkeAccept / DaoguoRepair / LuohanZhen / `RoomActions.BackPassage`（ma_chufang→wudu:midao5、qingyanggong→emei:midao5）+ `RoomItemInit` 进房触发。**单正 shanzheng 整体 NPC 未移植**，已按 UG-10「NPC 本体未移植·随角色移植批次处理」归档（`docs/移植缺口统一执行计划.zh-CN.md:70` ✅、`docs/lpc-port-gaps.zh-CN.md:1021`），非 do_back 缺口，不得重复计为未登记待办。 |

## 狂怒体系 craze/jianu（2026-12-11 落地）
`docs/combat-system.zh-CN.md:92` 的「毒/狂怒/团队仇杀未移植」是过时快照：毒（`poison_hit.ex`/`snake_venom.ex`）与团队仇杀（`league.ex`+want_kill 链）早已建模，**狂怒值才是真缺口**（`max_craze` 全库无写入点 → pique 上限恒 0；`combatd.c:684-696` 无消费点）。

- `lib/kantele/combat/craze.ex`：`max_craze/1`（光明磊落 5000 / 心狠手辣 4000 / 国士无双 6000 / 其余 0，唯一真源）、`current/1`、`put_current/2`、`improve/2`、`cost/2`、`most?/1`、`jianu/1`、`put_jianu/2`、`delete_jianu/1`、`pique_max/1`、`wrath?/1`。
- 存储：`craze` → `meta.damage.craze`（LPC `nosave int craze`，不落盘）；`jianu` → `meta.env[:jianu]`（LPC dbase 键，**落盘**，兼容 atom/string 两形）。
- `engine.ex`：`Fighter` 增 `:craze`/`:jianu`；`damage_calc` 在 `force_bonus/2` **之前**调 `apply_jianu/3`（LPC 顺序 query_str → jianu → force%）；RNG 同序 `random(jianu+200)`→`random(2)`→`random(300)`；`Round.attacker_craze_cost` 与 `attacker_craze`（improve 方向）分列。
- `pique_command` 对齐 `cmds/skill/pique.c`（`max<1` 人格门、`pts<0` 文案、`/100`|`/70`、`chinese_number`）；`baihua_cuoquan` 补 `craze>2000 && jianu` 加伤（置于两道门槛之前）；`hp` 增愤怒行。
- 顺带更正：`combat-system.zh-CN.md:92`、`clone_lib.ucl`(10)/`baituo.ucl`(8) 蛇毒注释、`lpc-objects-placement-issues.zh-CN.md`。

## 审计定案（2026-12-11 复核，全库无待办）
- **问询（inquiry）缺口真实为 0**。`scripts/survey_inquiry_closures.py` 有两处解析 bug 曾把缺口虚报成 **289 键 / 58 NPC**：① `UCL_CHAR` 未行首锚定 → 误匹配 `room_characters "<id>"` 引用块；② `UCL_INQ_ARRAY` 非贪婪 `\]` → 条目内 `improve_skills = [...]` 嵌套方括号提前闭合（黄药师 34 键被截成 4 键，误报缺 29）。已修为 `^[ \t]*characters` + 方括号配平 `iter_inquiry_array_bodies`，复跑 **11 键 / 5 NPC**：2 键为 `lingxiao/cheng` 的 LPC 自身缺陷，9 键为四位大宗师的 `评价`/`opinion`/`摄心大法`——均由代码层 `Kantele.Npc.Ultra.ask_specs/0` 实现（代码通道，非数据缺口）。
- 顺带更正过时表述：`docs/lpc-port-gaps.zh-CN.md` 剩余缺口章节（44 键/8 NPC → 0）；`docs/dangling-room-items-report.zh-CN.md`「剩下的 9 条是真待办」（实测 `classify_dangling_items.py` = 0）；`docs/C-PVE27-valid_learn-长尾补全进度.zh-CN.md` §6.1「剩余 2 项」（`guilty` 已由 `Precepts` 落地并落盘、`query_condition("qiankun-except")` 已接 `valid_learn`）。

## 用户定案（2026-12-11 续）
- **保真度审计 §5 已接受**：王重九/柳溪派（LPC 无对应师父源码）、青阳子/青阳门（UCL-only，无 LPC 原型）两项经用户定案接受，归档为「已接受差异」，不再作为待办。判定原则：**ex 可多于 LPC，但不应少于 LPC**。见 `docs/新手拜师门派指南保真度审计.zh-CN.md` §5。
- **#974 已闭合（虚报更正）**：NPC 顶层 gender/title/nickname/age/shen_type/score 被 loader 丢弃 —— 实为 **第 71 批 commit `22377a88` 已落地**（loader.ex:618-624 + npc_stats score；NonPlayerMeta 六字段齐；shen_type 消费端 wanshi.ex；测试 `npc_meta_attributes_test.exs` 5/0）。运行时 3,438 NPC 实测：shen_type 1950 / gender 3183 / age 2883 / title 676 / nickname 429 / score>0 496。`全真教教学门控移植计划` §5 第 146 行原是唯一未标「已落地」的陈旧行，已更正为删除线+落地证据。**此类「陈旧未标已落地」行是本轮虚报根源，已清除**。展示类消费端（RANK_D 敬称 #758、gender_pronoun）属独立缺口，不在 #974 范围。

## 已立项：area 坐标区域子系统（2026-12-11）
**唯一真缺口**（`docs/area-子系统移植计划.zh-CN.md`，A1–A5 分组；A1 数据基础已落地待提交，A2–A5 未实现）：
- **A1 已落地**：`lib/kantele/world/area.ex`（Area/Area.Cell + 纯网格函数）；Zone/World 增 `areas` 字段；loader `parse_zone/2`+`split_out_areas/1`；`city.ucl` 三地图 + city:mudren enter 传送门(x=75,y=69)。验证 validate_ucl ✅ / compile ✅ / area_test 12/0 / loader+story 定向 65/0 / format ✅。**仅数据落位无运行时行为**（玩家尚不能进入 area）。A2 再做 area_info 落盘 + 移动/present，A3 tell_area，A4 消费点，A5 命令入口。
- LPC 是整套坐标地图：`mudcore/inherit/area/{area,map,prompt_icon}.c`(1,276 行) + `simul_efun/area.c`(200，含 `area_move_side`/`area_move`/`tell_area`/重写 `present`) + `areapatternd.c`(125)；3 个实例（华夏地图 100×100 / 夜色镇 39×29 / 艾尔文森林 100×100）；30+ 处 `is_area()` 消费点（move/go/drop/say/look/chard/message/corpse/walker）。
- ex 全库无 area 建模：唯一出现是 `lib/kantele/world/story/gift.ex:34-35` 注释；`data/world/city.ucl:1765` 转换器明确跳过 `city:mudren` 的 `enter` mapping 出口（area 传送门），玩家无法进入华夏地图。ex Room 的 x/y/z 是展示坐标（非房内网格），不可复用。
- 触发：审计剧情守护进程 §6 四条「真待办」——前三条（S-03 过滤器 9/9 已接、rumor 10/10 覆盖、S-04 效果主体已落）均为陈旧虚报，已按证据更正；仅 area 为真缺口，按铁律立项。
- 建成前赠礼落点保持 `move + tell_room`（粗粒度），gift.ex 注释已记录差异，不静默简化。

## 剩余任务（唯一：UG-12，已归档，不自行执行）
`docs/待全量回归清单.zh-CN.md` 已归档（2026-12-08 完成，0 新增失败）。需用户明确授权才跑，且带 `character_metadata_backup.sql`。定向测试必跑。

## 已知既有红（不修，定向测试排除）
判据：全量回归以 0 新增失败为准；以下均 pre-existing，不计入新增失败。
- equipment_test 6 / carry_character_command_test 5：BadBooleanError（wear/remove 文案、female_only、armor_type 槽位；给昏迷 NPC 物品等）。
- inquiry_sect_masters_test 15–19 / honghua_teaching OOM：UCL 数据回填，32 位 BEAM eheap_alloc 债，单跑绿但全量 OOM。
- sect_master_test 2：DamoGate min_int<35（warning-only #997）。
- cross_zone_npc 1 / mingjiao_teaching 1 / lpc_condition 1 / ouyang_teaching 1 / veto_effectiveness 2 / wudu_teaching 1：各自已知原因。
- **`test/kantele/combat/` 基线 25 failures（2026-12-11 复核）**：多为「失手/目标侧结算」类断言 `conn.private.update_character == nil` 失败（fenglei_zifa/furong_jinzhen/huashan_jian/dagou_bang/force_hostile/duanjia_jian/boyun_suowu/chousui_zhang/riyue_bian/skills_b3_priority_batch3|4/sougu_muyeyingyang/t1_tail/t2_self_buffs/promoter_env）。判据：改动前后同集合同数量即 0 新增（`git stash` 基线实测 2845 tests/25 failures）。

## 易错项（勿"修正"）
- Loader gate_order 白名单（loader.ex:~2238），新增值须加入，否则回落 permit_first；阴面门派 apprentice 要 no_min_shen=true。
- LPC `query("jing")` 绝对阈值门必须建模；`practice_cost()==nil` → learn_command 禁练。
- 「极意」末式独立于 `@actions`（表长=entries−1）；剥离色码；未给字段不补；`@impl true` 加 query_action/3。
- `hit_ob/5` 返回 `{追加创伤,文案,affects,extra}`；extra 含 plain_damage/…/extra_attacks；`"busy"` affect 只给防守方；LPC `return 整数`→plain_damage。活跃 hit_ob 77/77 已全覆盖。
- LPC 里 `hit_ob` 字样 ≠ 活跃实现：jiechen-dao/qufannao-zhi/jinshe-jian arity-3 都在 `/* … */` 内，统计须先剥 C 注释。
- 多段 do_attack：extra[:extra_attacks]；CombatEvent 逐轮重放；is_attacking 防递归；action_flag 只在 fight() 第二击置 1、结算后回 0；14 个技能 double_attack/0 为 true，其余 false。
- AttackPlan.query_skill_prepare() 只读 Stats.prepared/1 六种空手 usage，D4 预备绝招键须过滤；持械武器 skill_type 优先，双持不成立。
- LPC hit_ob 先算文案再过门：随机须在门判定前掷；空手/持械掷数不同影响 RNG 序列；attack_time=min(lvl/40,9)，自耗 attack_time*30 走 attacker_neili，多段走 extra_attacks。
- query_skill_name(level) 用 Skill.skill_name_from/2 倒序选 skill_name；16 技能「极意」放 @ultimate，15 个查名需 actions()++[@ultimate]，kongming-quan 跳过末式；tanzhi-shentong/jinshe-jian/lingshe-zhangfa/sanhua-zhang 用 skill_name_random/1。
- skill_improved/1：LPC 任意升级都调；38 定义 19 空 19 非空；改动须更新 Stats.sub_skills / improve/2 / skill_notices/take_notices/2；qianzhumiji/yinzhen/wudu_liandu improve_skill 返回值未写回 bug（batch 1706）已修（92e94b2b），改用 SkillUpgrade.improve/3 统一入口。
- 战斗测试：LPC 只在 damage>0 时 interrupt_me 清忙；wounded>0 但 damage==0 的创伤回合不应清忙。
- valid_combine/1：LPC 91 活跃定义 / 103 有向关系，按 LPC 方向语义不补反向。
- Fighter.skills 是有效等级；LPC query_skill("sword"/"dodge") 读原始等级，须用 Skill.raw_skill_of/2 + Fighter.raw_skills。
- Skill 新回调须同时进 @optional_callbacks 和 defoverridable。
- query_neili_improve：me->query("sex") 为房事记录映射，非空即真；逐步整除 div(div(lvl*lvl*a*b,100),200)。
- LPC random(n)=0..n-1；ex :rand.uniform(n)=1..n；put_character 后读 meta.carrying 用 conn.private.update_character || conn.character；Simple.run/4 读 conn.character，exert 前须同步并清 update_character。
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 { id = characters.<id>.id }。
