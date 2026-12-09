# query_skill_name/1 移植计划

## 范围与依据

- LPC：`kungfu/skill/*.c` 的 `string query_skill_name(int level)`，按
  `for (i = sizeof(action)-1; i >= 0; i--) if (level >= action[i]["lvl"]) return action[i]["skill_name"];`
  从招式表倒序取当前等级对应的招式名。
- EX 消费点：`lib/kantele/character/commands/research_command.ex` 的
  `skill_name_hint/2`（LPC `research.c:201-212` 首次研修提示）：模块导出
  `query_skill_name/1` 时用它给玩家具体招式名，否则回落「有些新的领悟」。
- 审计口径：剥 C 注释后统计 LPC `query_skill_name` 且 `action` 表含
  `"skill_name"` 的技能共 **345**；EX 有 `def query_skill_name/1` 的模块
  **227**，缺 **143**（另有 82 个模块连 `skill_name` 字段也未回填）。

## 批次

1. ~~**批 63**：EX action 表已带 `skill_name` 的 61 个技能。~~ ✅ 已落地。
   `Kantele.Combat.Skill` 新增共用 `skill_name_from/2`（按 lvl 倒序）与
   `skill_name_random/1`（随机表变体），61 个模块逐一导出 `query_skill_name/1`。
   LPC 有 16 个技能把「极意」放在 `@ultimate` 而非 `actions()`，其中 15 个
   在查名时追加 `@ultimate`；`kongming-quan` 因 LPC 源码 `action[i-1]`
   越界写法实际上跳过末式，保持不追加。`riyue-lun` 的 8 行 `skill_name`
   从 LPC 回填。`tanzhi-shentong` 用随机表变体。定向测试按 LPC 表逐项
   断言低等级/高等级结果（`skills_query_name_test.exs`）。
2. **批 64（待推进）**：剩余 82 个技能先从 LPC `action` 表逐行补 `skill_name`
   到 EX（不得改动 lvl/攻防数值），再补 `query_skill_name/1`。
3. 每批跑 `mix compile`、定向测试、`test/kantele/combat`、
   `python tools/audit_doc_impl.py`，基线保持全 0。

## 验收

- EX 导出 `query_skill_name/1` 的模块数 = LPC 活跃实现数；
- 每个模块对 `lvl` 边界的返回与 LPC 表逐项一致；
- 研修首次提示不再对已覆盖技能误报「有些新的领悟」。
