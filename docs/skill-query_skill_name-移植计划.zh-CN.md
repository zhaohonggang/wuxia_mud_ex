# query_skill_name/1 移植计划

## 范围与依据

- LPC：`kungfu/skill/*.c` 的 `string query_skill_name(int level)`，按
  `for (i = sizeof(action)-1; i >= 0; i--) if (level >= action[i]["lvl"]) return action[i]["skill_name"];`
  从招式表倒序取当前等级对应的招式名。
- EX 消费点：`lib/kantele/character/commands/research_command.ex` 的
  `skill_name_hint/2`（LPC `research.c:201-212` 首次研修提示）：模块导出
  `query_skill_name/1` 时用它给玩家具体招式名，否则回落「有些新的领悟」。
- 审计口径（逐 entry 复核，剥 C 注释后）：LPC 活跃 `query_skill_name` 共
  **345**；EX 原导出 **227**。初扫的 143 缺口包含大量「LPC 函数存在但
  `action` 表无 `skill_name` 键、LPC 实际返回 nil」的假阳性。
- 精确分类：
  - LPC 有函数且表含 `skill_name`、EX 已覆盖：253（批 63 的 61 已含在内）。
  - LPC 有函数且表含 `skill_name`、EX 缺：17 → 批 64 全部闭合。
  - LPC 有函数但表无 `skill_name`（只有 `name`）：10 个 EX 曾回读合成字段返回招式名，
    与 LPC 的 nil 不符 → 批 64 / Task #1697 改为 `nil`。
  - LPC 有函数但表无 `skill_name`、EX 原本未导出：65，LPC/EX 同为 nil，无需实现。
  - LPC 表有数据但无 `query_skill_name`：11，EX 未导出，符合 LPC。
  - LPC 无函数但 EX 导出：24，登记为 EX 侧保守增强（研修首提示更具体），
    不删除已有行为；属于已登记的刻意偏差，不是遗漏。

## 批次

1. ~~**批 63**：EX action 表已带 `skill_name` 的 61 个技能。~~ ✅ 已落地。
   `Kantele.Combat.Skill` 新增共用 `skill_name_from/2`（按 lvl 倒序）与
   `skill_name_random/1`（随机表变体），61 个模块逐一导出 `query_skill_name/1`。
   LPC 有 16 个技能把「极意」放在 `@ultimate` 而非 `actions()`，其中 15 个
   在查名时追加 `@ultimate`；`kongming-quan` 因 LPC 源码 `action[i-1]`
   越界写法实际上跳过末式，保持不追加。`riyue-lun` 的 8 行 `skill_name`
   从 LPC 回填。`tanzhi-shentong` 用随机表变体。定向测试按 LPC 表逐项
   断言低等级/高等级结果（`skills_query_name_test.exs`）。
2. ~~**批 64（待推进）**：剩余 82 个技能先从 LPC `action` 表逐行补 `skill_name`
   到 EX（不得改动 lvl/攻防数值），再补 `query_skill_name/1`。~~ ✅ 已按精确分类落地：
   - 13 个表驱动技能（baibian-daxue / chuanyue-jian / duanyun-fu / furong-jian /
     henshan-jian / houquan / jiuqu-jian / luoyun-dao / mizong-houquan /
     pangen-cuojiefu / poguang-dao / sougu / tiangang-zhi）从 LPC 回填
     `skill_name`（lvl/攻防数值未动）并导出 `query_skill_name/1`。
   - 4 个 EX 招式表仍为占位的技能（jinshe-jian / lingshe-zhangfa /
     longxing-jian / sanhua-zhang）按 LPC 单列 `@skill_names` 常量：
     jinshe-jian / lingshe-zhangfa / sanhua-zhang 用随机表变体，longxing-jian
     按 lvl 倒序查表（末式「狄青降龙」lvl=0，低/高等级都命中末式，照抄 LPC）。
   - Task #1697 的 10 个 `name`/`skill_name` 键错配模块
     （chongling-jian / guanchong-sword / huashan-sword / liumai-shenjian /
     shangyang-sword / shaochong-sword / shaoshang-sword / shaoze-sword /
     six-finger / zhongchong-sword）改为 `query_skill_name(_level) -> nil`。
3. 每批跑 `mix compile`、定向测试、`test/kantele/combat` + `research_command_test.exs`、
   `python tools/audit_doc_impl.py`，基线保持全 0。

## 验收

- LPC 有函数且 `action` 表含 `skill_name` 的技能全部导出 `query_skill_name/1`；
- LPC 返回 nil 的类别（65 无数据函数 + 10 个键错配）在 EX 也返回 nil/不导出；
- 批 63/64 覆盖模块对 `lvl` 边界的返回与 LPC 表逐项一致
  （随机表用成员断言，longxing-jian 的末式 lvl=0 特性照抄）；
- 24 个 EX-only 实现保留并在本文档登记为刻意偏差；
- 研修首次提示不再对已覆盖技能误报「有些新的领悟」。
