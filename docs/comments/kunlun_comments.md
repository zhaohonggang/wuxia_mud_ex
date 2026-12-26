# kunlun_comments.md — .comments.txt 迁移记录（Zone: kunlun）

源文件：`data/world/kunlun.comments.txt`（470 行，24 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. bainiushan.c — do_wo / do_breathe / delete_done / valid_leave

**LPC 源**：`C:/files/git/mud/d/kunlun/bainiushan.c`

**原注释**：
```
# if (objectp(me))  →  delete_done
# if (! me->query_temp("marks/wo") )  →  do_breathe
# if (me->is_busy()) / marks/done / liangyi-shengong <120 / >199 / can_improve_skill / qi|jing <40
# if (! arg || (arg != "stone") ) / this_player()->is_busy() / query_temp("marks/wo")  →  do_wo
# UNHANDLED FUNCTION: delete_done / do_breathe / do_wo
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/kunlun/bainiushan/wo.ex` + `room_action_handlers.ex` 注册 `"kunlun:bainiushan" => do_wo`：
  - `arg != "stone"` → 「你要卧在什么上面？\n」；`Combat.busy?` → 「你正忙着呢。\n」；`marks/wo` → 「你已经躺在青石上了。\n」
  - 置 `PlayerMeta.put_temp("marks/wo", 1)` + `Records.save` + 「你侧身躺于青石上，意守丹田，口眼轻闭，双腿自然微曲，全身放松。\n」
- `lib/kantele/world/room_actions/kunlun/bainiushan/breathe.ex` 注册 `do_breathe`：
  - 门序与 LPC 逐字一致：`marks/wo` → `is_busy` → `marks/done` → `liangyi-shengong` 120..199 → `LearnGate.can_improve_skill?/2` → `qi/jing >= 40`（含 LPC 原文「休息一下再来吧息」笔误）
  - 广播「\n$N集聚体内的两仪真气，深深吸进几口气，又缓缓的将其呼出\n体外。$N只觉得全身透彻清凉心定似水，仿佛已物我浑然一体。\n\n」
  - 扣 `random(30)` 精与气（0..29），`SkillUpgrade.improve(stats, "liangyi-shengong")` 升 1 级
  - 置 `marks/done = issued_at`，`Process.send_after(pid, %Event{topic: "character/temp_clear", data: %{key: "marks/done", issued_at: ...}}, 5000)` 对应 `call_out("delete_done", 5, me)`；`lib/kantele/character/events/temp_clear_event.ex` + `events.ex` 在玩家进程按 `issued_at` 比对后清除，防旧定时器误清新标记
- `valid_leave` 的 `delete_temp("marks/wo")`：`lib/kantele/world/room_leave_handlers.ex` 为 `"kunlun:bainiushan"` 的 `southwest` 出口配置 `delete_temp_on_exit: ["marks/wo"]`。

**差异**：`improve_skill("liangyi-shengong", 10 + con*5 + force/2)` 按项目统一 `SkillUpgrade.improve/2` 折算为等级 +1（全库秘籍同口径）。

---

## 2. fufengshan.c — do_climb（攀崖摔落）

**LPC 源**：`C:/files/git/mud/d/kunlun/fufengshan.c::do_climb`

**原注释**：`# if (random(me->query_skill("dodge", 1)) <= 30) → 只见$N一不小心脚下踏空……` / `UNHANDLED FUNCTION: do_climb`

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/kunlun/fufengshan/climb.ex` + `room_action_handlers.ex` 注册 `do_climb`：
- 广播「$N深吸了一口气，飞身向山崖奔去。\n」
- `random(dodge) <= 30`（`dodge=0` 必摔）：`Damage.receive_damage(:qi, 50)` + `Damage.receive_wound(:qi, 50)`、广播「只见$N一不小心脚下踏空，摔了下来。\n」、落回 `kunlun:fufengshan`、私发「你从山上滚了下来，只觉得浑身疼痛无比，还受了几处伤。\n」、他人视角「只见<名>从山上骨碌碌地滚了下来，躺在地上半天爬不起来！\n」
- 成功：他人视角「<名>提一口真气，足尖连点数下，奔上山去。」、移入 `kunlun:sanshengao`、广播「$N从下面的扶峰山山脚爬了上来。\n」

**差异**：无（单测可注入 `params[:roll]` 固定掷骰，生产路径不传）。

---

## 3. qianting.c — valid_leave（西华子守南向）

**LPC 源**：`C:/files/git/mud/d/kunlun/qianting.c::valid_leave`

**原注释**：`# if (dir != "south" || ! objectp(xi = present("xi huazi", this_object()))) →`

**ex 实现（本次补齐）**：`kunlun.ucl` `rooms.qianting` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "xi huazi", guard_directions = ["south"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass" }`。`clone_lib.ucl` `characters.kunlun_xihuazi` 已配 `meta.guarder`（`family = "昆仑派"`、`refuse_other`/`refuse_carry` 逐字文案），`room_characters.qianting` 已挂该 NPC。

**差异**：无。

---

## 4. sanshengtang.c — valid_leave（班淑娴守北向）

**LPC 源**：`C:/files/git/mud/d/kunlun/sanshengtang.c::valid_leave`

**原注释**：`# if (dir != "north" || ! objectp(ban = present("ban shuxian", this_object()))) →`

**ex 实现（本次补齐）**：`kunlun.ucl` `rooms.sanshengtang` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "ban shuxian", guard_directions = ["north"], ... }`。`clone_lib.ucl` `characters.kunlun_banshuxian` 已配 `meta.guarder`（`family = "昆仑派"`），`room_characters.sanshengtang` 已挂该 NPC。`create()` 末尾 `"/clone/board/kunlun_b"->foo()` 由独立留言板系统承载。

**差异**：无。

---

## 5. npc/seller.c — F_VENDOR

**LPC 源**：`C:/files/git/mud/d/kunlun/npc/seller.c`

**原注释**：`# inherit F_VENDOR;`（无 UNHANDLED CONTENT 块）

