# qingcheng 区 .comments.txt 迁移记录

来源文件：`data/world/qingcheng.comments.txt`
Zone：`qingcheng`

迁移说明：该文件共 2 个 LPC 源文件块（jia.c、yu.c），均为 NPC 的 `init()` + `greeting()` 问候逻辑。核心机制（玩家进屋触发问候、NPC 问候台词）已在 ex 中实现；**在迁移前补齐了两处缺口**：
1. `jia.c` 的 `greeting(ob)` 按 `ob->query("gender")=="女性"` 分叉说不同的话 —— ex 中原无按性别分叉的 handler，已在 `npc_greeting.ex` 补齐 `QingchengJia.greet/2`。
2. LPC `init()` 里的 `!is_fighting()`（NPC 在战斗时不问候） —— ex `move_event.greet/2` 原无此检查，已补齐 `fighting?/1` 并在 `greet/2` 前置拦截。

全部实现后，注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：jia.c

- **LPC 源文件**：`C:/files/git/mud/d/qingcheng/npc/jia.c`
- **原注释内容**：
  - `init()`：`if ( interactive(ob=this_player()) && !is_fighting() )` → `remove_call_out("greeting"); call_out("greeting", 1, ob);`
  - `greeting(ob)`：`if (ob->query("gender")=="女性")` → 说暧昧话；else → 说骂人话

- **ex 实现位置**：
  - `data/world/qingcheng.ucl` 第 648-687 行：`characters "jia"` 块
    - name = "贾人达" ↔ set_name("贾人达", ...)
    - aliases = ["jia renda", "jia", "renda"] ↔ set_name 的 id 表
    - gender = "男性", age = 25, combat.combat_exp = 30000
    - skills: sword/pixie-sword/unarmed/dodge/parry 各 30，parry/sword 映射 pixie-sword
    - carry: changjian + bluecloth
    - `init = { greet_delay = 1 }`（第 679-681 行）↔ LPC `call_out("greeting", 1, ob)` 的 1 秒延迟
    - `greetings` 两条（第 683-686 行）：第1条对女性，第2条else分支
  - `lib/kantele/world/npc_greeting.ex`：
    - `handler("qingcheng:jia")` 注册（在第 117 行 `city:yanruyu` 之后）→ `QingchengJia.greet/2`
    - `QingchengJia.greet/2`：按 `PlayerState.gender(player) == "女性"` 分叉，分别返回两条台词，与 LPC `if gender=="女性"` 分支一一对应
  - `lib/kantele/character/events/move_event.ex`：
    - `greet/2`（第 382 行起）：玩家进屋（direction: :to）时触发，对应 LPC `init()` 的 `interactive(this_player())`；新增 `fighting?(npc)` 前置拦截，对应 LPC `!is_fighting()`
    - `fighting?/1`：读 `meta.combat`，非空即战斗中

- **字段级差异**：LPC `call_out` 的 1 秒延迟 + 到期复查「玩家仍在同房」，ex 中为「进屋当拍同步广播」，入住即视为「到期且仍在同房」。属可接受近似（同 KunlunHezudao #758、XiakedaoDaozhu #802 的既有说明），不影响功能等价。

判定：`init()` 触发机制 + `greeting()` 按性别分叉台词，全部已实现。

---

## 块 2：yu.c

- **LPC 源文件**：`C:/files/git/mud/d/qingcheng/npc/yu.c`
- **原注释内容**：
  - `init()`：`if ( interactive(ob=this_player()) && !is_fighting() )` → `remove_call_out("greeting"); call_out("greeting", 1, ob);`
  - `greeting(ob)`：不分性别，直接 `say ("于人豪大喊一声：老子就是于人豪！\n");`

- **ex 实现位置**：
  - `data/world/qingcheng.ucl` 第 755-794 行：`characters "yu"` 块
    - name = "于人豪" ↔ set_name("于人豪", ...)
    - aliases = ["yu renhao", "yu", "renhao"]
    - gender = "男性", age = 25, combat.combat_exp = 80000
    - skills: sword/pixie-sword/unarmed/dodge/parry 各 80，parry/sword 映射 pixie-sword
    - carry: changjian + bluecloth
    - `init = { greet_delay = 1 }`（第 787-789 行）↔ LPC `call_out("greeting", 1, ob)` 的 1 秒延迟
    - `greetings` 1条（第 791-793 行）："于人豪大喊一声：老子就是于人豪！" ↔ LPC `say` 台词
  - `lib/kantele/character/events/move_event.ex`：
    - `greet/2`：玩家进屋触发问候；`fighting?/1` 前置拦截（NPC 在战斗时不问候），对应 LPC `!is_fighting()`
  - `lib/kantele/world/npc_greeting.ex`：
    - `yu` 未注册专属 handler，走 `:fallback` 回退到 `meta.greetings` 静态池；因池内仅一条台词，`Enum.random` 必然取到该句，与 LPC 不分性别、固定台词等价

- **字段级差异**：同块 1（`call_out` 1 秒延迟 → 进屋当拍广播，可接受近似）。

判定：`init()` 触发机制 + `greeting()` 固定台词，全部已实现。

---

合计：2 个块全部实现（迁移前已补齐 `qingcheng:jia` 按性别分叉 handler + `!is_fighting()` 战斗拦截），`qingcheng.comments.txt` 已清空。
