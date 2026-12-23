# LPC → EX 全量审计计划

> 项目目标：把 LPC 原版 `C:\files\git\mud` 完整移植到 Elixir/Phoenix `C:\files\git\wuxia_mud_ex`，最终 ex 内容 ≥ lpc，零信息丢失。
> 审计原则：逐个角度对照 LPC 源码与 EX 实现，发现「LPC 有、EX 没有」的缺口，立即建立移植计划写入 `docs/*移植计划*.md`，不得简化、不得沉默。

## 1. 审计范围

| 维度 | LPC 来源 | EX 来源 |
|------|---------|---------|
| 根目录 | `C:\files\git\mud/` | `C:\files\git\wuxia_mud_ex/` |
| NPC 数据 | `d/*/npc/*.c`（`inherit NPC`） | `data/world/*.ucl`（`characters "xxx"` 块） |
| 房间/练功 | `d/*/room/*.c`, `inherit/room/` | `data/world/*.ucl`（`rooms`/`room_characters`）、`lib/kantele/world/` |
| 武功/技能 | `kungfu/skill/*.c`, `kungfu/class/*.c`, `kungfu/special/*.c`, `kungfu/condition/*.c` | `lib/kantele/character/learn_gate.ex`, `lib/kantele/character/skills/` |
| 技能升级门槛 | `feature/skill.c:278` `can_improve_skill()` | `lib/kantele/character/learn_gate.ex:54-58` `can_improve?/2` |
| 命令系统 | `cmds/usr/`, `cmds/skill/`, `cmds/adm/`, `cmds/chat/` | `lib/kantele/command/` |
| 门派系统 | `d/shaolin/`, `d/wudang/`, `d/emei/`, `d/gumu/`, `d/mingjiao/`, `d/wudu/`, `d/gaibang/`, `d/tangmen/`, `d/taohua/`, `d/xiaoyao/`, `d/huashan/`, `d/kunlun/`, `d/songshan/`, `d/taishan/`, `d/hengshan/` | `data/world/*.ucl`（对应区域） |
| 经济/商店 | `feature/vendor.c`, `feature/banker.c`, `feature/dealer.c`, `adm/daemons/shopd.c`, `adm/daemons/moneyd.c` | `lib/kantele/shop/`, `lib/kantele/economy/` |
| 装备/物品 | `d/item/`, `inherit/armor/`, `inherit/weapon/`, `feature/equip.c`, `feature/itemmake.c` | `data/world/*.ucl`（items）、`lib/kantele/item/` |
| 任务系统 | `adm/daemons/quest/`, `feature/user_quest.c`, `feature/quester.c` | `data/static_quests.json`, `lib/kantele/quest/` |
| 团队/PK/帮会 | `feature/team.c`, `adm/daemons/pkd.c`, `adm/daemons/leagued.c` | `lib/kantele/team/`, `lib/kantele/pkd/` |
| 生命/受伤/饮食 | `feature/dbase.c`, `feature/food.c`, `feature/liquid.c` | `lib/kantele/character/vitals.ex` |
| 年龄/农历/时间 | `feature/attribute.c`, `adm/daemons/chinesed.c` | 已移植 #1845 #1847 |
| 惩罚/捕快 | `adm/daemons/punishd.c` | 已移植 T4-T6 |
| 新闻/留言板/文选/景观 | `adm/daemons/newsd.c`, `adm/daemons/analectad.c`, `adm/daemons/bboard.c`, `feature/event/` | 已移植 N1-N6, W1-W4, EVENT_D #52-#56 |

## 2. 审计角度与优先级

