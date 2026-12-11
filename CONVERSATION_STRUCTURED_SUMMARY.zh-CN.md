# wuxia_mud_ex 项目 — 对话结构化总结

**生成时间**：2026-12-10 21:24 EST  
**当前分支**：`origin/kalevala`  
**当前 HEAD**：`4d04fff4`（docs: 精简 MEMORY.md 并同步 2026-12-10 工作日志）  
**上一核心提交**：`021b7d50`（feat: 引擎增强 ahinfo 缓冲区 + want_kill/kill_ob 战斗关系）  
**工作目录状态**：干净（无未提交修改）  
**提交/推送授权**：用户已明确授权 `提交 推送`，所有代码变更均已 commit 并 push。

---

## 1. 项目概况与核心目标

| 项 | 内容 |
|---|---|
| **项目名** | wuxia_mud_ex |
| **工作目录** | `C:\files\git\wuxia_mud_ex` |
| **源 LPC 库** | `C:\files\git\mud` |
| **目标引擎** | Kantele（Elixir/OTP） |
| **核心铁律** | LPC → Kantele 完整移植，**零信息丢失**；严禁简化重写；缺项须报告 + 建立 `docs/*移植计划*.md` |
| **全量回归判据** | 以 **0 新增失败** 为准；pre-existing 红不计入 |
| **提交策略** | 定向测试必跑；commit/push 需用户明确授权，且随提交带 `character_metadata_backup.sql` |

---

## 2. 环境配置

```
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH
MIX_HOME=/c/Users/honggang/tools/mix-1.13
MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13
ERL_LIBS=$MIX_BUILD_PATH/lib
MIX_ENV=test
ERL_CRASH_DUMP_BYTES=0
```

**已知环境限制**：32 位 BEAM 的 `eheap_alloc` 存在 OOM 债，`mix test` 全量重编译 865 个文件会 OOM；单测文件可基于已编译 beam 跳过重编译，单跑绿。

---

## 3. 已落地功能与指标（全部已提交并推送）

### 3.1 核心覆盖指标

| 指标 | 完成度 | 备注 |
|---|---|---|
| F4 perform | 728 / 728 | 全覆盖；protected 728 条；复核 PASS 727 / FAIL 1（beiming_shengong/suck `.c` 乱码例外） |
| hit_ob 活跃项 | 77 / 77 | 全覆盖（旧 79 口径含 2 个注释块死代码 jiechen-dao / qufannao-zhi） |
| skill_improved | batch 1705 | 5 项需 character 上下文已迁移（dugu-jiujian、longxiang-gong、qiankun-danuoyi、wudoumi-shengong、xixing-dafa） |
| practice_check | 514 | 余 218 跳过 |
| 极意（@ultimate） | 25 | |
| query_effect_dodge | 8 / 8 | |
| query_neili_improve | 72 / 72 | |
| query_effect_parry | 12 / 12 | |
| query_dodge_msg | 67 / 67 | |
| query_parry_msg | 10 / 10 | |
| difficult_level | 26 / 26 | |
| research 公式 | 7 项 | |
| xuanyuan_arrow/baibu | 完成 | 12 测试全部通过 |

### 3.2 五项挂起（已全部按 LPC 完成并推送）

| 任务 | 内容 | 提交 |
|---|---|---|
| #1641 | heal 目标显式指定 | `42c668e4` |
| #1642 | taiji-quan/tu eff_status_msg 10 阶 qi 表 | `8cdb8afb` |
| #1647 | 多段 do_attack（6 个技能） | `ab683da0` 等 |
| #1688 | 曲目 do_effect 13/13 全部实现 | `d1e8c333` |
| #1689 | research.c 前置门/knowledge/query_scale/query_action 4 组 | `d1e8c333` |

### 3.3 近期提交历史（最近 6 条）

1. `4d04fff4` docs: 精简 MEMORY.md 并同步 2026-12-10 工作日志
2. `021b7d50` feat: 引擎增强 ahinfo 缓冲区 + want_kill/kill_ob 战斗关系
3. `f2338a69` docs: 同步 MEMORY.md 当前状态（批 61 已提交、skill_improved batch 1705 已闭合、全部 pending 任务已落地）
4. `cf52a2ba` feat: 完成 xuanyuan_arrow/baibu 与 skill_improved 5 项 batch 1705
5. `ac87009f` @ B3 动作表迁移 + 拱猪房持久化字段（三技能）
6. `6b6bbd6c` B3 FanliangyiEvent.array/2 增加校验失败文案反馈

---

## 4. 引擎增强：ahinfo 缓冲区 + want_kill/kill_ob（核心交付）

提交 `021b7d50` 已完成 4 个阶段，全部代码、测试、文档落地并推送 `origin/kalevala`，随提交带 `character_metadata_backup.sql`。

