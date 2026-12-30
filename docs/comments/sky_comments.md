# sky_comments.md — .comments.txt 迁移记录（Zone: sky）

源文件：`data/world/sky.comments.txt`（470 行，30 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1–5. sky1.c–sky5.c — `do_move`（云梯逐层上升）

**LPC 源**：`C:/files/git/mud/d/sky/sky{1..5}.c::do_move`

**原注释**：
```
# if (! arg || arg == "")  →  (return 0)
# if (arg == "yunti")  →  write(守卫拦阻) / message_vision(云梯上升) + me->move(...)
# UNHANDLED FUNCTION: do_move
```

五间房在 `init()` 分别把 `jump` / `move` / `tiao` / `enter` / `up` 注册到各自独立的 `do_move`；`sky.ucl` 已落地这五个 `actions` 映射。

| 房间 | 守卫（`present`） | 拦阻文案 | 上升目标 |
|------|------------------|----------|----------|
| `sky:sky1` | `tie chuanjia` | `只听铁传甲一声暴喝：“这位<respect>，请停步。”` | `sky:sky2` |
| `sky:sky2` | `li xiaoyao` | `只见李逍遥身形一晃，剑如闪电，一剑凌空刺出，剑气纵横，挡住了去路。` | `sky:sky3` |
| `sky:sky3` | `hua yingxiong` | `只听华英雄说道：“这位<respect>，你还是下来吧。”` | `sky:sky4` |
| `sky:sky4` | `kou zhong` \|\| `xu ziling` | `只见一个人影突然晃动，挡在你面前。` | `sky:sky5` |
| `sky:sky5` | `bei chou` | `只见一个人影突然晃动，挡在你面前。` | `mudren:workroom` |

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/sky/yunti.ex` + `room_action_handlers.ex` 为 5 间房注册 `"do_move"`：
- `trailing` 为空或不是 `"yunti"` → `:not_handled`（LPC `return 0`，交回全局 `up`/`enter` 等命令）
- 守卫在场判定走 `Room.characters_for_conn(conn)`（生产房间进程快照，单测可注入 `conn.private.room.characters` 或 `sky_guard_present`），匹配 `id`/`name`/`meta.aliases`；快照为空按 UCL 静态常驻视为在场
- 拦阻文案只 `render_to_player`（LPC `write`），`<respect>` 由 `NpcActions.Helpers.respect/1` 动态计算
- 无守卫：`broadcast_vision("\n$N顺着云梯轻轻一纵，身体便随着气流飘了上去……\n")` + `Helpers.move_to(next)`

**差异**：无。

---

## 6–8、10–11. npc/{hua,li,li2,tie,xu}.c — 静态继承与初值

**LPC 源**：`d/sky/npc/{hua,li,li2,tie,xu}.c`

**原注释**：`# inherit F_UNIQUE;` / `# inherit F_COAGENT;` / `# inherit F_GUARDER;`（无 UNHANDLED CONTENT 块）

**ex 现状**：`sky.ucl` 8 个 `characters` 块（含 `beichou`）已落地姓名、别名、属性、技能映射、随身装备与聊天/战斗台词；`tie` 已有 `coagents = [{ id = "li xunhuan", startroom = "sky:tianmen" }]`。

**差异**：`F_UNIQUE` / `F_COAGENT` / `F_GUARDER` 由 UCL 静态常驻与引擎通用 `coagents` / `guarded_exit` 承载，无克隆去重层。

---

## 9、12. npc/kou.c、npc/xu.c — `kill_ob` 同伴互救

**LPC 源**：`d/sky/npc/kou.c::kill_ob`、`d/sky/npc/xu.c::kill_ob`

**原注释**：`# if (guard && !guard->is_fighting()) → message_vision (CYN '$N大怒道：阁下欺人太甚，别怪我无情！\n' NOR, guard);`

