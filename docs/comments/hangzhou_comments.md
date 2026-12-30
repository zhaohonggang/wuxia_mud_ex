# hangzhou.comments.txt 迁移记录（#56，964 行 / 55 块）

`data/world/hangzhou.comments.txt` 共 964 行，55 个 LPC 源文件块（房间 5、NPC 及其携带物 24、物品/食物/兵器 26），已逐块对照 LPC 源码、UCL 数据与 Elixir 引擎核对。

## 一、房间（5 块）

1. **`kedian.c` `valid_leave`**：UCL `rooms.kedian.valid_leave` 已有两条房租门禁（`up` 要求 `!rent_paid`、`west` 要求 `rent_paid`），逐字文案对齐 LPC，`enforceable?/1` 为真；无需新增引擎代码。
2. **`kedian3.c` `valid_leave`**：LPC `dir == "out"` 时 `me->delete_temp("rent_paid")`。`RoomLeaveHandlers` 新增 `"hangzhou:kedian3" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`，与 `fuzhou:rongcheng2` / `taishan:kedian2` 同路。
3. **`liuzhuang.c` `do_knock`**：仅 `notify_fail` 提示文案，已有 `RoomActionHandlers` 的 `MessageOnly` 覆盖。
4. **`tiejiangpu.c` `valid_leave`**：UCL 已有 `direction = "~"` 的通用提示与 `direction = "west"` 的 `dir == 'west' && (int)me->query_temp('marks/ouyezi')` 门禁，无需新增引擎代码。
5. **`loveroom.c`**：
   - `do_order` / `do_open` / `do_close` 及 `create_food` / `create_water` / `create_wine` 的 11 道宴席物品在 `Kantele.World.RoomActions.Hangzhou.Loveroom.Order` 中已按房 state `loveroom.items` 记录（20000 铜币、`order party` / `order end`、三色江湖通告）；`create_*` 的物品实体化受 `Room.move_object/2` 未落地限制，以房 state 数据等价保留。
   - **`valid_leave`**：LPC 以房间 `order_owner` 判断，包租者未 `order end` 前不可离场。因判定依赖房间 state 而非 `mover.meta.temp`，数据驱动 `LpcCondition` 无法求值，故在 `Kantele.World.Room` 的 `Room.Callbacks` 实现 `check_exit_vetoes/4` 中增加 `loveroom_order_veto/2`（按房间 id 特化，无论 `enforce_exit_vetoes` 开关均拦阻，文案「先用 order end 结束后再走.\n」）。`Order.owner/1` 公开供 veto 与 `RoomItemInit` 共用。
   - **`do_broadcast`**：新增 `Kantele.World.RoomActions.Hangzhou.Loveroom.Broadcast`，注册 `"hangzhou:loveroom"` 的 `do_broadcast`；仅当房 state `%{owner: character.id, type: "party"}` 时连续三次发「【江湖通告】{name}在杭州楼外楼和某人幽会！！！\n」（近似 LPC 红/绿/青三色 `message("channel:chat", ..., users())`），否则 `:not_handled`。
   - **`init`**：`RoomItemInit.on_enter(conn, "hangzhou:loveroom", _present_fun)` 在 `order_owner` 存在时把玩家 `food`、`water` 各整除 2 并 `Records.save/1`。

## 二、NPC（约 18 块）

6. **`honghua/huo.c`**：
   - `unconcious() { die(); }` → UCL `characters.huo.unconcious = "die"`。
   - `recognize_apprentice` → UCL `teach.recognize` 配置 `profile = "hangzhou_huo"`、`allowed_skills = ["muslim"]`、`once_temp = "can_learn/huoqingtong"`；`SectMaster.check_recognize_gate/6` 新增 `hangzhou_huo_recognize/3`：非 `muslim` → 「找你师父去，别来烦我。」；首次 `muslim` → `sigh` + 「我就教你一些回文，假如你哪时见到红…唉，还是算了吧。」并置 `can_learn/huoqingtong = 1`；之后静默放行。
   - `ask_skill1` 三分之剑法门控由既有 `SectMasterUnlockPerform` 覆盖。
