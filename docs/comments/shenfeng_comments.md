# #42 `data/world/shenfeng.comments.txt` 迁移记录

- 源：`C:/files/git/mud/d/shenfeng/**`；生成清单：`data/world/shenfeng.comments.txt`（589 行，28 个生成块）。
- 目标：`data/world/shenfeng.ucl`、`lib/kantele/**`、定向测试 `test/kantele/world/shenfeng_comments_test.exs`。

## 一、逐块核对（已有实现 / 非缺口）

| 生成块 | LPC 源 | 核对结论 |
|---|---|---|
| `caoyuan7.c` | `valid_leave` | 已实现：`shenfeng.ucl` `valid_leave` 条件 `! userp(me) && dir == 'north'`、消息「高昌迷宮NPC立入禁止。」；`LpcCondition` 判定 `direction_scoped?` + `enforceable?`，运行期由 `Room.check_exit_vetoes/4` 拦截。本轮补测试覆盖。 |
| `shenfeng.c` | `do_move sand` / `do_push gate` | 已实现：`RoomActions.Shenfeng.Shenfeng.Sand`（清沙 6 层、房间 `mark/sand`、busy 2）与 `RoomActions.Shenfeng.Shenfeng.Push`（`force >= 300` + `sand >= 5` + `neili >= 1500` 开双向 `enter`↔`yongdao1`、扣 1000 内力，失败震落 `shanjiao` 并扣 200 气昏厥）。 |
| `yongdao3.c` | `do_break gate` / `do_get` / `init` | 已实现：`RoomActions.Shenfeng.Yongdao3.Break`（空手/持武器分支、黄金斧判定、双向开 north→`yongdao4`）、`RoomActions.LonelyBook` `do_get`（`get huangjin fu from gate`）、`shenfeng.ucl` `item_desc` `room_temp_tiers` 对应 `init` 两套描述。 |
| `yushi.c` | `do_move table` | 已实现：`RoomActions.Shenfeng.Yushi.Move`（须 `marks/爬1`、读完即删、双向开 `enter`↔`yongdao5`）。 |
| `obj/skeleton1.c`、`obj/skeleton2.c` | `do_move` | 已实现：`shenfeng.ucl` 物品动作 `do_move_shenfeng_skeleton` → `ItemActions.LonelyBook`（单件 `clone_lib:zhujian2` / `zhujian3` 放房间地面，已领播「可是什么也没发现」）。 |
| `npc/jinxiangyu.c` | `init` / `greeting` switch 池 | 已实现：`characters.jinxiangyu` 静态 `greetings` 两句池 + `init.add_actions = ["buy","list"]`，由 `MoveEvent.greet/2` 随机择一。 |
| `npc/seller.c`、`obj/{skeleton,yudao,yufu,yujian}.c`、`npc/obj/{duandao,duanjian}.c` | `create()` 静态字段 | 已在 UCL；本轮补齐 `qcloth`/`ycloth` 的 `armor_prop`、`skeleton3` 的 `is_container`/`max_encumbrance`（见下）。`npc/obj/*.c` 与 `obj/*.c` 均按类别覆盖。 |

## 二、本轮补齐的缺口

1. **`bridge1.c` / `bridge2.c::do_zou`**（新 `RoomActions.Shenfeng.Bridge.Zou`，两房共用）
   - `zou bridge` 要求 `Stats.skill(stats, "dodge") >= 100`（LPC `query_skill("dodge", 1)`），不足播「你战战兢兢地向前迈出两步……危桥一阵狂\n颤，吓得你赶忙收回了脚步。」；参数非 `bridge` → 「你要走什么？」。
   - 成功：旧房广播「\\n只见$N轻轻跃上独木桥，飘然而去。\\n」→ 移至对岸 → 新房广播「$N从独木桥上飘然而下，来到了山峰的对面。\\n」。LPC 的 `find_object`/`load_object`/`objectp` 判空在本引擎无失败路径（两桥房恒在 UCL 中）。

2. **`feicui1.c::do_jump`**（新 `RoomActions.Shenfeng.Feicui1.Jump` + `ClothWet`）
   - `jump|tiao pool`：两段 vision → 移至 `shenfeng:feicui2` → 若穿衣（`combat.equipped[:cloth]`）按 `cloth->washed(120 + random(120))` 结算：按材质（cloth +30%、silk -30%、bamboo -50%、steel -70%、leather 不变）得干燥秒数，置 `no_wear`、清 `daub`、`:timer.apply_after` 安排干燥，私发「你身上的<衣名>全湿透了。」。空参数或非 `pool` → `:not_handled`。

3. **`feicui2.c::do_zuan` / `do_climb`**（新 `Feicui2.Zuan` / `Feicui2.Climb`）
   - `zuan hole`：旧房广播（排除本人）「只见<name>紧闭呼吸，一个猛子朝池底的洞钻去。」+ 私发暗流文案 → 移至 `shenfeng:lake3` → 新房广播「\\n$N被暗流从瀑布里抛了出来。\\n\\n」。
   - `climb rattan`：旧房广播（排除本人）「只见<name>顺着青藤爬了上去。」→ 移至 `shenfeng:feicui1` → 新房广播「\\n$N顺着青藤水淋淋地爬了上来。\\n\\n」。

4. **`shamo3.c::init()` / `kill_user()`**（新 `Shamo3.KillUser`，接入 `RoomItemInit.on_enter/3`）
   - 玩家进入 `shenfeng:shamo3` 安排 1 秒后 `:timer.apply_after(1000, ...)` 回调 `fire_kill_user/3`：若玩家已离房/进程已死或房内已有「突鹰」（`clone_lib:quarry_ying`，别名 `"tu ying"`）则跳过；否则广播「\\n突然间，只见一个黑影从天而降。\\n」、生成秃鹰并 `NpcAttack.kill_ob/2` 发起战斗。

