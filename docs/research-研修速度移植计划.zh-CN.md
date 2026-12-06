# research.c 研修速度完整移植计划

## 范围

- LPC 源：`C:\files\git\mud\cmds\skill\research.c`
- EX 现状：`lib/kantele/character/commands/research_command.ex`
- 已闭合（B3 批次 55）：`SKILL_D(skill)->difficult_level()` 已由 26 个技能模块实装，研修命令经 `Skills.get/1` 优先取 arity 2（带角色上下文）、回落 arity 1、再回落默认 100；分母 `100 + difficulty` 按 LPC 逐步整除。

## 真实缺口（本批未改，严禁静默丢信息）

1. **`improve` 结果未被消费**
   - LPC：`me->improve_skill(skill, random(improve))`（第 213 行），LPC `random(n)` 为 `0..n-1`。
   - EX：`Stats.improve_skill(stats, skill_id)` 固定 `+1`，`improve` 作为 `_improve` 被丢弃。
   - 影响：难度 9000 的技能（`huntian-baojian`）在 EX 仍按 1 级/次成长，LPC 应几乎不成长。

2. **悟性加成公式不同**
   - LPC：`improve += lvl / 50 + to_int(pow(int / 6.0, 2))`（`lvl>=500`）；否则 `lvl / 50 + to_int(pow(int / 12.0, 2))`。
   - EX：`improve + div(lvl, 50) + :rand.uniform(div(int, 6))`（`lvl>=500`）；否则 `div(lvl,50) + :rand.uniform(div(int,12))`。
   - 差异：LPC 是确定性平方项且 500 级仍是 `lvl/50`（EX 误写 `lvl/50` 相同但随机项不同）；需按 LPC 精确改写并去掉 `:rand`。

3. **转世 / 房间加成未建模**
   - `special_skill/guimai` 且 `valid_enable("force")` → `improve += improve * 30 / 100`（第 160 行）。
   - `special_skill/wuxing` → `improve += improve * 20 / 100`（第 163 行）。
   - `where->query("research_improve")` → `improve += improve * n / 100`（第 166 行）。

4. **`can_improve_skill(skill)` 门缺失**
   - LPC 第 173 行：不满足时输出「也许是缺乏实战经验…」并直接返回。
   - EX 无对应检查。

5. **潜能/悟性点数方向不符**
   - LPC 第 214 行：`me->add("learned_points", 1)`（增加）。
   - EX：`Stats.spend_potential(stats, 1)`（减少 potential）；`learned_points` 未变动。
   - 需核对 EX 的 potential/learned_points 语义后决定是双写还是替换。

6. **首研招式提示缺失**
   - LPC 第 200-208 行：`SKILL_D(skill)->query_skill_name(lvl)` 有结果时输出专属提示。
   - EX 固定输出「有些新的领悟」。

7. **自动回气续研缺失**
   - LPC 第 184-192 行：`env/auto_regenerate` 且 `force/regenerate->exert(me, me)` 成功时 `i--` 继续。
   - EX 精力不足即停止。

## 实施顺序

1. 先补 4/5 的纯门与点数语义（改动面小，可独立测试）。
2. 再补 2/3 的公式项，保留 LPC 整除顺序（`div(div(a,b),c)` 不可合并）。
3. 最后补 1/6/7（需要 `Stats.improve_skill/3` 或等价的 `set_skill` 路径，以及技能招式名查询、force/regenerate exert 调用）。
4. 每步必须：`mix compile`、定向测试、`mix test test/kantele/character/research_command_test.exs`、`python tools/audit_doc_impl.py`。

## 验收标准

- 上述 7 项全部实装或有明确的架构阻塞说明（并在本文件登记）。
- 每个公式项有 LPC 逐行对照与边界测试（`lvl=499/500`、`int=1/6/12`、转世特技组合）。
- 不引入无注释的简化；任何省略都写明原因与对应 LPC 行号。
