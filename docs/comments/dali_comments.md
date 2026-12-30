# dali.comments.txt 迁移记录（#58，1399 行 / 58 块）

`data/world/dali.comments.txt` 共 1399 行，58 个 LPC 源文件块（房间 5、NPC 17、NPC 携带物 33、房间物品 3），已逐块对照 LPC 源码、UCL 数据与 Elixir 引擎核对。

## 一、房间（5 块）

1. **`kedian.c valid_leave`**：UCL `rooms.kedian.valid_leave` 两条房租门禁逐字对齐，已由既有 UCL 覆盖，无行为缺口。

2. **`wangfugate.c valid_leave`**：UCL `rooms.wangfugate.behavior = "guarded_exit"` + `guard_npc = "chu wanli"` + `guard_directions = ["in"]` 已覆盖。

3. **`kedian2.c valid_leave`**：LPC `dir == "out"` 时 `me->delete_temp("rent_paid")`；`Kantele.World.RoomLeaveHandlers` 新增 `"dali:kedian2" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`，离开客店二楼向外移动时清 `rent_paid`（`lib/kantele/world/room_leave_handlers.ex`）。

4. **`heshang.c valid_leave`**：LPC `dex < 25` 时私发「你往藤桥下看了一眼，忽然怕了。」并 `me->unconcious()`，之后仍放行移动（不拦阻）；`RoomLeaveHandlers` 新增 `"dali:heshang" => %{heshang_dex: true}` 与 `apply_heshang_dex/1`，`Stats.dex < 25` 时私发文案 + `Break.unconcious()`（`lib/kantele/world/room_leave_handlers.ex`）。

5. **`lushui.c long()`**：LPC `d/dali/lushui.c::long()` 黄裳（huang shang）在场时按是否开战追加描述；`Kantele.World.Room.dynamic_long/3` 公开，新增 `dali:lushui` 分支、`lushui_long/2`、`fighting?/1`、`fighting?/2`；`look2_command.ex` `room_description/2` 非青草坪分支改调 `Room.dynamic_long/3`，使 look2 文字版与 LookView 共用泸水动态长描述（`lib/kantele/world/room.ex`、`lib/kantele/character/commands/look2_command.ex`）。

## 二、NPC（17 块）

### 已由既有实现覆盖（无需改动）

- `huo.c ask_for_gongzi`：`Kantele.NPC.Huo` 已完整实现（title 门 + `dlpaytimes` + 发 `clone_lib:gold`）。
- `jiading.c ask_me`：`Kantele.NPC.MeInquiries` 的 `{"家丁", "指点武功"}` 分支已实现。
- `xiaoer.c` / `xiaoer2.c greeting`：UCL `greetings` 静态池已覆盖。
- 其余 33 个 `npc/obj/*.c` + `npc/bshangfan.c`、`npc/keshang.c`、`npc/tshangfan.c`、`npc/turou.c`、`npc/wshangfan.c`、`npc/xueboss.c` + `obj/{chahua11,chahua12,chahua13,fuchen,xueli}.c` + 5 个 `F_VENDOR` 商贩：仅 `create()` 的 `clonep()` 蓝图/副本属性，UCL 已覆盖。

### 本批实现

6. **`bing.c init` / `accept_fight`**：
   - `init()`：带 `killer` 通缉条件的玩家进屋 1 拍后由官兵/武将发起开战（无台词）；`Kantele.World.NpcInit.Quanzhen` `@killer_ids` 补 `"dali:bing"`、`"dali:jiang"`、`"dali:laojisi"`，由 `NpcInit` 按 `dali_init?/2` 分发，复用 `NpcInit.Quanzhen.init/3`（`lib/kantele/world/npc_init/quanzhen.ex`、`lib/kantele/world/npc_init.ex`）。
   - `accept_fight()`：新增 `Kantele.NPC.DaliBing.engage_decide/3`，广播「大爷我正想找人杀呐，今天算你倒霉。」后返回 `:allow`；`EngageRule.dynamic_decide/4` 按 `handler` 分发，UCL `characters.bing.engage.fight.handler = "Kantele.NPC.DaliBing"`；合并转换器遗留的 6 条重复 `engage = { fight = { accept = true } }`（Elias 会合并为数组致 `parse_engage` 丢弃整块）（`lib/kantele/npc/dali_bing.ex`、`lib/kantele/npc/engage_rule.ex`、`data/world/dali.ucl`）。

7. **`duanwuwei.c` / `guanjia.c` `accept_fight`**：`kurong-changong >= 30` 方放行，否则 `{:deny, ""}` 静默拒绝（`lib/kantele/npc/dali_duan_family.ex`、`data/world/dali.ucl`）。

8. **`jiading.c` `accept_fight`**：`fight_ok` temp 置位方放行（由 `ask_me`「指点武功」分支置位），否则 `{:deny, ""}`（`lib/kantele/npc/dali_duan_family.ex`、`data/world/dali.ucl`）。

9. **`duanwuwei/guanjia/jiading.c checking` 同构体**：NPC 仍在战斗则 2 拍后重调；玩家不在同房则停；NPC `qi*100/max_qi <= 50` → 播「青出於蓝胜於蓝，不愧是大理段家的好弟子 ! 恭喜你了！」+「你的武功可以进一步深造了！」；段无畏/管家置 `have_fight1 = 1`，家丁升头衔「大理镇南王府家臣」（`upgrade_title`/`clear_title` 先清除旧「大理镇南王府家丁/婢女」再拼接）；否则玩家 `qi < 50%` → 播「看来{respect}还得多加练习，方能在大理段家诸多弟子中出人头地！」；玩家侧 meta 变更通过 `character/meta_patch` 事件投递到玩家 pid，由 `MetaPatchEvent.call/2` 应用并 `Records.save`（`lib/kantele/npc/dali_duan_family.ex`、`lib/kantele/character/events/meta_patch_event.ex`、`lib/kantele/character/events.ex`）。