| 优先级 | 角度 | LPC 关键文件 | EX 对应位置 | 审计目标 | 状态 |
|--------|------|-------------|------------|---------|------|
| P0 | NPC 基础属性全核对 | `d/*/npc/*.c` (`set("str")`/`set("con")`/`set("combat_exp")`/`set("max_kee")`等) | `data/world/*.ucl` `characters` 块 `stats` | 逐个 NPC 比对 str/con/dex/int/combat_exp/max_kee/max_sen/max_qi/max_jing/age/gender，缺失写入移植计划 | ✅ 已完成（见 §5；jiali/shen_type 系统性补齐已落地） |
| P1 | 武功/技能系统 | `kungfu/skill/*.c`, `kungfu/class/*.c`, `kungfu/special/*.c`, `kungfu/condition/*.c` | `lib/kantele/character/skills/`, 学习系统 | LPC 有但 EX 没有的武功/技能/特殊技能/状态条件，主动报告并建移植计划 | ✅ 已完成（719/719 覆盖，0 缺口） |
| P2 | 命令系统 | `cmds/usr/`, `cmds/skill/`, `cmds/adm/`, `cmds/chat/` | `lib/kantele/command/` | LPC 有但 EX 没有的命令，逐项补齐或记为差异 | ✅ 已完成（玩家可见命令 0 真缺口；mudcore 演示命令判 INTENTIONAL_SKIP，见命令系统差异报告 §6） |
| P3 | 门派系统 | `d/shaolin/`, `d/wudang/`, `d/emei/`, `d/gumu/`, `d/mingjiao/`, `d/wudu/`, `d/gaibang/`, `d/tangmen/`, `d/taohua/`, `d/xiaoyao/`, `d/huashan/`, `d/kunlun/`, `d/songshan/`, `d/taishan/`, `d/hengshan/` | `data/world/*.ucl` 对应区域 | 各门派 NPC、门派武功、掌门/长老是否在 EX 中都有对应 | ✅ 已完成 |
| P4 | 技能升级门槛 | `feature/skill.c:278` | `lib/kantele/character/learn_gate.ex:54-58` | LPC 始终开启经验门槛，EX 默认关闭；确认是否记为已决定差异 | ✅ 已决议差异 |
| P5 | 经济/商店系统 | `feature/vendor.c`, `feature/banker.c`, `feature/dealer.c`, `adm/daemons/shopd.c`, `adm/daemons/moneyd.c` | `lib/kantele/shop/`, `lib/kantele/economy/` | NPC 商品、货币、银行、交易机制是否对齐 | ✅ 已完成 |
| P6 | 装备/武器系统 | `d/item/`, `inherit/armor/`, `inherit/weapon/`, `feature/equip.c`, `feature/itemmake.c` | `data/world/*.ucl` items, `lib/kantele/item/` | 武器/防具/药品/特殊物品属性和制作公式是否对齐 | ✅ 已完成 |
| P7 | 任务系统（静态+开放） | `adm/daemons/quest/`, `feature/user_quest.c`, `feature/quester.c` | `data/static_quests.json`, `lib/kantele/quest/` | LPC 开放任务（击杀/对话/物品）是否在 EX 中都有对应 | ✅ 已完成 |
| P8 | 团队/PK/帮会系统 | `feature/team.c`, `adm/daemons/pkd.c`, `adm/daemons/leagued.c` | `lib/kantele/team/`, `lib/kantele/pkd/` | 确认已移植部分（team form/swear/kill, league kill, pkd）的完整性，检查遗漏 | ✅ 已完成（审计报告见 `docs/lpc-ex-团队PK帮会系统审计差异报告.zh-CN.md`；6 处缺口已列入移植计划） |
| P9 | 生命/受伤/饮食系统 | `feature/dbase.c`, `feature/food.c`, `feature/liquid.c` | `lib/kantele/character/vitals.ex` | 气血/神志/饮食/受伤恢复机制是否对齐 | ✅ 已完成 |
| P10 | 年龄/农历/时间 | `feature/attribute.c`, `adm/daemons/chinesed.c` | 已移植 #1845 #1847 | 确认已移植部分的准确性 | ✅ 已完成 |
| P11 | 惩罚/捕快系统 | `adm/daemons/punishd.c` | 已移植 T4-T6 + 缺口补齐 | 确认已移植部分的完整性，屠戮惩罚通用惩罚者已派发 | ✅ 已完成（72 tests 0 failures） |
| P12 | 新闻/留言板/文选/景观事件 | `adm/daemons/newsd.c`, `adm/daemons/analectad.c`, `adm/daemons/bboard.c`, `feature/event/` | 已移植 N1-N6, W1-W4, EVENT_D #52-#56 | 与 LPC 对应功能比对，确认无缺失 | ✅ 已验证（105 tests 0 failures） |
| P13 | 房间/练功系统 | `d/*/room/*.c`, `inherit/room/` | `lib/kantele/world/`, `exercise_improve/practice_improve` | 确认所有 LPC 房间属性在 EX 中都有对应，尤其练功房相关 | ✅ 已补齐 #9e7cad37 |
| P14 | 频道/聊天系统 | `adm/daemons/channeld.c` | `lib/kantele/character/channels.ex`, `channel_command.ex`, `ChannelEvent`, `RoomChannel` | 世界频道/帮会频道/私聊/组队频道是否对齐 | ✅ 已验证（63 tests 0 failures；缺口 #22 shout 空 arg 已补齐，#30-35 登记为后续项） |
| P15 | 击杀奖励机制 | `adm/daemons/combatd.c:1756-2082` `killer_reward()` | `lib/kantele/character/events/combat_event.ex:2825` `reward_for/1` | LPC 击杀几乎不奖励 combat_exp，EX 直接给 victim.combat_exp/10；已决议为永久不做差异 | ✅ 已决议不做 |

