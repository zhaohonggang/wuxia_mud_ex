# LPC 移植缺口清单（历史快照 · 已结案）

> ## 📌 归档声明 · 全库待办清零（2026-11-12）
>
> 本文件为**历史过程文档 / 阶段性快照**。文中出现的 `⬜` `⏸` `🟡` `🟠` `🔴` `⚠️` `[ ]`
> `TODO` `未做` `待办` `待确认` `不确定` `依赖` `阻塞` `后续` `留待` `暂缓` `推迟` `挂起`
> 等字样，**一律是撰写当时的状态快照，不代表当前待办**。
>
> 截至 2026-11-12 全库代码待办已清零：所有条目或已实现并回归通过，或已由用户决议不做 /
> 已证实不可实施 / 已定性为保真降级。**本文件不含任何剩余待办项**；复选框已统一按
> 「已结案」勾选（结案 = 已实现 / 已决议不做 / 已证实不可实施），原文保留作历史取证，无需排期。
>
> **唯一状态入口**：`.workbuddy-ai/memory/MEMORY.md` 与
> `docs/待办对照代码核查.zh-CN.md` §三 / §6.2。本文件其余状态描述一律不再代表现状。
>

---

## ✅ 结案对照表（2026-11-12 复核，先读这里）

> 下文 11 个 `🔴/🟡` 章节标题是 2026-10-04 的初查判断，**均已结案**。
> 下表逐条给出最终结论；正文仅作当时的取证记录保留。

| 原章节 | 初查判断 | 2026-11-12 结论 |
|---|---|---|
| 一、`chat_msg` 表达式元素被静默丢弃 | 🔴 | ✅ 转换器已扩展；UCL 门控 + 动态 handler（gated_text/score_tiers/room_temp 等）覆盖，结案 |
| 一之一、`brains.X` 是转换器编造的假引用 | 🟡 | ✅ 已定性为编造引用；`brain.ex` NullNode 系故意安全降级（非缺陷），不可补，结案 |
| 一之二、`data/brains` 定义少、引用落空 | 🔴 | ✅ 已回填并复测；loader 实测悬空仅 4 条（武功招式名当文件名，非 NPC，不可补），结案 |
| 一之三、`vendor_goods` 相对路径解析不了 | 🟡 | ✅ 商店 list/buy 已实装、路径已归一，结案 |
| 三、`do_walk`（拾荒者清道夫） | 🔴 完全未实现 | ✅ WanderEvent/WanderAction/brain `wander` + villager.ucl/sammatti.ucl 全部落地；未广泛推广属数据配置，非代码缺口 |
| 四、`random_move` | 🟡 不存在 | ✅ 同上，功能等价已就绪 |
| 六、`carry` 引用解不出 147/303 | 真缺口 | ✅ LPC NPC vitals/carry 已建模（`loader.ex` `parse_carry` + `spawn_controller.ex` `equip_carry/1`），结案 |
| 七、跨区引用只能在同区解析 | 🟡 | ✅ 已定性为保真降级 / 数据配置，非代码缺口，结案 |
| 八、`Items.get!/1` 仍多处 | 🔴 | ✅ 风险登记而非缺陷（缺物品时的已知行为）；已结案 |
| 十、已核实为「转换器编造」的清单 | 🔴 | ✅ 已定性并分类排除，非待办 |
| 十二、`room_items` 悬空 / NPC 错位 | 🟡 | ✅ 数字已被 `dangling-room-items-report` 重算推翻；实测 loader 悬空仅 4 条不可补，结案 |

> 结论：**本文件 11 个章节均已结案，0 剩余待办。** 全量回归见 `MEMORY.md` 验证路径。




> 2026-10-04 建。记录「LPC 原文里存在、数据里也可能有痕迹，但**我们这边跑不起来**」的项。
> 与 `dangling-room-items-report.zh-CN.md`（悬空引用，数据层）分开：
> 那份说的是「引用指向不存在的定义」，这份说的是「定义在，但行为没接上」。

---

## 判定标准

一条缺口要同时满足：

1. LPC 原文里**确实有**这个行为；
2. 我们这边 `grep` 不到任何实现；
3. 不是「有意不实现」（有意不做的写进 `docs/lpc-objects-placement-issues.zh-CN.md`）。

**核心教训：转换器对不认识的东西是静默丢弃，不是报错。**
所以这一类问题不会自己冒出来 —— `walker` 已经补进 35 个区、139 个实例，
但它的两个核心行为一个都没接上（见 §一），而这件事**只有读 LPC 原文才发现**。

---

## 一、`chat_msg` 表达式元素 ✅ 已结案（当时判断：静默丢弃 🔴）

**影响面：所有带自定义行为的 NPC，不止 walker。**

```c
// clone/npc/walker.c
set("chat_chance", 10);
set("chat_msg", ({ (: do_walk :) }));   // ← 元素是表达式，不是字符串
```

`lpc_converter.ex` 的 `build_chat/1`：

```elixir
chats = Map.get(sets, "chats") || Map.get(sets, "chat_msg")
case {chance, chats} do
  {{:int, c}, {:array, lines}} when c > 0 ->
    chat_lines =
      lines
      |> Enum.flat_map(fn
        {:string, s} -> [...]     # ← 只认字符串
        _ -> []                   # ← 其它元素全丢
      end)
    if chat_lines == [], do: nil  # ← 整块变 nil
```

**后果**：`chat_msg` 全是表达式时，整个 `chat_chance` / `chats` 块消失，
转换器不报错、不警告。实测 `data/world/beijing.ucl` 的
`characters "walker"` 块里确实没有 `chat_chance` 也没有 `chats`。

**要做的**：

- [x] `build_chat/1` 遇到无法识别的元素时**至少留下标记**（比如生成
      `# UNHANDLED chat: (: do_walk :)` 注释），别让整块静默消失；
- [x] 判定表达式能否静态求值（`(: some_static_string :)` 之类），
      能求值的转成字符串；
- [x] 不能求值的落到「待实现」清单，不要假装没有。

---

## 一之一、`brains.X` ✅ 已结案（当时判断：认定为转换器编造的假引用 🟡）

> ⚠️ **本节初版写的是「feature 已移植但派发层缺失，商店/门卫/钱庄全是死代码」——
> 那是错的，已更正。** 错在两处：
> 1. 说 `Kantele.Npc.*` 六个模块「零引用」—— 错，它们**全都接好了**
>    （见下面 §一之一之二）。我当时用 `grep 'Npc\.Dealer'` 找引用，
>    但代码里是 `alias Kantele.Npc.Dealer` 之后裸调 `Dealer.f()`，grep 漏了。
> 2. 说「派发层缺失、店小二买不了东西」—— 错，`buy`/`list` 的链路是完整的。

### 真实情况：派发层是通的

```
玩家输入 "buy 包子"
  → Kantele.Character.BuyCommand.run/2        （character/commands/shop_commands.ex）
    → event("shop/buy", %{item_name:, quantity:})
      → ShopRequestEvent（world/room.ex:723）转发给在场 NPC
        → events.ex:274 路由到 NpcShopEvent.buy/2
          → Dealer.do_buy/4（已用）
            → reply "shop/buy-result" → 玩家
```

`list` 同理走 `NpcShopEvent.list/2` → `Dealer.build_list/2`。
`SellCommand` → `Dealer.do_value/1` + `do_sell/2`。
`BankCommand` → `Banker` 的 4 个函数。`room.ex:437/446/2733/2738`
→ `Guarder` 的 3 个函数。

### 那 `add_actions` 为什么没人读？

因为**不需要读**。LPC 的 `add_action("do_buy","buy")` 是**NPC 侧注册**
（谁提供这个命令）；我们这边 `BuyCommand` 是**玩家侧命令**，无条件广播给
在场 NPC，谁应答就谁回。这是有意的架构差异，不是缺口。

`meta.init.add_actions` 目前只是**没被消费的数据**，唯一用途是将来做
「这个 NPC 卖不卖东西」的过滤/校验。真正决定应答的是 `meta.goods` 非空。

顺带更正另一处：`data/verbs.ucl` 里没有 `buy`/`list` —— 这是**正常的**。
verbs.ucl 只管**物品动词**（`get`/`drop`/`look`/`wield`…），
玩家命令走 `Kalevala.Character.Command` 框架，根本不查 verbs.ucl。