7. **`npc/jiangong.c`**：
   - **`ask_mine()`**：新增 `Kantele.World.InquiryHandlers.HangzhouMineJob`，UCL `mine` / `采矿` 由 `jobs_job` 切为 `kind = "hangzhou_mine_job"`；按 LPC 六道门顺序逐字落地（`job/mine`、`exp < 10000`、`exp > 300000 && mark/job_mine2 > 1000`、`qi < 120`、`str < 28`、`interactive`）与领活文案。
   - **`do_mine()` / `do_move()` / `working()` / `halt_working()`**：新增 `Kantele.World.NpcActions.HangzhouMine`，`NpcActionHandlers` 将 `"hangzhou:kuangshan"` 的 `mine` 切至该模块（原通用 `Jobs` 配置保留但不再被该房间使用）。`do_mine` 三道门（忙、未领活、同房持 `job/step` 者 >= 15）+ 置 `job/step = 1` / `start_busy(1)` / 「你开始工作。」；`do_move()` 由 `working/1` 的篮子上下井流程内联处理，无独立 EX 模块，随 `working/1` 一并覆盖；`working/1` 完整实现 LPC 16 段 `switch` 的逐段气力伤害与播报，第 16 段结算监工评语（`str >= 35` 分两支）、`product/cuprum_ore` 增 `10 + (str - 28)`、清两枚 temp、`mark/job_mine2 + 1`、`combat_exp < 300000` 时 `b = 40 + random(15)` 并加经验/潜能/徒手熟练度、发 `100 + (str - 28) * 3` 铜钱与两句私有文案；`halt_working/1` 广播摔工具文案并清两枚 temp。
   - **`accept_object()`**：UCL `accept` 改为 `{ kind = "hangzhou_jiangong" }` + `{ kind = "any" accept = false }`；loader 白名单加 `"hangzhou_jiangong"`；新增 `Kantele.World.HangzhouJiangongAccept`，按 `job/hz_cuprum_ore` 欠货量计 `ceil(debt / 100) * 10000` 文：不足播「就这点？一边儿去！」并拒收，足额播「算了，就不追究你了。」并回 `delete_marks: ["job/hz_cuprum_ore"]`，无欠货播「眉开眼笑…却不理会$n」照收；`GiveEvent.result_character_object/2` 新增 `delete_marks/2` 落盘，`Room.GiveRequestEvent` 新增 `from_job_hz_cuprum_ore` 字段供处理器读取。
   - **`ask_transit()`**：既有 `InquiryHandlers.TransitJob` 的 `"hangzhou"` profile 已完整覆盖（门禁、欠货赔货、矿石库存扣减、推车与 `job/hz_cuprum_ore` / `job/hz_cart` 记录），无需改动。
8. **`npc/xiaoer.c` / `npc/xiaoer2.c`**：
   - `accept_object()`：UCL `characters.xiaoer.accept` 改为 `{ kind = "hangzhou_xiaoer" min = 500 }` + `{ kind = "any" accept = false }`；loader 白名单加 `"hangzhou_xiaoer"`；新增 `Kantele.World.HangzhouXiaoerAccept` 收 >= 500 钱币，回「小二一哈腰，说道：多谢您老，客官请上楼歇息。」与 `temp_set: %{"rent_paid" => 1}`，打通 `kedian` / `kedian3` 房租闭环。两个 accept 处理器均优先读取实例 `meta.amount`，与 LPC `ob->value()` 一致。
   - `greeting()`：UCL `greetings` 已含两句随机池，以 `{respect}` 对齐 `RANK_D->query_respect(ob)`；`init()` 的 `interactive && !is_fighting` 由通用问候调度覆盖。