### 4.1 设计目标

将 LPC 的 `COMBAT_D->clear_ahinfo()` / `query_ahinfo()` 和 `me->want_kill(target)` / `target->kill_ob(me)` 机制建模进 Elixir 引擎，使之前在 `bingpo_shenzhen/bing.ex` 和 `mantian_xing/xing.ex` 中标注为“引擎无对应物，未建模”的 hit_ob 特殊文案与战斗敌对关系能够真实落地。

### 4.2 阶段划分与交付物

| 阶段 | 内容 | 状态 |
|---|---|---|
| Phase 1 | Combat 结构新增 `ahinfo` / `wants_to_kill` 字段；新增 `clear_ahinfo/1`, `query_ahinfo/1`, `put_ahinfo/2`, `want_kill/2`, `kill_ob/2`, `is_killing?/2`；Broadcast.publish 自动拼接 + 清空 ahinfo；unit test 5 个全绿 | 完成 |
| Phase 2 | bingpo_shenzhen/bing.ex hit_vital 通过 `put_ahinfo/2` 写入 hit_ob 文案；mantian_xing/xing.ex `run` 中 `want_kill/2` 标记敌意，`hit_vital`/`light_wound` 通过 `kill_ob/2` 建立双向敌对关系 + `clear_ahinfo`/`put_ahinfo` 写入文案；移除 moduledoc "未建模" 标记 | 完成 |
| Phase 3 | ahinfo_test.exs 4 个集成测试（Broadcast.publish ahinfo 拼接/清空）；`test/kantele/combat/` 2840 tests 22 failures（全 pre-existing，无新增）；`test/kantele/character/` 2786 tests 12 failures（全 pre-existing，无新增） | 完成 |
| Phase 4 | commit `021b7d50`（9 个文件，506 行新增，15 行删除）推送 origin/kalevala，带 `character_metadata_backup.sql` | 完成 |

### 4.3 代码变更清单

#### `lib/kantele/character/combat.ex`
- `defstruct` 新增 `ahinfo: ""` 与 `wants_to_kill: MapSet.new()`
- 纳入 `Jason.Encoder` impl
- 新增函数（guard 均放宽为接受任意 term，以兼容 EX 中 LPC 对象引用的字符串 ID 如 `"npc:1"`）：
  - `clear_ahinfo/1` → `%{combat \| ahinfo: ""}`
  - `query_ahinfo/1` → `combat.ahinfo`
  - `put_ahinfo/2` → `combat.ahinfo <> text`
  - `want_kill/2` → `MapSet.put(combat.wants_to_kill, target_id)`
  - `kill_ob/2` → `add_enemy/2` 建立敌对关系，返回 combat
  - `is_killing?/2` → `MapSet.member?(combat.wants_to_kill, target_id)`

#### `lib/kantele/combat/broadcast.ex`
- `publish/3` 读取角色改用 `Conn.character(conn)`（检查 `private.update_character \|\| conn.character`），确保读到 `put_character` 更新后的 combat 状态
- 自动拼接 ahinfo：若 `ahinfo != ""`，则 `interpolated <> ahinfo`
- 清空：`Combat.clear_ahinfo/1`，并通过 `put_character` 回写 conn
- **修复 BadBooleanError**：`ahinfo and ahinfo != ""` → `ahinfo != ""`（`and` 要求左操作数为布尔，但 ahinfo 是字符串）

#### `lib/kantele/combat/skills/performs/bingpo_shenzhen/bing.ex`
- `hit_vital/6` 调用 `Combat.put_ahinfo/2` 写入 hit_ob 特殊文案（"只感伤口处透处阵阵寒意，顿觉全身软弱无力。"）
- `put_character` 调整在 `Broadcast.publish` 之前，确保 conn 状态已更新
- 移除 moduledoc 中的 "未建模" 标记

#### `lib/kantele/combat/skills/performs/mantian_xing/xing.ex`
- `run/1` 调用 `Combat.want_kill/2` 标记目标敌意（LPC `me->want_kill(target)`）
- `hit_vital/11`、`light_wound/5` 调用 `Combat.kill_ob(attacker)` 建立目标对攻击方的敌对关系（LPC `target->kill_ob(me)`）
- `hit_vital` 通过 `Combat.clear_ahinfo/1` + `Combat.put_ahinfo/2` 写入 hit_ob 文案
- 移除 moduledoc 中的 "未建模" 标记

#### 新增测试文件
- `test/kantele/combat/ahinfo_test.exs`：4 个集成测试（空 ahinfo 不拼接；单 put_ahinfo 拼接+清空；多 put_ahinfo 累积+清空；连续 publish 第二次不重复 ahinfo）
- `test/kantele/character/combat_wantkill_test.exs`：5 个 unit test 全绿（ahinfo 缓冲区、want_kill/is_killing?、kill_ob 敌对建立、重复插入去重、new/0 默认值）