**ex 实现（本次补齐）**：`sky.ucl` `characters.kou` 增 `coagents = [{ id = "xu ziling", startroom = "sky:sky4", help_msg = "{npc}大怒道：阁下欺人太甚，别怪我无情！\n" }]`，`characters.xu` 增对称项（指向 `"kou zhong"`）。
- 引擎 `CombatEvent.notify_coagents/3` 按 `id` + `startroom` 找到同房间帮手 pid，投递 `coagent/help`；
- `CoagentEvent.help/2` 在 `help_msg` 模式下复刻 LPC `kill_ob` 覆写：`character.room_id != mate_room` 不跨房、已在战斗不参战、不跑 `yun powerup`，同房间广播 `help_msg`（`$N` 指向帮手）并 `combat/start` 双向开战；
- `set_temp("my_killer", ob)` 与 `::kill_ob(ob)` 由 `CombatEvent.record_combat_intent/3`（NPC 分支 `meta.my_killer`）统一承载。

**差异**：无。

---

## 13–22. npc/obj/*.c — 静态装备 `create()` / `setup()`

| 块 | LPC 源 | 原注释 | ex 现状 |
|----|--------|--------|---------|
| 13 | `npc/obj/chijian.c` | `clonep()` 分支 | `sky:chijian` 已落地名称/伤害/重量/挥舞文案 |
| 14 | `npc/obj/chiyoujian.c` | `clonep()` 分支 | `sky:chiyoujian` 已落地 |
| 15 | `npc/obj/cloth1.c` | `clonep()` 分支 | `sky:cloth1` 已落地 |
| 16 | `npc/obj/cloth2.c` | `clonep()` 分支 | `sky:cloth2` 已落地 |
| 17 | `npc/obj/cloth3.c` | `clonep()` 分支 | `sky:cloth3` 已落地 |
| 18 | `npc/obj/feidao.c` | `clonep()` 分支 | `sky:feidao` 已落地（含 `base_unit`/`base_weight`） |
| 19 | `npc/obj/hands.c` | `clonep()` 分支 | `sky:hands` 已落地 |
| 20 | `npc/obj/jingzhongyue.c` | `clonep()` 分支 | `sky:jingzhongyue` 已落地 |
| 21 | `npc/obj/pangukai.c` | `clonep()` 分支 | `sky:pangukai` 已落地 |
| 22 | `npc/obj/renou.c` | `UNHANDLED FUNCTION: setup` | `sky:renou` 已落地；`setup()` 为空函数 |

**差异**：`clonep()` 的「定义默认属性 vs 副本 `set_default_object`」区分由 UCL 静态定义承载；`chijian` 的 `rigidity = 8000` 未在 `Item.Meta` 建模（仅影响锻造硬度，本区无锻造流程）。

---

## 23. obj/heshibi.c — `do_eat("xi")` 与 `xiqu1`–`xiqu7`

**LPC 源**：`C:/files/git/mud/d/sky/obj/heshibi.c`

**原注释**：
```
# else → message_vision 惨叫/筋脉尽断
# if (max_neili>5000 && max_jingli>1200 && combat_exp>2000000 && force>330) → 光华稍退/奖励文案
# if (!id(arg)) / me->is_busy() / me->query("power/何氏壁") → do_eat
# UNHANDLED FUNCTION: do_eat / setup / xiqu1..xiqu7
```

**ex 实现（本次补齐）**：
- `sky.ucl` `items.heshibi` 增 `actions = [ { verb = "xi" handler = "do_xi_heshibi" } ]`；`ItemActionHandlers` 注册 `"do_xi_heshibi" => {Kantele.World.ItemActions.SkyXi, :run}`
- `lib/kantele/world/item_actions/sky_xi.ex` 复刻门序：`id(arg)`（经 `Item.matches?`）→ `Combat.busy?` → `Helpers.flag?("power/何氏壁")` → 贴壁起手文案 + `start_busy(60)` → 起链
- `lib/kantele/character/events/sky_xi_step_event.ex` + `events.ex("character/sky_xi_step")` 以玩家进程自投递实现 `call_out("xiqu1", 5)` → `xiqu2` → `xiqu3` → `xiqu4` → `xiqu5` → `xiqu6(2)` → `xiqu7(2)`，每拍逐字广播原文，按 `meta.temp["sky_xi/issued_at"]` 比对防过期定时器
- `xiqu7`：随机 `exp=30000+random(10000)`、`pot=5000+random(3000)`、`li1/li2=300+random(100)`；四门全过则加经验/潜能（封顶 `Stats.potential_limit`）、加最大内力/精力、全满气血/精/内力/精力/饱食/饮水、`LearnGate.improve_skill("force")`、清全部 condition、置 `meta.env["power/何氏壁"] = 1`、中文数字奖励文案（`chinese_number`）；否则广播惨叫、置 `die_reason` 并 `Damage.die`
- 末尾广播「何氏壁上的光华渐渐消逝，变成了一堆粉末。」并从背包/房间销毁实例