10. **`xiaoer.c accept_object`**：LPC 与 `d/hangzhou/npc/xiaoer.c` 完全一致（>=500 钱置 `rent_paid`，发「小二一哈腰，说道：多谢您老，客官请上楼歇息。」）；新增 `Kantele.World.DaliXiaoerAccept` 委托 `HangzhouXiaoerAccept.handle/5`；UCL `accept` 改 `kind = "dali_xiaoer" min = 500`，`Loader.parse_accept_rules/1` 白名单加 `"dali_xiaoer"`；`GiveEvent` 4 处加 `{:dali_xiaoer}` 分发 / accumulator / `rule_hit`（`lib/kantele/world/dali_xiaoer_accept.ex`、`lib/kantele/world/loader.ex`、`lib/kantele/character/events/give_event.ex`）。

## 三、NPC 携带物与房间物品（36 块）

- `obj/chahua11.c`、`chahua12.c`、`chahua13.c`、`fuchen.c`、`xueli.c` 等及 `npc/bshangfan.c`、`npc/keshang.c`、`npc/tshangfan.c`、`npc/turou.c`、`npc/wshangfan.c`、`npc/xueboss.c` 6 个 NPC 文件及 33 个 `npc/obj/*.c`、5 个 `F_VENDOR` 商贩：均为 `create()` 的 `clonep()` 蓝图/副本属性分支，静态属性已由 UCL 覆盖，无行为缺口。

## 已知差异（非缺口）

- `bing` 重复 6 条 engage 被 Elias 合并为数组，`parse_engage/1` 只处理 map 会整块丢弃；已合并为单条。
- 模块命名大小写不一致：`Kantele.Npc.EngageRule`（小写 `Npc`）与 `Kantele.NPC.DaliBing` / `Kantele.NPC.DaliDuanFamily`（大写 `NPC`）。
- `{:deny, ""}` 是「静默拒收」合法返回（`room.ex:5418` 跳过空文案渲染），对应 LPC `accept_fight` 直接 `return 0` 无提示。
- NPC 侧 `CallOut` 不能直接改玩家内存，使用 `character/meta_patch` 事件投递到玩家 `pid`。
- `lushui` 黄裳动态 long 的「在场」判定用 `character_present?/2` 按 `id` 与 `name` 双别名匹配，与 LPC `present("huang shang", ...)` 等价。

## 验证结果

- `python scripts/validate_ucl.py data/world/dali.ucl` ✅ All checks passed。
- Docker `mix compile` → EXIT 0（无本批新增警告）。
- `mix format --check-formatted` 本批新增/主要改动 `.ex`/`.exs` 文件全过。
- 定向测试：`test/kantele/world/dali_comments_test.exs` 24 tests, 0 failures；`test/kantele/world/room_action_handlers_test.exs` 8 tests, 0 failures（无回退）。
- `data/world/dali.comments.txt` 已清空（0 字节）。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/dali.ucl` | `bing` 合并 6 条重复 `engage` 并加 `handler = "Kantele.NPC.DaliBing"`；`duanwuwei`/`guanjia`/`jiading` engage 加 `handler = "Kantele.NPC.DaliDuanFamily"`；`xiaoer` accept 改 `kind = "dali_xiaoer" min = 500`；清空 `.comments.txt` |
| 引擎（新增） | `lib/kantele/npc/dali_bing.ex` | `accept_fight` 播报 + `:allow` |
| 引擎（新增） | `lib/kantele/npc/dali_duan_family.ex` | `accept_fight`/`checking`/`upgrade_title`（段无畏/管家/家丁） |
| 引擎（新增） | `lib/kantele/character/events/meta_patch_event.ex` | `"character/meta_patch"` 事件：NPC 跨进程改玩家 `meta.temp`/`meta.title` 并 `Records.save` |
| 引擎（新增） | `lib/kantele/world/dali_xiaoer_accept.ex` | `xiaoer.accept_object` 委托 `HangzhouXiaoerAccept` |
| 引擎 | `lib/kantele/character/events.ex` | 注册 `MetaPatchEvent` 到 `event("character/meta_patch", :call)` |
| 引擎 | `lib/kantele/character/events/give_event.ex` | 4 处加入 `{:dali_xiaoer}` 分发 / accumulator / `rule_hit` |
| 引擎 | `lib/kantele/npc/engage_rule.ex` | `dynamic_decide` 加 `"Kantele.NPC.DaliBing"`、`"Kantele.NPC.DaliDuanFamily"` |
| 引擎 | `lib/kantele/world/npc_init.ex` | `init/3` 加 `dali_init?/2` 分支，复用 `NpcInit.Quanzhen.init/3` |
| 引擎 | `lib/kantele/world/npc_init/quanzhen.ex` | `@killer_ids` 补 `dali:bing`/`dali:jiang`/`dali:laojisi` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_accept_rules/1` 白名单加 `"dali_xiaoer"` |
| 引擎 | `lib/kantele/world/room.ex` | `dynamic_long/3` 公开，新增 `dali:lushui` 分支、`lushui_long/2`、`fighting?/1`、`fighting?/2` |
| 引擎 | `lib/kantele/world/room_leave_handlers.ex` | 新增 `"dali:kedian2"`（`out` 清 `rent_paid`）、`"dali:heshang"`（`heshang_dex`）与 `apply_heshang_dex/1` |
| 引擎 | `lib/kantele/character/commands/look2_command.ex` | `room_description/2` 非青草坪分支改调 `Room.dynamic_long/3` |
| 测试（新增） | `test/kantele/world/dali_comments_test.exs` | 24 tests |
