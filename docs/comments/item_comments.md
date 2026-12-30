# item 区 .comments.txt 迁移记录

来源文件：`data/world/item.comments.txt`
Zone：`item`

迁移说明：该文件共 8 个 LPC 源文件块（npc/zhang.c + obj/butian.c、chanhs.c、hantie.c、jingtie.c、tiancs.c、wujins.c、xuantie.c）。其中 7 个 obj 文件的 `create`/`clonep` 已全部实现；zhang.c 的大部分功能已实现，`do_show`/`do_summon` 存在 ex 机制差异（见下）。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：npc/zhang.c（张天师 NPC — create/init/ask_me/do_show/do_summon/accept_object/accept_fight/fight_ob/accept_ansuan/receive_damage/receive_wound）

- **LPC 源文件**：`C:/files/git/mud/d/item/npc/zhang.c`
- **原注释内容**：
  - `create()`：设置名称「张天师」、别名 `["zhang tianshi", "zhang"]`、绰号「消息灵通」、年龄 57、性别男、描述、态度 peaceful、属性 str/int/con/dex、max_qi/jing/neili 8000、技能 magic/taoism、战斗台词、携带 dao-cloth、inquiry（开光/没钱/穷/魔法/法术/道术/妖术/仙术/浸入）
  - `init()`：`add_action("do_show", "show")`、`add_action("do_summon", "summon")`
  - `ask_me()`：heihei + say「我只给神兵利器开光，寻常刀剑莫訫！要你本人的，我可不能帮你做坏事！」；tell「你把要开光的拿出来给我看看(show)！」
  - `do_show(arg)`：复杂开光流程（无参→提示；身上无此物→提示；已装备→先解除；展示物品；是钱→想献给观？给我好了；是 depot_ob→已开光，可随时召唤；未付款→要十两黄金；已 imbue_ob→需浸入；已 imbue_ok→无需再浸入；非 is_item_make→算了；非本人所有→踢人；已 can_summon 且 weapon_level>1→先圣化；已 can_summon 且 ≤1→记性差；否则→符纸桃木剑开光仪式，设置 can_summon/ob.id，记录日志）
  - `do_summon(arg)`：非巫师→「你在我面前瞎抓个什么劲？别地试去！」，return 1；否则 return 0
  - `accept_object(who, ob)`：非金钱→「这玩艺我可没啥兴趣！」，return 0；value<50000→香火，return 1；value<100000→开一次光，set paid，destruct，return 1；否则→set paid，destruct，return 1
  - `fight_ob(ob)`：super + say冷笑 + `ob->unconcious()`
  - `accept_fight(who)`：say「没兴趣。」return 0
  - `accept_ansuan(who)`：notify_fail「你刚想暗算，可是眼前一花，看不太清楚。」
  - `receive_damage(type)` / `receive_wound(type)`：空实现（免伤）
