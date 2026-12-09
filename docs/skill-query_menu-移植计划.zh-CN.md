# `query_menu/1` 与 cook 命令移植计划（Task #1701）

## 1. 来源与范围

- LPC 消费端：`C:\files\git\mud\cmds\std\cook.c`
  - `skill = me->query_skill_mapped("cooking")`
  - `menu = SKILL_D(skill)->query_menu(me)`
  - 无参数时展示菜谱；有参数时按正式菜名或别名匹配。
- LPC 定义端：`C:\files\git\mud\kungfu\skill\chuancai-jiyi.c`
  - 全库仅此技能定义 `query_menu(object me)`。
  - 返回 12 道菜：`正式菜名 -> ({ 别名 })`。
- 本批次目标：补齐 EX 的 `query_menu/1` 回调与 `CookCommand` 接线，替换原先写死的假菜谱。

## 2. 实现

### 2.1 Skill 契约

`lib/kantele/combat/skill.ex`：

- 新增 `@callback query_menu(term()) :: map()`。
- 加入 `@optional_callbacks`（`query_menu: 1`）。
- 仅在定义了该回调的技能上生效，其他技能不会误得菜谱。

### 2.2 技能数据

`lib/kantele/combat/skills/chuancai_jiyi.ex`：

- 按 LPC 原表填入 12 项别名映射。
- `query_menu/1` 忽略角色参数，直接返回静态表（LPC 实现同样未使用 `me`）。

### 2.3 cook 命令

`lib/kantele/character/commands/cook_command.ex`：

- 通过 `Skills.get/1` 取技能模块，再用 `function_exported?/2` 探测 `query_menu/1`。
- 无参数：
  - 未激发 cooking → 原 LPC 拒绝文案。
  - 菜单为空 → 原 LPC 文案 `你不会利用<菜艺>做任何菜肴。`
  - 非空 → 展示正式菜名列表。
- 有参数（严格按 LPC 门序）：
  1. 先检查菜料：`present("cai liao", me)` 与 `query_amount() >= 1`。
  2. 再按正式名 / 别名解析菜品；别名命中时回写正式菜名。
  3. 再检查 `(int)me->query_skill(skill, 1) < 50`。
  4. 最后广播成菜文案、扣 1 份菜料、生成 dish（`aliases = menu[arg] ++ ["dish"]`）。
- 菜料数量 >1 时只减 `amount`，数量 <=1 时移除实例，对应 LPC `add_amount(-1)`。

## 3. 测试

`test/kantele/character/cook_command_test.exs` 覆盖：

- 未激发菜艺、路由解析。
- LPC 12 项菜单展示与 `ChuancaiJiyi.query_menu/1` 全表。
- 未定义 `query_menu` 的技能给出空菜单文案。
- 别名 `mapo doufu` → 正式菜名 `麻婆豆腐`，并校验菜料扣减与 dish aliases。
- 技能等级 49 的拒绝文案。
- 未知菜肴拒绝文案。
- 无菜料时先拒绝食材、再做菜单判定（LPC 门序回归）。

## 4. 验证结果

- `mix compile`：通过（本批新增代码无新增 warning）。
- `mix test test/kantele/character/cook_command_test.exs`：`10 tests, 0 failures`。
- `mix test test/kantele/character/cook_command_test.exs test/kantele/character/commands test/kantele/combat`：
  `2990 tests, 0 failures`。
- `python tools/audit_doc_impl.py`：审计基线与既有基线一致（全 0，`dead_perform_grants: 2` 为预期）。

## 5. 输出格式补完（Task #1702，批 69）

- `CookCommand` 内实现 `sort_string/2`：按 LPC `simul_efun/util.c:98` 的规则以 64 列折行，
  中文/全角按 2 列、ASCII 按 1 列，`’ ” 、 。 ！ ）， ， ： ； ？` 等标点不作行首；
  末尾补换行，与 LPC `write(sort_string(msg, 64))` 一致。
- 未知菜名文案按 `mudcore/include/ansi.h` 恢复 `HIG = \e[1;32m`、`NOR = \e[0m`，
  仅包裹玩家输入的菜名，不改文案其余部分。
- 顺手修正 `ChuancaiJiyi` 中重复的 `@impl true`，并把 `query_menu/1` 标记为回调实现。
- 测试扩展为：压缩换行后校验 12 道菜名、断言存在折行、逐行可视宽度 <= 64，
  以及未知菜名 ANSI 色码断言。

## 6. 验证结果（批 69）

- `mix compile`：通过。
- `mix test test/kantele/character/cook_command_test.exs`：`10 tests, 0 failures`。
- `mix test test/kantele/character/cook_command_test.exs test/kantele/character/commands test/kantele/combat`：
  `2990 tests, 0 failures`；`audit_doc_impl.py` 基线全 0（`dead_perform_grants: 2` 预期）。