**差异**：`improve_skill("force", 20000)` 按项目统一折算等级 +1；`eff_qi`/`eff_jing` 由 `Vitals` 的 `qi`/`jing` 承载。

---

## 24–26. obj/jue.c、obj/miji1.c、obj/miji2.c — 静态秘籍

**原注释**：`# else →` / `# if (clonep()) →` 分支

**ex 实现（本次修正）**：`sky.ucl` 的 `book.skill` 由转换器截断名修正为 LPC 原技能 id：`jue` → `changsheng-jue`、`miji1` → `tiexian-quan`、`miji2` → `siji-jianfa`；其余 `exp_required`/`jing_cost`/`difficulty`/`max_skill` 与 LPC 一致。读书走 `StudyCommand` / `ItemStudy`。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载。

---

## 27. obj/miji3.c — 静态秘籍

**原注释**：`# else →` / `# if (clonep()) →`

**ex 实现（本次修正）**：`sky.ucl` `items.miji3` `book.skill` 修正为 `feilong-shou`（李逍遥家传飞龙探云手）。

---

## 28. obj/sheli.c — `do_eat("xi")` 与 `xiqu1`–`xiqu7`

**LPC 源**：`C:/files/git/mud/d/sky/obj/sheli.c`

**原注释**：与 `heshibi.c` 同构，成功门额外要求 `me->query("power/何氏壁")`，成功置 `power/魔尊舍利 = 1`（不提升 `force` 技能）。

**ex 实现（本次补齐）**：`sky.ucl` `items.sheli` 增 `actions = [ { verb = "xi" handler = "do_xi_sheli" } ]`，与 `heshibi` 共用 `SkyXi` + `SkyXiStepEvent`（`kind = "sheli"`）：`call_out("xiqu1", 5)` → `xiqu2` → `xiqu3` → `xiqu4` → `xiqu5` → `xiqu6(2)` → `xiqu7(2)`，逐字广播魔尊舍利七拍文案，成功门 `kind != "sheli" or Helpers.flag?(character, "power/何氏壁")`，成功后置 `meta.env["power/魔尊舍利"] = 1`，失败死因「妄图吸取魔尊舍利，结果全身筋脉尽断而亡。」。

**差异**：同 `heshibi.c`。

---

## 29. obj/shenjiu.c — `do_eat("drink")`

**LPC 源**：`C:/files/git/mud/d/sky/obj/shenjiu.c::do_eat`

**原注释**：
```
# if (! id(arg) && arg != "tianyi shenjiu" && arg != "jiu" && arg != "shenjiu" && arg != "tianyi") →
# if (me->is_busy()) →
# if (random(30) > 1) → 普通的女儿红
# UNHANDLED FUNCTION: do_eat
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_drinks.ex` 增 `SkyShenjiu.drink/4` 并按 `"sky:shenjiu"` 派发（复用 #30 建立的 `DrinkCommand` 自定义钩子）
- 忙门 → 「急什么，小心别噎着了。\n」；`random(30) > 1`（29/30）→ 广播「$N喝了几口，却发现瓶内所装不过是普通的女儿红。\n」并销毁；1/30 → 满回 `qi/jing/neili/jingli`、`LearnGate.improve_skill("force")`、`ConditionEvent.grant("drunk", %{"level" => 500+random(500), "id" => ..., "duration" => 500+random(500)})`、`start_busy(6)`、销毁
- 配套修正 `lib/kantele/world/loader.ex`：`parse_item_meta` 的 `aliases` 改为 `Map.get(meta, :aliases) || Map.get(item_data, :aliases)`——转换器把 `set_name` 别名写在物品块顶层，此前运行时别名全丢（导致 `drink jiu` / `xi heshi` 无法命中）