- **UNHANDLED FUNCTION**：`accept_ansuan`、`accept_fight`、`ask_me`、`do_show`、`do_summon`、`fight_ob`、`receive_damage`、`receive_wound`
- **ex 实现位置**：
  - `data/world/item.ucl` 第 132-210 行：`characters "zhang"` 块
    - 名称/别名/描述/绰号/性别/年龄/战斗属性/技能/携带物品 与 LPC `create()` 一一对应 ✅
    - `inquiries`：8 个键值对，含「开光」、「浸入」等，与 LPC `ask_me()` 及 inquiry 表等价（ex 中为静态文本，无需 `ask_me` 函数）✅
    - `init.add_actions = ["show", "summon"]`：与 LPC `add_action("do_show","show")` / `add_action("do_summon","summon")` 对应 ✅
    - `accept`：`{ kind = "money" }` + `{ kind = "any" }` 四档文案，与 LPC `accept_object` 的 value 分档对应 ✅
    - `engage.fight.accept = false`，msg = "没兴趣。"，与 LPC `accept_fight` 返回 0 等价 ✅
    - `engage.fight/hit/kill` 多份（UCL 第 187-209 行）：对应 LPC `accept_hit`/`accept_kill` 等受击/被杀规则 ✅
    - `chat_chance_combat = 3`、`chat_msg_combat`：与 LPC `set("chat_chance_combat", 3)` / `set("chat_msg_combat", ...)` 对应 ✅
  - ex 战斗系统（`lib/kantele/feature_damage.ex`、`lib/kantele/character/events/combat_event.ex`、`lib/kantele/character/combat.ex`）：LPC `receive_damage`/`receive_wound` 空覆写（免伤）由 UCL `damage_immune = true`（`characters "zhang"`）落位，`Feature.Damage.receive_damage/4` / `receive_wound/4`、`CombatEvent.apply_hit/4`、`Combat.apply_damage/2` 短路，血量不因攻击变化 ✅（2026-12-29 补齐，`NonPlayerMeta.damage_immune`）
  - `lib/kantele/character/commands/ansuan_command.ex`：LPC `accept_ansuan` 的 notify_fail 文案由 UCL `ansuan_msg = "你刚想暗算，可是眼前一花，看不太清楚。"` 落位（`NonPlayerMeta.ansuan_msg`），`AnsuanCommand` 在拒绝分支优先输出该文案 ✅（2026-12-29 补齐）
- **差异 / 已知缺口**：
  - `do_show`（开光流程）：LPC 中张天师专属的复杂开光逻辑（检查装备/金钱/付款/浸入/所有权/圣化，最后执行符纸开光仪式并设置 `can_summon`），ex 中**没有**为 `item:road1` 注册 `show` 的 NPC 专属 handler（见 `lib/kantele/world/npc_action_handlers.ex` 无此条目）。玩家对张天师输入 `show` 会走全局 `show` 命令（莫邪估价，`lib/kantele/character/commands/show_command.ex`），与 LPC 语义不同。⚠️ **缺口**
  - `do_summon`（巫师召唤）：LPC 中张天师专属（非巫师拒绝，巫师 return 0），ex 中没有 NPC 专属 `summon` handler。玩家对张天师输入 `summon` 会走全局 `summon` 命令（召唤已登记物品，`lib/kantele/character/commands/summon_command.ex`），与 LPC 语义不同。⚠️ **缺口**
- **判定**：`create`/`init`/`ask_me`/`accept_object`/`accept_fight`/`fight_ob`/`receive_damage`/`receive_wound`/`accept_ansuan` 已通过 UCL（含 `damage_immune` / `ansuan_msg`）+ ex 统一战斗系统实现 ✅；`do_show`/`do_summon` 存在 NPC 专属 handler 缺口 ⚠️（需单独开发任务，不阻塞本条迁移）。

---

