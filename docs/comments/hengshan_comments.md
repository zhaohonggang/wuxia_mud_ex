# hengshan 区 .comments.txt 迁移记录

来源文件：`data/world/hengshan.comments.txt`
Zone：`hengshan`

迁移说明：该文件共 10 个 LPC 源文件块（he.c、jing.c、lin.c、qin.c、qing.c、wen.c、xian.c、yi.c、zheng.c、zhi.c）。每个块仅含 `inherit F_MASTER;`（LPC 继承声明），无条件分支、未处理函数、原始代码块。10 个 NPC 在 ex 中均以 UCL `characters` 块完整定义于 `data/world/hengshan.ucl`，`inherit F_MASTER` 对等 ex 的 NPC 生成与行为系统，无缺口。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：he.c（inherit F_MASTER，仪和）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/he.c`
- **原注释内容**：`inherit F_MASTER;` —— 仪和 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为（心跳、战斗、交互等）。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 560-610 行：`characters "he"` 块，含 `name = "仪和"`、`aliases = ["yi he", "he"]`、`gender = "女性"`、`age = 35`、`shen_type = 1`，`combat = { attitude = "peaceful" ... jiali = 30 }`，`skills` 数组（unarmed/sword/force/parry/dodge/hengshan-jian/lingxu-bu，等级 90，带 type 声明），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.cheng_cloth.id }]`，`engage = { fight/hit/kill = { accept = false } }`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 2：jing.c（inherit F_MASTER，定静师太）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/jing.c`
- **原注释内容**：`inherit F_MASTER;` —— 定静师太 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 615-654 行：`characters "jing"` 块，含 `name = "定静师太"`、`aliases = ["dingjing shitai", "shitai", "dingjing"]`、`gender = "女性"`、`age = 45`、`shen_type = 1`，`combat = { attitude = "peaceful" combat_exp = 1000000 ... }`，`skills` 数组（等级 130），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.xuan_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 3：lin.c（inherit F_MASTER，仪琳）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/lin.c`
- **原注释内容**：`inherit F_MASTER;` —— 仪琳 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 659-699 行：`characters "lin"` 块，含 `name = "仪琳"`、`aliases = ["yi lin", "lin"]`、`gender = "女性"`、`age = 16`、`shen_type = 1`，`combat = { attitude = "peaceful" ... jiali = 30 }`，`skills` 数组（等级 70），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.cheng_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 4：qin.c（inherit F_MASTER，秦绢）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/qin.c`
- **原注释内容**：`inherit F_MASTER;` —— 秦绢 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 704-743 行：`characters "qin"` 块，含 `name = "秦绢"`、`aliases = ["qin juan", "qin", "juan"]`、`gender = "女性"`、`age = 16`、`shen_type = 1`，`combat = { attitude = "peaceful" combat_exp = 200000 ... }`，`skills` 数组（等级 50），`carry = [{ id = clone_lib.items.changjian.id }, { id = clone_lib.items.cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 5：qing.c（inherit F_MASTER，仪清）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/qing.c`
- **原注释内容**：`inherit F_MASTER;` —— 仪清 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 748-788 行：`characters "qing"` 块，含 `name = "仪清"`、`aliases = ["yi qing", "qing"]`、`gender = "女性"`、`age = 35`、`shen_type = 1`，`combat = { attitude = "peaceful" ... jiali = 30 }`，`skills` 数组（等级 90），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.cheng_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 6：wen.c（inherit F_MASTER，仪文）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/wen.c`
- **原注释内容**：`inherit F_MASTER;` —— 仪文 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 793-833 行：`characters "wen"` 块，含 `name = "仪文"`、`aliases = ["yi wen", "wen"]`、`gender = "女性"`、`age = 28`、`shen_type = 1`，`combat = { attitude = "peaceful" ... jiali = 30 }`，`skills` 数组（等级 80），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.cheng_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 7：xian.c（inherit F_MASTER，定闲师太）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/xian.c`
- **原注释内容**：`inherit F_MASTER;` —— 定闲师太 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 838-879 行：`characters "xian"` 块，含 `name = "定闲师太"`、`aliases = ["dingxian shitai", "shitai", "dingxian"]`、`title = "恒山派第十三代掌门"`、`gender = "女性"`、`age = 45`、`shen_type = 1`，`combat = { attitude = "peaceful" combat_exp = 1200000 ... jiali = 30 }`，`skills` 数组（等级 130），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.xuan_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 8：yi.c（inherit F_MASTER，定逸师太）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/yi.c`
- **原注释内容**：`inherit F_MASTER;` —— 定逸师太 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 910-950 行：`characters "yi"` 块，含 `name = "定逸师太"`、`aliases = ["dingyi shitai", "shitai", "dingyi"]`、`gender = "女性"`、`age = 45`、`shen_type = 1`，`combat = { attitude = "peaceful" combat_exp = 1000000 ... jiali = 30 }`，`skills` 数组（等级 130），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.xuan_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 9：zheng.c（inherit F_MASTER，郑萼）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/zheng.c`
- **原注释内容**：`inherit F_MASTER;` —— 郑萼 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 955-995 行：`characters "zheng"` 块，含 `name = "郑萼"`、`aliases = ["zheng e", "zheng", "e"]`、`gender = "女性"`、`age = 16`、`shen_type = 1`，`combat = { attitude = "peaceful" combat_exp = 200000 ... jiali = 30 }`，`skills` 数组（等级 50），`carry = [{ id = clone_lib.items.changjian.id }, { id = clone_lib.items.cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

## 块 10：zhi.c（inherit F_MASTER，仪质）

- **LPC 源文件**：`C:/files/git/mud/d/hengshan/npc/zhi.c`
- **原注释内容**：`inherit F_MASTER;` —— 仪质 NPC 继承自 F_MASTER（标准 NPC 基础对象），获得基础 NPC 行为。
- **ex 实现位置**：
  - `data/world/hengshan.ucl` 第 1000-1039 行：`characters "zhi"` 块，含 `name = "仪质"`、`aliases = ["yi zhi", "zhi"]`、`gender = "女性"`、`age = 25`、`shen_type = 1`，`combat = { attitude = "peaceful" ... jiali = 30 }`，`skills` 数组（等级 90），`carry = [{ id = clone_lib.items.changjian.id }, { id = shaolin.items.cheng_cloth.id }]`。
  - ex 以 UCL 角色定义表达 LPC NPC 对象，`inherit F_MASTER` 的基础 NPC 能力由 ex 的 NPC 生成与行为系统统一提供，无需额外代码。
- **判定**：已实现，无缺口。

---

合计：10 个块全部实现，无缺口，`hengshan.comments.txt` 已清空。
