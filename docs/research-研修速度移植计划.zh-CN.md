# research.c 研修速度完整移植计划

## 范围

- LPC 源：`C:\files\git\mud\cmds\skill\research.c`
- EX 实现：`lib/kantele/character/commands/research_command.ex`
- 定向测试：`test/kantele/character/research_command_test.exs`

## 已闭合（B3 批次 56 / Task #1687）

1. **`improve` 被真实消费（LPC 第 213 行）**
   - `gain = lpc_random(improve)`，其中 `lpc_random(n) = :rand.uniform(n) - 1`，严格对应 LPC `random(n)` 的 `0..n-1`。
   - 技能等级通过 `Stats.set_skill/3` 写入；`Stats.spend_potential/1` 保留（见第 5 项）。
   - 验证：固定 `:rand.seed` 后精确断言 gain，而不是仅断言「有成长」。

2. **悟性平方项精确建模（LPC 第 153-158 行）**
   - `lvl >= 500`：`div(lvl, 50) + trunc(:math.pow(int / 6.0, 2))`。
   - `lvl < 500`：`div(lvl, 50) + trunc(:math.pow(int / 12.0, 2))`。
   - 删除旧的 `:rand.uniform(div(int, 6/12))` 随机项。
   - 验证：`lvl=499/500`、`int=12` 分别得到 improve 10/14，固定种子断言 gain。

3. **转世 / 房间加成按 LPC 顺序叠加（第 160-167 行）**
   - `guimai` 且 `valid_enable("force")` → `improve + div(improve * 30, 100)`。
   - `wuxing` → `improve + div(improve * 20, 100)`。
   - 房间 `research_improve` → `improve + div(improve * room_value, 100)`。
   - 验证：`force 200` 基底 6 → guimai 7 → wuxing 8 → room 100% 16；并验证 `guimai` 对 `sword` 不生效。

4. **`can_improve_skill` 门（第 173-178 行）**
   - 对应 LPC `feature/skill.c:255`：`knowledge`/`technic` 恒 1；`martial`/`poison` 要求 `lvl^3/10 <= combat_exp`。
   - 逐条抄录 `kungfu/skill/*.c` 中显式 `string type()` 为 knowledge/technic 的技能 id（含 `array`、`axe`、`bencao-changshi`、`jingluo-xue`、`magic`、`training`、两处唐门技能等）；未列出者按 SKILL 基类默认 `"martial"` 处理。
   - 验证：`combat_exp=0` 且 `sword=200` 时输出「缺乏实战经验」且不成长。

5. **潜能 / learned_points 方向（第 214 行）**
   - 复核后确认是**误报**：EX `Stats.spend_potential/2` 的语义就是 `learned_points += cost`，而 `available_potential = potential - learned_points`，与 LPC `add("learned_points", 1)` 一致。无需双写。
   - 同时修正 `save/1`：保存 `conn.private.update_character || conn.character`，避免把研究前快照写回数据库。

6. **首研招式提示（第 201-212 行）**
   - 改为优先调用 `SKILL_D(skill)->query_skill_name(lvl)` 的 EX 对应 `query_skill_name/1`；未实现的技能返回 nil 并走「有些新的领悟」。
   - 验证：`bagua-quan` 在 `lvl=200` 输出 `query_skill_name(200)` 的招式名。

7. **自动回气续研（第 184-192 行）**
   - 研究循环改为递归：精力不足时若 `meta.env.auto_regenerate` 开启，调用 `Kantele.Combat.Skills.Force.Regenerate` 的 spec；成功则打印「你觉得精神好了一些，继续进行研究。」并让同一轮继续，失败则按 LPC 把 `jing` 置 0 并停止。
   - 调用前同步 `conn.character` 并清除上一轮 `update_character`，否则 exert 会基于旧快照回血并覆盖已获得的技能成长。
   - 验证：`jing=60`、`max_jing=200`、两次研究时成功续研，`learned_points=2`，最终 `jing=150`。

## 本批验证