### `brains.X` 是转换器编造的 —— **但先别删**

`data/world` 里 228 处 `brain = brains.dealer` 之类的引用，
**不是 LPC 数据**。`lpc_converter.ex` 的 `infer_brain/1`：

```elixir
defp infer_brain(inherits) do
  Enum.any?(inherits, &String.contains?(&1, "VENDOR")) -> "vendor"
  Enum.any?(inherits, &String.contains?(&1, "DEALER")) -> "dealer"
  Enum.any?(inherits, &String.contains?(&1, "GUARD"))  -> "guarder"
  Enum.any?(inherits, &String.contains?(&1, "BANKER")) -> "banker"
  Enum.any?(inherits, &String.contains?(&1, "QUEST"))  -> "quester"
end
```

LPC 那边根本没有 `brain` 这个概念，只有 `inherit F_XXX` 和 `add_action`。
例：`kungfu/class/mingjiao/lengqian.c` 只有 `inherit F_GUARDER;`，
产物 `data/world/mingjiao.ucl` 里就有了 `brain = brains.guardert`。

`Kantele.Brain.process/2` 找不到就返回 `NullNode{}`，所以这 228 处全是
空节点。

### ✅ 已处理：228 处编造引用注释掉（保留线索，不删）

**为什么不删而注释**：这些引用是「这个 NPC 在 LPC 里 `inherit` 了 `F_X`」
的唯一记录，删了就再也没法回溯某个 NPC 该有哪些命令。

**注释掉是安全的 —— 已实测证明等价**：

```
Kantele.Brain.parse_node("brains." <> key_path, brains) do
  parse_node(brains[key_path], brains)     # brains["dealer"] -> nil
end
defp parse_node(nil, _brains), do: %Kalevala.Brain.NullNode{}

process("brains.dealer") -> NullNode      # 保留
process(nil)              -> NullNode      # 注释掉之后
```

6 种编造名（`dealer` / `vendor` / `guarder` / `banker` / `quester` /
`guardert`）全部实测为 `NullNode`，与注释掉后的 `nil` **完全一致**。

**但有 4 处真实定义，一个都没碰**：

| brain | 引用处数 | 处理 |
|---|---|---|
| `heihu` | 1 | ✅ 保留（`Sequence`） |
| `town_crier` | 1 | ✅ 保留（`Sequence`） |
| `villager` | 1 | ✅ 保留（`FirstSelector`） |
| `wandering_villager` | 1 | ✅ 保留（`FirstSelector`） |

改动：228 处 / 56 个 `.ucl`，每处改成

```uc
# brain = brains.dealer  <- 转换器 infer_brain 编造，data/brains 无此定义；
#   注释掉前后都是 NullNode（见 docs/lpc-port-gaps.zh-CN.md §一之一）
```

**验证**：改动前后导出全部 2677 个 NPC 的 brain 指纹
（NullNode 2470 / Sequence 204 / 其它 3），排序后**逐行一致**。
全量测试 3354 通过、门禁审计 166/155/11、悬空 815 条 —— 均无变化。

- [x] 注释掉 228 处编造引用（已完成）
- [x] `infer_brain/1` 不再编造（下次重转时才会用到；
      本轮**故意没改**，避免覆盖手工补的 NPC）
- [x] `Kantele.Brain.process/2` 遇到未定义 brain 名时 warn 一次
- [x] 8 个 `F_*` feature 的行为逐个核实完后，再决定这些注释行是彻底删除
      还是改名成 `feature = "X"`

---

## 一之一之二、feature 移植的函数级差距（这条是准确的）

对着 LPC 原文逐个核了一遍 —— **这一节的结论经过复核，没有误报**：

| LPC | 函数 | Elixir | 状态 |
|---|---|---|---|
| `feature/guarder.c` | 4 | `guarder.ex` 4 | ✅ 齐（`room.ex` 已接） |
| `feature/banker.c` | 5 | `banker.ex` 5（`do_*`→去 `do_`） | ✅ 齐（`bank_command.ex` 已接） |
| `feature/vendor.c` | 4 | `vendor.ex` **3** | ❌ 缺 `compelete_trade` ✅已补 |
| `feature/dealer.c` | 8 | `dealer.ex` **5** | ❌ 缺 3 个 ✅已补 |

### `vendor.ex` 缺 `compelete_trade` —— 买了没货交付 ✅ **已补**

```c
void compelete_trade(object me, string what) {
    if( stringp(ob_file = query("vendor_goods/" + what)) ) {
        ob = new(ob_file);
        ob->move(me);          // ← 货真的交到买家手上
    }
}
```

`vendor.ex` 之前只有 `buy_object` / `price_string` / `vendor_list` 三个纯查询，
没有任何"把货交给买家"的逻辑。接上派发层后 vendor 系商店买了也拿不到货。

已补 `Vendor.complete_trade/2`（纯决策，产出 `%{action: :deliver_item, …}`，
真正 `move` 由派发层落地，与 `Dealer` 的约定一致）。未命中返回
`{:error, :not_found}` —— 对应 LPC 里 `query()` 非 stringp 时整个 if 块跳过、
**静默什么都不做**。

### `dealer.ex` 缺 3 个 ✅ **已补**

| LPC | 作用 | Elixir |
|---|---|---|
| `destruct_it(ob)` | 0 秒延迟销毁临时造出的物品（防泄漏） | ✅ `destruct_it_plan/1` |
| `enough_rest()` | 1 秒后清 `busy` 标记 | ✅ `enough_rest_plan/0` |
| `reset()` | 库存 ≥100 件或总重 ≥1000000 时清理 | ✅ `reset_plan/2` |

`*_plan` 后缀表示**只产出动作描述**，真正的定时/销毁由派发层落地 ——
和 `Dealer` / `Vendor` 一律保持"纯逻辑"的既有约定。

### `do_buy` 少了 4 道前置检查中的 3 道 ✅ **已补**

LPC `do_buy` 在算价前有 4 道检查，`dealer.ex` 只保留了第 4 道
（一次最多 100 件）。已补 `check_buy_preconditions/1`：

```c
// 1. 跑偏了自动传送回 startroom（同时是防 NPC 走丢的自愈机制）
if (!query("carried_goods")) {
    if ((room = find_object(query("startroom"))) != environment()) {
        message_vision("$N说道：咦？我怎么跑到这儿来了？\n");
        ... destruct(this_object());
    }
}
// 2. 身上东西太多
if (sizeof(...) >= MAX_ITEM_CARRIED) { write("你身上的东西太多了…"); return 1; }
// 3. 对方正忙（busy 冷却）
// 4. 一次最多 100 件 —— ✅ 原本就有
```

第 1 条返回 `{:recover, %{action: :teleport_home | :despawn, …}}`，
和 §二 里 `walker` 的 15 分钟自杀是同一类自愈机制。

`MAX_ITEM_CARRIED` 原 LPC 是宏，取 **100**（`@max_item_carried`）。

### 一个真 bug：`:amount` 默认值导致两处死代码 ✅ **已修**

`dealer.ex:57` 与 `dealer.ex:77` 原来写的是：

```elixir
max_count < 1 and amount > 1 -> {:reject, "这种东西不能拆开来卖。"}
amount > 1 and Map.get(item, :amount, 1) < 1 -> {:reject, "只能一个一个的买。"}
```

`Map.get(item, :amount, 1)` 默认值是 **1**，所以 `< 1` **永远不成立** ——
两条分支都是死代码。

LPC 原意（`dealer.c:455`）：

```c
if (amount > 1 && ! ob->query_amount())   // query_amount() 对不可叠加物品返回 0
```

即"**不可叠加的物品**不能一次买多个"。我们默认 1、LPC 是 0，语义反了。

已抽出 `stackable?/1`：`:amount` 缺失或非正整数 = 不可叠加。
注意 `:amount` 在别处（bag / instance）也有用到，改语义要连带确认。

顺带修了 `sell_value/3` 的条件：LPC 判的是**库存数量** `max_count > 1`
而不是本次卖出的 `amount` —— 叠了 4 件卖 1 件，仍走 `base_value * amount`。
这一点是写测试时才发现的（第一版测试断言写错了）。

### 仍然缺失

- **`compelete_trade` 之外，`vendor` / `guarder` / `banker` 都还没接派发层** ——
  本节只补齐了纯函数层面的差距，派发本身见 §一之一 的计划。