**差异**：`data/verbs.ucl` 无 `drink` 动词，沿用 `only_do_effect`/自定义 `ItemDrinks` 路由，不依赖 `verbs` 表。

---

## 30. obj/tianxiadan.c — `do_effect(object me)`

**LPC 源**：`C:/files/git/mud/d/sky/obj/tianxiadan.c::do_effect`

**原注释**：`# if (me->is_busy()) →` / `UNHANDLED FUNCTION: do_effect`

**ex 实现（本次补齐）**：
- `sky.ucl` `items.tianxiadan` 增 `only_do_effect = true`
- 新建 `lib/kantele/world/item_eats.ex`（镜像 `ItemDrinks`），按 `"sky:tianxiadan"` 派发 `SkyTianxiadan.eat/4`，并在 `EatCommand.run/2` 的 `edible?` 判定前挂钩（LPC `only_do_effect` 不经过 `verbs`）
- 忙门 → 「急什么，小心别噎着了。\n」；否则置 `temp["last_eat/dan(full)"] = time()`、广播「$N吃下一粒天霞神丹，再也感觉不到任何疲惫。\n」、全满 `qi/jing/neili/jingli`、`LearnGate.improve_skill("force")`、`start_busy(6)`、销毁实例

**差异**：`improve_skill("force", 200000000)` 按项目统一折算等级 +1。

---

## 31. obj/yishu.c — 静态秘籍

**原注释**：`# else →` / `# if (clonep()) →`

**ex 实现（本次修正）**：`sky.ucl` `items.yishu` `book.skill` 修正为 `badao-daofa`；其余字段与 LPC 一致。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/sky.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/sky_comments_test.exs` 7 项） | 14 tests, 0 failures ✅ |
| 更广回归（含 #27–#30、loader、eat/drink 命令） | 78 tests, 0 failures ✅ |
| `sky.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 1–5 | `sky1.c`–`sky5.c::do_move` | 云梯逐层上升与 5 组守卫拦阻 | `room_actions/sky/yunti.ex` + `room_action_handlers.ex` |
| 9、12 | `npc/kou.c`、`npc/xu.c::kill_ob` | 同伴互救链与 `my_killer` | `sky.ucl` `coagents` + `CoagentEvent`/`CombatEvent` 通用机制 |
| 23、28 | `obj/heshibi.c`、`obj/sheli.c` | `xi` 吸能 7 拍链、奖励/死亡与销毁 | `item_actions/sky_xi.ex` + `character/events/sky_xi_step_event.ex` + `events.ex` + `item_action_handlers.ex` + `sky.ucl` |
| 24–27、31 | `obj/{jue,miji1,miji2,miji3,yishu}.c` | 秘籍 `book.skill` 全名 | `sky.ucl` |
| 29 | `obj/shenjiu.c::do_eat` | 天乙神酒 29/30 女儿红与醉酒 | `item_drinks.ex` + `loader.ex` 顶层别名落地 |
| 30 | `obj/tianxiadan.c::do_effect` | 天霞神丹全满/内力提升 | `item_eats.ex` + `eat_command.ex` + `sky.ucl` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 6–11 | `npc/*.c` | `F_UNIQUE` / `F_COAGENT` / `F_GUARDER` | UCL 静态常驻 + 引擎通用 `coagents`/`guarded_exit` 承载 |
| 13–22 | `npc/obj/*.c` | `clonep()` 与 `set_default_object` | UCL 静态定义承载；`chijian.rigidity` 未建模 |
| 23、28、30 | `obj/{heshibi,sheli,tianxiadan}.c` | `improve_skill` 学习点曲线 | 统一 `LearnGate.improve_skill/2` 等级 +1 |
| 29 | `obj/shenjiu.c` | `data/verbs.ucl` 无 `drink` 动词 | 走 `ItemDrinks` 自定义通道，不依赖动词表 |