9. **`npc/qianlong.c`**：`unconcious = "die"`；`do_kneel()` 已由 `Kantele.World.NpcActions.Kneel` 覆盖（陈家洛打断、弱者踢至 `hangzhou:liuheta` 并扣 20 气与 1% 经验、重复 `marks/qianlong` 拒绝、+10000 经验奖励）。
10. **`npc/yuenv.c`**：
    - `unconcious = "die"`。
    - `teach_me()`：UCL `越女剑术` 由 `"(: teach_me : )"` 改为 `kind = "yuenv_teach_me"`；新增 `Kantele.World.InquiryHandlers.YuenvTeachMe`，按 LPC 四门（非女性、已会 `yuenv-jian`、`dex < 36`、`dodge < 270`）逐字拒绝，通过后 `say` + 授 `yuenv-jian` 10 级 + 绿色「你学会了越女剑术！」+ `say` 收尾。
    - `accept_ask("西子捧心")`：UCL inquiries 新增 `kind = "sect_master_grant"`，`perform_id = "yuenv-jian/xin"`、`level_order = ["yuenv-jian", "max-neili"]`、`min_levels = { yuenv_jian = 140 max_neili = 2800 }`，走 `SectMasterGrant`。
11. **`npc/dao-ke.c` / `npc/jian-ke.c` `init()`**：与 `d/taishan/npc/{dao-ke,jian-ke}.c` 的盟主迎宾逻辑相同，由 `Kantele.World.NpcInit.Taishan` 按名称跨区覆盖；`player.id == "mengzhu"` 的近似与 `clone/npc/meng-zhu.c::winner` 未建模问题见「已知差异」。
12. **其余 `honghua/*.c` 19 块（`an`、`chang1`、`chang2`、`chen`、`jiang`、`lu`、`luo`、`meng`、`shi`、`wei`、`wen`、`xinyan`、`xu`、`yang`、`yu`、`zhang`、`zhou`、`zhouyi` 等）与 `honghua/obj/*.c`、`npc/dabei.c` / `npc/smith.c`**：仅继承 / `clonep()` 模板或由既有 NPC 机制覆盖，无行为缺口。

## 三、物品、食物与兵器（26 块）

13. **`obj/shuzhi.c` `fire()`**：`FireCommand.start_fire/5` 增加 `room_warm(character.room_id) >= 40` 门槛（优先读 `Room.get_state_by_id(room_id, "warm")`，兼容 `attrs["warm"]`），命中即「这里已经够热的了，你还是换个地方点火吧。」；并新增 `fire_texts(%{id: "hangzhou:shuzhi"})` 的专属逐字播报「{npc}用火折点燃了大树枝，一片红红的火光映红了四周。\n」/「你用火折点燃了大树枝，一片红红的火光映红了四周。\n」。
14. **`honghua/obj/*.c`**（`cuiyu`、`huangshan`、`shortsword`、`tiebian`、`tiedan`、`tiejiang`）、**`npc/obj/*.c`**（`baozi`、`chicken`、`cloth`、`fish`、`geng`、`goupi`、`jiuping`、`pork`、`shrimp`）、**`obj/*.c`**（`eluanshi`、`shitou`）：全部为 `create()` 的 `clonep()` 蓝图/副本属性分支（`set_weight` / `set_amount` / `set("food", ...)` / 材质与 wield_msg 等），静态属性已由 `data/world/hangzhou.ucl` items 覆盖，无行为缺口。

## 已知差异（非缺口）

- `loveroom.c` 的 `create_food` / `create_water` / `create_wine` 以房 state `items` 记录 11 道宴席，不生成地面实体实例（`Room.move_object/2` 尚未落地）；`message("channel:chat", ..., users())` 的全服三色通告以本房 `broadcast_vision` 三次近似。
- `dao-ke` / `jian-ke` 的 `init()` 沿 `taishan_comments.md` 既有近似：未建模 `clone/npc/meng-zhu.c` 与其 `winner` 竞技场胜利者状态，当前按 `player.id == "mengzhu"` 判定盟主。
- `HangzhouMine` 的 LPC `start_busy(bind(working), bind(halt_working))` 心跳驱动 16 拍在本引擎按「每次输入 mine 推进一步」实现（`NpcActions.Jobs` 惯例），公开 `working/1` 与 `halt_working/1` 供中断路径与测试直接调用。
- `accept_object` 两个专用处理器优先使用实例 `meta.amount`，比既有 `FuzhouXiaoerAccept` 等只读定义 `meta["amount"]` 更贴近 LPC `ob->value()`；不影响既有 UCL 数据。