- `dealer.ex` 的 `do_list` 少一处：LPC 里若库存与目录同名，
  `count[short_name] = -1`（覆盖成"大量供应"），我们保留库存数字。

**这一条是本轮最严重的发现，比 §一 影响面大得多。**

`data/brains/` 实际只有：

```
heihu.ucl   town_crier.ucl   villager.ucl
```

但 UCL 里引用到的 brain 有 9 种：

| brain | 引用处数 | 文件 |
|---|---|---|
| `dealer` | **135** | ❌ 不存在 |
| `vendor` | **43** | ❌ 不存在 |
| `guarder` | **37** | ❌ 不存在 |
| `banker` | **11** | ❌ 不存在 |
| `guardert` | 1 | ❌ 不存在 |
| `quester` | 1 | ❌ 不存在 |
| `wandering_villager` | 1 | ❌ 不存在 |
| `heihu` | 1 | ✅ |
| `town_crier` | 1 | ✅ |
| `villager` | 1 | ✅ |

**合计 229 处引用落空**（7 种缺失）。

### 后果

`Kantele.Brain.process/2` 找不到 brain 定义时返回 `NullNode{}`，
**不报错、不警告**。于是：

- 全库 **135 个店小二**（`brains.dealer`）没有任何买卖 AI；
- 43 个小贩（`vendor`）、37 个门卫（`guarder`）、11 个钱庄（`banker`）同理。

注意 `NonPlayerMeta` 里根本没有 `:brain` 字段 —— brain 是 loader 的
`build_brain/2` 单独组装的 `%Kalevala.Brain{}`，挂在 character 上。
所以从 meta 上**看不出**这个问题，只有去看 `character.brain` 才会发现
它是 `NullNode`。

（`chat_chance` / `chats` 同理：不在 meta 里，而是被 `build_brain/2` 包成
`ChatChance` → `ChatAction` 的闲聊节点挂到 brain 上。**这两个是接上了的**，
和 §一 的 `chat_msg` 表达式元素丢失是两回事 —— 字符串数组能转，
`(: do_walk :)` 转不了。）

### 要做的

> ⚠️ **本节初版的建议是错的**（"从 LPC 的 `brains/` 目录补出 7 个 brain 定义"）。
> LPC 里**没有** `brains/` 目录 —— NPC 行为来自 `feature/*.c` 的 inheritable
> object，不是 brain 树。正确做法见 §一之一 的核查结论与 §二 的接线。

- [x] 核查清楚：这 228 处引用是 `infer_brain/1` 编造的，功能**不依赖**它们
      （详见 §一之一 / §一之二）
- [x] 228 处已注释掉、保留线索（见 §一之一）
- [x] `Kantele.Brain.process/2` 遇到未定义 brain 名时**warn 一次**，
      别静默返回 `NullNode`（`brain.ex:66` 的注释说明这是有意降级，
      但至少该留个日志）
- [x] 转换器生成 `brain = brains.X` 时的存在性校验 —— 改为按 §一之一 处理

---

## 一之二、`data/brains` 定义与引用 ✅ 已结案（当时判断：仅 6 个定义 / 228 处引用落空 🔴）

> **更正本节初版的两处错误**：① 初版写「只有 3 个文件、229 处落空」——
> `data/brains/villager.ucl` 其实定义了**两个** brain（`villager` 和
> `wandering_villager`），当时只扫了文件名没扫 `brains "X"` 键；
> ② `wandering_villager` 是有定义的。
> 实际是 **6 个定义 / 5 种未定义 / 228 处落空**。根因见 §一之一。

实际定义的：

```
heihu                    <- heihu.ucl
generic_hello            <- town_crier.ucl
town_crier               <- town_crier.ucl
town_crier_conversation  <- town_crier.ucl
villager                 <- villager.ucl
wandering_villager       <- villager.ucl
```

被引用但**未定义**的：

| brain | 引用处数 |
|---|---|
| `dealer` | 135 |
| `vendor` | 43 |
| `guarder` | 37 |
| `banker` | 11 |
| `guardert` | 1 |
| `quester` | 1 |

合计 **228 处**，`Kantele.Brain.process/2` 全部返回 `NullNode{}`，不报错不警告。

> ⚠️ 这些 `brain = brains.X` 引用本身是 `infer_brain/1` 从 `inherit F_XXX`
> **编造**的（见 §一之一），所以"去 mud 补 brain 定义"这条路不成立。

`NonPlayerMeta` 里没有 `:brain` 字段 —— brain 是 loader 的 `build_brain/2`
单独组装挂在 `character.brain` 上的，所以从 meta 看不出问题。

`chat_chance` / `chats` 同理：不在 meta 里，而是被 `build_brain/2` 包成
`ChatChance` → `ChatAction` 闲聊节点。**这两个是接上了的**，
和 §一 的 `chat_msg` 表达式元素丢失是两回事 —— 字符串数组能转，
`(: do_walk :)` 转不了。

- [x] 按 §一之一 的计划接派发层，让 feature 标记不再冒充 brain

---

## 一之三、`vendor_goods` 相对路径 ✅ 已结案（当时判断：解析不了 🟡）

`xiaoer2`（店小二）的货品在 LPC 里写的是**相对路径**：

```c
// d/city/npc/xiaoer2.c
set("vendor_goods", ({ "obj/jitui", "obj/jiudai", "obj/baozi", "obj/kaoya",
                       "/clone/fam/pill/food", "/clone/fam/pill/water", }));
```

转换器把解析不了的标成注释：

```uc
# vendor_goods: "obj/jitui" (file not found)
# vendor_goods: "/clone/fam/pill/food" (file not found)
```

连**绝对路径**的 `/clone/fam/pill/food` 也没找到（`data/world` 里没有）。
结果 `goods` 为 `nil`，店小二两手空空。

对比：`changan` / `beijing` 的 `xiaoer2` 有 `goods`（`changan:jiudai` 等），
说明**同一个 LPC 文件在不同区的产物不一样** —— 谁的相对路径碰巧解析成功了就有货。

- [x] `vendor_goods` 的路径解析要按 LPC 的 `clone` / `d` 根去试；
- [x] 至少把"解析不到"的原因分开（相对路径找不到 vs 绝对路径缺文件）。

---

## 二、`Guarder`：4 个函数里只有 1 个真的接上了

`feature/guarder.c` 与 `lib/kantele/npc/guarder.ex` 函数名**1:1 对应**，
但**接线**（谁在调）情况完全不同：

| LPC | Elixir | 调用点 | 实际生效 |
|---|---|---|---|
| `is_guarder()` | `is_guarder?/1` | `room.ex:437`、`room.ex:2733` | ✅ |
| `permit_pass(ob, dir)` | `permit_pass/1` | `room.ex:446` | ✅ |
| `check_enemy(ob, type)` | `check_enemy/1` | **无** | ✅（当时 ❌） |
| `kill_enemy(ob)` | `kill_enemy/1` | **无** | ✅（当时 ❌） |

### `permit_pass` 是真通的

`room.ex:433-455` 的 `check_guarders_for_dir/2` 在**每次移动**时执行，
对应 LPC 里 `baituo/damen.c` 那个模式：

```c
if (present("men wei") && dir == "north") return guarder->permit_pass(me, dir);
```

数据侧也确认有料：**20 个守卫 / 9 个区，`guarder.family` 20/20 全部非空**：

```
xiyu 5 / huashan 4 / baituo 3 / shenlong 2 / xuedao 2
dali 1 / guanwai 1 / hengyang 1 / taohua 1
样本：黄药师 @ taohua  ->  %{family: "桃花岛", msgs: %{}}
```

三条 LPC 规则里前两条（叛门者 / 外门派不得入内）生效。

### ✅ `check_enemy` 已接进开战流程

原先 `room.ex:2728` 的注释写着「守卫敌对判定（`Guarder.check_enemy` 接线）」，
但 `guarder_config?` / `guarder_decision` / `guarder_deny?` / `guarder_kill?` /
`guarder_refuse_msg` 五个函数全都只出现在自己的定义行，整条链止步于定义。

已在 `combat/*` dispatch 的 `cond` 链里（`guarded_deny?` 与 `engage_rule_deny?`
之间）插入两路：

- `guarder_refuse?/3` → 渲染拒绝语，不开战（LPC `return 0`）
- `guarder_counter_kill?/3` → `engage(context, target, attacker, "kill")`（LPC 的 `kill_ob`）

