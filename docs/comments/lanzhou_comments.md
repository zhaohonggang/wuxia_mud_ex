# lanzhou_comments.md — .comments.txt 迁移记录（Zone: lanzhou）

源文件：`data/world/lanzhou.comments.txt`（430 行，25 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1/2/5/9. beimen.c / dongmen.c / nanmen.c / ximen.c — look_gaoshi（通缉告示）

**LPC 源**：`C:/files/git/mud/d/lanzhou/{beimen,dongmen,nanmen,ximen}.c::look_gaoshi`

**原注释**：`# UNHANDLED FUNCTION: look_gaoshi`（四块相同）

**LPC 原文**：`return FINGER_D->get_killer() + "\n         兰州知府\n                     耶律巡\n";`

**ex 实现**：`lanzhou.ucl` 四间房 `item_desc.gaoshi = { kind = "finger_d_killer" footer = "\n         兰州知府\n                     耶律巡\n" }`，`lib/kantele/world/item_desc_handlers.ex` 已注册四房 `"finger_d_killer" => {FingerDKiller, :run}`，`FingerDKiller` 运行时拼 `FINGER_D->get_killer()` 与落款。

**差异**：无。

---

## 3. guangchang.c — do_zuan（明教弟子钻地道）

**LPC 源**：`C:/files/git/mud/d/lanzhou/guangchang.c::do_zuan`

**原注释**：
```
# if (me->is_busy() || me->is_fighting())  →
# if (me->query("family/family_name") != "明教")  →
# UNHANDLED FUNCTION: do_zuan
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/lanzhou/guangchang/zuan.ex` + `room_action_handlers.ex` 注册 `"lanzhou:guangchang" => %{"do_zuan" => ...}`：
- 忙碌或战斗中 → 「等你忙完了再说吧！\n」
- 非明教 → 「什么？\n」
- 明教 → `start_busy(1)`、私发「你趁人不注意，悄悄地钻进地道。\n」、移入 `mingjiao:didao2`。

**差异**：无。

---

## 4. huasen.c — 五香花生 create / clonep

**LPC 源**：`C:/files/git/mud/d/lanzhou/huasen.c`

**原注释**：`else` / `if (clonep())` 两支。

**ex 实现**：`lanzhou.ucl` `items.huasen` 静态定义（food_remaining=1、food_supply=30 等），食物消耗走通用 `eat_command.ex`。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载。

---

## 6. kedian.c — valid_leave（房钱双向门）

**LPC 源**：`C:/files/git/mud/d/lanzhou/kedian.c::valid_leave`

**原注释**：
```
# if ( !me->query_temp("rent_paid") && dir == "up" )  →
# if ( me->query_temp("rent_paid") && dir == "west" )  →
```

**ex 实现**：`lanzhou.ucl` `rooms.kedian.valid_leave` 保留两条内联 `condition`，`LpcCondition` 支持 `query_temp` / `dir` / `&&` / `!`，受 `enforce_exit_vetoes` 灰度开关控制；文案逐字对齐（含店小二两句拦阻）。

**差异**：同 `huanghe:kedian`，由灰度开关控制启用。

---

## 7. kedian3.c — valid_leave（离房删 rent_paid）

**LPC 源**：`C:/files/git/mud/d/lanzhou/kedian3.c::valid_leave`

**原注释**：`# if ( dir == "out" )  →`

**LPC 原文**：`if ( dir == "out" ) me->delete_temp("rent_paid");`

**ex 实现（本次补齐）**：`lib/kantele/world/room_leave_handlers.ex` 新增 `"lanzhou:kedian3" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`。

**差异**：无。

---

## 8. npc/cainong.c — inherit F_VENDOR

**原注释**：`# inherit F_VENDOR;`

**ex 实现**：`lanzhou.ucl` `characters.cainong` 的 `goods` / `vendor` 数据驱动商贩链路已覆盖。

**差异**：无。

---

## 10. npc/qian.c — inherit F_BANKER

**原注释**：`# inherit F_BANKER;`

**ex 实现**：`lanzhou.ucl` `characters.qian` 的钱庄配置已覆盖，存取走通用银行链路。

**差异**：无。

---

## 11/12/13. npc/xiaoer.c / xiaoer2.c / xiaoer3.c — greeting / init

**LPC 源**：`C:/files/git/mud/d/lanzhou/npc/xiaoer{,2,3}.c::init`, `::greeting`

**原注释**：`init` 中 `interactive(ob = this_player()) && !is_fighting()` → `call_out("greeting", 1, ob)`；`greeting` 中 `! ob || environment(ob) != environment()`；`SWITCH POOL: switch(random(2))` 两句台词。

**ex 实现**：`lanzhou.ucl` 三名 `characters.xiaoer{,2,3}` 均已配置：
- `init = { greet_delay = 1 add_actions = ["buy", "list"] }`；
- `greetings = [{ line = "...{respect}，进来喝杯茶，歇歇腿吧。" }, { line = "...{respect}，请进请进。" }]`；
- `MoveEvent.greet/2` 在玩家进入房间且 NPC 不战斗时择一广播，`render_greeting/3` 渲染 `{respect}`。

**差异**：`call_out` 1 秒延迟同步到进房问候；`environment(ob) != environment()` 的离开竞态由进房事件语义天然规避。

---

## 14. npc/xiaofan.c — inherit F_VENDOR

**原注释**：`# inherit F_VENDOR;`

**ex 实现**：`lanzhou.ucl` `characters.xiaofan` 商贩配置已覆盖。

**差异**：无。

---

## 15–25. `npc/obj/*.c` — 11 件物品 create / clonep

**LPC 源**：`npc/obj/{bottle,cloth,gourou,jiouhulu,jiudai,kaoya,maoniurou,shoes,stick,tangbo,tanghulu}.c`

**原注释**：均为 `inherit ITEM/CLOTH/BOOTS/STAFF` + `if (clonep()) set_default_object(__FILE__); else { ...静态属性... }`；其中 `huasen`（第 4 块）与 `bottle/jiouhulu/jiudai` 等继承 `F_LIQUID`，`gourou/kaoya/maoniurou/tangbo/tanghulu` 继承 `F_FOOD`。

**ex 实现**：`lanzhou.ucl` 已定义上述全部物品；饮品/食物消耗走通用 `drink_command.ex` / `eat_command.ex`。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载，无缺口。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/lanzhou.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/lanzhou_comments_test.exs` 3 项） | 19 tests, 0 failures ✅ |
| `lanzhou.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 3 | `guangchang.c::do_zuan` | 明教弟子 `zuan` 钻入 `mingjiao:didao2` | `lib/kantele/world/room_actions/lanzhou/guangchang/zuan.ex` + `room_action_handlers.ex` |
| 7 | `kedian3.c::valid_leave` | `out` 离开删 `rent_paid` | `lib/kantele/world/room_leave_handlers.ex` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 11–13 | `npc/xiaoer{,2,3}.c::init/greeting` | `call_out` 1 秒延迟同步化 | 进房即问候，`environment` 竞态由进房事件语义规避 |
| 4、15–25 | `npc/obj/*::create` | `set_default_object` 静态承载 | 由 UCL 物品定义与通用吃喝链路覆盖 |
| 6 | `kedian.c::valid_leave` | 灰度开关控制 | 与 `huanghe:kedian` 同口径，受 `enforce_exit_vetoes` 控制 |