## 3. 执行顺序与里程碑

```
第一阶段：P0 NPC 基础属性全核对（当前进行中）
  └─ 逐区域读取 LPC d/*/npc/*.c，提取属性
  └─ 对比 EX data/world/*.ucl 对应 NPC
  └─ 差异写入 docs/lpc-ex-NPC基础属性审计差异.zh-CN.md

第二阶段：P1 武功/技能系统审计
  └─ 读取 kungfu/ 下所有 .c 文件
  └─ 对比 EX 技能系统
  └─ 差异写入移植计划

第三阶段：P2 命令系统审计
  └─ 读取 cmds/ 下所有 .c 文件
  └─ 对比 EX 命令系统
  └─ 差异写入移植计划

第四阶段：P3-P15 依次审计
  └─ 每个角度完成后写入对应差异文档
  └─ 全量回归（由用户指示后执行）

## 4. 文档约定

- 每个审计角度完成后，产出一份差异文档：`docs/lpc-ex-<角度名称>审计差异.zh-CN.md`
- 差异分类：P0 系统性缺口 / P1 个别数据修复 / P3 已决定差异（不做）
- 所有缺口必须主动报告，禁止用「简化版 / 保真降级」搪塞
- 审计进度实时记录在本文档的状态列中

## 5. 当前状态

- P0 NPC 基础属性全核对：✅ 已完成（755 NPC，744 匹配，11 缺失，307 差异；报告见 `docs/lpc-ex-NPC基础属性审计差异报告.zh-CN.md`）
- P1 武功/技能系统审计：✅ 已完成（719/719 技能覆盖，14 EX-only；报告见 `docs/lpc-ex-武功技能系统审计差异报告.zh-CN.md`）
- P2 命令系统审计：✅ 已完成（310 vs 228 命令，115 缺失全数处理：111 个已实施 P2a/P2b/P2c，4 个 W5 永久不做，0 真缺口；报告见 `docs/lpc-ex-命令系统审计差异报告.zh-CN.md` §6）
- P3 门派系统审计：✅ 已完成（164/164 NPC 匹配，0 缺失，74 差异；报告见 `docs/lpc-ex-门派系统审计差异报告.zh-CN.md`）
- P4 技能升级门槛：✅ 已决议差异（LPC 恒开，EX 默认关）
- P5 经济/商店系统审计：✅ 已完成（全部核心功能对齐，0 缺口；报告见 `docs/lpc-ex-经济商店系统审计差异报告.zh-CN.md`）
- P6 装备/武器系统审计：✅ 已完成（武器/防具/消耗品/锻造材料/尸体切割/唯一物品全部对齐，0 缺口；报告见 `docs/lpc-ex-装备武器系统审计差异报告.zh-CN.md`；2 项已决议差异、2 项待确认）
- P7 任务系统审计：✅ 已完成（静态任务 11/11、状态机、命令层、里程碑奖励均对齐；8 种开放任务品种齐全，capture/judge/shen/trace 已于 2026-12-18 落地；LPC 多阶段动态追杀 NPC 链（QUEST_OB，NPC1→NPC2→NPC3 + 死亡钩子）已于 2026-12-23 通过 OpenQuest 落地（commit `68b99704` + 文档 `bedd12ec`，open_quest_test 15/0），0 缺口；报告见 `docs/lpc-ex-任务系统审计差异报告.zh-CN.md` §5）
- P8 团队/PK/帮会系统：✅ 已完成（6 处缺口 G1–G6 已由 Task #125 全部补齐；报告见 `docs/lpc-ex-团队PK帮会系统审计差异报告.zh-CN.md` §6）
- P9-P15：P9、P10、P11、P12、P14 ✅ 已验证；P11 屠戮惩罚通用惩罚者缺口已补齐；P13 ✅ 已补齐；P15 ✅ 已决议不做（见永久不做清单）
- 已决议差异（不做）：P4 技能升级门槛、P15 击杀奖励机制、P3 jiali/shen_type（与 P0 同源，列入永久不做清单）
- 已完成移植：P13 房间/练功（#9e7cad37）、P10 年龄/农历（#1845/#1847）、P11 惩罚/捕快（T4-T6）、P12 新闻/留言板/文选/景观

---
文档位置：`C:\files\git\wuxia_mud_ex\docs\lpc-ex-全量审计计划.zh-CN.md`
下一步动作：全部 P0–P15 审计角度已闭合；仅剩 UG-12 全量回归（等用户明确授权）。命令层当前复核见 `docs/lpc-ex-命令系统审计差异报告.zh-CN.md` §6。