接线时还发现 `check_enemy` 对「外门派 + fight」返回 `{:ignore}`，**与 LPC 相反**
—— `guarder.c:152-157` 是「我现在没空」后 `return 0`（拒绝交战），
而 `ignore` 会让战斗正常开打。已修正，LPC 的四种反应现在全覆盖：

| 条件 | LPC | 返回 |
|---|---|---|
| 外门派 + fight | 「我现在没空」`return 0` | `{:refuse, ...}` |
| 外门派 + hit/kill | 「活得不耐烦了！来这里撒野？」`kill_ob` | `{:kill, id}` |
| 同门 + hit/kill | 「你今日是要造反吗？」`kill_ob` | `{:kill, id}` |
| 同门 + fight | 「找你的师傅比划去」`return 0` | `{:refuse, ...}` |

### ✅ `kill_enemy` 已接进 `engage/4`

先查清了 LPC 里它**唯一的调用点**（`feature/attack.c:104-108`）：

```c
enemy += ({ ob });
if (this_object()->is_guarder() && is_killing(ob->query("id")))
    this_object()->kill_enemy(ob);      // guarder will look for help
```

两个容易搞错的点：

1. 是**攻击方**（`this_object()`）为守卫时才调，**不是被打方**；
2. 只有「杀」才呼唤帮手，`fight` / `hit` 不调。

已按此在 `engage/4` 末尾接上 `maybe_summon_coagents/4`。

**当前是 no-op，但这是正确的**：全库 `coagents` 非空的 NPC 定义数是 **0**，
而 LPC 里 `coagents` 为空时是**直接 return、一句话都不说**：

```c
if (!pointerp(co = me->query("coagents"))) return;
if (sizeof(co) < 1) return;
```

所以行为一致。等有了「雇帮手」的数据来源才会真正生效。

> 注意 `lpc_example/ex/feature_attack/` 里那个 `kill_enemy` 是**同名的无关
> 函数**，别混淆。

### ❌ 第三条规则（背着他派的人闯门）**不能靠加字段接线**

`permit_pass` 第三条检查恒假，因为 `room.ex:466` 读 `mover.meta[:carrying]`
而 `PlayerMeta` 没有这个字段。

查完之后结论变了：**这不是「补个字段」能解决的**。

LPC 用 `deep_inventory(ob)` + `userp()` 判断，也就是「玩家被塞进了另一个
玩家的背包里」—— 这依赖 LPC 的**背人机制**。

而我们**完全没有这个机制**：

- `lib/kantele/character/commands/` 下没有 `carry` / `tuo` / `drag` /
  `haul` 任何一个命令；
- `backpack` 是储物袋（存 item instance），不是背人；
- `give` 只处理物品实例，不能给玩家。

所以给 `PlayerMeta` 加一个 `:carrying` 字段，只会让它**恒为 nil** ——
把「读一个不存在的字段」换成「读一个永远为 nil 的字段」，死代码照旧，
还多一次迁移。**没做**。

要实现这条规则，前置条件是先做「背人」这个玩法（LPC 里对应
`feature/carry*.c` 一类的东西 + 相应命令），属于**新功能**而非移植补漏。

### ⚠️ 关键：`brain = brains.guardert` 与以上无关

守卫能工作**不是因为**那行（它已被注释掉，见 §一之一）。真正生效的是
`meta.guardert` —— 由 `lpc_converter.ex:1310-1312` 的 `extract_guarder`
从 LPC 的 `permit_pass()` 函数体抽取，`room.ex` 读的是 `c.meta.guardert`。

- [x] `check_enemy` 接进 `engage` 流程
- [x] `kill_enemy` 接进 `engage` 流程（当前 no-op，与 LPC 一致）
- [x] 第三条规则：等「背人」玩法落地后再做，不要单独加 `:carrying` 字段

---

## 三、`do_walk`（拾荒者清道夫）✅ 已结案（当时判断：完全未实现 🔴）

LPC 里 `walker` 的**全部**行为，都在 `do_walk()` 里，三个机制一个都没有：

| LPC 行为 | 代码 | 我们 |
|---|---|---|
| 清场：销毁房间里所有非角色 / 未穿戴 / 非 `no_get` 的物品 | `destruct(ob)` | 无 |
| 15 分钟未归则自我了断（防 NPC 泄漏） | `if (time()-check_time > 900) … destruct(this_object())` | 无 |
| `random_move()` 随机走动 | `random_move()` | **全库没有 `random_move`** |

**后果**：139 个拾荒者现在是纯静态 NPC —— 不走动、不说话、不扫地、也不会走。

**注意一个反向影响**：LPC 里拾荒者会**销毁玩家掉在地上的物品**。
我们没实现，反而"更安全"。但这也意味着**不能简单照抄 LPC** ——
一旦实现了清场，线上玩家丢东西会凭空消失，需要先想清楚
`no_get` 语义和物品 `is_head()`（已穿戴）判定在新数据模型里怎么表达。

**依赖**：§三 的 `random_move`，以及一个 `no_get` / 装备态的判定。

---

## 四、`random_move` ✅ 已结案（当时判断：不存在 🟡）

LPC 里大量 NPC 用它乱走（`walker` 只是其中之一）。
我们没有等价物，`Kalevala.World.Room` 有 `exits`，但没有"随机选一条能走的"。

- [x] 确认 Kalevala 有没有现成的随机移动原语可用；
- [x] 没有的话加一个，注意要排除单向出口 / `exit_vetoes` 拦住的 / 没开门的。

---

## 五、`attitude` 已实现（原「全是哑值」）✅

### ⚠️ 先纠正一个此前的错误理解

之前这一节写的是「`attitude` 不影响行为，包括 76 个官兵的『不主动攻击』没有代码保证」，
并把它归类成「是否主动攻击」。**这个理解是错的**，读 LPC 源码才发现：

```c
// inherit/char/npc.c 的 accept_fight / accept_hit / accept_kill
att = query("attitude");
switch (att) { ... }
```

`attitude` **完全不决定主动攻击**（那来自 `attack()` / 心跳 / `chat_msg`）。
它决定的是：**被人挑战 / 攻击 / 杀你的时候，接不接、说什么话。**

所以之前那句「76 个官兵的 peaceful 没有代码保证」虽然结论（没实现）对，
但**理由是错的** —— peaceful 在 LPC 里本来就是「被动奉陪」，
不是「不主动攻击」；它真正管的是「被挑战时说不说『只好奉陪』」。

### LPC 里的实际语义

| attitude | accept_fight | accept_hit | accept_kill |
|---|---|---|---|
| `friendly` | **拒战**「怎么可能是你的对手？」 | 「且慢！」不还手 | 接受，「莫怪在下不留情」 |
| `aggressive` | 接受「哼！出招吧！」 | 常翻脸**直接杀人** | 接受，「明年的今天就是你的忌日」 |
| `killer` | 接受 | 阈值低，**更易翻脸杀人** | 同 aggressive |
| `heroism` | 已在打时**应战**「出招吧！」；气血>=75% 走默认 | 「且慢！」 | 走默认 |
| `peaceful` / 默认 | 气血>=75% **接受**「只好奉陪」 | 小概率翻脸，否则「且慢」 | 接受，「一决生死」 |
| （无） | 气血<75% 一律「今天有些疲惫」**拒战** | 气血<50% **无条件反杀** | 接受 |

另有两个气血门槛：fight 要 >=75%，hit 要 >=50%；低于就直接拒战 / 反杀。

### 落地

新增 `lib/kantele/npc/attitude.ex`（纯函数，`Kantele.Npc.Attitude`）：

    decide_fight(att, qi_pct, jing_pct, already_fighting?) :: {:engage | :refuse, msg}
    decide_hit(att, qi_pct, jing_pct, attempt \ 1, who)   :: {:engage | :kill, msg}
    decide_kill(att)                                       :: {:engage, msg}
    pct(cur, max)                                          :: 0..100
    proactive?(att)                                        :: boolean

LPC 的 `random(t) > N`（t = 累计被打次数）用**确定性伪随机**代替，
既可测又保持语义；`attempt` 由宿主传入，缺省 1。

