# 详细笔记 — 易错项与已定案细节

> 从 MEMORY.md 拆分（2026-12-11），仅作索引详情；MEMORY.md 保留状态与铁律。以下均为已验证结论，勿「修正」。

## 狂怒体系 craze/jianu（2026-12-11 落地）
`docs/combat-system.zh-CN.md:92` 的「毒/狂怒/团队仇杀未移植」是过时快照：毒（`poison_hit.ex`/`snake_venom.ex`）与团队仇杀（`league.ex` + want_kill 链）早已建模，**狂怒值才是真缺口**（`max_craze` 全库无写入点 → pique 上限恒 0；`combatd.c:684-696` 无消费点）。
- `lib/kantele/combat/craze.ex`：`max_craze/1`（光明磊落 5000 / 心狠手辣 4000 / 国士无双 6000 / 其余 0，唯一真源）、`current/1`、`put_current/2`、`improve/2`、`cost/2`、`most?/1`、`jianu/1`、`put_jianu/2`、`delete_jianu/1`、`pique_max/1`、`wrath?/1`。
- 存储：`craze` → `meta.damage.craze`（LPC `nosave int craze`，不落盘）；`jianu` → `meta.env[:jianu]`（LPC dbase 键，落盘，兼容 atom/string 两形）。
- `engine.ex`：`Fighter` 增 `:craze`/`:jianu`；`damage_calc` 在 `force_bonus/2` **之前**调 `apply_jianu/3`（LPC 顺序 query_str → jianu → force%）；RNG 同序 `random(jianu+200)` → `random(2)` → `random(300)`；`Round.attacker_craze_cost` 与 `attacker_craze`（improve 方向）分列。
- `pique_command` 对齐 `cmds/skill/pique.c`（`max<1` 人格门、`pts<0` 文案、`/100`|`/70`、`chinese_number`）；`baihua_cuoquan` 补 `craze>2000 && jianu` 加伤（置于两道门槛之前）；`hp` 增愤怒行。
- 顺带更正：`combat-system.zh-CN.md:92`、`clone_lib.ucl`(10)/`baituo.ucl`(8) 蛇毒注释、`lpc-objects-placement-issues.zh-CN.md`。

## 审计脚本与文档陷阱（2026-12-11）
- `scripts/survey_inquiry_closures.py` 两处解析 bug 曾把缺口虚报成 **289 键 / 58 NPC**：① `UCL_CHAR` 未行首锚定 → 误匹配 `room_characters "<id>"` 引用块；② `UCL_INQ_ARRAY` 非贪婪 `\]` → 条目内 `improve_skills = [...]` 嵌套方括号提前闭合（黄药师 34 键被截成 4 键，误报缺 29）。已修为 `^[ \t]*characters` + 方括号配平 `iter_inquiry_array_bodies/1`，复跑 **11 键 / 5 NPC**：2 键为 `lingxiao/cheng` 的 LPC 自身缺陷，9 键为四位大宗师的 `评价`/`opinion`/`摄心大法` —— 均由 `Kantele.Npc.Ultra.ask_specs/0` 实现（代码通道，非数据缺口）。
- 顺带更正：`docs/lpc-port-gaps.zh-CN.md`（44 键/8 NPC → 0）；`docs/dangling-room-items-report.zh-CN.md`「剩下的 9 条是真待办」（实测 `classify_dangling_items.py` = 0）；`docs/C-PVE27-valid_learn-长尾补全进度.zh-CN.md` §6.1「剩余 2 项」（`guilty` 已由 `Precepts` 落地并落盘、`query_condition("qiankun-except")` 已接 `valid_learn`）。
- 陈旧文档表述统一用 `📌 归档声明` + 删除线 + 落地证据（commit hash、文件行号、测试数、运行时数）更正，避免未来审计再冒出幻影待办。

## 易错项（勿「修正」）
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
- NPC 数据双源：clone_lib.ucl 模板 + <zone>.ucl；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。

## 赠礼落地路径（A4 修复，勿回退）
- `Kalevala.World.Room.global_name/1` 返回 GenServer via 元组 `{:global, {Kalevala.World.Room, id}}`；`:global.whereis_name/1` 要的是注册键 `{Kalevala.World.Room, id}`，不能再传 via 元组（`gift.ex::room_pid/1` 曾因此永远拿不到房间进程）。
- `Kalevala.World.Room.Private` 是不实现 `Access` 的结构体，`get_in(state, [:private, :item_instances])` 会抛 `UndefinedFunctionError`；用 `Map.get(Map.get(state, :private) || %{}, :item_instances)`。

## area A5/A6（勿回退）
- 新注册命令必须加词边界：`sa` 曾把 `say` 吞成 `SaCommand`；照 `MoveCommand` 用 `lookahead_not(utf8_char([a-zA-Z0-9,汉字]))`。
- area overlay UCL：`name_code`/`map_ansi_code`（键含数字 `name_b64` 会被 Elias lex 成 word+digit 而语法错）；数组元素必须逗号；`areas` 必须是顶层块，放 `zones` 内 loader 读到空。
- `validate_ucl.py` 的 room-less 豁免只有两类：object-only(`items`/`characters`) 与 area overlay(`areas`)，都必须有 `zones` 且零 `rooms`/`room_exits`；不可放宽到任意无房间文件。
- area 测试隔离：`sa save` 会写默认 `data/area_data`；loader 用例须传临时空 `area_data_path`，save 用例须清理落盘文件；共享 helper 放文件首，避免随机 seed 偶发 `UndefinedFunctionError`。
