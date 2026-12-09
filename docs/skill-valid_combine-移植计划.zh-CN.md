# `valid_combine/1` 移植计划（Task #1700）

> 记录 LPC `kungfu/skill/*.c` 的 `int valid_combine(string combo)` 在 Kantele 中的移植状态。

## 1. 审计

- 扫描 `C:\files\git\mud\kungfu\skill\*.c`，先剥 C 注释再匹配活跃函数定义。
- LPC 活跃 `valid_combine`：**91** 个技能、**103** 条有向许可关系。
- EX 原 `Kantele.Combat.SkillCombos` 仅含 `taiji-quan` 一项，且 moduledoc 错误声称
  「LPC 源本身不包含此函数」。这是**数据缺口 + 文档误导**，本批一并修正。

## 2. 实现口径

- `SkillCombos.@combos` 逐条照抄 LPC 返回值；不自动补反向关系。
- 对称组合（如 `taiji-quan` ↔ `wudang-zhang`）在 LPC 两侧各自声明，EX 保留两侧。
- `pili-quan` 返回 `feihua-zhang`，但 LPC `feihua-zhang` 只返回 `piaofeng-quan`；
  按方向语义保留这种不对称，不「修正」成双向。
- `xuanfeng-leg` / `xuanfeng-tui` 是 LPC 中两个不同文件 id，按源文件 id 入表。

## 3. 验证结果（已通过）

- `mix compile`：通过。
- `skill_combos_test.exs` + `prepare_command_test.exs` + `t5_prepared_gates_test.exs`：
  **22 tests / 0 failures**。
- 战斗 + prepare + research + t5 + npc_prepared 回归：
  **2797 tests / 0 failures**。
- `python tools/audit_doc_impl.py`：基线全 0
  （`dead_perform_grants: 2` 预期）。