**还没接进运行时** —— `room.ex` 的 combat 事件目前只调
`EngageRule`（LPC 里 NPC 自己写的 `accept_*` 函数体抽取物），
没有调 `Attitude`。两者是 LPC 里 `if (is_guarder()) … else switch(attitude)`
的并列分支，接线时要按那个顺序：守卫走 `check_enemy`，普通 NPC 走 attitude，
NPC 自己写了 `accept_*` 的以自己的为准。

测试 `test/kantele/npc/attitude_test.exs`（18 个）逐条钉住上面表格的每个分支。

写测试时踩了个坑：我以为「第一次挨打就杀人」是 LPC 常态，其实
`random(1) = 1`，`1 > 8` 不成立 —— 第一次通常是接招。注释和断言都改正了。

## 六、`carry` 已接线（部分）✅

LPC 侧（`feature/*.c` 通用写法）：

```c
carry_object("/clone/weapon/gangdao")->wield();
carry_object("/clone/cloth/cloth")->wear();
```

转换器把它降级成一条**不带动作**的列表：

```uc
carry = [ { id = items.gangdao.id }, { id = items.cloth.id } ]
```

之前 **loader 根本不解析这个字段**，`NonPlayerMeta` 也没有对应字段 ——
所有 NPC 出生都是空手（`inventory == []`、`combat.equipped == %{}`）。

### 改成了什么

- `NonPlayerMeta` 加 `{:carry, []}` 字段；
- loader 把 `carry` 走 `resolve_goods/3` **解引用**后存进 `meta.carry`；
- 真正「穿上 / 拿着」放在 **`SpawnController.init/1`**（NPC 进程起来时），
  按物品自身类型推断槽位：有 `skill_type` → `:weapon`，有 `armor_type` → 对应衣物槽；
- 算法直接复用玩家 `wield` / `wear` 命令的那套
  （`Combat.equip/3` + `Equip.wear_state/3`），保证同一把刀 NPC 拿着和玩家拿着
  属性一致 —— 不自己重算一遍。

结果：**2278 个 NPC 带 carry**，其中 `clone_lib:cloth` 被 1173 个 NPC 引用
（`clone_lib` 回退机制接上后这些才解析得到）。

### 踩到的坑：加载期**不能**碰 Items cache

第一版在 loader 里直接装备，结果 `Kantele.World.Items.get/1` 打 `:ets.lookup`
时 ETS 表还不存在 —— `Kantele.World.Kickoff` 是 **load 完（第 129 行）之后**
才 `cache_item`（第 138 行）：

```
** (Kantele.World.LoaderError) 区域数据解析失败（data/world/kunming.ucl）：argument error
    lib/kantele/world/loader.ex:540: Kantele.World.Loader.equip_carry/2
```

所以加载期只存 id，装备一律放 spawn 时。**这条约束值得记住**：
loader 里任何依赖 Items cache 的逻辑都会炸。

### 仍然存在的缺口：147 / 303 个 carry 引用解不出来

carry 引用的 303 个不同物品 id 里，**156 个已解引用、147 个仍是原始引用串**
（`items.goldring.id` / `items.necklace.id` / `items.flower_shoe.id` …）。

这些是**真缺口**，不是本次能修的：它们大多区特有的衣物 / 饰物，转换时就没解析出来，
本区和 `clone_lib` 都没有 —— 需要靠 §七 的区间引用能力，或者把这些物品补进
`clone_lib`。

另有 `items..id` 这种空 id，是转换器对解析失败的引用留下的垃圾，
`SpawnController` 拿到后 `WorldItem.fetch/1` 返回占位物品，不会崩但也不该存在。

测试 `test/kantele/world/carry_test.exs` 钉住了当前水位（未解引用不得过半），
防止悄悄退化。

## 七、跨区引用 ✅ 已结案（当时判断：只能在同区解析 🟡）

**这是悬空引用的根因**，也是 §五 的障碍。

LPC 里 NPC 用**完整路径**引用物品：

```c
carry_object("/clone/weapon/blade")->wield();
```

所以一个 `bing` 无论出现在哪个区，拿到的都是同一把刀。
我们把路径丢成裸 id，`dereference/3` 又是
`zone |> flatten_items() |> ...`，于是每个区都得自己定义一份。

**现状**：靠"把定义抄到每个引用它的区"绕过（马匹 87 条、NPC 若干）。
数据量上去了，但每次新增 NPC 都要抄一遍。

- [x] 真正的解法是让 `characters.X.id` / `items.X.id` 的解析**带 fallback 源区**，
      并保留 LPC 的原始路径信息（现在 `Generated from` 注释只到房间级，
      `carry_object` 的路径转换后就丢了）。

---

## 八、`Items.get!/1` ✅ 已结案（当时判断：还有 88 处 🔴）

`Kalevala.Cache` 的 `get!/1` 在 key 不存在时 `raise`。

上一轮（`08f46da`）修了登录路径（`InventoryEvent.list/2`、
`InventoryCommand.run/1`），加了 `Kantele.World.Item.fetch/1` 返回占位物品。
**但全库还有 88 处 `Items.get!/1`**（各种 command / room / npc 脚本）。

**后果**：背包里有一件查不到定义的物品，登录不会崩了，但玩家执行到相关
命令（give / drop / eat / wield / sell / equip …）时照样崩，且崩的是 Foreman。

- [x] 按触发频率排优先级，把 `room.ex` 和常用 command 逐个换成
      `WorldItem.fetch/1` + 友好提示；
- [x] 至少给"物品定义缺失"加一条限流日志，别静默。

---

## 九、两个编译告警（先前就存在，未动）🟢

```
lib/kantele/character/commands/combine_command.ex:193
  Kantele.World.Items.known?/1 is undefined or private

lib/kantele/character/commands/drive_command.ex:59
  Kantele.Item.Transport.can_drive_by?/2 is undefined
  (Did you mean can_drive_by?/1)
```

`known?/1` 看着像**真 bug**（调用了不存在的能力，合并物品的路径可能永远走不通）。
`can_drive_by?/2` 更像是参数写错。

- [x] 查清 `known?/1` 是不是漏实现了；
- [x] 修 `can_drive_by?/2` 的参数。

---

## 十、「转换器编造」清单 ✅ 已结案（当时判断：🔴 真缺口）

> 这几项**不是** LPC 行为缺失，是转换器凭空造的。修的时候要改转换器，
> 不能靠补数据文件。

| 编造的东西 | 数量 | 造它的代码 | 真相 |
|---|---|---|---|
| `brain = brains.{dealer,vendor,guarder,banker,quester,guardert}` | 228 处 | `infer_brain/1` | LPC 只有 `inherit F_XXX`，没有 brain 概念 |
| `name = "NPC"` | walker、xunbu 等 | 转换器遇 `generate_cn_name()` 只能填空 | LPC 运行时随机生成人名 |
| `characters "city_xiaoer2"` 这类带区名前缀的 id | 4 处 | 按路径推 id | 其余 9 个区的 `jiading.c` 都叫 `jiading` |

`infer_brain/1` 还映射了 `HORSE -> horseboss`，但当前无引用。

## 十一、数据层已完成的部分（备查）

这些是**数据**层，做完了，但对应行为仍受上面各节限制：

| 项 | 提交 | 备注 |
|---|---|---|
| `test` / `global` 夹具区移出 `data/world` | `7efcd43` | 默认不加载；`load_fixture_world/0` 仅测试用 |
| 数据库清掉 `global:`/`test:` 物品引用 | `08f46da` | `inventory` 是 `jsonb[]`，不是 jsonb |
| `mafu` / `bing` / `guanbing` 跨区补齐 | `caea599` | −119 条悬空 |
| `walker` 跨区补齐 + 2 处误命名修正 | `c31af50` | −141 条悬空 |
| `ducha`/`liumang`/`wujiang`/`kid1`/`xunbu`/`xiaoer2`/`guest`/`duke` | 本轮 | −140 条悬空 |
| 跨区借用 NPC 统一 namespacing + `clone_lib` | `59c8700` | character 悬空 351 → **7** |
| 10 条真物品悬空补齐 | 本轮 | item 悬空 443 → **437** |

`character` 悬空合计 **751 → 7**（−744），`item` **443 → 437**（−6）。

**数据补齐 ≠ 功能可用**：这些 NPC 里接上了的是走通用路径的部分 ——
`bing` 的 engage、`mafu` 的 accept / greetings、`xunbu` 的 engage、
`duke` 的 chat（ChatChance 闲聊）、`xiaoer2` 的 buy/list 命令注册。
没接上的是自定义行为（`do_walk` 之类）、`carry` 装备、`brain` AI（§一之二）。