## 验证结果

- `python scripts/validate_ucl.py data/world/hangzhou.ucl` ✅ All checks passed。
- `mix compile` EXIT 0（无新增警告）。
- `mix format --check-formatted` 本批 18 个新增/主要改动 `.ex`/`.exs` 文件全过。
- 定向 12 文件回归：**172 tests, 0 failures**（含新增 `hangzhou_comments_test.exs` 23 tests）。
- 同步修正两处陈旧精确断言：`npc_action_handlers_test.exs`（`hangzhou:kuangshan` `mine` → `HangzhouMine`）、`exit_veto_runtime_test.exs`（#54 给 `xiyu:xxh6` 补外层守卫后未限定清单由 3 → 2）。
- `data/world/hangzhou.comments.txt` 已清空。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/hangzhou.ucl` | `huo`/`qianlong`/`yuenv` `unconcious = "die"`；`huo.teach.recognize`；`jiangong` inquiries/accept；`xiaoer` accept；`yuenv` inquiries；清空 `.comments.txt` |
| 引擎 | `lib/kantele/world/room_leave_handlers.ex` | `"hangzhou:kedian3"` 离房清 `rent_paid` |
| 引擎 | `lib/kantele/world/room.ex` | `loveroom_order_veto/2`；`GiveRequestEvent.from_job_hz_cuprum_ore` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_accept_rules/1` 白名单加 `"hangzhou_xiaoer"` / `"hangzhou_jiangong"` |
| 引擎 | `lib/kantele/character/events/give_event.ex` | 两个 accept kind 分发、`rule_hit`、`delete_marks/2` |
| 引擎 | `lib/kantele/character/commands/fire_command.ex` | `room_warm/1` 门槛与 `hangzhou:shuzhi` 专属播报 |
| 引擎 | `lib/kantele/sect_master.ex` | `"hangzhou_huo"` recognize profile |
| 引擎 | `lib/kantele/world/room_item_init.ex` | `loveroom` `init` food/water 减半 |
| 引擎 | `lib/kantele/world/room_action_handlers.ex` | 注册 `do_broadcast` |
| 引擎 | `lib/kantele/world/npc_action_handlers.ex` | `hangzhou:kuangshan` `mine` → `HangzhouMine` |
| 引擎 | `lib/kantele/world/inquiry_handlers.ex` | 注册 `hangzhou_mine_job` / `yuenv_teach_me` |
| 引擎（新增） | `lib/kantele/world/room_actions/hangzhou/loveroom/broadcast.ex` | `do_broadcast` |
| 引擎（新增） | `lib/kantele/world/inquiry_handlers/hangzhou_mine_job.ex` | `ask_mine` |
| 引擎（新增） | `lib/kantele/world/npc_actions/hangzhou_mine.ex` | `do_mine` / `working` / `halt_working` |
| 引擎（新增） | `lib/kantele/world/inquiry_handlers/yuenv_teach_me.ex` | `teach_me` |
| 引擎（新增） | `lib/kantele/world/hangzhou_xiaoer_accept.ex` | `xiaoer.accept_object` |
| 引擎（新增） | `lib/kantele/world/hangzhou_jiangong_accept.ex` | `jiangong.accept_object` |
| 引擎 | `lib/kantele/world/room_actions/hangzhou/loveroom/order.ex` | 公开 `owner/1` |
| 测试（新增） | `test/kantele/world/hangzhou_comments_test.exs` | 23 tests |
| 测试 | `test/kantele/world/npc_action_handlers_test.exs`、`test/kantele/world/exit_veto_runtime_test.exs` | 同步陈旧断言 |