- `mix compile`：通过（仅余既有 `@impl true for yanjiu_run/2` 警告）。
- `mix test test/kantele/character/research_command_test.exs`：**40/0**（原 16 + 新增 24 项：9 项前置门、3 项开局文案/vision、4 项资格门控）。
- `mix test test/kantele/character`：**2737 tests / 12 failures**，12 项均为既有 Equipment/Carry（`BadBooleanError` / Ecto sandbox）基线红，非本批引入。
- `python tools/audit_doc_impl.py`：审计基线与批次 55 一致（`missing_skills=0`、`missing_performs=0`、`dead_perform_grants=2` 为预期、其余均为 0）。

## 新发现：仍待迁移（Task #1689）

Task #1687 的 7 项已闭合，但逐行复核 `research.c` 后发现以下既有简化尚未建模，已登记为 Task #1689，禁止静默丢弃：

1. 第 27-38 行：`where->query("pigging")`、第 33-35 行 `time/research` 连续研究间隔、`where->query("no_fight")` 且 `doing != "scheme"`。
2. 第 52-72 行：`is_fighting()`、knowledge 类型提前拒绝（`type()=="knowledge"` → 「只能靠你学习才能提高的」）、`valid_learn`、`valid_research`、`XUE_CMD->can_learn`。
3. 第 79-81 行：开局「你开始研究 N 次有关「技能」的奥秘。」与 `message("vision", ... 在冥神思索。)`。
4. 第 87-141 行：相关技能选择需按 `valid_enable` 双向判定、子技能 `main_skill()` 去重、`query_action(me, 0)` 的 `force/damage/attack/parry/dodge` 加成、降序排序，以及 `query_scale(skill)` 逐项相乘；当前 `compute_related_bonus/2` 仅把全部技能等级简单求和，是保真缺口。

## 实施顺序（Task #1689）

1. ✅ **已闭合**：纯前置门与 knowledge 类型拒绝。
   - `pigging` 房间标志（第 27 行）、`time/research` 同秒连续研究（第 33 行，并在通过 can_improve 门后写回 temp，第 180 行）、`no_fight && doing != "scheme"`（第 37 行）、`is_fighting`（第 48 行）、`!lvl`（第 52 行）、`type()=="knowledge"` 拒绝（第 55 行）。
   - knowledge 表按 `kungfu/skill/*.c` 的 `string type() { return "knowledge"; }` 逐条抄录 65 项；technic（calligraphy/certosina/chess/drawing/driving/higgling/liquor）不在拒绝表内，可研究。
   - 验证：`mix compile` 通过（仅余既有 `yanjiu_run/2 @impl` 告警）；`python tools/audit_doc_impl.py` 基线全零；定向 `research_command_test.exs` 40 tests / 0 failures。

2. ✅ **已闭合**：研究资格门 `valid_research` + `can_learn`（LPC 第 65-72 行）。
   - `Kantele.Combat.Skill` behaviour 新增可选 `valid_research/2` 回调（默认 `:ok`、已登记 `@optional_callbacks`）；`culture-cognize` / `martial-cognize` / `technic-cognize` 各实装 `@impl true def valid_research/2`，无条件返回 `{:error, ...}`，文案与 LPC 各 cognize .c 逐字对齐。
   - `research_command.ex` 新增 `research_gate/3` 与 `skill_gate/4`、`can_learn_gate/3`、`main_skill_gate/2`、`no_learn_gate/2`、`force_conflict_gate/2`、`main_skill_of/1`，按 LPC 顺序依次过 `valid_research` → `can_learn`（main_skill 重复学习 → `env/no_learn` → `LearnGate.force_conflict` 内功互斥）。
   - `valid_learn` **故意不接入 research**：EX `valid_learn/2` 承载练习/学习专用门槛（持械/最大内力/基础技能火等，如 bagua-quan 要求 cuff >= bagua-quan 等级、需空手、max_neili >= 150），与研究资格语义不同；直接复用会误伤合法研究（实测 bagua-quan 200 级无 cuff 时被 `你的基本拳法火候有限，无法领会更高深的八卦拳。` 拒）。LPC research.c 虽调 `valid_learn`，但 EX 侧按文档决议保留 research 专用回调，不继承练习门槛。
   - 验证：定向新增 4 项门控测试（三类 cognize 拒绝 / 主技能重复 / env/no_learn / 内功互斥）；`research_command_test.exs` 40 tests / 0 failures；`mix test test/kantele/combat` 2444 tests / 0 failures；审计 `gate_order_gaps=0`、`missing_skills=0`、`missing_performs=0`。