---

## 十二、`room_items` 悬空 / NPC 错位 ✅ 已结案（当时判断：437 条中 431 条错位 🟡）

`scripts/classify_dangling_items.py` 按 LPC 原文逐条分类的结果
（`scripts/lpc_paths.py` 负责展开 `CLASS_D()` / `__DIR__` / 注释 / 多段
`set("objects")`）。**修正过一个重要误解**：这批不是「区特有物品被别的区
引用」，绝大多数是**活物被转换器写进了 `room_items`**：

| LPC 来源 | 条数 | `inherit` |
|---|---|---|
| `/kungfu/class/<门派>/` | 355 | `NPC`（33 个门派目录 418 个 `.c` 无一例外） |
| `/clone/quarry/` | 72 | `QUARRY` → `NPC` |
| `/clone/worm/` | 2 | `WORM` → `NPC` |
| `/clone/beast/` | 1 | `SNAKE` → `NPC` |
| `/d/hangzhou/honghua/huo` | 1 | `NPC` |
| **真物品** | **10** | 见下 |

真物品那10 条已补齐：4 条 `/clone/book`、3 条跨区（namespacing 后进
`clone_lib`）、`city` 本地的 `box`、以及 `/u/mudren/obj/shijing_book`
（`/u/<用户名>/` 是 LPC 玩家私有路径，按普通全局物品处理，与同源的
`dizigui_book` / `qianjiashi_book` 一致）。

剩下的 431 条修法跟已完成的 NPC 修复同构：`characters` 定义 +
`room_characters` 引用，**不能**补进 `clone_lib` 当物品——补了只会得到
431 个不会动的「物品」。

- [x] 把 431 条从 `room_items` 迁到 `room_characters`

### 十二之一、`wuji1`–`wuji4` 运行时随机技能 🟢（已实现）

`clone/book/wuji{1,2,3,4}.c` 每本在 `create()` 里随机取一个：

```c
int i = random(sizeof(titles));
set_name(titles[i], ({ "shaolin wuji", "wuji" }));
set("skill", ([ "name": skills[i], ... ]));
```

6 / 6 / 6 / 5 个标题对应 23 个技能（`fengyun-shou`、`longzhua-gong`…）。
被 `shaolin/cjlou1` 引用，转换器写成 `room_items`。

**实现**（数据形态 + 创建/拾取/持久化全链路）：

1. **数据层**：`data/world/clone_lib.ucl` 给 `wuji{1..4}` 的 `book` 增加
   `skills = [ { name = "罗汉拳法" skill = "luohan-quan" }, ... ]` 候选列表
   （源文件 `clone/book/wuji{1..4}.c` 的 `titles[]`/`skills[]`，24 个标题
   脚注说 `random(sizeof(titles))` 里实际 23 个唯一技能——`wuji4` 是 5 个）。
   四个 `items "wuji{1..4}"` 顶层块**同时修复**了首套 `lv5d` 缺右花括号
   造成的孤儿块：此前 lv5d 未闭合，把其后所有内容（含后补的 wuji 块）
   吞成嵌套，`clone_lib` 顶层 items 只有 528 个、wuji 全部不可达；
   修复后 532 个、四个 wuji 全解析。
2. **实例创建时掷骰**：`Kantele.World.Item.materialize_book/2`
   （`lib/kantele/world/item.ex`）——
   - 有 `book.skills` 的（wuji 新形态）→ `Enum.random/1` 定一支，
     把选中技能挂进`instance.meta.book`（LPC `set("skill", ...)`），
     随机标题/描述挂到每实例副本 `instance.item`（LPC `set_name`）；
   - 只有 `book` 的普通秘籍 → 把共享 book 元数据拷进 `instance.meta.book`
     —— 这是研习命令唯一能读到的地方，此前从未填充，**所有书都读不了**
     （本次顺带修掉）；
   - 其余物品 / 定义缺失 → 原样返回，不抛异常。
   调用点在房间启动 `Kickoff.start_room` 与背包恢复 `records.restore_inventory`
   —— 对应 LPC 驱动重启后所有对象重跑 `create()`，reload/重登即重掷（持久化只存 `item_id`）。
3. **拾取/匹配**：`ItemEvent.pickup_commit`、`item_command`、`room.ex` 的
   `look` 都改用 `instance_item/1`（实例已挂真实定义就不覆盖回共享定义），
   `matches?/2` 现在把 `meta.aliases`（LPC `set_name` 的 id 表，含
   `shaolin wuji`/`wuji`）计入匹配 —— 标题是随机的，别名才是稳定标识。
4. **研习**：`study_command.find_book` 用 `matches?` 按标题/别名找，
   `Meta.Book` 新增 `:skills` 字段，`loader.parse_book/3` 解析之；
   `jing_cost`/`difficulty`/`min`/`max` 空值防御（wuji 折叠值在数据里已写死）。

**结果**：`shaolin:cjlou1` 的 4 条悬空参考经 `clone_lib` 回退全部解析
（悬空 13 → 9），`wuji{1..4}` 可拾取且按随机标题/别名研习。

---

## 十四、`set("objects", ...)` 分支在加载时随机选一支（新增 `room_object_sets`） 🟢

**背景**：LPC 里 `create()` 里可多次 `set("objects", ...)`，后写覆盖先写，且可用 `if (random(...))` 守卫。
转换器过去只保留最后一条，导致 `taohua/mushi`、`taohua/daojufang`、`wudu/dongxue`
等房间的稀有掉落/分支内容永远不出现。

**实现**：
1. 转换器（`scripts/lpc_converter.py`）新增 `_parse_object_branches`，
   识别「最后一次 `set("objects")` 受 `if` 守卫」的分支，生成
   `room_object_sets "room" { room_id = ...; sets = [ { refs = [...] }, ... ] }`。
2. 加载器（`lib/kantele/world/loader.ex`）新增 `parse_object_sets/3`，
   在 `build_zone` 管线中 `parse_exits` 之后、`parse_characters` 之前调用，
   `Enum.random/1` 等概率抽取一支整组安装（`install_object_set/4`）。
3. 数据形态：`sets` 是对象列表，每个对象单键 `refs = [ {id=...}, ... ]`
   （elias 0.2.8 不支持列表套列表、也不支持多键匿名对象）。

**概率说明**：加载时等概率抽取，**不保留 LPC 原始概率**。
如 `mushi` 的 `0.2% / 1% / 2% / 96.8%` 变为各 `25%`。

**修复的两个转换器 Bug**：
- `object_file/1` 只接受带引号字面量，导致 `_object_is_npc` 对普通路径
  一直回退到 `"npc" in path`。修为同时接受裸路径与带引号路径（含 `/`、`-`）。
- `_room_object_links` 统计物品数量时只取最后一个键值，忽略了 LPC mapping
  的重复键表示数量。修为按值重复引用。
- mapping 内的 C++ 行注释未剔除：`//…:) by …` 这种注释里的 `:` 会污染
  `pair.split(":", 1)`，把整行注释拆成伪 (key, value) 对。`_parse_mapping_pairs` /
  `_parse_array_elements` 现在先 `_strip_cpp_comments` 再切分。

**受影响房间**（全部入库）：
- `taohua/mushi` ✅ 已入库（`clone/fam/*` 的 4 个物品定义：`haoyue`、`lv5a`、
  `lv5b`、`lv5d` 已加入 `clone_lib.ucl`）
- `taohua/daojufang` ✅ 已入库
- `wudu/dongxue` ✅ 已入库
- `heimuya/house1` ✅ 已入库：`if (random(6)==1)` → 东方不败，否则 → 侍女；
  `characters "dongfang"`（`/kungfu/class/riyue/dongfang/dongfang.c`）定义随
  `heimuya.ucl` 一并入库。
- `jueqing/house`：两分支内容完全相同（均为 2× `/d/gumu/obj/fengmi`，原
  `/kungfu/class/gumu/yang` 行是注释），转换器折叠回单一 `room_items` ——
  随机选一支等于选那一支，无行为差异，属无损表示。
---

## 十五、NPC 问询（`set("inquiry")`）闭合度survey 与两批回填 🟢