**ex 实现**：`kunlun.ucl` `characters.seller` 已定义（含 `init.add_actions = ["list", "buy"]`），商店交互走通用 `Shop`/`Vendor` 链路。

**差异**：无。

---

## 6–24. obj/*.c — 静态物品定义与两处自定义物品行为

### 11. obj/lyj-book.c — 两仪剑心得 do_study

**原注释**：`arg != "shu"|"book"|"xinde"` / `jing < 30` / `100 < liangyi-jian <= 180` / `init()` / `UNHANDLED FUNCTION: do_study`

**ex 实现**：`lib/kantele/world/item_study.ex` `LiangyiXinde` 已实现自定义 `do_study`（`StudyCommand` 抢在通用流程之前派发）；本次修正 `item_study.ex` handler 键补 `"kunlun:lyj_book"`（Loader 实际物品 id），`kunlun.ucl` `items.lyj_book` 修正 `name = "两仪剑心得"`（原 `Item`）、`aliases` 补 `"xinde"`、`meta.book.skill = "liangyi-jian"`（原 `"liangyi"`）。

**差异**：`improve_skill(..., gain)` 按统一 `SkillUpgrade.improve/2` 折算等级 +1。

### 24. obj/xiangcha.c — 香茶 do_drink

**原注释**：`COMPLEX IF: if (jing < e_jing ) ...` / `id(arg)` / `is_busy` / `water >= max_water_capacity` / `jing < e_jing` / `is_fighting` / `remaining` 两分支 / `UNHANDLED FUNCTION: do_drink / do_eat`

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_drinks.ex`（新，仿 `ItemStudy` 按物品定义 id 派发）+ `drink_command.ex` 入口挂钩；`KunlunXiangcha` 逐门复刻：忙 →「你上一个动作还没有完成。\n」；水满 →「你已经喝太多了，再也灌不下一滴水了。\n」；补水 25、回精 5（上限 `eff_jing`）、实例 `value = 0`、战斗中 `start_busy(2)`、`remaining - 1` 分「有滋有味地品了几口」/「把剩下的香茶一饮而尽」两分支，归零时从背包销毁实例。
- `kunlun.ucl` `items.xiangcha` 补 `meta.remaining = 2`、`drink_supply = 25`、`only_do_effect = true`、`can_drink = true`（`data/verbs.ucl` 无 `drink` 动词定义，靠 `only_do_effect` 路由）。

**差异**：LPC `eff_jing` 在 ex `Vitals` 无对应字段，回精上限取 `max_jing`；`void do_eat();` 为 LPC 空前置声明，无实现体。

### 6–10、12–23 其余静态 create / clonep / inherit 块

**LPC 源**：`obj/{cloth,da-shitou,dawancha,force-book,fuchen,guzheng,jwqin,kaoya,pao1,pao2,pao3,pao4,rice,sangmending,sword,w-cloth,weiqi}.c`

**原注释**：均为 `if (clonep()) set_default_object(__FILE__); else { ...静态属性... }`（`dawancha` 继承 `F_LIQUID`、`jwqin` 继承 `MI_QIN`）。

**ex 实现**：`kunlun.ucl` 已逐项定义上述 17 个 `items` 块（含 `jwqin` `actions = [{ verb = "play", handler = "play_qin" }]`、`dawancha` `liquid` 块）；吃喝走通用 `eat_command.ex` / `drink_command.ex`，琴类走 `ItemActionHandlers`。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/kunlun.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/kunlun_comments_test.exs` 5 项） | 13 tests, 0 failures（7 文件更广集合 39 tests, 0 failures）✅ |
| `kunlun.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 1 | `bainiushan.c` | `do_wo` / `do_breathe` / `delete_done` / `valid_leave` 清 `marks/wo` | `room_actions/kunlun/bainiushan/{wo,breathe}.ex` + `room_action_handlers.ex` + `room_leave_handlers.ex` + `character/events/temp_clear_event.ex` + `events.ex` |
| 2 | `fufengshan.c::do_climb` | 攀崖摔落扣气/创伤与登顶移动 | `room_actions/kunlun/fufengshan/climb.ex` + `room_action_handlers.ex` |
| 3、4 | `qianting.c` / `sanshengtang.c::valid_leave` | 西华子/班淑娴守卫门 | `kunlun.ucl` `behavior = "guarded_exit"` + `behavior_config` |
| 11 | `obj/lyj-book.c` | 两仪剑心得 id 与书名/技能名对齐 | `item_study.ex` + `kunlun.ucl` |
| 24 | `obj/xiangcha.c::do_drink` | 香茶补水/回精/余量/销毁 | `item_drinks.ex` + `drink_command.ex` + `kunlun.ucl` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1、11 | `bainiushan.c`、`obj/lyj-book.c` | `improve_skill` 学习点曲线 | 统一按 `SkillUpgrade.improve/2` 等级 +1 |
| 4 | `sanshengtang.c::create()` | `kunlun_b->foo()` | 独立留言板系统承载 |
| 6–24 | `obj/*.c` | `set_default_object(__FILE__)` | UCL 静态定义承载 |
| 24 | `obj/xiangcha.c::do_drink` | `eff_jing` 上限与空 `do_eat` 声明 | `max_jing` 替代 `eff_jing`；`do_eat` 为 LPC 死声明 |