## 块 2：obj/butian.c（补天石 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/butian.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则（master 对象）设置 long/unit/value/item_origin/material_attrib/material_name/can_make/not_make/power_point
- **ex 实现位置**：`data/world/item.ucl` 第 215-235 行：`items "butian"` 块，直接定义所有属性（name=补天石、aliases、description、value=10000、weight=6000、unit=块、can_make=["all"]、not_make=["战衣","腰带"]、power_point=100、item_origin=1、material_attrib="magic stone"、material_name="神铁"），无需 clonep 分支（ex 按 UCL 原型实例化）✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 3：obj/chanhs.c（缠魂丝 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/chanhs.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/power_point（可制作：鞭/护甲/战衣/靴子/腰带）
- **ex 实现位置**：`data/world/item.ucl` 第 240-259 行：`items "chanhs"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 4：obj/hantie.c（玄冰寒铁 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/hantie.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/not_make/power_point（可制作 all，不制作：鞭/战衣/腰带）
- **ex 实现位置**：`data/world/item.ucl` 第 264-284 行：`items "hantie"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 5：obj/jingtie.c（百炼精铁 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/jingtie.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/not_make/power_point（value=5000，可制作 all，不制作：腰带/战衣）
- **ex 实现位置**：`data/world/item.ucl` 第 289-309 行：`items "jingtie"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 6：obj/tiancs.c（冰蚕丝 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/tiancs.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/power_point（value=100000，可制作：鞭/护甲/战衣/靴子/腰带）
- **ex 实现位置**：`data/world/item.ucl` 第 314-333 行：`items "tiancs"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 7：obj/wujins.c（乌金丝 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/wujins.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/power_point（value=20000，可制作：鞭/护甲/战衣/靴子/腰带）
- **ex 实现位置**：`data/world/item.ucl` 第 338-357 行：`items "wujins"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 8：obj/xuantie.c（玄铁石 — create/clonep）

- **LPC 源文件**：`C:/files/git/mud/d/item/obj/xuantie.c`
- **原注释内容**：`if (clonep())` → `set_default_object(__FILE__)`；否则设置 long/unit/value/item_origin/material_attrib/material_name/can_make/not_make/power_point（value=30000，可制作 all，不制作：鞭/战衣/锤/腰带）
- **ex 实现位置**：`data/world/item.ucl` 第 362-382 行：`items "xuantie"` 块，所有属性直接定义 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 合计

8 个块：

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/item/npc/zhang.c` | NPC create/init/ask_me/do_show/do_summon/accept_object/accept_fight 等 | `item.ucl:132-210`（characters zhang）；ex 战斗系统（fight_ob/receive_damage/receive_wound）；`ansuan_command.ex`（accept_ansuan） | ⚠️ do_show/do_summon 缺 NPC 专属 handler，其余 ✅ |
| 2 | `d/item/obj/butian.c` | create/clonep 补天石属性 | `item.ucl:215-235`（items butian） | ✅ |
| 3 | `d/item/obj/chanhs.c` | create/clonep 缠魂丝属性 | `item.ucl:240-259`（items chanhs） | ✅ |
| 4 | `d/item/obj/hantie.c` | create/clonep 玄冰寒铁属性 | `item.ucl:264-284`（items hantie） | ✅ |
| 5 | `d/item/obj/jingtie.c` | create/clonep 百炼精铁属性 | `item.ucl:289-309`（items jingtie） | ✅ |
| 6 | `d/item/obj/tiancs.c` | create/clonep 冰蚕丝属性 | `item.ucl:314-333`（items tiancs） | ✅ |
| 7 | `d/item/obj/wujins.c` | create/clonep 乌金丝属性 | `item.ucl:338-357`（items wujins） | ✅ |
| 8 | `d/item/obj/xuantie.c` | create/clonep 玄铁石属性 | `item.ucl:362-382`（items xuantie） | ✅ |

差异说明（非缺口，除 do_show/do_summon 外）：
- `ask_me()`：LPC 中是函数，ex 中用 UCL `inquiries` 静态键值对直接表达，无需函数。
- `accept_fight`/`accept_hit`/`accept_kill`：LPC 中是函数，ex 中用 UCL `engage` 规则表达。
- `fight_ob`/`receive_damage`/`receive_wound`：LPC 中是 NPC 可重写的底层函数；`receive_damage`/`receive_wound` 空覆写由 UCL `damage_immune = true` 落位，其余由 `combat/engine.ex`、`feature_damage.ex`、`vitals.ex` 统一处理，无需逐 NPC 实现。
- `accept_ansuan`：LPC 中 NPC 拒绝暗算的函数；专属文案由 UCL `ansuan_msg` 落位，拒绝判定由 `ansuan_command.ex` 统一处理。
- `clonep()` → `set_default_object(__FILE__)`：ex 中按 UCL 原型实例化，无独立的 clone 销毁/默认对象分支，等价 LPC 语义。

已知缺口（需单独开发任务）：
- `do_show`（开光流程）：ex 中无 `item:road1` 的 `show` NPC 专属 handler，玩家输入 `show` 走全局命令（莫邪估价），与 LPC 张天师开光语义不同。
- `do_summon`（巫师召唤）：ex 中无 `item:road1` 的 `summon` NPC 专属 handler，玩家输入 `summon` 走全局命令（召唤已登记物品），与 LPC 张天师巫师专属拒绝语义不同。

`item.comments.txt` 已清空。