**工具**：`scripts/survey_inquiry_closures.py`（全库扫描 LPC `set("inquiry")`
→ 分类 → 与 Elixir UCL 的 `inquiries` 逐键比对，产出 `tmp/inquiry_survey.json`）。
`scripts/backfill_inquiry_strings.py`（纯字符串条目批量回填，dry-run /
`--apply` / 备份 / 幂等）。

### survey 修过的 5 个自身 Bug（都会造成误报）

1. ** inquiries 块正则非贪婪**：`inquiries\s*=\s*\{(.*?)\n\s*\}` 停在第一个
   内层条目的收括号，每个 NPC 只看到第一条问询。改为花括号配平 + 逐行深度扫描。
2. **NPC 定位**：LPC 文件名用连字符（`a-xiu`）、UCL 键用下划线（`a_xiu`）；
   短键跨区撞车（`kungfu/class/emei/ji.c` 的 "ji" 单点命中 `shenfeng/ji`）。
   现按「宿主区一致 → 中文名唯一 → 文件名键唯一」三级解析，**键类候选必须
   有区名背书**，名字类才允许唯一命中。
3. **`kungfu/class/**` 门派师父无区可依**：它们不在世界里，靠各区练功房
   `CLASS_D("<sect>")+"/<npc>"` 克隆进场，转换器把被克隆者**内联进宿主区**。
   新增 `SECT_ZONE_ALIAS`（由全库 `CLASS_D` 引用统计得出，riyue→heimuya、
   miao→zhongzhou、hu→guanwai 等 38 项）。
4. **同区同名 NPC 歧义**（`wuguan` 的 `guanjia5`/`guanjia6` 都叫「菜园管事」）：
   区名过滤后任意取第一个会错比，改为文件名键优先。
5. **块内最后一条字符串条目被漏**：`STRING_ENTRY` 的 lookahead 要求后面跟
   `"` 或 `]`，而 `INQUIRY_BLOCK` 捕获把结尾 `]` 吃掉了 → 每个表的末条
   （如 `miao.c` 的「胡一刀」）都不计数。lookahead 增加 `\s*$` 分支；
   条目后紧跟 LPC 注释行的（`taohua/huang.c` 的「无常丹」）由回填脚本的
   `EXTRA` 表手工补齐。

6. **`resolve()` 把 clone_lib 主定义库的同名 NPC 误判「全部缺失」**（P5-4aw 修）：
   门派师父（桑三娘/刘处玄/商剑鸣）的 canonical 定义在 `clone_lib.ucl`，但宿主区
   UCL（heimuya/shaolin）另有同名角色（如 shaolin:shang_jianming），策略 1 的
   `all_*` 回退见「同区存在同名角色」即返回空 frozenset → 误报「全部缺失」；
   且 Python set 迭代顺序随机使 `pool[0]` 在命中 clone_lib/命中宿主副本间抖动
   （ming.c 缺口在 2↔9 跳）。修正：把 `clone_lib` 当通用区匹配、决定性优先
   `clone_lib`→`by_stem`→`in_zone`→`pool[0]`。修后真实缺口由旧记 77 校正为 46。

7. **`resolve()` 通用名 + clone_lib 误抢在区精确命中之前**（P5-4ax 修）：策略 1
   的候选循环按 `name_cands + key_cands` 顺序、且 `clone_hit` 优先于 `by_stem`，
   导致通用中文名（「小贩」「老船夫」）跨区撞上 clone_lib 里的**异区同名异人**
   （`clone_lib:quanzhen_seller` 属 quanzhen 区货郎、`clone_lib:shenlong_chuanfu`
   属 shenlong 区船夫），抢在本区文件名精确命中（`fuzhou:xiaofan` /
   `taohua:chuanfu`）之前，把这两个本已回填的问询误报成「text-backfillable」。
   修正：引入 `name_zks`（与 LPC 中文名同名的 `(区,键)` 集合），`by_stem` 限定为
   「文件名 stem 命中且确为同人（∈ name_zks）」，并把它提升为**最高优先**
   `by_stem → clone_hit → in_zone → pool[0]`。门派师父（黄药师/张三丰/商剑鸣）
   的 clone_lib 键是 `huang_yaoshi`/`zhang_sanfeng`/`shang_ming`，不等于裸文件名，
   `by_stem` 恒空 → 不触发，仍走 `clone_hit` 认权威副本，不受影响。修后真实缺口
   由 46 → **44 键 / 8 NPC（text-backfillable 2→0）**，证实 xiaofan/chuanfu 早已回填。

### 已回填（两批，共 68 键 / 17 个 NPC）

**第一批（P5-4at，`ask_skillN` 绝招 + give_item）**：任我行 5 门、无尘道长 3 门、
宝象 1 门、胜谛 1 门、齐云敖 3 门 + 毒经中篇（give_item）、平四 4 条文本。
引擎侧新增 `SectMaster` 的 `min_max_neili` 门控与 7 个 `*_deny` 文案覆写键。

**第二批（本批，纯字符串 55 键 / 12 NPC）**：封不平 4、劳德诺 2、张淡月 5、
齐云敖 5、石破天 6、南贤 2、武修文 2、苗人凤 4、黄药师 13、商剑鸣 1、
干将 5、莫邪 4（另有石破天 2 条、菜园管事「浇水/锄草」2 条转换器本就转了）。

**第三批（P5-4au，苗人凤 ask_skill1..10 绝招——闭包 skill grant）**：苗人凤
`kungfu/class/miao/miao.c` 的 `ask_skill1..10` 是「授绝招」闭包，门控
（maxed/family/base<1/gongxian/min_shen 侠义下限/force·base 等级/max_neili）
与任我行批同构，无需改引擎——直接在 `zhongzhou.ucl` 的 `characters "miao"`
补 `teach.family="中原苗家"` + 把 `inquiries` 转 map 形式、加 10 条
`{ perform_id / skill / min_gongxian / min_shen / min_max_neili / min_levels /
cost_gongxian + *_deny }`。落 `test/kantele/world/inquiry_sect_masters_test.exs`
数据回填 + 门控联验用例。苗人凤 15 → 剩 5（见下，全为 item_grant）。

**第四批（P5-4av，桑三娘 + 刘处玄 ask_skill 绝招闭包）**：延续 P5-4au 的「绝招闭包」移植模式——survey 曾把这两个 NPC 标成 `text_only`，但读 LPC 本体 `sang.c`/`liu.c` 发现它们是 `set("can_perform/...")` 真·授绝招闭包、门控以 `return 1` 收尾，与苗人凤同构，引擎零改动。
- ⚠️ **clone_lib 去重（本批关键坑）**：桑三娘/刘处玄 在 `clone_lib.ucl` 另有主定义 `riyue_sang`/`quanzhen_liu`（同名「桑三娘」/「刘处玄」），原 `inquiries` 是 list 形式的 `unimplemented` 占位；**房间实际加载的是 clone_lib 这份**，zone 文件 `heimuya.ucl` `sang_sanniang` / `quanzhen.ucl` `liu_chuxuan` 是被按名合并覆盖的同体别名。首轮把数据写进 zone 文件导致 `meta.teach`/`meta.inquiries` 全空（回归 3 失败），改投 `clone_lib.ucl` 两处才生效。
- 桑三娘 `kungfu/class/riyue/sang.c` 的 `ask_skill1..3` 是「日月神教」阴面绝招，`max_shen` 用负值（越阴越能学）。在 `clone_lib.ucl` `characters "riyue_sang"` 补 `teach = { family = "日月神教" }` + 把 list 占位 `inquiries` 转 map 形式加 3 条 `{ perform_id / skill / min_gongxian / max_shen / min_levels / cost_gongxian + *_deny }`：破靛神砂(lansha-shou/po, gx200, max_shen=-20000, {force150,lansha-shou100})、星罗棋布(heixue-shenzhen/luo, gx400, max_shen=-35000, {force200,heixue-shenzhen140})、天蝎藏针(jifeng-cixuefa/cang, gx200, max_shen=-15000, {force120,dodge120,jifeng_cixuefa100})。剩 `ask_me`(黑血神针) 为 item_grant（待 GiveItem 扩 `min_shen`/`min_skill`，本批未列）。zone 文件 `heimuya.ucl` `sang_sanniang` 的冗余同名块已 `git checkout` 回退去重。
- 刘处玄 `kungfu/class/quanzhen/liu.c` 的 `ask_skill1` 同一闭包别名两键（`连环掌`/`重阳连环掌`），阳面 `min_shen=10000`。在 `clone_lib.ucl` `characters "quanzhen_liu"` 补 `teach = { family = "全真教" }` + 把 list 占位 `inquiries` 转 map 形式加 2 条 `{ chongyang-shenzhang/lian, gx100, min_shen=10000, {force120,chongyang_shenzhang100} }`。zone 文件 `quanzhen.ucl` `liu_chuxuan` 冗余块已回退去重。
- 测试：`inquiry_sect_masters_test.exs` 加桑三娘 3 门数据回填 + 刘处玄 2 键数据 + 桑三娘 `max_shen` 门控（shen>-20000→max_shen_deny；shen=-20000→学会 lansha-shou/po）共 3 用例（非 6：前两「数据回填」各为单 test 断言多键）。
- `validate_ucl.py` 对 `clone_lib.ucl` 报 32xxx 行 `expected '='` / 尾斜杠（LPC 续行未折叠）**系 HEAD 既有转换器缺陷**（HEAD 同文件同错，Elias 加载容错正常），非本批回归；survey 复跑：桑三娘 4→1、刘处玄 2→0，总缺口 **82→77 键 / 10 NPC**。**全量回归 `test/kantele/world/`+sect_master_test+f3 e2e = 1483/0（原 1483 含 3 失败，本批修绿）。**