### 4.4 关键修复回顾

1. **Guard 类型不匹配** — `want_kill/2`、`is_killing?/2` 原有 `when is_integer(target_id)` 会拒绝字符串 ID `"npc:1"`，导致 `FunctionClauseError`。已移除该 guard，接受任意 term。
2. **conn.character vs put_character 状态不同步** — `Broadcast.publish` 原直接读 `conn.character.meta.combat.ahinfo`，绕过 `conn.private.update_character`，导致 `put_character` 写入的 ahinfo 不可见。已改为 `Conn.character(conn)`。
3. **BadBooleanError** — `if ahinfo and ahinfo != ""` 因 `and` 左操作数为字符串而崩溃。已改为 `if ahinfo != "", do: interpolated <> ahinfo, else: interpolated`。
4. **测试断言修正** — `$n` 插值为绑定变量值（如 "李四"）而非字面 "$n"；`channel_changes` 是 prepend，最新条目在表头，断言时需按倒序/对比 head。

---

## 5. 已知既有红（pre-existing，不修，定向测试排除）

以下全部为 2026-12-08 UG-12 全量回归确认的 pre-existing 失败，与本次未修改代码区域相关，**不修**，以后定向测试时排除，不计入新增失败。

| 测试文件 | 失败数 | 失败模块 | 原因 |
|---|---|---|---|
| `equipment_test.exs` | 6 | `Kantele.Character.EquipmentTest` | BadBooleanError（wear/remove 文案、female_only、armor_type 槽位） |
| `carry_character_command_test.exs` | 5 | `Kantele.Character.CarryCharacterCommandTest` | BadBooleanError（给昏迷 NPC 物品等） |
| `inquiry_sect_masters_test.exs` | 15–19 | `Kantele.World.InquirySectMastersTest` | UCL 数据回填，32 位 BEAM eheap_alloc 债，单跑绿但全量 OOM |
| `honghua_teaching_test.exs` | OOM | `Kantele.World.HonghuaTeachingTest` | 同上 OOM |
| `sect_master_test.exs` | 2 | `Kantele.SectMasterDamoGateTest` | DamoGate min_int<35（warning-only #997） |
| `cross_zone_npc_test.exs` | 1 | `Kantele.World.CrossZoneNpcTest` | 同名定义优先逻辑 |
| `mingjiao_teaching_test.exs` | 1 | `Kantele.World.MingjiaoTeachingTest` | 引擎门序联验（lpc_masterd 授艺） |
| `lpc_condition_test.exs` | 1 | `Kantele.World.LpcConditionTest` | valid_leave 条件搬迁 |
| `ouyang_teaching_test.exs` | 1 | `Kantele.World.OuyangTeachingTest` | coagents 指向欧阳锋 |
| `veto_effectiveness_test.exs` | 2 | `Kantele.World.VetoEffectivenessTest` | loader room_items/characters warn、总账拦人比例 |
| `wudu_teaching_test.exs` | 1 | `Kantele.World.WuduTeachingTest` | shen_ladder 两档负侠义阶梯 |

---

## 6. 保真度审计与闭合项

- **#1497**：四项闭合（check_poison get/wear、killer、calc_level RNG、find_valid_room/1、NAME_D）
- **#1584 / #1585 / #1582**：F_MASTER 299/299 可查，异常不自动修
- **#1497 四项**已闭合
- **docs/待全量回归清单.zh-CN.md**：已归档（2026-12-08 UG-12 完成，0 新增失败），不再新增待回归项

---

## 7. 易错项 / 编码约定（勿“修正”）

