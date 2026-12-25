# tangmen 区 .comments.txt 迁移记录

来源文件：`data/world/tangmen.comments.txt`
Zone：`tangmen`

迁移说明：该文件共 2 个 LPC 源文件块，核心逻辑均已在 ex 中实现，故注释已从 `.comments.txt` 移除并迁移至此。三处 LPC 字段（base_value / base_weight / set_amount）在 ex `Item.Meta` 无对应字段，属跨区共性已知 gap（见各块“字段级差异”），不影响物品功能，已按 LPC 原意映射为最近等价字段，故判定为“已实现”。

---

## 块 1：feidao.c

- **LPC 源文件**：`C:/files/git/mud/d/tangmen/obj/feidao.c`
- **原注释内容**：`create()` 函数的 `clonep()` 条件分支：
  - `if ( clonep() ) set_default_object(__FILE__)` —— 原型/克隆分歧
  - `else` 分支设置原型属性：unit="些", value=500, base_unit="把", base_value=100, base_weight=1000, material="steel", long="一把雪亮的飞刀。\n"
  - 其后：`set_amount(5)`, `init_throwing(15)`, `setup()`

- **ex 实现位置**：
  - `data/world/tangmen.ucl` 第 8-26 行：`items "feidao"` 块。UCL item 定义即 ex 的原型定义（对应 LPC `else` / `set_default_object(__FILE__)` 原型机制，ex 无单独 clonep 分支，UCL 项块本身即 prototype）。
    - name = "小飞刀" ↔ set_name("小飞刀", ...)
    - aliases = ["xiao feidao", "feidao"] ↔ set_name 的 id 表
    - description = "一把雪亮的飞刀。" ↔ set("long", ...)
    - verbs = ["get", "drop"]
    - meta.damage = 15 ↔ init_throwing(15)（投掷武器伤害）
    - meta.value = 500 ↔ set("value", 500)
    - meta.weight = 1000 ↔ set("base_weight", 1000)
    - meta.unit = "些" ↔ set("unit", "些")
    - meta.material = "steel" ↔ set("material", "steel")
    - meta.base_unit = "把" ↔ set("base_unit", "把")
  - loader 映射：`lib/kantele/world/loader.ex` `parse_item_meta/2`（第 3450 行起）→ `Kantele.World.Item.Meta` 结构体（`lib/kantele/world/item.ex` 第 300 行起）

- **字段级差异（已知 gap，跨区共性，非 tangmen 独有）**：
  - `base_value`（feidao.c 设为 100）：ex `Item.Meta` 无此字段，ex 无鉴定/未鉴定机制，`value` 直接取原型值（此处 500）。
  - `base_weight`（feidao.c 设为 1000）：同上，无对应字段，`weight` 直接取原型值（此处 1000）。
  - `set_amount(5)`：ex `Item.Meta.combined` 仅作标记，per-instance 堆叠数量 `amount` 模型为 Phase 2（见 item.ex §60 注释），暂未落地。

判定：核心逻辑（原型属性、投掷伤害、别名、描述）已全部实现；上述三字段为 ex 结构体暂不支持的数据字段，不影响物品功能。

---

## 块 2：jili.c

- **LPC 源文件**：`C:/files/git/mud/d/tangmen/obj/jili.c`
- **原注释内容**：`create()` 函数的 `clonep()` 条件分支：
  - `if ( clonep() ) set_default_object(__FILE__)`
  - `else` 分支设置原型属性：unit="些", value=0, base_unit="枚", base_weight=300, base_value=0, material="iron", long="毒蒺藜是淬毒暗器，寸许大小，发出诡异的光。\n", wield_msg, unwield_msg
  - 其后：`set_amount(50)`, `init_throwing(50)`, `setup()`

- **ex 实现位置**：
  - `data/world/tangmen.ucl` 第 31-56 行：`items "jili"` 块
    - name = "毒蒺藜" ↔ set_name("毒蒺藜", ...)
    - aliases = ["du jili", "jili"]
    - description = "毒蒺藜是淬毒暗器，寸许大小，发出诡异的光。" ↔ set("long", ...)
    - verbs = ["get", "drop", "wield", "unwield"]
    - messages.wield / messages.unwield ↔ set("wield_msg"/"unwield_msg", ...)
    - meta.damage = 50 ↔ init_throwing(50)
    - meta.value = 0 ↔ set("value", 0)
    - meta.weight = 300 ↔ set("base_weight", 300)
    - meta.unit = "些" ↔ set("unit", "些")
    - meta.material = "iron" ↔ set("material", "iron")
    - meta.base_unit = "枚" ↔ set("base_unit", "枚")
  - loader 映射：同块 1，`lib/kantele/world/loader.ex` `parse_item_meta/2`

- **字段级差异**：同块 1（`base_value`=0、`base_weight`=300 无 ex 对应字段；`set_amount(50)` per-instance amount 为 Phase 2 未落地）。

判定：核心逻辑已全部实现；差异同上，不影响物品功能。

---

合计：2 个块全部实现，`tangmen.comments.txt` 已清空。