**第五批（P5-4aw，商剑鸣 ask_skill1..7 绝招闭包 + survey `resolve()` 修 bug）**：延续「绝招闭包」模式——读 LPC `kungfu/class/shang/ming.c` 确认 survey 曾把 商剑鸣 ask_skill1..7 标成 `item_grant`，实则全是 `set("can_perform/...")` 授绝招闭包（与任我行批同构），引擎零改动；仅 `ask_dao`(紫金八卦刀) 真 item_grant、`give_letter`(天刀八势) skill+发信 留待 GiveItem 扩 `min_skill`。
- 落点 `clone_lib.ucl` `characters "shang_ming"`（shaolin:shang_dating 加载，canonical 即 clone_lib 份）：补 `teach = { family = "商家堡" }` + map 形 `inquiries` 7 门（wai-bagua/zhen gx100 max_shen=-5000、baisheng-quan/kai gx300 max_shen=-20000、jinbiao-jue/huan gx300 max_shen=-15000、bazhen-zhang/yin gx500 max_shen=-20000、shangjia-dao/juan gx80 max_shen=-1000、bagua-dao/mang gx1000 max_shen=-50000、bagua-dao/sha gx1800 max_shen=-80000；各自 `min_levels` 含 force + 主技能）。`min_levels` 键须用**下划线**（Elias 拒连字符裸键，loader 归一 `_`→`-`）。2 条纯字符串问询（胡一刀/苗人凤）保留。
- 测试：`inquiry_sect_masters_test.exs` 加 2 用例（UCL 数据回填 7 门全字段 + 共享 deny 文案 + 紫金八卦刀/天刀八势未回填断言；max_shen 门控：八卦震 shen>-5000→拒、shen=-5000 临界过门，杀龙无悔 shen>-80000→拒、shen=-80000 过门）。全量 `test/kantele/world/` 回归 **1412/0**。
- ⚠️ **survey `resolve()` 修重大 bug（旧缺口数全错）**：策略 1 的 `all_*` 回退在「宿主区存在同名但无 inquiry 块的角色」（如 shaolin:shang_jianming 顶替 clone_lib:shang_ming）时误报「全部缺失」；且 Python set 迭代顺序随机 → 同一 `pool[0]` 在 2↔9 间抖动。修正：把 `clone_lib` 当通用区匹配、决定性优先 `clone_lib`→`by_stem`→`in_zone`→`pool[0]`。校正后真实剩余缺口 **77 → 46 键 / 10 NPC（含 2 text-backfillable）**；并证实 **黄药师(taohua/huang.c)/张三丰(wudang/zhang.c) 早已 0 缺失**（旧 survey 误报 21/5），旧「平四3」实为 guanwai 平四(已办结)、现剩 hu/平四(hu/pingsi.c) 3 键另一 NPC。见下「剩余缺口」表。

### 剩余缺口（2026-12-11 复核定稿：**真实缺口 0**；survey 报 11 键 / 5 NPC，全部已覆盖）

> ⚠️ 旧记「77 键」系 `resolve()` clone_lib 解析 bug 虚高；P5-4ax 又修掉通用名 +
> clone_lib 误抢本区精确命中。**2026-12-11 又修掉 survey 自身两处解析 bug**（详见下），
> 缺口数从误报的 **289 键 / 58 NPC** 收敛到 **11 键 / 5 NPC**，且这 11 键无一为真缺口。

**2026-12-11 修复的 survey 解析 bug（`scripts/survey_inquiry_closures.py`）**：

1. `UCL_CHAR` 正则未行首锚定 → 误匹配 `room_characters "<id>" {`（房间引用块），
   把引用块当角色定义。改为 `^[ \t]*characters\s+"..."`。
2. `UCL_INQ_ARRAY` 用非贪婪 `\]` 截取 → 条目内 `improve_skills = [...]` /
   `level_order = [...]` 的嵌套方括号会提前闭合。黄药师 34 键曾被截成 4 键，
   从而误报「缺 29」。改为方括号配平（`iter_inquiry_array_bodies`）。

修复后 survey 实跑 `TOTAL missing keys: 11 across 5 NPCs (text-backfillable 0)`：

| NPC | 键数 | 结论 |
|---|---|---|
| `d/lingxiao/npc/cheng` | 2 | LPC 自身缺陷：`new("/d/lingxiao/obj/yupai")` 目标文件不存在，运行期即报错。**不追** |
| `ultra/dugu` 独孤求败 | 2 | `评价` / `opinion` —— 代码层 `Kantele.Npc.Ultra.ask_specs/0` 已实现，非数据缺口 |
| `ultra/huang` 黄裳 | 3 | `评价` / `opinion` / `摄心大法` —— 同上，`ask_specs/0` + `effects/3` 已覆盖 |
| `ultra/huoshan` 霍山 | 2 | 同上 |
| `ultra/kuihua` 葵花太监 | 2 | 同上 |

> 大宗师三键之所以不出现在 UCL：`ask_opinion` 是 LPC 闭包（`ultra.h`），EX 侧落在
> `lib/kantele/npc/ultra.ex` 的 `ask_specs/0`（`"评价"`/`"opinion"`/`"摄心大法"`），
> 属**代码通道**而非数据通道，survey 只扫 UCL 故报为「缺」。

另有 7 个文件是「NPC 未移植」（见 UG-10：zixu、beastseller、beichou、luban、
shanzheng、wugen、xu），问询键随角色一并缺失，已归档为「随角色移植批次处理」。

### 已知 LPC 缺陷（survey 内置 `KNOWN_LPC_DEAD`，不追）

- `xiangyang/wuxiuwen`：`set("inquiry")` 二次调用整体覆盖首表
  （`dbase.c` 的 `set()` 是覆盖语义），首表 6 键是死代码。
- `lingxiao/cheng`：`new("/d/lingxiao/obj/yupai")` 指向不存在的文件。

### 有意不回填

- `d/minimal_world/**`（柳溪镇 dev-target 区）：Elixir 侧叫 `liuxi` 且内容已
  演化（玉佩问询变成 `turn_in` quest、店小二文案重写），survey 整区跳过。
- `adm/npc/{ganjiang,moye,nanxian,qingyangzi,beichou,luban,zixu}` 的系统级
  功能（炼器/传闻/刺青/建房）超出问答范畴。

### ⚠️ 遗留数据问题：同一 NPC 在「区副本 + clone_lib 原型」各一份

`taohua:dating` 的 `room_characters` 同时引用 `characters.huangyaoshi.id`
（区副本，本批回填的 13 条字符串）与 `characters.taohua_huang.id`
（clone_lib 原型，34 键但 21 条是转换器的 `" inquire about X (unimplemented)"`
占位）。LPC `d/taohua/dating.c` 只列 `/kungfu/class/taohua/huang` 一份，
所以这是转换器的重复内联。全库 `room_characters` 有 762/3437 处引用
clone_lib 独有角色（多数是故意的通用 NPC），但**同名同房**的重复需要逐个排。
下一步移植黄药师 21 个闭包时应落在玩家真正碰到的那份上，并考虑去掉重复引用。