- Loader `gate_order` 有白名单（`loader.ex`:~2238），新增值须加入，否则回落 `permit_first`；阴面门派 `apprentice` 要 `no_min_shen=true`。
- LPC `query("jing")` 绝对阈值门必须建模；`practice_cost()==nil` → `learn_command` 禁练。
- 「极意」末式独立于 `@actions`（表长 = entries − 1）；剥离色码；未给字段不补；`@impl true` 加 `query_action/3`。
- `hit_ob/5` 返回 `{追加创伤, 文案, affects, extra}`；extra 含 `plain_damage/…/extra_attacks`；`"busy"` affect 只给防守方；LPC `return 整数` → `plain_damage`。
- LPC 里 `hit_ob` 字样 ≠ 活跃实现：`jiechen-dao`/`qufannao-zhi`/`jinshe-jian` arity-3 都在 `/* … */` 内，统计须先剥 C 注释。
- 多段 do_attack：`extra[:extra_attacks]`；`CombatEvent` 逐轮重放；`is_attacking` 防递归；`action_flag` 只在 `fight()` 第二击置 1、结算后回 0；14 个技能 `double_attack/0` 为 true，其余 false。
- `AttackPlan.query_skill_prepare()` 只读 `Stats.prepared/1` 六种空手 usage，D4 预备绝招键须过滤；持械武器 `skill_type` 优先，双持不成立。
- LPC `hit_ob` 先算文案再过门：随机须在门判定前掷；空手/持械掷数不同影响 RNG 序列；`attack_time=min(lvl/40,9)`，自耗 `attack_time*30` 走 `attacker_neili`，多段走 `extra_attacks`。
- `query_skill_name(level)` 用 `Skill.skill_name_from/2` 倒序选 `skill_name`；16 技能「极意」放 `@ultimate`，15 个查名需 `actions() ++ [@ultimate]`，`kongming-quan` 跳过末式；`tanzhi-shentong`/`jinshe-jian`/`lingshe-zhangfa`/`sanhua-zhang` 用 `skill_name_random/1`。
- `skill_improved/1`：LPC 任意升级都调；38 定义 19 空 19 非空；改动须更新 `Stats.sub_skills` / `improve/2` / `skill_notices` / `take_notices/2`；`qianzhumiji`/`yinzhen`/`wudu_liandu` 的 `improve_skill` 返回值未写回属既有 bug（batch 1706）。
- 战斗测试：LPC 只在 `damage > 0` 时 `interrupt_me` 清忙；`wounded > 0` 但 `damage == 0` 的创伤回合不应清忙。
- `valid_combine/1`：LPC 91 活跃定义 / 103 有向关系，按 LPC 方向语义不补反向。
- `Fighter.skills` 是有效等级；LPC `query_skill("sword"/"dodge")` 读原始等级，须用 `Skill.raw_skill_of/2` + `Fighter.raw_skills`。
- Skill 新回调须同时进 `@optional_callbacks` 和 `defoverridable`。
- `query_neili_improve`：`me->query("sex")` 为房事记录映射，非空即真；逐步整除 `div(div(lvl*lvl*a*b,100),200)`。
- LPC `random(n)=0..n-1`；Elixir `:rand.uniform(n)=1..n`；`put_character` 后读 `meta.carrying` 用 `conn.private.update_character \|\| conn.character`；`Simple.run/4` 读 `conn.character`，`exert` 前须同步并清 `update_character`。
- NPC 数据双源：`clone_lib.ucl` 模板 + `<zone>.ucl`；补数据只补 zone 文件；查落位用 `{ id = characters.<id>.id }`。

---

## 8. 记忆文件状态

| 文件 | 状态 | 说明 |
|---|---|---|
| `.workbuddy-ai/memory/MEMORY.md` | 已提交 `4d04fff4` | 已精简重写，保留宪章/铁律、环境、当前状态、已闭合审计项、已知既有红、易错项 |
| `.workbuddy-ai/memory/2026-12-10.md` | 已提交 `4d04fff4` | 工作日志，记录引擎增强完成、提交 `021b7d50`、测试结果等 |
| 工作目录 | 干净 | 无未提交修改，HEAD 与 `origin/kalevala` 同步 |

---

## 9. 生产环境问题（已关闭任务）

- 生产 `app-1` 崩溃日志：`ERROR 42703 (undefined_column) column c0.pig_played does not exist`，根因是 `pig_played` / `pig_score` / `pig_head` 列缺失。
- 原计划：`MIX_ENV=prod mix ecto.migrate` 然后 restart `app-1`。
- 用户指令：**已关闭该任务**，不再作为当前待办推进。

---

## 10. 可选后续项（尚未启动）

| 项 | 说明 | 优先级 |
|---|---|---|
| Phase 4 可选扩展 | 迁移其他仍在注释中的 `want_kill` / `kill_ob` / `clear_ahinfo` / `query_ahinfo` perform，如 `beiming_shengong/suck`、`chousui_zhang/tao`、`hamagong/tan`、`huanyin_zhi/huanyin`、`jiuyin_baiguzhao/zhua` 等 | 低（可选） |
| 结构化对话总结 | 本文档 | — |

---

## 11. 结论与建议

1. **所有代码层面任务均已完成并推送**：引擎增强 `ahinfo` + `want_kill/kill_ob`（4 阶段）、F4 perform 全覆盖、hit_ob 77/77、skill_improved batch 1705、xuanyuan_arrow/baibu、五项挂起均落地。
2. **工作目录干净**，`mix compile` 通过，已知测试红全为 pre-existing（定向测试排除，不计入新增失败）。
3. **记忆文件已精简并提交**，便于后续持续维护。
4. 如无新指令，建议暂停；若需继续，可聚焦第 10 项的 Phase 4 可选扩展，或开展新的 LPC → Kantele 移植缺项。