5. **`shamo3.c::valid_leave` 三档饮水结算**（`RoomLeaveHandlers` 新增 `shamo3_water`）
   - `water == 0`：写「你已经感到快不行了，冥冥中觉得有人把你抬到龙门客栈。」+ `Damage.unconcious` + 移至 `shenfeng:longmen`。
   - `0 < water < 20`：写「你过度缺水，渴得眼冒金星。」+ `water = 0`。
   - `water >= 20`：`water - 20`。

6. **`shanjiao.c::do_climb("up")` / `shenfeng.c::do_climb("down")`**（新 `Shanjiao.Climb` / `Shenfeng.Climb`）
   - 均为「旧房广播（排除本人）→ 移动 → 私发喘息文案 → 新房广播（排除本人）」三段，保留 LPC 的「气喘嘘嘘」「战战兢兢」原文。

7. **`shibi.c::create()` 10% 随机物品集**（`shenfeng.ucl` `room_object_sets "shibi"`）
   - 原 `room_items "shibi"` 无条件放 `gold`/`bixue`/`skeleton`，现改为 10 组 `sets`：9 个空组 + 1 个宝藏组。Loader `parse_object_sets/3` 用 `Enum.random/1` 抽一组，精确复刻 `random(10) > 8`（10%）概率，且 fidelities 高于此前「等概率分支」的近似做法。

8. **`shishi.c` / `yongdao1.c::do_use` / `do_tiao`**（新共享 `DarkCave` + 四间薄 handler）
   - `use fire`：须持 `fire`、`mark/light` 未置；播各自 vision、写房间 state `"long"` 覆盖与 `"mark/light" = me->query("id")`；`shishi` 通过 UCL `item_desc.wall` 的 `room_temp_tiers` 按 `mark/light` 切换「只见石壁上有一大裂缝……」。`shishi.ucl` 房述恢复为 LPC 初始黑暗描述。
   - `jump|tiao down`：须 `mark/light` 且 `arg == "down"`；播犹豫一跳，若点灯者跳下则清 `mark/light`、恢复黑暗房述并旧房广播「径自拿着火折跳了下去，洞内随即又是一片漆黑。」；`dodge < 150` → 坠至 `shenfeng:yongdao2`（`yongdao1` 坠至 `shenfeng:shishi`）、扣 300 气 + 昏厥 + 新房播「砰」；否则平稳落地播「从上面跳了下来。」。`yongdao1` 两支都销毁火折，成功支另播「手一松，火折子不知掉到哪里去了。」。

9. **`yushi.c::do_climb("bed")`**（新 `Yushi.Climb`）
   - 置 `marks/爬1`（`Yushi.Move` 的前置标记），播「$N一溜身，爬上了玉床。」；重复攀爬提示「你已经在玉床上了。」；错词提示「你要爬上那里？」。

10. **`obj/skeleton3.c::create()` 内藏飞驼金甲**（新 `Feicui1.Skeleton3`，接入 `RoomItemInit.on_enter/3`）
    - `skeleton3` 标 `is_container = true`、`max_encumbrance = 800000`；首次进入 `shenfeng:feicui1` 时经 `SingletonItems.claim("clone_lib:feituo", ...)` 把飞驼金甲装入骸骨容器（幂等），玩家可 `get feituo from skeleton`。

11. **静态物品字段补齐**（`shenfeng.ucl`）
    - `dogrou`：`food_remaining = 4`、`food_supply = 50`。
    - `hulu`：`max_liquid = 15`、`liquid_type = "alcohol"`、`liquid = { type = "alcohol", name = "米酒", remaining = 15, drunk_apply = 3 }`。
    - `qcloth` / `ycloth`：`armor_prop = { armor = 3 }`。

## 三、已知差异（不丢信息）

- `inherit/armor/cloth.c::washed` 依赖衣物独立进程的 `set_temp("no_wear")` / `delete_temp("daub")` / `call_out("dry_cloth", n)`；ex 装备槽只是快照，故把 `no_wear` 与干燥定时记在玩家 `meta.temp["armor/cloth/no_wear"]`，并以 `{:dry_cloth, key}` 消息清除。目前 `wear_command` 尚未校验 `no_wear`（与 ex 既有装备系统一致），语义文案与状态完整保留。
- `shamo3.c::kill_user` 的「1 秒后」由 `:timer.apply_after/4` 在独立回调进程执行，无 `conn`；通过房间快照与角色 pid 校验玩家仍在原房，直接 `NpcAttack.kill_ob/2` 起持久战斗，与 LPC 的 `call_out` 语义等价。
- `shishi.c` 的 `message_sort` 折行按 54 列排版，ex 直接输出整段文案（同前批次已知差异）。

## 四、验收

- `mix compile` exit 0；`python scripts/validate_ucl.py data/world/shenfeng.ucl` ✅。
- Elias 全量解析 `TOTAL=77 GOOD=77 BAD=0`；`Loader.load()` `rooms=4410 zones=77 items=2190 chars=3438`，0 unresolved。
- 定向测试 `test/kantele/world/shenfeng_comments_test.exs`：**12 tests, 0 failures**。
- `test/kantele/world/room_action_handlers_test.exs`：新增 `shenfeng:` 9 个房间 id 到 `registered_rooms()` 精确列表。
- 更广回归：待跑（拆 comments 批 + handler/dispatcher 批，防 OOM；不含已知过期 `register_comments_test.exs:128`）。
- `data/world/shenfeng.comments.txt`：已清空（0 字节），所有 28 块已迁移至本文档。