3. ✅ **已闭合**：开局文案与 vision 广播（LPC 第 79-80 行）。
   - `write` → `render` 给玩家本人："你开始研究N次有关「技能」的奥秘。"，其中 N 用 `chinese_number(times)`（times 已被 potential 门限制为实际次数）；放在 potential 门之后，潜能不足时不发（与 LPC 第 74-79 行顺序一致）。
   - `message("vision", me->name()+"在冥神思索。\n", where, ({me}))` → `Helpers.broadcast_vision(..., exclude_actor: true)`；第 4 参 `({me})` 即排除行动者。
   - **实现细节**：vision 广播放在 `research_loop` 之后发出——`Conn.publish_message` 内部消耗进程随机数，若放在循环前会偏移 `:rand.uniform` 序列，破坏固定种子的增益断言；房间其他人收到广播的时机仍在同一次命令处理内，与 LPC 异步 message 等价。
   - 验证：定向 **28 tests / 0 failures**（原 25 + 新增 3 项开局文案/vision/潜能耗尽）。
4. ✅ **已闭合**：相关技能 `valid_enable` / `query_scale` / `main_skill` / `query_action` 全部按 LPC 实装。
   - `query_scale/1`（LPC 第 226-244 行）逐行移植：force/parry/dodge/默认四组数组；`valid_enable("force")` 为真时先折算为 force 再取表。
   - `compute_related_bonus/4`（LPC 第 84-133 行）改为：排除自身、跳过 0 级、双向 `valid_enable`（第 96 行 `SKILL_D(skill)->valid_enable(ks[i])` 与第 98 行 `SKILL_D(ks[i])->valid_enable(skill) || is_force_skill && ...valid_enable("force")` 是**两个独立 if**，同一技能双向命中会贡献两次）、降序排序、与 scale 逐项相乘；外层保留 500 级 /2 与 `div(...,15)/(100+difficulty)` 整除顺序。`/2` 为兼容入口，默认使用进程随机数与空快照。
   - ✅ **main_skill 缺口已闭合**：`Kantele.Combat.Skill` behaviour 新增可选 `main_skill/0` 回调（默认 nil、`@impl true`），66 个 LPC 定义了 `main_skill()` 的 EX 模块逐一实装；`compute_related_bonus/4` 按 LPC 第 92-94 行跳过「子技能且主技能等级>0」的条目。注意主技能自身仍会被收集（它是独立技能）。
   - ✅ **query_action 缺口已闭合**：LPC 第 107-118 行 `action = SKILL_D(ks[i])->query_action(me, 0)` 与五项权重加成已实装。EX 侧调用 `query_action(level, rng, attacker)`（未覆写 `query_action/3` 的技能由默认实现回落 `/2`），`attacker.skills` 取当前技能表、`weapon_name: nil` 对应 LPC 的 `weapon == 0` 空手表；`rng` 参数让单测固定 `NewRandom` 序列，生产传进程随机数以保持 LPC 的随机消耗顺序。`action` 为空表时按 LPC `if (action)` 不加成。
   - 验证：定向 **36 tests / 0 failures**（新增 2 项 query_action 加权与随机选招差异断言，并更新 1 项 main_skill 期望值）；编译无新增告警；审计基线全零。
5. 每步必须：`mix compile`、定向测试、`python tools/audit_doc_impl.py`、更新本文件与工作记忆。

## 验收标准

- Task #1687 的 7 项：全部实装并通过固定种子边界测试（`lvl=499/500`、`int=12`、转世特技组合）。
- Task #1689 的 4 组：实装或写明架构阻塞；任何省略都必须写明 LPC 行号。
- 不引入无注释的简化。
